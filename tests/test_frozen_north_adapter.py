import json
from pathlib import Path
import tempfile
import unittest
from types import SimpleNamespace

from roleweaver.module_import import analyse
from roleweaver.module_export import export_bundle
from roleweaver.module_reader.analysis_formats import gff
from roleweaver import story
from tests.test_module_import import fixture, archive
from tools.build_frozen_north_test import build, function_body, quest_library


class FrozenNorthAdapterTests(unittest.TestCase):
    def test_pilot_rejects_old_compiled_nwnx_before_conversion(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            original = repo / ".build/modules/TFN.mod"
            original.parent.mkdir(parents=True)
            archive(
                original, {("world_load", 2010): b"NCS V1.0\x42NWNXEE!ABIv2!NWNX_Util"}
            )
            args = SimpleNamespace(repo=repo, output=repo / "pilot", resume=False)
            with self.assertRaisesRegex(ValueError, "legacy NWNX ABI"):
                build(args)
            self.assertFalse(args.output.exists())

    def test_scope_is_explicit_and_preserves_other_characters(self):
        with tempfile.TemporaryDirectory() as tmp:
            mod = Path(tmp) / "world.mod"
            fixture(mod)
            report, review, _ = analyse(mod, {"area_scope": "hall"})
            self.assertTrue(review["npcs"])
            self.assertTrue(
                all(r["source"].startswith("hall.git/") for r in review["npcs"])
            )
            self.assertEqual(report["conversion_scope"]["areas"], ["hall"])
            bundle = Path(tmp) / "bundle"
            export_bundle(mod, review, {}, bundle)
            creatures = gff((bundle / "resources/hall.git").read_bytes())[
                "Creature List"
            ]
            for npc in creatures:
                locals_ = {v["Name"]: v["Value"] for v in npc["VarTable"]}
                self.assertEqual(locals_["rw_import_scope"], ",hall,")
                self.assertEqual(locals_["rw_import_handler"], "nw_c2_default4")
                self.assertEqual(locals_["rw_import_wrapper"], npc["ScriptDialogue"])
            with self.assertRaisesRegex(ValueError, "No placed characters"):
                analyse(mod, {"area_scope": "not_here"})

    def test_merchant_adapter_preserves_native_body_with_explicit_customer(self):
        source = "void OpenMerchant(object oMerchant, object oStore, object oPC) { object oPC = GetLastSpeaker(); if (ShouldRestockMerchant(oStore)) { oStore = AttemptMerchantRestock(oStore); } OpenStore(oStore, oPC, -nBonusMarkUp, nBonusMarkDown); }"
        result = function_body(source, "OpenMerchant")
        self.assertNotIn("GetLastSpeaker()", result)
        self.assertIn("RWTFNOpenMerchant", result)
        self.assertIn("AttemptMerchantRestock(oStore)", result)
        self.assertIn("OpenStore(oStore, oPC, -nBonusMarkUp, nBonusMarkDown)", result)
        with self.assertRaises(ValueError):
            function_body(
                source.replace("GetLastSpeaker", "DifferentContext"), "OpenMerchant"
            )

    def test_read_only_quests_reach_lore_validation_without_capabilities(self):
        v = dict(
            protocol=1,
            token="session:turn",
            actions=[],
            read_only_quests=True,
            quests=[
                dict(tag="training", stage=2, journal="Report back to the captain.")
            ],
            companion_relationship="currently recruited by this player",
        )
        self.assertEqual(story.context(v), v)
        facts = story.facts(v)
        self.assertEqual(facts["quests"], v["quests"])
        self.assertNotIn("token", facts)
        self.assertNotIn("actions", facts)

    def test_context_script_does_not_mutate_quests_or_read_another_owner(self):
        script = (
            Path(__file__).parents[1] / "integrations/frozen-north/rw_tfn_story.nss"
        ).read_text()
        self.assertIn("if(master==pc)", script)
        self.assertIn("RWTFNCompanionQuests(pc)", script)
        self.assertIn("else if(!GetIsPC(master))", script)
        self.assertNotIn("AdvanceQuest(", script)
        self.assertNotIn("SetQuestEntry(", script)
        self.assertIn("JsonArray()", script)

    def test_native_handler_repair_excludes_role_weaver_shim(self):
        root = Path(__file__).parents[1]
        core = (root / "bridge/rw_core.nss").read_text()
        self.assertIn('current!="rw_talk"', core)
        imported = (root / "bridge/rw_import.nss").read_text()
        self.assertIn("GetListenPatternNumber()!=-1", imported)
        handler = imported.index('original=GetLocalString(npc,"rw_import_handler")')
        self.assertLess(handler, imported.index("GetListenPatternNumber()!=-1"))


if __name__ == "__main__":
    unittest.main()
