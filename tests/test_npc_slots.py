import json
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from roleweaver import backup, npc_slots
from roleweaver.service import Service
from tests.test_actions import FakeRedis
from roleweaver.store import DEFAULT_NPC


class SlotTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.app = Service(
            Path(self.tmp.name), dict(provider="offline", world_id="test")
        )
        self.app.redis = FakeRedis()

    def tearDown(self):
        self.app.close()
        self.tmp.cleanup()

    def hello(self, **changes):
        return dict(
            kind="hello",
            world="test",
            session="game",
            tick=100,
            slots_protocol=1,
            slots_revision=self.app.slot_revision,
            **changes,
        )

    def test_policy_validation_and_compare_before_save(self):
        old = self.app.slot_revision
        policy = dict(npc_slots.DEFAULTS, reserved=8)
        result = self.app.save_slots(dict(settings=policy, revision=old))
        self.assertEqual(result["limit"], 32)
        self.assertEqual(result["settings"]["reserved"], 8)
        with self.assertRaises(ValueError):
            self.app.save_slots(dict(settings=policy, revision=old))
        for change in (
            {"reserved": 0},
            {"reserved": True},
            {"background_per_area": 33},
            {"background_enabled": 1},
            {"wait_seconds": 1000},
            {"limit": 64},
        ):
            with self.subTest(change=change), self.assertRaises(ValueError):
                npc_slots.settings(dict(policy, **change))
        with self.assertRaises(ValueError):
            self.app.save_slots(dict(revision=self.app.slot_revision))
        self.assertEqual(self.app.setting("npc_slots", None), policy)

    def test_old_bridge_offline_and_applied_are_distinct(self):
        self.assertEqual(self.app.slot_status()["status"], "offline")
        self.app.slot_event(dict(self.hello(), slots_protocol=0))
        self.assertEqual(self.app.slot_status()["status"], "upgrade_required")
        self.assertFalse(self.app.redis.commands)
        self.app.slot_event(dict(self.hello(), slots_revision="old"))
        self.assertEqual(self.app.slot_status()["status"], "pending")
        self.assertEqual(self.app.redis.last()["settings"]["reserved"], 4)
        self.app.slot_event(self.hello())
        self.assertEqual(self.app.slot_status()["status"], "applied")

    def test_reports_are_bounded_fresh_and_do_not_expose_player_ids(self):
        self.app.slot_event(self.hello())
        report = dict(
            kind="slot_status",
            world="test",
            session="game",
            tick=100,
            rows=[dict(npc="mira", name="Mira", reason="Conversation", area="Keep")],
            waiting=[dict(name="Mira", seconds=10, player="PRIVATE_PLAYER")],
        )
        self.app.slot_event(report)
        status = self.app.slot_status()
        self.assertEqual(len(status["report"]["rows"]), 1)
        self.assertNotIn("PRIVATE_PLAYER", json.dumps(status))
        self.app.slot_event(dict(report, rows=[{}] * 33))
        self.assertEqual(len(self.app.slot_status()["report"]["rows"]), 1)
        self.app.slot_event(dict(report, world="other", rows=[]))
        self.assertEqual(len(self.app.slot_status()["report"]["rows"]), 1)
        self.app.slot_report["seen"] -= 20
        self.assertIsNone(self.app.slot_status()["report"])
        self.app.slot_event(dict(self.hello(), session="restart"))
        self.assertIsNone(self.app.slot_status()["report"])

    def test_busy_generation_checkin_and_pending_commands_hold_matching_instances(self):
        for name in ("mira", "oren", "peer", "old"):
            self.app.states[name] = dict(session="game", epoch=2)
        self.app.states["old"]["session"] = "previous"
        self.app.busy.update(("mira", "old"))
        self.app.checkin = dict(pair=["oren", "peer"])
        self.app.pending["request"] = dict(npc="mira")
        self.app.slot_event(self.hello())
        cmd = self.app.redis.last()
        self.assertEqual({p["npc"] for p in cmd["holds"]}, {"mira", "oren", "peer"})
        self.assertTrue(all(p["epoch"] == 2 for p in cmd["holds"]))
        self.assertEqual(cmd["expires"], 105)
        count = len(self.app.redis.commands)
        self.app.slot_event(self.hello())
        self.assertEqual(len(self.app.redis.commands), count)

    def test_portable_policy_and_memories_survive_retirement_and_rebinding(self):
        self.app.store.save(dict(DEFAULT_NPC, id="mira", name="Mira"))
        self.app.store.message("mira", "player", "npc", "We met at the keep.")
        policy = dict(npc_slots.DEFAULTS, background_enabled=False)
        self.app.save_slots(dict(settings=policy, revision=self.app.slot_revision))
        data = self.app.backup_data()
        self.assertEqual(backup.validate(data)["npc_slots"], policy)
        # Slot/queue status is transient. Neither is a prerequisite for memory lookup.
        self.app.states.clear()
        self.app.init_slots()
        self.assertEqual(self.app.slot_policy, policy)
        self.assertIn(
            "We met at the keep.",
            json.dumps(self.app.store.transcript("mira", "player", 4)),
        )
        del data["npc_slots"]
        self.assertEqual(backup.validate(data)["npc_slots"], npc_slots.DEFAULTS)


class SlotHTTPTests(unittest.TestCase):
    from test_recovery_http import RecoveryHTTPTests as Fixture

    setUp = Fixture.setUp
    tearDown = Fixture.tearDown
    start = Fixture.start
    halt = Fixture.halt
    request = Fixture.request

    def test_dashboard_save_and_authentication(self):
        from urllib.error import HTTPError

        self.start(authenticate=False)
        with self.assertRaises(HTTPError) as error:
            self.request("/api/npc-slots")
        self.assertEqual(error.exception.code, 401)
        self.request("/api/login", {"password": "roleweaver"})
        self.assertIn(b"NPC Capacity", self.request("/"))
        self.assertIn(b"32 active world NPC", self.request("/npc-slots.js"))
        d = self.request("/api/npc-slots")
        saved = self.request(
            "/api/npc-slots",
            dict(revision=d["revision"], settings=dict(d["settings"], reserved=6)),
        )
        self.assertEqual(saved["settings"]["reserved"], 6)
        with self.assertRaises(HTTPError):
            self.request(
                "/api/npc-slots", dict(revision=d["revision"], settings=d["settings"])
            )
        with self.assertRaises(HTTPError) as error:
            self.request("/api/npc-slots", {}, origin="https://outside.invalid")
        self.assertEqual(error.exception.code, 403)


if __name__ == "__main__":
    unittest.main()
