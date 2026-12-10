"""Structural and converter regressions using the authored, playable-world sources."""

from pathlib import Path
import tempfile
import unittest

from tools.build_pw_conversion_test import (
    DEFAULT_TEMPLATE,
    NPCS,
    SOURCE,
    archive,
    native_resources,
)
from roleweaver.module_import import analyse, validate_review
from roleweaver.module_export import export_bundle
from roleweaver.module_reader.analysis_formats import Archive, gff


@unittest.skipUnless(
    DEFAULT_TEMPLATE.is_file(), "Requires authored demo geometry in full checkout"
)
class PWConversionWorldTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)
        self.entries = native_resources()
        for file in SOURCE.glob("*.nss"):
            self.entries[file.stem, 2009] = file.read_bytes()
        self.original = self.folder / "original.mod"
        self.original.write_bytes(archive(self.entries))

    def test_connected_geometry_and_no_inherited_runtime(self):
        info = gff(self.entries["module", 2014])
        self.assertEqual(
            [a["Area_Name"] for a in info["Mod_Area_list"]], ["pwt_hall", "pwt_mine"]
        )
        self.assertEqual(info["Mod_OnModLoad"], "pwt_load")
        self.assertEqual(info["Mod_HakList"], [])
        points, doors = set(), []
        for ref in ("pwt_hall", "pwt_mine"):
            area = gff(self.entries[ref, 2012])
            self.assertEqual(len(area["Tile_List"]), area["Width"] * area["Height"])
            placed = gff(self.entries[ref, 2023])
            points.update(p["Tag"] for p in placed["WaypointList"])
            doors.extend(placed["Door List"])
            for npc in placed["Creature List"]:
                self.assertFalse(
                    any(v["Name"].startswith("rw_") for v in npc["VarTable"])
                )
        self.assertEqual(len(doors), 2)
        self.assertTrue(
            all(d["LinkedTo"] in points and d["LinkedToFlags"] == 2 for d in doors)
        )
        self.assertFalse(
            any(n.startswith(("rq_", "rw_", "nwnx_")) for n, _ in self.entries)
        )

    def test_quest_store_and_spawn_resources(self):
        journal = gff(self.entries["module", 2056])["Categories"][0]
        self.assertEqual(journal["Tag"], "pwt_ledger")
        self.assertEqual([e["ID"] for e in journal["EntryList"]], [10, 20, 30])
        self.assertTrue(journal["EntryList"][-1]["End"])
        store = gff(self.entries["pwt_store", 2051])
        stock = [i for category in store["StoreList"] for i in category["ItemList"]]
        self.assertEqual(len(stock), 4)
        self.assertTrue(all(i["Infinite"] for i in stock))
        for item in stock:
            self.assertIn((item["TemplateResRef"], 2025), self.entries)
        for tag in ("pwt_jory", "pwt_rusk"):
            self.assertIn((tag, 2027), self.entries)
        dialogue = gff(self.entries["pwt_mira", 2029])
        self.assertEqual(
            dialogue["ReplyList"][0]["ActionParams"],
            [{"Key": "quest", "Value": "pwt_ledger"}],
        )

    def test_real_converter_profiles_guards_and_resource_preservation(self):
        report, review, _ = analyse(self.original, {})
        self.assertEqual(report["counts"]["areas"], 2)
        self.assertEqual(report["counts"]["journal_quests"], 1)
        self.assertEqual(len(review["npcs"]), len(NPCS))
        self.assertEqual(sum(n["kind"] == "blueprint" for n in review["npcs"]), 2)
        for row in review["npcs"]:
            self.assertTrue(row["enabled"], row)
            if row["name"] in (
                "Captain Mira",
                "Oren the Quartermaster",
                "Rusk the Deserter",
            ):
                self.assertTrue(row["ai_only_blockers"])
            else:
                self.assertFalse(row["ai_only_blockers"], row)
        tessa = next(n for n in review["npcs"] if n["name"] == "Tessa Reed")
        tessa["mode"] = "ai"
        validate_review(review, review)
        bundle = self.folder / "converted"
        manifest = export_bundle(self.original, review, {}, bundle)
        self.assertFalse(manifest["compiled"])
        original = Archive(bundle / "original.mod")
        self.assertEqual(original.get("module", 2014), self.entries["module", 2014])
        self.assertTrue(
            all(
                row["type"] in (2023, 2027, 2029)
                for row in manifest["changed_resources"]
            )
        )
        # Structural paths through the quest are identical after action wrapping.
        patched = gff((bundle / "resources/pwt_mira.dlg").read_bytes())
        before = gff(self.entries["pwt_mira", 2029])
        self.assertEqual(patched["StartingList"], before["StartingList"])
        self.assertEqual(
            patched["ReplyList"][0]["ActionParams"],
            before["ReplyList"][0]["ActionParams"],
        )
        for resource in (bundle / "resources").glob("*.dlg"):
            original_dialogue = gff(self.entries[resource.stem, 2029])
            converted = gff(resource.read_bytes())
            original_count = len(original_dialogue["ReplyList"])
            added = converted["ReplyList"][original_count:]
            self.assertTrue(added, resource.name)
            for reply in added:
                self.assertEqual(reply["Delay"], 0xFFFFFFFF, resource.name)
                self.assertEqual(reply["Quest"], "", resource.name)
                self.assertEqual(reply["QuestEntry"], 0, resource.name)
        hall = gff((bundle / "resources/pwt_hall.git").read_bytes())
        original_hall = gff(self.entries["pwt_hall", 2023])
        for key in original_hall:
            if key != "Creature List":
                self.assertEqual(hall[key], original_hall[key], key)
        rusk = gff((bundle / "resources/pwt_rusk.utc").read_bytes())
        self.assertEqual(rusk["ScriptDeath"], "pwt_dead")
        wrappers = "\n".join(p.read_text() for p in (bundle / "scripts").glob("*.nss"))
        self.assertIn('SetScriptParam("quest",GetScriptParam("quest"))', wrappers)

    def test_compiled_only_variant_removes_only_sources(self):
        # Binary behavior is verified again with real nwnsc output by the builder.
        filtered = {key: value for key, value in self.entries.items() if key[1] != 2009}
        path = self.folder / "compiled-only.mod"
        path.write_bytes(archive(filtered))
        report, review, _ = analyse(path, {})
        self.assertEqual(report["sources"], [])
        self.assertEqual(len(review["npcs"]), 6)
        for key, value in filtered.items():
            self.assertEqual(Archive(path).get(*key), value)


if __name__ == "__main__":
    unittest.main()
