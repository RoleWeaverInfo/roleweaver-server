import copy
import json
from pathlib import Path
import tempfile
import unittest
import time
from unittest.mock import patch

from roleweaver.module_import import analyse, validate_review
from roleweaver.module_export import export_bundle
from roleweaver.module_reader.analysis_formats import Archive, gff
from roleweaver.module_reader.gff_writer import read, write
from roleweaver.module_eligibility import Eligibility
from roleweaver.module_reader.analysis import Resources
from roleweaver.service import Service
from roleweaver.module_jobs import write_json
from tests.test_module_import import fixture, archive


def filtered_fixture(path):
    fixture(path)
    original = Archive(path)
    entries = {k: original.get(*k) for k in original.index}
    sig, root = read(entries["hall", 2023])
    creatures = root[1]["Creature List"][1]
    template = copy.deepcopy(creatures[0])
    for faction, dialogue, random in (
        (1, True, False),
        (2, False, False),
        (2, True, True),
        (9, True, False),
    ):
        node = copy.deepcopy(template)
        node[1]["FactionID"] = (4, faction)
        if not dialogue:
            node[1]["Conversation"] = (11, b"")
        if random:
            node[1]["VarTable"] = (
                15,
                [(0, {"Name": (10, b"random_spawn"), "Type": (4, 1), "Value": (5, 1)})],
            )
        creatures.append(node)
    entries["hall", 2023] = write(sig, root)
    # Deliberately asymmetric: PCs regard everyone as friendly, while faction 1
    # is hostile to PCs. Reading the matrix backwards must not convert monsters.
    entries["repute", 2038] = write(
        b"FAC V3.2",
        (
            0,
            {
                "FactionList": (
                    15,
                    [
                        (i, {"FactionName": (10, n.encode())})
                        for i, n in enumerate(("PC", "Hostile", "Commoner"))
                    ],
                ),
                "RepList": (
                    15,
                    [
                        (
                            i,
                            {
                                "FactionID1": (4, a),
                                "FactionID2": (4, b),
                                "FactionRep": (4, r),
                            },
                        )
                        for i, (a, b, r) in enumerate(
                            ((0, 1, 0), (1, 0, 100), (0, 2, 50), (2, 0, 100))
                        )
                    ],
                ),
            },
        ),
    )
    archive(path, entries)


