import json
import time
import unittest
from unittest.mock import patch

from roleweaver import party_banter, backup
from tests import test_checkins


def journal():
    return dict(
        protocol=1,
        token="native-turn",
        actions=[],
        read_only_quests=True,
        quests=[
            dict(
                title="Academy training",
                stage=2,
                completed=0,
                journal="Speak with Herban downstairs.",
                future="UNREACHED SECRET",
            )
        ],
        private_notes="PRIVATE PLAYER NOTES",
    )


class PartyBanterTests(unittest.TestCase):
    setUp = test_checkins.CheckinTests.setUp
    tearDown = test_checkins.CheckinTests.tearDown

    def ready(self):
        test_checkins.CheckinTests.ready(self)
        self.app.cancel_checkin("guard")
        self.app.checkin_last.clear()
        scope = party_banter.identity("test", self.app.salt, "account:traveller")
        for npc in ("guard", "mira"):
            self.app.states[npc].update(
                player_companion=1,
                party_context_protocol=1,
                party_owner="native-owner-token",
                party_identity=scope,
            )
        with patch.object(self.app.pool, "submit") as submit:
            self.app.start_checkin(
                "guard",
                "party",
                dict(checkins={"party": "mira"}, party=True, social=True),
            )
        submit.assert_not_called()
        self.assertEqual(self.app.redis.last()["kind"], "party_context")
        return self.app.checkin

    def context(self, item):
        command = self.app.redis.last()
        with patch.object(self.app.pool, "submit") as submit:
            self.app.event(dict(command, kind="ack", ok=1, party_story=journal()))
        self.assertEqual(submit.call_count, 1)
        self.assertNotIn("context_request", item)

    def generate(self, item, speech, inspect=None):
        def reply(config, profile, memories, history):
            if inspect:
                inspect(profile, memories, history)
            return speech

        with (
            patch("roleweaver.checkins.provider.reply", side_effect=reply),
            patch.object(self.app, "review_dialogue", return_value="allow"),
            patch.object(self.app.validation, "check", return_value=""),
        ):
            self.app.generate_checkin(item)
        return self.app.redis.last()

    def ack(self, command):
        with patch.object(self.app.pool, "submit"):
            self.app.event(dict(command, kind="ack", ok=1))

    def test_only_reached_quest_fields_are_shared_without_actions(self):
        value = party_banter.context(journal())
        wire = json.dumps(value)
        self.assertIn("Speak with Herban", wire)
        self.assertNotIn("UNREACHED", wire)
        self.assertNotIn("PRIVATE", wire)
        self.assertEqual(value["actions"], [])
        value = journal()
        value["quests"][0]["stage"] = 0
        self.assertEqual(party_banter.context(value)["quests"], [])
        value = journal()
        value.pop("read_only_quests")
        self.assertEqual(party_banter.context(value)["quests"], [])

    def test_party_prompt_uses_current_quest_not_other_private_context(self):
        item = self.ready()
        self.context(item)
        self.app.store.message(
            "guard", "player", "player", "PRIVATE PLAYER CONVERSATION"
        )
        peer = self.app.store.get("mira")
        peer["lore"] = "UNSAID PEER SECRET"
        self.app.store.save(peer)

        def inspect(profile, memories, history):
            wire = json.dumps([profile, memories, history])
            self.assertIn("Speak with Herban", wire)
            for secret in (
                "PRIVATE PLAYER",
                "UNSAID PEER",
                "account:traveller",
                "native-owner-token",
            ):
                self.assertNotIn(secret, wire)
            self.assertEqual(profile["story"]["actions"], [])
            self.assertEqual(profile["party_bond"]["remembered_exchanges"], 0)
            self.assertIn("current concern", history[-1]["text"])

        command = self.generate(item, "We should ask Herban what he needs.", inspect)
        self.assertEqual(command["kind"], "checkin_say")
        self.assertEqual(command["party"], 1)
        self.assertEqual(command["party_owner"], "native-owner-token")

    def test_delivered_exchange_builds_scoped_durable_familiarity(self):
        item = self.ready()
        self.context(item)
        first = self.generate(item, "My brother and I grew up on a farm.")
        self.assertEqual(
            party_banter.relationship(
                self.app.store, "guard", "mira", item["party_scope"]
            )["remembered_exchanges"],
            0,
        )
        self.ack(first)

        def inspect(profile, memories, history):
            self.assertIn("grew up on a farm", json.dumps(history))

        second = self.generate(
            item, "My family tended orchards. We have that in common.", inspect
        )
        self.ack(second)
        bond = party_banter.relationship(
            self.app.store, "mira", "guard", item["party_scope"]
        )
        self.assertEqual(bond["remembered_exchanges"], 1)
        self.assertIn("farm", json.dumps(bond))
        self.ack(second)
        self.assertEqual(
            party_banter.relationship(
                self.app.store, "mira", "guard", item["party_scope"]
            )["remembered_exchanges"],
            1,
        )
        self.assertEqual(
            party_banter.relationship(
                self.app.store, "mira", "guard", "different-party"
            )["remembered_exchanges"],
            0,
        )
        self.assertEqual(self.app.checkin_reports("mira"), [])
        restored = backup.validate(self.app.backup_data())
        self.assertIn("grew up on a farm", json.dumps(restored))

    def test_changed_owner_discards_inflight_line(self):
        item = self.ready()
        self.context(item)

        def moved(profile, memories, history):
            self.app.states["mira"]["party_owner"] = "another-player"

        command = self.generate(item, "Private party business.", moved)
        self.assertEqual(command["kind"], "party_context")
        self.assertFalse(self.app.checkin_valid(item))

    def test_missing_context_times_out_without_model_request(self):
        item = self.ready()
        item["context_deadline"] = time.monotonic() - 1
        with patch.object(self.app.pool, "submit") as submit:
            self.app.checkin_tick()
        submit.assert_not_called()
        self.assertIsNone(self.app.checkin)

    def test_quest_surroundings_and_background_topics_rotate(self):
        current = party_banter.context(journal())
        topics = [
            party_banter.prompt(dict(remembered_exchanges=n), current, 0)
            for n in range(3)
        ]
        self.assertIn("current concern", topics[0])
        self.assertIn("currently see", topics[1])
        self.assertIn("background", topics[2])
