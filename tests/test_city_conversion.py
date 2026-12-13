import copy
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from roleweaver import backup
from roleweaver.module_import import analyse
from roleweaver.module_export import export_bundle, text
from roleweaver.module_reader.analysis import Resources
from roleweaver.module_reader.analysis_formats import Archive, gff
from roleweaver.module_reader.gff_writer import read, write
from tools.frozen_north_city import (
    selected_areas,
    city_profile,
    prepare_external_dialogues,
    review_merchant,
)
from tests import test_module_import


class CityConversionTests(unittest.TestCase):
    def test_city_scope_includes_gates_and_dungeons_but_not_wood_or_prefabs(self):
        with tempfile.TemporaryDirectory() as tmp:
            mod = Path(tmp) / "world.mod"
            test_module_import.fixture(mod)
            original = Archive(mod)
            entries = {key: original.get(*key) for key in original.index}
            for ref, name in (
                ("core", "Neverwinter - City Core"),
                ("sewers_north", "Neverwinter - Sewers - North"),
                ("nw_sgate", "Neverwinter South Gate"),
                ("nwood", "Neverwinter Wood - Heart"),
                ("prefab", "_PREFAB_Neverwinter - City Core"),
            ):
                entries[ref, 2012] = write(b"ARE V3.2", (0, {"Name": (12, text(name))}))
            test_module_import.archive(mod, entries)
            res = Resources(mod, {})
            self.assertEqual(
                selected_areas(res, "city"), ("core", "nw_sgate", "sewers_north")
            )
            self.assertEqual(
                set(selected_areas(res, "world")),
                {ref for ref, kind in entries if kind == 2012},
            )

    def test_profiles_use_own_introduction_and_keep_quest_actions_out_of_lore(self):
        with tempfile.TemporaryDirectory() as tmp:
            mod = Path(tmp) / "world.mod"
            test_module_import.fixture(mod)
            _, review, _ = analyse(mod, {})
            res = Resources(mod, {})
            nodes = gff(res.module.get("hall", 2023))["Creature List"]
            for row, node in zip(review["npcs"], nodes):
                city_profile(row, node, res, "Neverwinter - City Core")
            self.assertNotIn("wardstone", review["npcs"][0]["profile"]["lore"])
            self.assertIn("Good day", review["npcs"][1]["profile"]["lore"])
            animal = copy.deepcopy(review["npcs"][1])
            city_profile(animal, dict(nodes[1], Race=8), res, "Neverwinter")
            self.assertIn("nonverbal", animal["profile"]["voice"])
            city_profile(review["npcs"][1], nodes[1], res, "Luskan", world=True)
            self.assertIn("Luskan", review["npcs"][1]["profile"]["lore"])
            self.assertNotIn("quarantine", review["npcs"][1]["profile"]["lore"])

    def test_custom_shop_and_empty_dialogue_keep_native_behaviour(self):
        with tempfile.TemporaryDirectory() as tmp:
            mod = Path(tmp) / "world.mod"
            test_module_import.fixture(mod)
            report, review, _ = analyse(mod, {})
            res = Resources(mod, {})
            row = review["npcs"][1]
            node = {
                "VarTable": [{"Name": "merchant", "Type": 3, "Value": "custom_shop"}]
            }
            self.assertFalse(review_merchant(row, node, res, report))
            self.assertFalse(row["merchant"]["verified"])
            self.assertIn("Custom shop", row["merchant"]["note"])
            blank = dict(npcs=[dict(conversation="", issues=[], enabled=True)])
            config = {}
            prepare_external_dialogues(blank, res, config)
            self.assertEqual(config["reviewed_external_dialogues"], {})

    def test_external_dialogue_is_checksum_pinned_on_export_and_retry(self):
        with tempfile.TemporaryDirectory() as tmp:
            mod = Path(tmp) / "world.mod"
            test_module_import.fixture(mod)
            _, review, _ = analyse(mod, {})
            archive = Archive(mod)
            external = archive.get("small_talk", 2029)
            entries = {
                key: archive.get(*key)
                for key in archive.index
                if key != ("small_talk", 2029)
            }
            test_module_import.archive(mod, entries)
            review["module_sha256"] = hashlib.sha256(mod.read_bytes()).hexdigest()
            get = Resources.get

            def resolve(self, name, kind):
                if name == "small_talk" and kind == 2029:
                    return external, "game:small_talk.dlg"
                return get(self, name, kind)

            with patch.object(Resources, "get", resolve):
                with self.assertRaisesRegex(ValueError, "reviewed checksum"):
                    export_bundle(mod, review, {}, Path(tmp) / "unapproved")
                config = {
                    "reviewed_external_dialogues": {
                        "small_talk": hashlib.sha256(external).hexdigest()
                    }
                }
                output = Path(tmp) / "approved"
                export_bundle(mod, review, config, output)
                manifest = json.loads((output / "manifest.json").read_text())
                added = next(
                    r
                    for r in manifest["changed_resources"]
                    if r["name"] == "small_talk"
                )
                self.assertIsNone(added["original_sha256"])
                self.assertEqual(
                    added["external_sha256"],
                    config["reviewed_external_dialogues"]["small_talk"],
                )
                res = Resources(mod, {})
                with patch.object(
                    res, "get", return_value=(external, "game:x3_dlg_saddlebag.dlg")
                ):
                    approved = dict(
                        npcs=[
                            dict(
                                conversation="x3_dlg_saddlebag", issues=[], enabled=True
                            )
                        ]
                    )
                    prepare_external_dialogues(approved, res, config)
                    first = copy.deepcopy(config)
                    prepare_external_dialogues(approved, res, config)
                    self.assertEqual(config, first)


class RegionalProfileTests(unittest.TestCase):
    setUp = test_module_import.ImportRuntimeTests.setUp
    tearDown = test_module_import.ImportRuntimeTests.tearDown
    state = test_module_import.ImportRuntimeTests.state

    def test_regional_profiles_apply_and_roundtrip_above_old_limit(self):
        review = copy.deepcopy(self.review)
        for index in range(1100):
            row = copy.deepcopy(review["npcs"][0])
            row["id"] = "mi_" + hashlib.sha256(str(index).encode()).hexdigest()[:8]
            row["profile"]["id"] = row["id"]
            review["npcs"].append(row)
        path = self.jobs.folder(self.ident) / "review.json"
        path.write_text(json.dumps(review), encoding="utf-8")
        result = self.jobs.apply(self.ident, review["revision"])
        self.assertGreater(result["profiles"], 1000)
        data = backup.validate(self.app.backup_data())
        self.assertEqual(len(data["module_import_registry"]), len(review["npcs"]))
        self.assertGreater(len(data["npcs"]), 1000)
