"""Party leaders issue normal dialogue orders bound to one server turn."""

import json
import unittest
from unittest.mock import patch
from roleweaver import field_orders, companion_inventory
from tests import test_actions


class FieldOrders(unittest.TestCase):
    tearDown = test_actions.ActionsTests.tearDown

    def setUp(self):
        test_actions.ActionsTests.setUp(self)
        self.state.update(source="dm_persistent", player_companion=1)
        self.app.config["provider"] = "openai-compatible"
        self.view = dict(
            targets=[
                dict(kind="chest", name="Oak Chest", metres=4),
                dict(kind="door", name="Oak Gate", metres=3),
                dict(kind="inside", name="Potion", metres=4, container="Oak Chest"),
                dict(kind="ground", name="Book", metres=2),
            ],
            pack=["Potion x10"],
            kits=10,
            potions=10,
            kit_ok=1,
            spells=[
                dict(name="Cure Light Wounds", mask=43, left=2, heal=2),
                dict(name="Magic Missile", mask=58, left=1, hostile=1),
                dict(name="Shield", mask=9, left=0),
            ],
            creatures=[
                dict(name="Aria", kind="leader", wounded=1),
                dict(name="Mira", kind="self", wounded=0),
                dict(name="Bim", kind="ally", wounded=1),
                dict(name="Skeleton", kind="enemy", wounded=1),
            ],
        )

    def options(self, line):
        profile = dict(name="Mira")
        actions, plan = field_orders.choices(
            self.app,
            profile,
            self.state,
            dict(event_id="g:1", field_orders=self.view),
            line,
        )
        return [a["id"] for a in actions], plan

    def chat(self, speech, action="", fallback=False):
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
            field_orders=self.view,
        )
        captured = {}

        def reply(config, profile, *args):
            captured.update(profile)
            if profile.get("controlled_actions"):
                return json.dumps(dict(speech="I'll try.", action=action))
            return "I'm listening."

        with (
            patch.object(
                self.app, "queue_work", side_effect=lambda f, *a: (f(*a), True)[1]
            ),
            patch("roleweaver.provider.reply", side_effect=reply),
        ):
            self.app.event(event)
        return captured, self.app.redis.last()

    def test_ordinary_request_bound_to_speech(self):
        profile, cmd = self.chat("Mira, would you please open the chest?")
        self.assertEqual(cmd["order_action"], "order:0:open")
        self.assertEqual(cmd["order_event"], "game:17")
        self.assertEqual(cmd["listener"], "pc")
        self.assertFalse(cmd["action_choice"] or cmd["item_action"])
        self.assertEqual(profile["planned_action"], cmd["order_action"])

    def test_converted_party_member(self):
        self.state.update(source="import", import_profile="original")
        self.assertEqual(
            self.options("pick the lock on that door")[1], "order:1:unlock"
        )
        self.assertIn(
            "order:2:fetch", self.options("Bring me the potion from the chest")[0]
        )
        self.assertIn("order:3:take", self.options("Pick up the book")[0])

    def test_choice_from_model(self):
        _, cmd = self.chat("Can you bring me that book over there?", "order:3:fetch")
        self.assertEqual(cmd["order_action"], "order:3:fetch")
        self.assertEqual(cmd["action_choice"], "")

    def test_disabled_chests_do_not_disable_other_orders(self):
        for mode in ("off", "tagged"):
            self.app.config["companion_inventory"] = dict(container_access=mode)
            self.assertEqual(self.options("Open the chest"), ([], ""))
            self.assertEqual(self.options("Open the door")[1], "order:1:open")
            self.assertNotIn("order:2:fetch", self.options("Bring me the potion")[0])
        self.app.config["companion_inventory"] = dict(
            container_access="tagged", containers=["OakChest"]
        )
        self.assertEqual(self.options("Open the chest")[1], "order:0:open")

    def test_traps_and_ambiguity(self):
        self.view["targets"].append(
            dict(kind="trap", name="Floor trap", metres=4, trap=1)
        )
        self.assertEqual(self.options("clear the trap")[1], "order:4:disarm")
        self.view["targets"].append(dict(kind="chest", name="Chest", metres=1))
        self.assertFalse(self.options("open the chest")[1])
        self.assertEqual(self.options("open the nearest chest")[1], "order:5:open")
        self.assertFalse(self.options("don't open the door")[0])

    def test_chest_trap_beats_nearer_floor_trap_and_door(self):
        chest, door = self.view["targets"][:2]
        chest.update(trap=1, personal=1)
        door.update(trap=1)
        self.view["targets"].append(
            dict(kind="trap", name="Floor trap", metres=1, trap=1)
        )
        for line in (
            "Mira, please disarm the trap on this chest",
            "Disarm the trap on the chest",
            "Remove the trap from that chest",
            "Disable the chest",
        ):
            self.assertEqual(
                self.options(line), (["order:0:disarm"], "order:0:disarm"), line
            )
        self.assertEqual(self.options("Disarm the floor trap")[1], "order:4:disarm")
        self.assertFalse(self.options("Open the chest")[0])
        self.assertFalse(self.options("Pick the lock on the chest")[0])
        self.assertFalse(self.options("Don't disarm the trap on the chest")[0])

    def test_search_named_chest_does_not_reveal_or_target_other_traps(self):
        self.view["targets"].append(
            dict(kind="trap", name="Floor trap", metres=2, trap=1)
        )
        self.assertEqual(
            self.options("disarm the trap on this chest")[1], "order:0:disarm"
        )
        self.assertEqual(self.options("please disarm the trap")[1], "order:4:disarm")
        self.assertFalse(self.options("can you see the trap on the chest?")[0])
        self.assertFalse(self.options("check the chest for traps")[0])
        self.view["targets"].append(
            dict(kind="chest", name="Another chest", metres=7, trap=1)
        )
        self.assertEqual(
            self.options("disarm the trap on this chest")[1], "order:5:disarm"
        )

    def test_followup_uses_recent_target_and_rechecks_trap(self):
        chest = self.view["targets"][0]
        chest.update(personal=1, focused=1)
        self.assertEqual(self.options("pick the lock")[1], "order:0:unlock")
        self.assertEqual(self.options("open it")[1], "order:0:open")
        self.assertEqual(self.options("open the door")[1], "order:1:open")
        chest["trap"] = 1
        self.assertFalse(self.options("open it")[0])
        self.assertEqual(self.options("disarm it")[1], "order:0:disarm")
        chest.pop("focused")
        chest["trap"] = 0
        self.assertFalse(self.options("pick the lock")[1])

    def test_only_the_real_leader_offer(self):
        for key in ("dead", "combat", "possessed"):
            self.state[key] = 1
            self.assertFalse(self.options("open the chest")[0])
            self.state[key] = 0
        self.state["player_companion"] = 0
        self.assertFalse(self.options("Heal me")[0])
        self.state["player_companion"] = 1
        self.app.config["companion_inventory"] = dict(field_orders=False)
        self.assertFalse(self.options("Open the chest")[0])
        self.assertFalse(
            companion_inventory.configured(
                {"companion_inventory": {"field_orders": 1}}
            )["enabled"]
        )

    def test_pack_and_spell_report_is_read_only(self):
        profile, cmd = self.chat("What spells do you have left? How many potions?")
        self.assertEqual(profile["party_resources"]["healing_potions"], 10)
        self.assertEqual(profile["party_resources"]["spells"][2]["left"], 0)
        self.assertFalse(cmd["order_action"])

    def test_spells_and_kits(self):
        for text, key in [
            ("Mira, heal me!", "order:kit:0"),
            ("Please cast a healing spell on me", "order:cast:0:0"),
            ("Cast Cure Light Wounds on Bim", "order:cast:0:2"),
            ("Cast Magic Missile on the skeleton", "order:cast:1:3"),
            ("Use a healer's kit on Bim", "order:kit:2"),
        ]:
            self.assertEqual(self.options(text)[1], key, text)
        for line in (
            "Cast Magic Missile on me",
            "Cast Shield on yourself",
            "Don't heal me",
            "Heal Bob",
            "Should we heal Bim?",
            "Heal the skeleton",
        ):
            self.assertFalse(self.options(line)[1], line)
        self.view["spells"][0]["left"] = 0
        self.assertFalse(self.options("Cast a healing spell on me")[0])
        self.view["creatures"].append(self.view["creatures"][3])
        self.assertFalse(self.options("Cast Magic Missile on the skeleton")[0])

    def test_combat_bypasses_dialogue_only_for_matching_order(self):
        self.state["combat"] = 1
        self.view.update(combat=1, kit_ok=0)
        profile, cmd = self.chat("Cast a healing spell on me")
        self.assertFalse(profile)
        self.assertEqual(cmd["kind"], "field_order")
        self.assertEqual(cmd["order_action"], "order:cast:0:0")

    def test_invalid_view_and_unknown_handles(self):
        for rows in ("bad", [], [{}], [None], self.view["targets"] * 12):
            self.view["targets"] = rows
            self.assertFalse(self.options("open the chest")[0])
