"""Self-use is distinct from sharing inventory and from scripted actor tasks."""

import json
import unittest
from unittest.mock import patch

from roleweaver import actions, inventory, personal_items
from tests import test_actions


def offer(leader=1, combat=0):
    return dict(
        leader=leader,
        combat=combat,
        options=[
            dict(name="Cure Potion", kind="heal", power="Cure Light Wounds", potion=1),
            dict(name="Potion of Speed", kind="buff", power="Haste", potion=1),
            dict(name="Amber Ring", kind="buff", power="Barkskin", potion=0),
        ],
    )


class PersonalItemsTests(unittest.TestCase):
    setUp = test_actions.ActionsTests.setUp
    tearDown = test_actions.ActionsTests.tearDown

    def test_legacy_policy_and_independent_default(self):
        old = inventory.policy()
        del old["self_care"]
        self.assertEqual(inventory.policy(old)["self_care"], "auto")
        self.assertFalse(inventory.policy(old)["give"])
        self.assertFalse(inventory.policy(old)["use_items"])
        with self.assertRaises(ValueError):
            inventory.policy(dict(old, self_care="all"))
        self.app.conversation_hello["inventory_protocol"] = 1
        self.app.sync_inventory("mira", self.state)
        cmd = self.app.redis.last()
        self.assertEqual(cmd["enabled"], 0)
        self.assertEqual(cmd["policy"]["self_care"], "auto")

    def test_orders_match_only_current_self_powers(self):
        items = personal_items.view(offer(), self.state, "auto")
        for text, expected in (
            ("Mira, please drink a healing potion!", "personal:0"),
            ("Could you use your potion of haste?", "personal:1"),
            ("Use your Amber Ring", "personal:2"),
            ("Heal yourself", "personal:0"),
            ("Drink the potion I gave you", ""),
            ("Use your ring on me", ""),
            ("What does your potion do?", ""),
            ("Can you use this on my friend?", ""),
            ("Don't drink a healing potion", ""),
            ("If you're hurt, drink a potion", ""),
            ("Drink the haste potion later", ""),
            ("Use your wand", ""),
            ("Give me a potion", ""),
            ("Can you use potions?", ""),
            (
                "Go ahead and drink one of those healing potions I gave you.",
                "personal:0",
            ),
        ):
            with self.subTest(text=text):
                choices = personal_items.matches(items, text, "Mira")
                self.assertEqual(personal_items.order(items, choices), expected)
        single = dict(items, powers=items["powers"][:1])
        self.assertEqual(
            personal_items.order(
                single,
                personal_items.matches(
                    single, "Use the potion I just gave you", "Mira"
                ),
            ),
            "personal:0",
        )

    def test_guest_or_off_has_no_spending_path(self):
        self.state["player_companion"] = 1
        self.assertFalse(personal_items.view(offer(0), self.state, "auto"))
        self.assertFalse(personal_items.view(offer(), self.state, "off"))
        old = [dict(id=k) for k in ("aid:self:i1", "use:self:i2:0", "equip:self:i3:0")]
        self.assertFalse(personal_items.dialogue(old, {}, [], self.state, "auto"))

    def test_bad_options_are_skipped_without_renumbering(self):
        raw = offer()
        raw["options"][0] = {"kind": "bad"}
        opts = personal_items.view(raw, self.state, "orders")["powers"]
        self.assertEqual(opts[0]["id"], "personal:1")

    def chat(self, raw, text="Mira, drink a healing potion", answer=""):
        self.app.config["provider"] = "openai-compatible"
        event = dict(
            kind="chat",
            npc="mira",
            player="test:Aria",
            listener="pc",
            session="game",
            epoch=1,
            event_id="game:17",
            text=text,
            personal_items=raw,
            speech_format=1,
        )
        with (
            patch.object(
                self.app, "queue_work", side_effect=lambda f, *a: (f(*a), True)[1]
            ),
            patch(
                "roleweaver.provider.reply",
                return_value=json.dumps(dict(speech="Aye, I will try.", action=answer)),
            ) as reply,
        ):
            self.app.event(event)
            return reply

    def test_recruit_obeys_and_binds_to_chat_turn(self):
        self.state["player_companion"] = 1
        reply = self.chat(offer())
        self.assertEqual(reply.call_args.args[1]["planned_action"], "personal:0")
        cmd = self.app.redis.last()
        self.assertEqual((cmd["kind"], cmd["item_action"]), ("say", "personal:0"))
        self.assertEqual(cmd["item_event"], "game:17")
        self.assertEqual(cmd["action_choice"], "")
        self.assertEqual(cmd["listener"], "pc")

    def test_unrecruited_npc_can_decline(self):
        reply = self.chat(offer(0))
        self.assertNotIn("planned_action", reply.call_args.args[1])
        self.assertEqual(self.app.redis.last()["item_action"], "")

    def test_unrecruited_npc_can_accept(self):
        self.chat(offer(0), answer="personal:0")
        self.assertEqual(self.app.redis.last()["item_action"], "personal:0")

    def test_combat_order_needs_no_model(self):
        self.state.update(combat=1, player_companion=1)
        self.chat(offer(combat=1), "Drink a potion of speed").assert_not_called()
        cmd = self.app.redis.last()
        self.assertEqual(
            (cmd["kind"], cmd["item_action"]), ("item_order", "personal:1")
        )
        self.assertEqual(cmd["conversation_revision"], self.app.conversation_revision)

    def test_no_combat_order_from_bystander(self):
        self.state.update(combat=1, player_companion=1)
        self.chat(offer(leader=0, combat=1)).assert_not_called()
        self.assertFalse(self.app.redis.commands)

    def test_disabled_policy_blocks_combat_order(self):
        self.app.save_action_policy(
            "mira",
            dict(
                actions.DEFAULT_POLICY,
                inventory=dict(inventory.DEFAULT, self_care="off"),
            ),
        )
        self.state.update(combat=1, player_companion=1)
        self.chat(offer(combat=1)).assert_not_called()
        self.assertFalse(any("item_order" in str(c) for c in self.app.redis.commands))
