import time
import unittest
from unittest.mock import patch

from roleweaver import actions, backup, nearby, village
from tests import test_checkins


class AudibleChatterTests(unittest.TestCase):
    setUp = test_checkins.CheckinTests.setUp
    tearDown = test_checkins.CheckinTests.tearDown

    def ready(self):
        test_checkins.CheckinTests.ready(self)
        self.app.cancel_checkin("guard")
        self.app.checkin_last.clear()
        self.app.action_config["destinations"]["inn"] = self.point
        self.control = dict(
            activity="lively", enable_imported=True, max_conversations=150
        )
        self.app.action_config["village_areas"]["inn"] = self.control
        for n in ("mira", "guard"):
            self.app.action_config["npcs"][n] = actions.policy(
                dict(
                    actions.DEFAULT_POLICY,
                    enabled=True,
                    home="inn",
                    village=dict(village.DEFAULT, enabled=True),
                    nearby=dict(nearby.DEFAULT, talk=True, receive=True),
                ),
                self.app.action_config["destinations"],
            )
            self.app.states[n].update(
                area_resref="inn",
                area_tag="inn",
                area="Inn",
                x=1.0,
                y=2.0,
                village_protocol=1,
                nearby_players=1,
                seen=time.monotonic(),
            )
        self.app.redis.commands.clear()

    def start(self):
        self.app.village_tick("mira", self.app.states["mira"])
        self.app.ambient_runtime["mira"]["next"] = 0
        with patch.object(self.app.pool, "submit"):
            self.app.village_tick("mira", self.app.states["mira"])
        return self.app.checkin

    def test_lively_residents_talk_without_a_prior_walk(self):
        self.ready()
        item = self.start()
        self.assertTrue(item["ambient"] and item["social"])
        self.assertEqual(item["pair"], ["mira", "guard"])
        self.assertNotIn("mira", self.app.action_jobs)
        self.assertEqual(len(self.app.village_visit_times), 1)
        self.assertGreater(self.app.ambient_runtime["mira"]["next"], time.monotonic())

    def test_first_attempt_is_brief_and_resets_after_audience_leaves(self):
        self.ready()
        before = time.monotonic()
        self.app.village_tick("mira", self.app.states["mira"])
        when = self.app.ambient_runtime["mira"]["next"]
        self.assertGreaterEqual(when - before, 2)
        self.assertLess(when - before, 4)
        self.app.states["mira"]["nearby_players"] = 0
        self.app.party_social_tick("mira", self.app.states["mira"], "inn", self.control)
        self.assertNotIn("mira", self.app.ambient_runtime)
        self.assertIsNone(self.app.checkin)

    def test_both_speakers_need_fresh_hearing_range_counts(self):
        self.ready()
        for changes in ({"nearby_players": 0}, {"seen": time.monotonic() - 4}):
            original = dict(self.app.states["guard"])
            self.app.states["guard"].update(changes)
            self.assertIsNone(self.start())
            self.app.states["guard"] = original
        self.assertIsNotNone(self.start())

    def test_no_provider_request_without_an_audience(self):
        self.ready()
        item = self.start()
        self.app.states["guard"]["nearby_players"] = 0
        with patch("roleweaver.checkins.provider.reply") as reply:
            self.app.generate_checkin(item)
        reply.assert_not_called()
        self.assertFalse(self.app.redis.commands)

    def test_audience_leaving_during_generation_discards_the_line(self):
        self.ready()
        item = self.start()

        def reply(*args):
            self.app.states["mira"]["nearby_players"] = 0
            return "The market smells of fresh bread today."

        with (
            patch("roleweaver.checkins.provider.reply", side_effect=reply),
            patch.object(self.app, "review_dialogue", return_value="allow"),
            patch.object(self.app.validation, "check", return_value=""),
        ):
            self.app.generate_checkin(item)
        self.assertFalse(self.app.redis.commands)
        self.assertFalse(self.app.store.transcript("mira"))

    def test_second_line_stops_when_listeners_leave(self):
        self.ready()
        item = self.start()
        item["request"] = "first"
        self.app.states["guard"]["nearby_players"] = 0
        with patch.object(self.app.pool, "submit") as submit:
            self.app.checkin_ack(
                dict(
                    npc="mira",
                    peer="guard",
                    text="Fresh bread again.",
                    checkin_id=item["id"],
                ),
                dict(request="first", world="test", session="game", epoch=1, ok=1),
            )
        submit.assert_not_called()
        self.assertIsNone(self.app.checkin)
        self.assertEqual(len(self.app.store.transcript("mira")), 1)

    def test_off_permissions_and_player_dialogue_interrupt_ambient_work(self):
        self.ready()
        item = self.start()
        self.app.action_config["village_areas"]["inn"]["activity"] = "off"
        self.assertFalse(self.app.checkin_valid(item))
        self.app.action_config["village_areas"]["inn"]["activity"] = "lively"
        self.app.action_config["npcs"]["guard"]["nearby"]["receive"] = False
        self.assertFalse(self.app.checkin_valid(item))
        self.app.action_config["npcs"]["guard"]["nearby"]["receive"] = True
        self.app.states["guard"]["conversation_active"] = 1
        self.assertFalse(self.app.checkin_valid(item))

    def test_area_global_and_worker_limits_prevent_bursts(self):
        self.ready()
        now = time.monotonic()
        for rows, working in (
            ([(now - 10, "inn")], 0),
            ([(now - 2, "other")], 0),
            ([(now - 400, "other")] * village.AMBIENT_HOURLY_LIMIT, 0),
            ([(now - 400, "inn")] * 150, 0),
            ([], 1),
        ):
            self.app.village_visit_times = rows
            self.app.checkin_working = working
            self.assertFalse(self.app.village_visit_available("inn", self.control, now))
        self.app.checkin_working = 0
        self.app.village_visit_times = [(now - 19, "inn")]
        self.assertTrue(self.app.village_visit_available("inn", self.control, now))

    def test_lively_pair_cooldown_does_not_change_directed_visits(self):
        self.ready()
        self.app.checkin_last["mira:guard"] = time.time() - 59
        self.assertIsNone(self.start())
        self.app.checkin_last["mira:guard"] = time.time() - 61
        self.assertFalse(self.app.can_visit("mira", "guard"))
        self.assertIsNotNone(self.start())

    def test_area_caps_validate_new_range(self):
        self.ready()
        self.assertEqual(
            village.area_controls({"inn": self.control})["inn"]["max_conversations"],
            150,
        )
        for invalid in (151, -1, True):
            with self.assertRaises(ValueError):
                village.area_controls(
                    {"inn": dict(self.control, max_conversations=invalid)}
                )

    def test_stationary_imports_do_not_need_available_home_destinations(self):
        self.ready()
        self.app.action_config["npcs"]["guard"]["home"] = ""
        for activity, count in (("lively", 0), ("lively", 100), ("normal", 100)):
            with self.subTest(activity=activity, destinations=count):
                self.app.action_config["npcs"].pop("mira", None)
                self.app.action_config["destinations"] = {
                    f"home_{i}": dict(self.point, id=f"home_{i}") for i in range(count)
                }
                self.app.states["mira"]["import_profile"] = "mira"
                self.control["activity"] = activity
                with patch.object(self.app.module_imports, "allows", return_value=True):
                    self.app.village_prepare_imported(
                        "mira", self.app.states["mira"], self.control
                    )
                    policy = self.app.action_config["npcs"]["mira"]
                    self.assertTrue(policy["village"]["enabled"])
                    self.assertEqual(policy["home"], "")
                    self.assertEqual(len(self.app.action_config["destinations"]), count)
                    self.assertEqual(
                        actions.settings(self.app.action_config), self.app.action_config
                    )
                    backup.validate(self.app.backup_data())
                    self.assertIsNotNone(self.start())
                    self.app.cancel_checkin("mira")
                    self.app.checkin_working = 0
                    self.app.checkin_last.clear()
                    self.app.ambient_history.clear()
                    self.app.village_visit_times.clear()
                    self.assertNotIn("mira", self.app.action_jobs)
                    self.app.states["mira"]["nearby_players"] = 0
                    self.app.village_tick("mira", self.app.states["mira"])
                    self.assertNotIn("mira", self.app.action_jobs)
                    self.app.states["mira"]["nearby_players"] = 1

    def test_import_enrollment_preserves_existing_permissions(self):
        self.ready()
        original = self.app.action_config["npcs"]["mira"]
        original["nearby"]["talk"] = False
        self.app.states["mira"]["import_profile"] = "mira"
        with patch.object(self.app.module_imports, "allows", return_value=True):
            self.app.village_prepare_imported(
                "mira", self.app.states["mira"], self.control
            )
        self.assertIs(self.app.action_config["npcs"]["mira"], original)
        self.assertFalse(original["nearby"]["talk"])

    def test_stationary_permissions_can_be_disabled_without_adding_a_home(self):
        self.ready()
        p = self.app.action_config["npcs"]["mira"]
        p["home"] = ""
        p["nearby"].update(talk=False, receive=False)
        actions.settings(self.app.action_config)
        self.app.village_tick("mira", self.app.states["mira"])
        self.assertIsNone(self.app.checkin)
        self.assertNotIn("mira", self.app.action_jobs)

    def test_duties_and_explicit_stop_are_respected(self):
        self.ready()
        for field in ("combat", "conversation_active", "possessed"):
            self.app.states["mira"][field] = 1
            self.assertFalse(
                self.app.party_social_tick(
                    "mira", self.app.states["mira"], "inn", self.control
                )
            )
            self.app.states["mira"][field] = 0
        self.app.village_runtime["mira"] = {"halted": True}
        self.assertFalse(
            self.app.party_social_tick(
                "mira", self.app.states["mira"], "inn", self.control
            )
        )
        self.assertIsNone(self.app.checkin)


if __name__ == "__main__":
    unittest.main()
