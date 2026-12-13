import copy
import hashlib
import io
import json
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from roleweaver.module_import import analyse, validate_review
from roleweaver.module_export import (
    compile_bundle,
    export_bundle,
    pack,
    prepare_dialogue,
    text,
)
from roleweaver.module_jobs import ModuleImports
from roleweaver.module_reader.analysis import Resources
from roleweaver.module_reader.analysis_formats import Archive, gff
from roleweaver.module_reader.gff_writer import write, read
from roleweaver.service import Service


def archive(path, entries):
    header = bytearray(160)
    header[:8] = b"MOD V1.0"
    struct.pack_into(
        "<IIII", header, 16, len(entries), 160, 160, 160 + len(entries) * 24
    )
    offset = 160 + len(entries) * 32
    keys, sizes, values = bytearray(), bytearray(), bytearray()
    for index, ((name, kind), raw) in enumerate(entries.items()):
        keys += struct.pack("<16sIHH", name.encode(), index, kind, 0)
        sizes += struct.pack("<II", offset + len(values), len(raw))
        values += raw
    path.write_bytes(header + keys + sizes + values)


def fixture(path):
    entries = {}

    def add(name, kind, signature, fields):
        entries[name, kind] = write(signature, (0, fields))

    add(
        "module",
        2014,
        b"IFO V3.2",
        {
            "Mod_Name": (12, text("Test PW")),
            "Mod_Tag": (10, b"test_pw"),
            "Mod_OnModLoad": (11, b"world_load"),
        },
    )
    add(
        "hall",
        2012,
        b"ARE V3.2",
        {
            "Name": (12, text("Castle Hall")),
            "Tileset": (11, b"tin01"),
            "Width": (4, 2),
            "Height": (4, 2),
        },
    )
    creatures = []
    for index, (name, dialogue) in enumerate(
        [("Captain", "quest_talk"), ("Citizen", "small_talk")]
    ):
        fields = {
            "FirstName": (12, text(name)),
            "Tag": (10, name.lower().encode()),
            "Conversation": (11, dialogue.encode()),
            "ScriptDialogue": (11, b"nw_c2_default4"),
            "ScriptHeartbeat": (11, b"world_beat"),
            "Description": (12, text("A resident of the castle.")),
            "XPosition": (8, 5.0 + index),
            "YPosition": (8, 5.0),
            "ZPosition": (8, 0.0),
            "FactionID": (4, 2),
        }
        creatures.append((index, fields))
    add(
        "hall",
        2023,
        b"GIT V3.2",
        {
            "Creature List": (15, creatures),
            "Door List": (15, [(0, {"Tag": (10, b"door"), "LinkedTo": (10, b"exit")})]),
        },
    )
    for name, quest in [("quest_talk", True), ("small_talk", False)]:
        entry = {
            "Text": (12, text("Bring back the wardstone." if quest else "Good day.")),
            "RepliesList": (15, []),
            "Script": (11, b"quest_action" if quest else b""),
        }
        if quest:
            entry.update(
                Quest=(10, b"wardstone"),
                QuestEntry=(4, 1),
                ActionParams=(
                    15,
                    [(0, {"Key": (10, b"quest_name"), "Value": (10, b"wardstone")})],
                ),
            )
        add(
            name,
            2029,
            b"DLG V3.2",
            {
                "EntryList": (15, [(0, entry)]),
                "ReplyList": (15, []),
                "StartingList": (
                    15,
                    [
                        (
                            0,
                            {
                                "Index": (4, 0),
                                "Active": (11, b"quest_gate" if quest else b""),
                            },
                        )
                    ],
                ),
            },
        )
    add(
        "module",
        2056,
        b"JRL V3.2",
        {
            "Categories": (
                15,
                [
                    (
                        0,
                        {
                            "Tag": (10, b"wardstone"),
                            "Name": (12, text("The wardstone")),
                            "EntryList": (
                                15,
                                [
                                    (
                                        0,
                                        {
                                            "ID": (4, 1),
                                            "Text": (12, text("Recover the stone.")),
                                            "End": (0, 0),
                                        },
                                    )
                                ],
                            ),
                        },
                    )
                ],
            )
        },
    )
    for name in ["world_load", "world_beat", "quest_action", "quest_gate"]:
        code = b"\x20\x00"  # RETN
        entries[name, 2010] = (
            b"NCS V1.0" + b"\x42" + struct.pack(">I", 13 + len(code)) + code
        )
    entries["quest_action", 2009] = (
        b'void main(){AddJournalQuestEntry("wardstone",1,GetPCSpeaker());}'
    )
    archive(path, entries)
    return entries


class ImportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.source = self.root / "original.mod"
        self.entries = fixture(self.source)

    def tearDown(self):
        self.temp.cleanup()

    def test_read_only_source_and_compiled_review_no_spoiler_grant(self):
        before = self.source.read_bytes()
        report, review, details = analyse(self.source, {})
        self.assertEqual(self.source.read_bytes(), before)
        self.assertEqual(report["counts"]["placed_characters"], 2)
        self.assertEqual(len(report["sources"]), 1)
        self.assertTrue(details["quest_action"]["instructions"])
        self.assertTrue(report["sources"][0]["compiled_present"])
        captain, citizen = review["npcs"]
        self.assertTrue(captain["ai_only_blockers"])
        self.assertFalse(citizen["ai_only_blockers"])
        self.assertNotIn("wardstone", captain["profile"]["lore"])
        self.assertEqual(review["quests"], "original")

    def test_ai_only_cannot_skip_native_quest_conditions_or_actions(self):
        _, review, _ = analyse(self.source, {})
        changed = copy.deepcopy(review)
        changed["default_mode"] = "ai"
        with self.assertRaisesRegex(ValueError, "bypass native"):
            validate_review(changed, review)
        changed["npcs"][0]["mode"] = "both"
        saved = validate_review(changed, review)
        self.assertEqual(saved["revision"], 2)
        self.assertEqual(saved["default_mode"], "ai")
        changed["npcs"][0]["profile"]["name"] = "Captain Updated"
        with self.assertRaisesRegex(ValueError, "Reload"):
            validate_review(changed, saved)

    def test_compiled_only_and_missing_dialogue_are_reviewable(self):
        self.entries.pop(("quest_action", 2009))
        self.entries.pop(("small_talk", 2029))
        archive(self.source, self.entries)
        report, review, _ = analyse(self.source, {})
        self.assertFalse(report["sources"])
        self.assertTrue(report["scripts"])
        self.assertFalse(review["npcs"][1]["enabled"])
        changed = copy.deepcopy(review)
        changed["npcs"][1]["enabled"] = True
        with self.assertRaisesRegex(ValueError, "issues"):
            validate_review(changed, review)

    def test_native_conditions_actions_journals_params_and_maps_preserved(self):
        _, review, _ = analyse(self.source, {})
        original_hash = hashlib.sha256(self.source.read_bytes()).hexdigest()
        output = self.root / "bundle"
        manifest = export_bundle(self.source, review, {}, output)
        self.assertFalse(manifest["compiled"])
        self.assertEqual(
            original_hash, hashlib.sha256(self.source.read_bytes()).hexdigest()
        )
        self.assertEqual(
            (output / "original.mod").read_bytes(), self.source.read_bytes()
        )
        prepared = gff((output / "resources/quest_talk.dlg").read_bytes())
        before = gff(self.entries["quest_talk", 2029])
        self.assertEqual(prepared["StartingList"], before["StartingList"])
        self.assertEqual(prepared["EntryList"][0]["Quest"], "wardstone")
        self.assertEqual(
            prepared["EntryList"][0]["ActionParams"],
            before["EntryList"][0]["ActionParams"],
        )
        wrapper = (
            output / "scripts" / (prepared["EntryList"][0]["Script"] + ".nss")
        ).read_text()
        self.assertEqual(wrapper.count('ExecuteScript("quest_action",OBJECT_SELF)'), 1)
        self.assertIn(
            'SetScriptParam("quest_name",GetScriptParam("quest_name"))', wrapper
        )
        self.assertNotIn("quest_gate", wrapper)
        self.assertEqual(prepared["EntryList"][0]["RepliesList"], [])
        ordinary = gff((output / "resources/small_talk.dlg").read_bytes())
        self.assertEqual(len(ordinary["ReplyList"]), 2)
        # These are live engine nodes, not only a graph for the analyser.
        # An absent Delay makes NWN reject even the original dialogue paths.
        for reply in ordinary["ReplyList"]:
            self.assertEqual(reply["Delay"], 0xFFFFFFFF)
            self.assertEqual(reply["Quest"], "")
            self.assertEqual(reply["QuestEntry"], 0)
        old_area = gff(self.entries["hall", 2023])
        area = gff((output / "resources/hall.git").read_bytes())
        self.assertEqual(area["Door List"], old_area["Door List"])
        for old, new in zip(old_area["Creature List"], area["Creature List"]):
            self.assertEqual(new["ScriptHeartbeat"], old["ScriptHeartbeat"])
            self.assertEqual(new["FactionID"], old["FactionID"])
            self.assertEqual(new["XPosition"], old["XPosition"])

    def test_streamed_copy_preserves_all_unmodified_resources(self):
        target = self.root / "copy.mod"
        changes = {("new_wrapper", 2009): b"void main(){}"}
        pack(self.source, target, changes)
        result = Archive(target)
        for key, value in self.entries.items():
            self.assertEqual(result.get(*key), value)
        self.assertEqual(result.get("new_wrapper", 2009), changes["new_wrapper", 2009])
        with self.assertRaises(FileExistsError):
            pack(self.source, target, changes)

    def test_repeat_preparation_and_source_changes_rejected(self):
        _, review, _ = analyse(self.source, {})
        self.source.write_bytes(self.source.read_bytes() + b"changed")
        with self.assertRaisesRegex(ValueError, "changed"):
            export_bundle(self.source, review, {}, self.root / "bad")
        self.assertFalse((self.root / "bad").exists())

    def test_invalid_archive_rejected(self):
        self.source.write_bytes(b"not a module")
        with self.assertRaises(ValueError):
            analyse(self.source, {})

    def test_compilation_rejects_edited_resources_or_wrapper_substitution(self):
        _, review, _ = analyse(self.source, {})
        bundle = self.root / "bundle"
        export_bundle(self.source, review, {}, bundle)
        resource = bundle / "resources/hall.git"
        original = resource.read_bytes()
        resource.write_bytes(original + b"changed")
        with self.assertRaisesRegex(ValueError, "Prepared resources changed"):
            compile_bundle(bundle, "unused", "unused", "unused")
        resource.write_bytes(original)
        (bundle / "scripts/quest_action.nss").write_text("void main(){}")
        with self.assertRaisesRegex(ValueError, "Generated wrappers changed"):
            compile_bundle(bundle, "unused", "unused", "unused")

    def test_compiled_export_keeps_original_scripts_and_reports_checksums(self):
        _, review, _ = analyse(self.source, {})
        bundle = self.root / "compiled"
        export_bundle(self.source, review, {}, bundle)

        def compiler(argv, **options):
            source = Path(argv[-1])
            self.assertTrue(source.name.startswith("rwi_"))
            source.with_suffix(".ncs").write_bytes(self.entries["quest_action", 2010])

        with patch("roleweaver.module_export.subprocess.run", side_effect=compiler):
            result = compile_bundle(bundle, "compiler", self.root, self.root)
        self.assertTrue(result["compiled"])
        exported = Archive(bundle / "ai_world.mod")
        for key, raw in self.entries.items():
            if key[1] in (2009, 2010, 2012, 2014, 2056):
                self.assertEqual(exported.get(*key), raw)

    def test_compiler_failure_does_not_publish_partial_module(self):
        _, review, _ = analyse(self.source, {})
        bundle = self.root / "failed_compile"
        export_bundle(self.source, review, {}, bundle)
        failure = subprocess.CalledProcessError(1, "compiler", stderr=b"bad include")
        with patch("roleweaver.module_export.subprocess.run", side_effect=failure):
            with self.assertRaisesRegex(ValueError, "bad include"):
                compile_bundle(bundle, "compiler", self.root, self.root)
        self.assertFalse((bundle / "ai_world.mod").exists())
        self.assertFalse(json.loads((bundle / "manifest.json").read_text())["compiled"])


class ImportRuntimeTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.source = self.root / "world.mod"
        fixture(self.source)
        self.app = Service(self.root / "data", {"provider": "offline"})

        class Redis:
            commands = []

            def call(self, *args):
                self.commands.append(args)
                return 1

        self.app.redis = Redis()
        self.jobs = self.app.module_imports
        result = self.jobs.import_path({"path": str(self.source)})
        self.ident = result["id"]
        self.jobs.future.result(timeout=10)
        self.assertEqual(
            self.jobs.status(self.ident)["state"],
            "complete",
            self.jobs.status(self.ident),
        )
        self.review = self.jobs.read(self.ident, "review.json")
        self.jobs.apply(self.ident, self.review["revision"])
        self.row = self.review["npcs"][0]
        self.npc = self.row["id"]
        self.state()

    def tearDown(self):
        self.app.close()
        self.temp.cleanup()

    def state(self, **fields):
        self.event = dict(
            kind="state",
            npc=self.npc,
            import_profile=self.npc,
            import_protocol=1,
            import_build=self.review["module_sha256"],
            import_revision=self.jobs.registry[self.npc]["revision"],
            dialogue_mode="both",
            world="roleweaver_development",
            session="test",
            epoch=2,
            tick=10,
            mode="auto",
            object="ab",
        )
        self.event.update(fields)
        self.app.event(self.event)

    def memory(self, **fields):
        event = dict(
            self.event,
            kind="native_dialogue",
            event_id="test:1",
            player="key:Alice",
            text="Bring back the wardstone.",
            speaker="npc",
            node="quest_talk:EntryList:0",
        )
        event.update(fields)
        self.app.event(event)

    def test_observed_native_dialogue_is_player_scoped_and_deduplicated(self):
        self.memory()
        self.memory()
        alice = hashlib.sha256((self.app.salt + "key:Alice").encode()).hexdigest()[:24]
        bob = hashlib.sha256((self.app.salt + "key:Bob").encode()).hexdigest()[:24]
        self.assertEqual(len(self.app.store.transcript(self.npc, alice)), 1)
        self.assertFalse(self.app.store.transcript(self.npc, bob))
        self.memory(event_id="test:2", session="old")
        self.memory(event_id="test:3", node="another_quest:EntryList:0")
        self.memory(event_id="test:4", world="other_world")
        self.assertEqual(len(self.app.store.transcript(self.npc, alice)), 1)

    def test_original_mode_prevents_chat_and_cancels_inflight_generation(self):
        before = self.app.generations.get(self.npc, 0)
        self.review["npcs"][0]["mode"] = "original"
        saved = self.jobs.save(self.ident, self.review)
        self.jobs.apply(self.ident, saved["revision"])
        self.assertGreater(self.app.generations[self.npc], before)
        self.assertFalse(self.jobs.allows(self.npc))
        with patch.object(self.app, "queue_work") as work:
            self.app.event(
                dict(
                    self.event,
                    kind="chat",
                    event_id="chat:1",
                    text="Hello",
                    player="key:Alice",
                )
            )
            work.assert_not_called()
        with self.assertRaisesRegex(ValueError, "original dialogue"):
            self.app.command(self.npc, "say", text="Late reply")

    def test_mode_changes_do_not_clear_memories_or_profiles(self):
        self.memory()
        self.review["npcs"][0]["profile"][
            "personality"
        ] = "Dry humour and patient explanations."
        saved = self.jobs.save(self.ident, self.review)
        self.jobs.apply(self.ident, saved["revision"])
        self.assertEqual(
            self.app.store.get(self.npc)["personality"],
            "Dry humour and patient explanations.",
        )
        self.assertEqual(len(self.app.store.transcript(self.npc)), 1)
        self.state(import_revision="stale")
        self.assertFalse(self.jobs.allows(self.npc))
        self.state()
        self.assertTrue(self.jobs.allows(self.npc))

    def test_immutable_identity_and_profile_conflicts(self):
        changed = copy.deepcopy(self.review)
        changed["npcs"][0]["id"] = "mira"
        with self.assertRaisesRegex(ValueError, "Unknown"):
            self.jobs.save(self.ident, changed)
        with self.assertRaisesRegex(ValueError, "changed"):
            self.jobs.apply(self.ident, 999)
        with self.assertRaisesRegex(ValueError, "identity"):
            self.jobs.folder("../elsewhere")

    def test_review_and_registry_survive_service_restart(self):
        self.memory()
        self.app.close()
        self.app = Service(self.root / "data", {"provider": "offline"})
        self.jobs = self.app.module_imports
        self.assertEqual(self.jobs.read(self.ident, "review.json"), self.review)
        self.assertIn(self.npc, self.jobs.registry)
        self.assertEqual(len(self.app.store.transcript(self.npc)), 1)

    def test_partial_upload_error_retains_explicit_failure(self):
        with self.assertRaises(ValueError):
            self.jobs.create("bad.mod", [b"bad"])
        self.assertTrue(any(row["state"] == "failed" for row in self.jobs.list()))

    def test_import_policies_and_memory_roundtrip_in_backup(self):
        from roleweaver import backup

        self.memory()
        data = backup.validate(self.app.backup_data())
        self.assertEqual(data["module_import_registry"], self.jobs.registry)
        self.assertEqual(len(data["messages"]), 1)
        broken = copy.deepcopy(data)
        broken["module_import_registry"][self.npc]["mode"] = "ai"
        with self.assertRaisesRegex(ValueError, "Unsafe"):
            backup.validate(broken)

    def test_failed_apply_has_no_partial_profile_changes(self):
        second = self.review["npcs"][1]["id"]
        self.jobs.registry.pop(second)
        before = self.app.store.get(self.npc)
        self.review["npcs"][0]["profile"]["name"] = "Changed before conflict"
        saved = self.jobs.save(self.ident, self.review)
        with self.assertRaisesRegex(ValueError, "unrelated profile"):
            self.jobs.apply(self.ident, saved["revision"])
        self.assertEqual(self.app.store.get(self.npc), before)

    def test_wrong_build_never_uses_existing_profile_for_ai(self):
        self.state(import_build="0" * 64)
        self.assertFalse(self.jobs.allows(self.npc))
        with patch.object(self.app, "queue_work") as work:
            self.app.event(
                dict(
                    self.event,
                    kind="chat",
                    event_id="wrong:1",
                    text="Hello",
                    player="key:Alice",
                )
            )
            work.assert_not_called()


if __name__ == "__main__":
    unittest.main()
