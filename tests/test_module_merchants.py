import copy
import json
from pathlib import Path
import tempfile
import time
import unittest

from roleweaver import merchants, module_merchants
from roleweaver.module_import import analyse, validate_review
from roleweaver.module_export import export_bundle
from roleweaver.module_reader.analysis_formats import gff
from roleweaver.service import Service
from roleweaver.store import DEFAULT_NPC
from tools.build_pw_conversion_test import native_resources, archive, DEFAULT_TEMPLATE
from test_actions import FakeRedis

# nwnsc output for the authored pwt_store.nss (GetPCSpeaker, unique store tag,
# GetIsPC/GetIsObjectValid guards, OpenStore). No NSS needed for these checks.
STORE_NCS = bytes.fromhex(
    "4e43532056312e3042000000b11e000000000820000206050000ee000101fffffff80004"
    "1b00fffffffc0206040300000000040500097077745f73746f7265050000c8020101ffff"
    "fff800041b00fffffffc0301fffffff80004050000d9010301fffffffc00041f000000"
    "00150301fffffff800040500002a0106201f000000002d040300000000040300000000"
    "0301fffffff000040301fffffff000040500017a041d00000000061b00fffffff82000"
)


@unittest.skipUnless(DEFAULT_TEMPLATE.is_file(), "Requires authored geometry")
class NativeMerchantImportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = self.root / "native.mod"
        self.entries = native_resources()
        self.entries["pwt_store", 2010] = STORE_NCS

    def review(self):
        self.source.write_bytes(archive(self.entries))
        _, review, _ = analyse(self.source, {})
        return review, next(r for r in review["npcs"] if r["name"].startswith("Oren"))

    def test_compiled_only_merchant_and_world_resources_preserved(self):
        review, oren = self.review()
        self.assertTrue(oren["merchant"]["verified"])
        self.assertTrue(oren["merchant"]["settings"]["enabled"])
        self.assertEqual(oren["merchant"]["settings"]["tag"], "pwt_store")
        self.assertTrue(oren["ai_only_blockers"])
        target = self.root / "export"
        manifest = export_bundle(self.source, review, {}, target)
        self.assertNotIn(2051, {r["type"] for r in manifest["changed_resources"]})
        hall = gff((target / "resources/pwt_hall.git").read_bytes())
        self.assertEqual(
            hall["StoreList"], gff(self.entries["pwt_hall", 2023])["StoreList"]
        )
        npc = next(n for n in hall["Creature List"] if n["Tag"] == "pwt_oren")
        self.assertEqual(
            next(v["Value"] for v in npc["VarTable"] if v["Name"] == "rw_native_store"),
            "pwt_store",
        )
        self.assertEqual(
            (target / "original.mod").read_bytes(), self.source.read_bytes()
        )

    def test_only_enable_toggle_is_editable_and_survives_validation(self):
        review, oren = self.review()
        changed = copy.deepcopy(review)
        row = next(r for r in changed["npcs"] if r["id"] == oren["id"])
        row["merchant"]["settings"]["enabled"] = False
        saved = validate_review(changed, review)
        self.assertFalse(
            next(r for r in saved["npcs"] if r["id"] == oren["id"])["merchant"][
                "settings"
            ]["enabled"]
        )
        row["merchant"]["settings"]["tag"] = "secret_shop"
        with self.assertRaisesRegex(ValueError, "verified"):
            validate_review(changed, review)

    def test_native_conditions_and_custom_handlers_need_review(self):
        from roleweaver.module_reader.gff_writer import read, write

        original_hall = self.entries["pwt_hall", 2023]
        signature, hall = read(original_hall)
        oren = next(
            n[1] for n in hall[1]["Creature List"][1] if n[1]["Tag"][1] == b"pwt_oren"
        )
        oren["ScriptDialogue"] = (11, b"access_check")
        self.entries["pwt_hall", 2023] = write(signature, hall)
        _, row = self.review()
        self.assertFalse(row["merchant"]["verified"])
        self.entries["pwt_hall", 2023] = original_hall
        original_dialogue = self.entries["pwt_oren", 2029]
        signature, document = read(original_dialogue)
        shop_reply = next(
            n[1]
            for n in document[1]["ReplyList"][1]
            if n[1]["Script"][1] == b"pwt_store"
        )
        shop_reply["EntriesList"] = (15, [(0, {"Index": (4, 0), "Active": (11, b"")})])
        self.entries["pwt_oren", 2029] = write(signature, document)
        _, row = self.review()
        self.assertFalse(row["merchant"]["verified"])
        self.entries["pwt_oren", 2029] = original_dialogue
        signature, document = read(self.entries["pwt_oren", 2029])
        document[1]["StartingList"][1][0][1]["Active"] = (11, b"quest_gate")
        self.entries["pwt_oren", 2029] = write(signature, document)
        _, oren = self.review()
        self.assertFalse(oren["merchant"]["verified"])
        self.assertEqual(oren["merchant"]["scripts"], ["pwt_store"])

    def test_duplicate_store_tags_and_custom_compiled_logic_are_not_automatic(self):
        with self.assertRaises(ValueError):
            module_merchants.opener(STORE_NCS, set())
        custom = STORE_NCS.replace(b"\x05\x00\x00\x2a\x01", b"\x05\x00\x00\x64\x01")
        with self.assertRaisesRegex(ValueError, "custom"):
            module_merchants.opener(custom, {"pwt_store"})
        self.entries["pwt_store", 2010] = custom
        _, oren = self.review()
        self.assertFalse(oren["merchant"]["verified"])

    def test_application_and_registry_preserve_merchant_permission(self):
        review, oren = self.review()
        app = Service(self.root / "service", {"provider": "offline"})
        self.addCleanup(app.close)
        result = app.module_imports.import_path({"path": str(self.source)})
        app.module_imports.future.result(timeout=10)
        app.module_imports.apply(result["id"], 1)
        policy = app.module_imports.registry[oren["id"]]
        self.assertEqual(policy["merchant"], oren["merchant"]["settings"])
        from roleweaver.module_policy import registry

        self.assertEqual(registry(app.module_imports.registry)[oren["id"]], policy)
        wire = app.module_imports.merchant_wire(dict(policy, mode="original"))
        self.assertEqual(wire["enabled"], 0)
        self.assertEqual(app.module_imports.merchant_wire(policy)["enabled"], 1)


