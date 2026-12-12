import io
import json
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from roleweaver import provider, village, actions, backup
from roleweaver.llm_settings import Settings, ENDPOINTS
from roleweaver.usage import counts
from tests import test_companions as cp_tests
from tests import test_village as village_tests


class ClaudeTests(unittest.TestCase):
    def test_existing_settings_acquire_empty_claude_profile(self):
        with tempfile.TemporaryDirectory() as d:
            s = Settings(Path(d), dict(provider="offline"))
            data = s.data
            del data["profiles"]["claude"]
            (Path(d) / "llm-settings.json").write_text(json.dumps(data))
            loaded = Settings(Path(d), dict(provider="offline"))
            self.assertEqual(loaded.status()["active"], "offline")
            self.assertFalse(loaded.status()["profiles"]["claude"]["key_set"])

    def test_native_messages_transport_and_usage(self):
        response = dict(
            content=[dict(type="text", text='{"speech":"Hello","action":""}')],
            stop_reason="end_turn",
            usage=dict(input_tokens=17, output_tokens=9),
        )
        config = dict(llm_service="claude", _api_key="test-key")
        body = json.dumps(
            dict(
                model="test-claude",
                messages=[
                    dict(role="system", content="Rules"),
                    dict(role="user", content="Hello"),
                ],
                max_tokens=128,
            )
        ).encode()
        observed = []

        def open_request(req, timeout):
            self.assertEqual(req.full_url, ENDPOINTS["claude"] + "/messages")
            self.assertEqual(req.get_header("X-api-key"), "test-key")
            self.assertIsNone(req.get_header("Authorization"))
            payload = json.loads(req.data)
            self.assertEqual(payload["system"], "Rules")
            self.assertEqual(payload["messages"], [dict(role="user", content="Hello")])
            self.assertEqual(payload["max_tokens"], 128)
            return io.BytesIO(json.dumps(response).encode())

        with (
            patch("roleweaver.provider.open_url", side_effect=open_request),
            provider.observe_requests(observed.append),
        ):
            answer = provider.complete(
                ENDPOINTS["claude"] + "/chat/completions",
                body,
                {},
                10,
                10000,
                lambda d: json.loads(d["choices"][0]["message"]["content"]),
                config=config,
            )
        self.assertEqual(answer["speech"], "Hello")
        self.assertEqual(counts(observed[0]["data"])["input_tokens"], 17)
        self.assertNotIn("test-key", json.dumps(observed))
        response["stop_reason"] = "max_tokens"
        with (
            patch("roleweaver.provider.open_url", side_effect=open_request),
            self.assertRaises(ValueError),
        ):
            provider.complete(
                ENDPOINTS["claude"] + "/chat/completions",
                body,
                {},
                10,
                10000,
                lambda d: d,
                config=config,
            )


class CompanionUpgradeTests(unittest.TestCase):
    setUp = cp_tests.CompanionTests.setUp
    tearDown = cp_tests.CompanionTests.tearDown
    event = cp_tests.CompanionTests.event
    run_chat = cp_tests.CompanionTests.run_chat

    def test_companion_gets_current_player_journal(self):
        quest = dict(
            protocol=1,
            token="turn",
            actions=[],
            read_only_quests=True,
            quests=[dict(tag="training", stage=2, journal="Find the instructor")],
        )

        def inspect(c, p, m, h):
            self.assertEqual(p["story"], quest)
            return '{"speech":"We should find the instructor.","action":""}'

        self.run_chat(self.event(story=quest), effect=inspect)

    def test_guest_memory_and_capabilities_are_separate(self):
        npc = self.run_chat(
            self.event(text="Secret owner mission"),
            reply='{"speech":"Our private plan.","action":""}',
        )
        self.app.event(dict(self.app.redis.last(), kind="companion_ack", ok=1))

        def inspect(c, p, m, h):
            self.assertFalse(p["story"])
            self.assertFalse(p["inventory"])
            self.assertFalse(p["heard_speech"])
            self.assertNotIn("Secret owner mission", json.dumps(h))
            self.assertEqual(
                p["controlled_actions"],
                [dict(id="", description="Speak only; no action.")],
            )
            return '{"speech":"Good morning, traveler.","action":""}'

        e = self.event(
            guest=1,
            speaker="key:Visitor",
            listener="321",
            sequence=2,
            token="guest",
            story=dict(protocol=1, token="x", actions=[], quests=["secret"]),
        )
        self.run_chat(e, effect=inspect)
        self.assertEqual(self.app.redis.last()["guest"], 1)
        self.app.event(dict(self.app.redis.last(), kind="companion_ack", ok=1))
        self.assertEqual(len(self.app.store.transcript(npc, npc)), 2)
        # A public visitor cannot select an owner action even if the model proposes one.
        before = len(self.app.redis.commands)
        self.run_chat(
            dict(e, sequence=3, token="later"),
            reply='{"speech":"Taking it.","action":"companion:follow"}',
        )
        self.assertEqual(len(self.app.redis.commands), before)

    def test_social_server_switch_rejects_guest(self):
        self.app.config.update(
            companions_enabled=True, companion_public_conversations=False
        )
        with patch.object(self.app.pool, "submit") as submit:
            self.app.event(self.event(guest=1, speaker="visitor", listener="321"))
            self.assertFalse(submit.called)