class ModuleEligibilityTests(unittest.TestCase):
    def test_generic_names_do_not_hide_named_story_characters(self):
        with tempfile.TemporaryDirectory() as directory:
            module = Path(directory) / "world.mod"
            filtered_fixture(module)
            resources = Resources(module, {})
            policy = Eligibility(resources, "dialogue_nonhostile")
            node = {"FactionID": 2}
            for name in (
                "Random Creature Spawn",
                " RANDOM  creature Spawn 9 ",
                "Mustard Jelly",
                "Zombie",
            ):
                result = policy.classify(node, "small_talk", name)
                self.assertFalse(result["eligible"], name)
                self.assertIn("Generic monster", result["reasons"][0])
                self.assertTrue(
                    Eligibility(resources, "all").classify(node, "small_talk", name)[
                        "eligible"
                    ]
                )
            for name in ("Zombie Hunter", "Captain Zombie", "Bim", "Militia Guard"):
                self.assertTrue(
                    policy.classify(node, "small_talk", name)["eligible"], name
                )

    def test_filtered_conversion_retires_old_reviews_and_spawned_profiles(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "world.mod"
            filtered_fixture(source)
            _, pilot, _ = analyse(source, {})
            pilot.pop("npc_filter")
            for row in pilot["npcs"]:
                row.pop("eligibility")
                row["spawn_instances"] = True
            _, world, _ = analyse(source, {"npc_filter": "dialogue_nonhostile"})
            app = Service(root / "data", {"provider": "offline"})
            try:
                jobs = app.module_imports
                old_id, new_id = "b" * 24, "c" * 24
                for ident, review in ((old_id, pilot), (new_id, world)):
                    folder = jobs.root / ident
                    folder.mkdir()
                    write_json(folder / "status.json", {"state": "complete"})
                    write_json(folder / "review.json", review)
                    jobs.apply(ident, review["revision"])
                retired = pilot["npcs"][2]["id"]
                clone = retired + "_721"
                app.save_profile(dict(app.store.get(retired), id=clone))
                app.store.add_memory(clone, "player", "Older conversation")
                snapshot = app.snapshot()
                self.assertEqual(snapshot["excluded_profile_count"], 5)
                self.assertNotIn(retired, snapshot["npc_areas"])
                self.assertNotIn(clone, snapshot["diagnostics"])
                self.assertIn(pilot["npcs"][0]["id"], snapshot["npc_areas"])
                self.assertEqual(
                    app.store.memories(clone)[0]["text"], "Older conversation"
                )
                self.assertTrue(
                    any(p["id"] == clone for p in app.backup_data()["npcs"])
                )

                # An earlier review opened before the filter was applied cannot
                # re-enable excluded profiles by saving stale checkboxes.
                with self.assertRaisesRegex(ValueError, "excluded"):
                    jobs.save(old_id, pilot)
                reopened = jobs.read(old_id, "review.json")
                self.assertFalse(reopened["npcs"][2]["enabled"])
                self.assertEqual(
                    jobs.apply(old_id, reopened["revision"])["profiles"], 2
                )
                self.assertFalse(jobs.registry[retired]["enabled"])
                self.assertTrue(jobs.registry[retired]["template"])
                app.states[clone] = dict(seen=time.monotonic(), mode="paused")
                self.assertFalse(jobs.allows(clone))
                with patch.object(app, "command") as command:
                    self.assertIn(clone, app.control_all("auto")["skipped"])
                    with self.assertRaisesRegex(ValueError, "excluded"):
                        app.control(clone, "auto")
                    command.assert_not_called()
                self.assertNotIn(clone, app.snapshot()["states"])
            finally:
                app.close()

    def test_nonhostile_filter_uses_correct_faction_direction_and_spawn_flag(self):
        with tempfile.TemporaryDirectory() as directory:
            module = Path(directory) / "world.mod"
            filtered_fixture(module)
            _, review, _ = analyse(module, {"npc_filter": "dialogue_nonhostile"})
            rows = review["npcs"]
            self.assertEqual(
                [r["enabled"] for r in rows], [True, True, False, False, False, False]
            )
            self.assertEqual(rows[2]["eligibility"]["reputation_to_players"], 0)
            self.assertIn("Hostile", rows[2]["eligibility"]["reasons"][0])
            self.assertIn("random spawn", rows[4]["eligibility"]["reasons"][0])
            changed = copy.deepcopy(review)
            changed["npcs"][2]["enabled"] = True
            changed["npcs"][2]["eligibility"]["eligible"] = True
            with self.assertRaisesRegex(ValueError, "excluded"):
                validate_review(changed, review)

    def test_export_preserves_excluded_creatures_and_originals(self):
        with tempfile.TemporaryDirectory() as directory:
            module = Path(directory) / "world.mod"
            filtered_fixture(module)
            before = module.read_bytes()
            _, review, _ = analyse(module, {"npc_filter": "dialogue_nonhostile"})
            output = Path(directory) / "export"
            export_bundle(module, review, {}, output)
            old = gff(Archive(module).get("hall", 2023))["Creature List"]
            new = gff((output / "resources/hall.git").read_bytes())["Creature List"]
            self.assertEqual(old[2:], new[2:])
            self.assertEqual(module.read_bytes(), before)
            for node in new[:2]:
                self.assertEqual(
                    next(
                        v["Value"]
                        for v in node["VarTable"]
                        if v["Name"] == "rw_import_social"
                    ),
                    1,
                )

    def test_all_mode_keeps_previous_explicit_review_workflow(self):
        with tempfile.TemporaryDirectory() as directory:
            module = Path(directory) / "world.mod"
            filtered_fixture(module)
            _, review, _ = analyse(module, {"npc_filter": "all"})
            self.assertTrue(all(r["enabled"] for r in review["npcs"]))
            with self.assertRaisesRegex(ValueError, "Choose"):
                analyse(module, {"npc_filter": "invalid"})

    def test_apply_retires_existing_excluded_policies_but_keeps_memories(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            module = root / "world.mod"
            filtered_fixture(module)
            _, all_review, _ = analyse(module, {})
            _, review, _ = analyse(module, {"npc_filter": "dialogue_nonhostile"})
            app = Service(root / "data", {"provider": "offline"})
            try:
                ident = "a" * 24
                folder = app.module_imports.root / ident
                folder.mkdir()
                write_json(folder / "review.json", all_review)
                app.module_imports.apply(ident, all_review["revision"])
                excluded = review["npcs"][2]["id"]
                app.store.add_memory(excluded, "player", "Existing memory")
                write_json(folder / "review.json", review)
                app.module_imports.apply(ident, review["revision"])
                policy = app.module_imports.registry[excluded]
                self.assertFalse(policy["enabled"])
                self.assertEqual(policy["mode"], "original")
                self.assertEqual(
                    app.store.memories(excluded)[0]["text"], "Existing memory"
                )
            finally:
                app.close()

    def test_first_apply_does_not_create_thousands_of_unused_policies(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            module = root / "world.mod"
            filtered_fixture(module)
            _, review, _ = analyse(module, {"npc_filter": "dialogue_nonhostile"})
            app = Service(root / "data", {"provider": "offline"})
            try:
                ident = "a" * 24
                folder = app.module_imports.root / ident
                folder.mkdir()
                write_json(folder / "review.json", review)
                result = app.module_imports.apply(ident, review["revision"])
                self.assertEqual(result["profiles"], 2)
                self.assertEqual(len(app.module_imports.registry), 2)
            finally:
                app.close()


if __name__ == "__main__":
    unittest.main()