class NativeMerchantRuntimeTests(unittest.TestCase):
    def test_stock_questions_do_not_open_store_but_natural_browse_requests_can(self):
        choices = [dict(id="shop:open"), dict(id="gesture:bow")]
        for speech in [
            "What swords do you have for sale?",
            "Do you have any potions?",
            "Tell me about your work here.",
            "Don't open the store yet.",
        ]:
            with self.subTest(speech=speech):
                self.assertEqual(
                    merchants.native_dialogue_choices(choices, speech),
                    [dict(id="gesture:bow")],
                )
        for speech in [
            "Show me your wares",
            "Could I browse your shop, please?",
            "I'd like to trade",
            "Let's shop",
            "Yes please",
            "Open your store",
        ]:
            with self.subTest(speech=speech):
                self.assertEqual(
                    merchants.native_dialogue_choices(choices, speech), choices
                )

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.app = Service(
            Path(self.temp.name), dict(provider="offline", world_id="test")
        )
        self.addCleanup(self.app.close)
        self.app.redis = FakeRedis()
        self.npc = "mi_12345678"
        self.app.store.save(dict(DEFAULT_NPC, id=self.npc, name="Oren", mode="auto"))
        self.policy = dict(
            enabled=True,
            mode="both",
            revision="a" * 24,
            merchant=dict(enabled=True, tag="pwt_store", buy_adjust=0, sell_adjust=0),
        )
        self.app.module_imports.registry[self.npc] = self.policy
        self.app.conversation_hello = dict(
            seen=time.monotonic(), session="game", actions_protocol=6
        )
        self.state = dict(
            session="game",
            epoch=1,
            tick=100,
            mode="auto",
            object="npc",
            seen=time.monotonic(),
            import_profile=self.npc,
            import_verified=True,
            import_revision="a" * 24,
            native_merchant_protocol=1,
        )
        self.app.states[self.npc] = self.state
        self.stock = dict(
            npc=self.npc,
            world="test",
            session="game",
            epoch=1,
            native=1,
            status="ready",
            rules_revision="a" * 24,
            store_tag="pwt_store",
            stock_revision="store1",
            items=[dict(name="Short sword", quantity=1, resref="sword")],
        )
        self.app.merchant_event(self.stock)

    def choices(self):
        return [a["id"] for a in self.app.action_choices(self.npc, "pc")]

    def test_real_stock_and_only_native_open_action_without_generated_shop(self):
        shop = self.app.shop_context(self.npc)
        self.assertTrue(shop["available"])
        self.assertEqual(shop["items"], self.stock["items"])
        self.assertEqual(self.choices(), ["shop:open"])
        self.assertEqual(self.app.action_config["npcs"], {})
        self.app.run_action(self.npc, "shop:open", "pc")
        command = self.app.redis.last()
        self.assertEqual(
            (command["action"], command["target"], command["listener"]),
            ("shop", "open", "pc"),
        )
        self.assertEqual(command["import_revision"], "a" * 24)
        self.app.redis.commands.clear()
        self.app.sync_merchant(self.npc, self.state)
        self.assertEqual(self.app.redis.commands, [])

    def test_old_bridge_wrong_store_stale_state_and_original_mode_block(self):
        instance = self.npc + "_123"
        self.app.states[instance] = dict(self.state)
        self.assertEqual(
            self.app.module_imports.merchant(instance), self.policy["merchant"]
        )
        for field, value in [
            ("native_merchant_protocol", 0),
            ("import_revision", "old"),
            ("epoch", 2),
            ("import_verified", False),
        ]:
            with self.subTest(field=field):
                previous = self.state[field]
                self.state[field] = value
                self.assertNotIn("shop:open", self.choices())
                self.state[field] = previous
        self.app.merchant_event(dict(self.stock, store_tag="another_store"))
        self.assertFalse(self.app.shop_context(self.npc)["available"])
        self.app.merchant_event(self.stock)
        self.policy["mode"] = "original"
        self.assertNotIn("shop:open", self.choices())
        with self.assertRaisesRegex(ValueError, "original dialogue"):
            self.app.command(
                self.npc,
                "controlled_action",
                action="shop",
                target="open",
                listener="pc",
            )

    def test_native_prices_and_stock_cannot_be_replaced_or_invented(self):
        for fn, args in [
            (self.app.edit_merchant_stock, (self.npc, "add", "store1")),
            (
                self.app.save_merchant_rules,
                (self.npc, merchants.DEFAULT_RULES, "defaults-v2"),
            ),
        ]:
            with self.assertRaisesRegex(ValueError, "original module"):
                fn(*args)
        speech, quoted = merchants.price_reply(
            "Swords are 5 gold.", "How much?", self.app.shop_context(self.npc)
        )
        self.assertFalse(quoted)
        self.assertNotIn("5 gold", speech)
        speech, _ = merchants.price_reply(
            "I have short swords.",
            "What swords do you sell?",
            self.app.shop_context(self.npc),
        )
        self.assertEqual(speech, "I have short swords.")


if __name__ == "__main__":
    unittest.main()
