import copy
import time
import unittest
from unittest.mock import patch

from roleweaver.store import DEFAULT_NPC
from tests import test_audible_chatter as audible


class ChatterRotationTests(unittest.TestCase):
    setUp = audible.AudibleChatterTests.setUp
    tearDown = audible.AudibleChatterTests.tearDown

    def crowd(self):
        audible.AudibleChatterTests.ready(self)
        self.names = ("guard", "mira", "baker", "sailor", "clerk", "smith")
        for npc in self.names:
            if npc not in self.app.states:
                self.app.store.save(dict(DEFAULT_NPC, id=npc, name=npc, mode="auto"))
                self.app.states[npc] = dict(self.app.states["mira"])
                self.app.action_config["npcs"][npc] = copy.deepcopy(
                    self.app.action_config["npcs"]["mira"]
                )
            self.app.states[npc]["nearby_npcs"] = [n for n in self.names if n != npc]
            self.app.ambient_runtime[npc] = dict(
                stamp=("game", "inn", "inn"),
                next=0,
                ready=0,
                priority=self.names.index(npc),
            )
        self.app.request_budget.per_player = 60

    def advance(self, now):
        for state in self.app.states.values():
            state["seen"] = now
        for runtime in self.app.ambient_runtime.values():
            runtime["next"] = 0

    def attempt(self, npc):
        with (
            patch.object(self.app.pool, "submit"),
            patch("roleweaver.village.random.shuffle"),
        ):
            self.app.village_tick(npc, self.app.states[npc])
        return self.app.checkin

    def finish(self):
        self.app.cancel_checkin(self.app.checkin["pair"][0])
        self.app.checkin_working = 0

    def test_fixed_heartbeat_order_rotates_initiators_and_listeners(self):
        self.crowd()
        starts, heard, pairs = {}, {}, {}
        base = time.monotonic()
        wall = time.time()
        for step in range(12):
            now = base + step * 19
            self.advance(now)
            with (
                patch("time.monotonic", return_value=now),
                patch("time.time", return_value=wall + step * 19),
            ):
                for npc in self.names:  # Guard always gets the first heartbeat.
                    self.attempt(npc)
                    if self.app.checkin:
                        first, second = self.app.checkin["pair"]
                        self.assertGreaterEqual(now - starts.get(first, base - 999), 60)
                        for participant in (first, second):
                            self.assertGreaterEqual(
                                now - heard.get(participant, base - 999), 30
                            )
                            heard[participant] = now
                        pair = frozenset((first, second))
                        self.assertGreaterEqual(now - pairs.get(pair, base - 999), 60)
                        pairs[pair] = now
                        starts[first] = now
                        self.finish()
                        break
        self.assertEqual(set(starts), set(self.names))
        counts = {
            n: sum(a == n for _, a, _ in self.app.ambient_history) for n in self.names
        }
        self.assertLessEqual(max(counts.values()) - min(counts.values()), 1)
        self.assertGreaterEqual(len(self.app.ambient_history), 8)

    def test_recent_starter_yields_despite_ready_timer_and_new_partner(self):
        self.crowd()
        now = time.monotonic()
        self.app.ambient_history = [(now - 40, "guard", "sailor")]
        self.assertIsNone(self.attempt("guard"))
        self.assertIsNotNone(self.attempt("mira"))
        self.assertEqual(self.app.checkin["pair"][0], "mira")

    def test_quieter_starter_wins_even_after_other_speakers_cooldown_expires(self):
        self.crowd()
        now = time.monotonic()
        self.app.ambient_history = [(now - 70, "guard", "sailor")]
        self.assertIsNone(self.attempt("guard"))
        self.assertIn("another nearby NPC", self.app.ambient_runtime["guard"]["status"])
        self.assertIsNotNone(self.attempt("mira"))

    def test_recent_partner_is_not_selected_again_by_another_speaker(self):
        self.crowd()
        now = time.monotonic()
        self.app.ambient_history = [(now - 10, "guard", "sailor")]
        item = self.attempt("mira")
        self.assertIsNotNone(item)
        self.assertNotIn(item["pair"][1], ("guard", "sailor"))

    def test_reverse_pair_cannot_bypass_cooldown(self):
        self.crowd()
        self.app.states["mira"]["nearby_npcs"] = ["guard"]
        self.app.states["guard"]["nearby_npcs"] = ["mira"]
        now = time.monotonic()
        self.app.ambient_history = [(now - 40, "guard", "mira")]
        self.assertIsNone(self.attempt("mira"))

    def test_unavailable_quiet_candidates_do_not_block_ready_speaker(self):
        self.crowd()
        now = time.monotonic()
        self.app.ambient_history = [(now - 70, "guard", "sailor")]
        for npc in self.names[1:]:
            self.app.action_config["npcs"][npc]["nearby"]["talk"] = False
        self.assertIsNotNone(self.attempt("guard"))

    def test_candidate_without_mutual_visible_partner_does_not_block(self):
        self.crowd()
        now = time.monotonic()
        self.app.ambient_history = [(now - 70, "guard", "sailor")]
        for npc in self.names[1:]:
            self.app.action_config["npcs"][npc]["nearby"]["talk"] = False
        self.app.action_config["npcs"]["mira"]["nearby"]["talk"] = True
        self.app.states["mira"]["nearby_npcs"] = ["absent"]
        self.assertIsNotNone(self.attempt("guard"))

    def test_travel_and_area_setting_refresh_do_not_reset_personal_cooldown(self):
        self.crowd()
        self.assertIsNotNone(self.attempt("guard"))
        self.finish()
        self.app.save_village_area("inn", self.control)
        self.assertNotIn("guard", self.app.ambient_runtime)
        self.app.village_visit_times.clear()
        self.app.checkin_last.clear()
        self.app.states["guard"]["area_tag"] = "new_instance"
        self.attempt("guard")
        self.app.ambient_runtime["guard"]["next"] = 0
        self.assertIsNone(self.attempt("guard"))
        self.assertEqual(len(self.app.ambient_history), 1)

    def test_directed_checkin_ignores_ambient_rotation(self):
        self.crowd()
        self.app.ambient_history = [(time.monotonic(), "guard", "mira")]
        with patch.object(self.app.pool, "submit"):
            self.app.start_checkin(
                "guard",
                "visit",
                dict(checkins={"visit": "mira"}, topic="Ask about supplies"),
            )
        self.assertIsNotNone(self.app.checkin)
        self.assertFalse(self.app.checkin["ambient"])
        self.assertEqual(len(self.app.ambient_history), 1)

    def test_party_candidate_uses_processed_identity_not_raw_event(self):
        self.crowd()
        for npc in ("guard", "mira"):
            self.app.states[npc].update(
                player_companion=1,
                party_context_protocol=1,
                party_owner="player",
                party_identity="private-party-identity",
            )
        self.app.states["guard"]["nearby_npcs"] = ["mira"]
        event = dict(self.app.states["guard"])
        event.pop("party_identity")  # The game sends an owner key, not this digest.
        with patch.object(self.app, "command", return_value="context-request"):
            self.app.village_tick("guard", event)
        self.assertIsNotNone(self.app.checkin)
        self.assertTrue(self.app.checkin["party"])
        self.assertEqual(self.app.checkin["pair"], ["guard", "mira"])


if __name__ == "__main__":
    unittest.main()