class VillageAreaTests(unittest.TestCase):
    setUp = village_tests.VillageTests.setUp
    tearDown = village_tests.VillageTests.tearDown
    ready = village_tests.VillageTests.ready
    tick = village_tests.VillageTests.tick

    def test_new_imported_recruit_gets_social_permissions_without_wandering(self):
        self.ready()
        self.app.action_config["npcs"].pop("mira")
        self.state.update(player_companion=1, import_profile="imported")
        with patch.object(self.app.module_imports, "allows", return_value=True):
            self.app.village_tick("mira", self.state)
        p = self.app.action_config["npcs"]["mira"]
        self.assertTrue(p["nearby"]["talk"] and p["nearby"]["receive"])
        self.assertFalse(p["village"]["enabled"])
        self.assertEqual(p["home"], "")
        self.assertNotIn("mira", self.app.action_jobs)
        p["nearby"]["talk"] = False
        with patch.object(self.app.module_imports, "allows", return_value=True):
            self.app.village_tick("mira", self.state)
        self.assertFalse(p["nearby"]["talk"])

    def test_original_dialogue_recruit_is_not_given_social_permissions(self):
        self.ready()
        self.app.action_config["npcs"].pop("mira")
        self.state.update(player_companion=1, import_profile="imported")
        with patch.object(self.app.module_imports, "allows", return_value=False):
            self.app.village_tick("mira", self.state)
        self.assertNotIn("mira", self.app.action_config["npcs"])

    def test_area_enrollment_is_opt_in_throttled_and_revocable(self):
        self.app.action_config["village_areas"] = {
            "inn": dict(village.AREA_DEFAULT, enable_imported=True, activity="quiet"),
            "off": dict(village.AREA_DEFAULT, enable_imported=True, activity="off"),
        }
        event = dict(world="test", session="game", tick=100, import_activity_protocol=1)
        self.app.village_hello(event)
        self.assertEqual(self.app.redis.last()["areas"], ["inn"])
        count = len(self.app.redis.commands)
        self.app.village_hello(event)
        self.assertEqual(len(self.app.redis.commands), count)
        self.app.action_config["village_areas"]["inn"]["activity"] = "off"
        self.app.village_hello(event)
        self.assertEqual(self.app.redis.last()["areas"], [])

    def test_area_off_and_backup_round_trip(self):
        self.ready()
        self.app.save_village_area("inn", dict(village.AREA_DEFAULT, activity="off"))
        self.tick()
        self.assertNotIn("mira", self.app.action_jobs)
        restored = backup.validate(self.app.backup_data())
        self.assertIn("inn", json.dumps(restored))
        self.assertEqual(
            actions.settings(self.app.action_config)["village_areas"]["inn"][
                "activity"
            ],
            "off",
        )

    def test_area_and_server_social_budgets(self):
        now = time.monotonic()
        p = dict(village.AREA_DEFAULT, activity="quiet", max_conversations=2)
        self.assertTrue(self.app.village_visit_available("inn", p, now))
        self.app.village_visit_times = [(now - 60, "inn")]
        self.assertFalse(self.app.village_visit_available("inn", p, now))
        self.app.village_visit_times = [(now - 900, "inn"), (now - 400, "inn")]
        self.assertFalse(self.app.village_visit_available("inn", p, now))
        self.assertTrue(self.app.village_visit_available("market", p, now))
        self.app.village_visit_times = [
            (now - 400, "other")
        ] * village.AMBIENT_HOURLY_LIMIT
        self.assertFalse(self.app.village_visit_available("market", p, now))
        self.app.village_visit_times = [
            (now - 3601, "other")
        ] * village.AMBIENT_HOURLY_LIMIT
        self.assertTrue(self.app.village_visit_available("market", p, now))

    def test_recruited_companion_does_not_wander(self):
        self.ready()
        self.state["player_companion"] = 1
        self.tick()
        self.assertNotIn("mira", self.app.action_jobs)
