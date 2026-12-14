"""Exercise invitation, confirmation, revocation and release with a simulated game."""

import json
import unittest
from unittest.mock import patch

from roleweaver import backup, recruitment
from tests import test_actions


class RecruitmentTests(unittest.TestCase):
    tearDown = test_actions.ActionsTests.tearDown

    def setUp(self):
        test_actions.ActionsTests.setUp(self)
        self.state.update(source="dm_persistent", player_companion=0)
        self.app.config["provider"] = "openai-compatible"

    def enable(self, value=True):
        return self.app.save_profile(
            dict(self.app.store.get("mira"), recruitable=value)
        )

    def chat(
        self, option="join", action="party:join", speech="Would you travel with us?"
    ):
        event = dict(
            kind="chat",
            npc="mira",
            listener="pc",
            session="game",
            epoch=1,
            event_id="game:17",
            player="test:Aria",
            text=speech,
            speech_format=1,
            party_option=option,
        )

        def reply(config, profile, *args):
            answer = "I could come with you." if action else "I must stay."
            if profile.get("controlled_actions"):
                return json.dumps(dict(speech=answer, action=action))
            return answer

        with (
            patch.object(
                self.app, "queue_work", side_effect=lambda f, *a: (f(*a), True)[1]
            ),
            patch("roleweaver.provider.reply", side_effect=reply) as model,
        ):
            self.app.event(event)
        model.assert_called_once()
        return model.call_args.args[1], self.app.redis.last()

    def offer(self):
        self.enable()
        profile, cmd = self.chat()
        self.assertEqual(profile["party_status"], "join")
        self.assertIn("party:join", [a["id"] for a in profile["controlled_actions"]])
        self.assertEqual(cmd["party_action"], "party:join")
        self.assertEqual(cmd["party_event"], "game:17")
        self.assertEqual(cmd["kind"], "say")
        self.assertFalse(
            cmd["action_choice"] or cmd["story_action"] or cmd["item_action"]
        )
        self.app.event(dict(kind="ack", npc="mira", request=cmd["request"], ok=1))
        self.assertEqual(self.app.redis.last()["kind"], "say")
        return self.confirmation(cmd)

    @staticmethod
    def confirmation(cmd):
        return dict(
            kind="party_confirm",
            npc="mira",
            session="game",
            epoch=1,
            world="test",
            listener="pc",
            offer=cmd["request"],
        )

    def test_profile_default_preservation_and_backup(self):
        self.assertIs(self.app.store.get("mira")["recruitable"], False)
        self.enable()
        profile = self.app.store.get("mira")
        del profile["recruitable"]
        self.assertIs(self.app.save_profile(profile)["recruitable"], True)
        data = backup.export(self.app.store, self.app.salt)
        self.assertIs(backup.validate(data)["npcs"][0]["recruitable"], True)
        del data["npcs"][0]["recruitable"]
        self.assertIs(backup.validate(data)["npcs"][0]["recruitable"], False)
        self.assertIs(
            self.app.duplicate_profile("mira", "kira", "Kira")["recruitable"], False
        )
        for invalid in ("false", "true", 1, None):
            with self.assertRaises(ValueError):
                self.enable(invalid)
            data["npcs"][0]["recruitable"] = invalid
            with self.assertRaises(ValueError):
                backup.validate(data)

    def test_one_confirmation_for_original_listener_only(self):
        event = self.offer()
        for changes in (
            dict(listener="other"),
            dict(offer="unknown"),
            dict(world="other"),
            dict(session="other"),
            dict(epoch=2),
        ):
            self.app.event(dict(event, **changes))
            self.assertEqual(self.app.redis.last()["kind"], "say")
        self.app.event(event)
        cmd = self.app.redis.last()
        self.assertEqual(cmd["kind"], "party_commit")
        self.assertEqual(cmd["party_action"], "party:join")
        self.assertEqual(cmd["listener"], "pc")
        self.assertEqual(cmd["offer"], event["offer"])
        self.assertEqual(cmd["party_event"], "game:17")
        self.app.event(event)
        self.assertEqual(self.app.redis.last(), cmd)

    def test_unchecked_does_not_grant_action(self):
        profile, cmd = self.chat(action="")
        self.assertNotIn("party_status", profile)
        self.assertFalse(cmd["party_action"])
        self.assertFalse(self.app.party_offers)

    def test_temporary_spawn_can_decline(self):
        self.enable()
        self.state["source"] = "dm_temporary"
        profile, cmd = self.chat(action="")
        self.assertEqual(profile["party_status"], "join")
        self.assertFalse(cmd["party_action"])
        self.assertFalse(self.app.party_offers)

    def test_old_bridge_and_native_or_occupied_actors(self):
        profile = self.enable()
        for changes, option in (
            ({}, ""),
            ({}, "taken"),
            ({}, "full"),
            ({}, "dismiss"),
            ({}, "arbitrary"),
            (dict(source="bind"), "join"),
            (dict(source=""), "join"),
            (dict(import_profile="hero"), "join"),
            (dict(live_owner="scene"), "join"),
            (dict(player_companion=1), "join"),
            (dict(dead=1), "join"),
            (dict(possessed=1), "join"),
            (dict(combat=1), "join"),
            (dict(mode="paused"), "join"),
        ):
            with self.subTest(changes=changes, option=option):
                self.assertFalse(
                    recruitment.choices(
                        self.app,
                        "mira",
                        dict(profile),
                        dict(self.state, **changes),
                        dict(event_id="game:1", party_option=option),
                    )
                )

    def test_owner_can_dismiss_even_with_new_invitations_disabled(self):
        self.state["player_companion"] = 1
        self.app.config["companions_enabled"] = False
        profile, cmd = self.chat(
            "dismiss", "party:dismiss", "You can leave our party now."
        )
        self.assertEqual(profile["party_status"], "dismiss")
        self.app.event(self.confirmation(cmd))
        self.assertEqual(self.app.redis.last()["kind"], "party_commit")
        self.assertEqual(self.app.redis.last()["party_action"], "party:dismiss")

    def test_game_rejects_speech_before_player_sees_invitation(self):
        self.enable()
        _, cmd = self.chat()
        self.app.event(dict(kind="ack", npc="mira", request=cmd["request"], ok=0))
        self.app.event(self.confirmation(cmd))
        self.assertFalse(self.app.party_offers)
        self.assertEqual(self.app.redis.last()["kind"], "say")

    def test_guardrail_replacement_drops_party_choice(self):
        self.enable()
        with patch.object(
            self.app.validation,
            "check",
            side_effect=lambda text, phase, *args: (
                "blocked" if phase == "output" else ""
            ),
        ):
            _, cmd = self.chat()
        self.assertFalse(self.app.party_offers)
        self.assertFalse(cmd["party_action"])

    def test_profile_off_before_click(self):
        event = self.offer()
        self.enable(False)
        self.app.event(event)
        self.assertEqual(self.app.redis.last()["kind"], "say")

    def test_expired(self):
        event = self.offer()
        self.app.party_offers["mira"]["expires"] = 0
        self.app.event(event)
        self.assertEqual(self.app.redis.last()["kind"], "say")

    def test_encounter_starts_before_confirmation(self):
        event = self.offer()
        with patch.object(self.app, "encounter_for", return_value={"status": "armed"}):
            self.app.event(event)
        self.assertEqual(self.app.redis.last()["kind"], "say")

    def test_already_taken_before_confirmation(self):
        event = self.offer()
        self.state["player_companion"] = 1
        self.app.event(event)
        self.assertEqual(self.app.redis.last()["kind"], "say")

    def test_server_disables_companions(self):
        event = self.offer()
        self.app.config["companions_enabled"] = False
        self.app.event(event)
        self.assertEqual(self.app.redis.last()["kind"], "say")

    def test_new_actor_after_respawn(self):
        event = self.offer()
        self.state["object"] = "respawned"
        self.app.event(event)
        self.assertEqual(self.app.redis.last()["kind"], "say")
