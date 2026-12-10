"""Build Briarford Watch and convert it using the production PW importer.

Creates new files only. Never installs a module, starts a server or edits live data.
Requires nwnsc and the matching NWN/NWNX include files; see the test-world guide.
"""

import argparse
import copy
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from tools.expand_demo_world import (
    comments_for,
    door,
    empty_objects,
    node,
    pack_module,
    set_value,
    waypoint,
)
from tools.gff import read, write, text
from tools.module_copy import resources
from roleweaver.module_import import analyse
from roleweaver.module_export import export_bundle, compile_bundle, pack
from roleweaver.module_reader.analysis import build_report
from roleweaver.module_reader.script_analysis import prototypes

WORLD = "briarford_test"
PREFIX = "roleweaver:briarford_test"
TITLE = "Briarford Watch - PW Conversion Test"
SOURCE = ROOT / "examples/pw-conversion"
DEFAULT_TEMPLATE = ROOT / "demo/world/YourWorld_Fixed.mod"

# Public background only. Quest stages and unrevealed dialogue are not global lore.
NPCS = (
    (
        "pwt_mira",
        "Captain Mira",
        "pwt_mira",
        227,
        25.0,
        46.0,
        "Briarford's watch captain. A patient, practical veteran who values evidence "
        "and keeps promises. Speaks in short, courteous sentences. Knows the watch "
        "hall, Oren's supplies, the old mine and the stolen patrol ledger. Offers "
        "150 gold and 100 XP for its return. Cannot know a visitor's progress "
        "until they actually discuss it. Quest decisions use her normal dialogue.",
    ),
    (
        "pwt_oren",
        "Oren the Quartermaster",
        "pwt_oren",
        227,
        30.0,
        38.0,
        "A careful quartermaster at Briarford Watch. Dry humour, precise about "
        "prices, friendly to new recruits. Sells a dagger, short sword, small "
        "shield and torch. Knows Captain Mira and the mine road. Actual stock "
        "and prices are controlled by his native store; never invent a sale.",
    ),
    (
        "pwt_tessa",
        "Tessa Reed",
        "pwt_tessa",
        228,
        20.0,
        28.0,
        "A local beekeeper sheltering at Briarford Watch. Warm, observant and "
        "slightly wry; talks about weather, bees and her village. Knows Mira "
        "protects the road and Oren sells supplies. Has no secret knowledge "
        "of bandit plans or a visitor's quest progress.",
    ),
    (
        "pwt_pell",
        "Guard Pell",
        "pwt_pell",
        227,
        32.0,
        33.0,
        "A young guard posted beside the east door to the old mine. Earnest, "
        "formal and eager to be useful. Knows local directions, Captain Mira's "
        "name and that travellers should buy supplies from Oren. Does not "
        "know whether any particular visitor has completed Mira's task.",
    ),
    (
        "pwt_jory",
        "Jory the Runner",
        "pwt_jory",
        227,
        None,
        None,
        "A cheerful courier visiting Briarford Watch. Likes tea, road stories "
        "and talking to other travellers. Knows the watch hall and the nearby "
        "mine entrance, but carries no confidential information. This "
        "traveller is created from a creature blueprint when the world starts.",
    ),
    (
        "pwt_rusk",
        "Rusk the Deserter",
        "pwt_rusk",
        227,
        None,
        None,
        "A resentful former watchman occupying the old mine. Blunt, suspicious "
        "and proud; distrusts Captain Mira. Guards a coffer of stolen watch "
        "dispatches. He threatens intruders and fights when challenged. "
        "Does not know private conversations held in the watch hall.",
    ),
)


def link(index, active=""):
    return node(0, Index=(4, index), Active=(11, active.encode()), IsChild=(0, 0))


def line(value, children=(), *, entry=True, script="", params=()):
    fields = dict(
        Text=(12, text(value)),
        Script=(11, script.encode()),
        Quest=(10, b""),
        QuestEntry=(4, 0),
        Delay=(4, 0xFFFFFFFF),
        Comment=(10, b"Briarford Watch native dialogue"),
    )
    fields["RepliesList" if entry else "EntriesList"] = (
        15,
        [link(index) for index in children],
    )
    if entry:
        fields.update(
            Speaker=(10, b""), Sound=(11, b""), Animation=(4, 0), AnimLoop=(0, 0)
        )
    if params:
        fields["ActionParams"] = (
            15,
            [node(0, Key=(10, k.encode()), Value=(10, v.encode())) for k, v in params],
        )
    return node(0, **fields)


def dialogue(entries, replies, starts=None):
    return write(
        b"DLG V3.2",
        node(
            0xFFFFFFFF,
            EntryList=(15, entries),
            ReplyList=(15, replies),
            StartingList=(15, starts if starts is not None else [link(0)]),
            DelayEntry=(4, 0),
            DelayReply=(4, 0),
            EndConversation=(11, b""),
            EndConverAbort=(11, b""),
            PreventZoomIn=(0, 1),
            NumWords=(4, 0),
        ),
    )


def dialogues():
    result = {
        "pwt_mira": dialogue(
            [
                line(
                    "Our patrol ledger was stolen. Rusk is hiding in the old mine beyond the east door. Recover the ledger from his dispatch coffer and I will pay you 150 gold and 100 experience.",
                    [0, 1],
                ),
                line(
                    "Rusk guards the dispatch coffer in the old mine. Once it is safe, use the coffer and bring me the ledger.",
                    [1],
                ),
                line("You have the patrol ledger. May I have it?", [2, 1]),
                line(
                    "The ledger is safely returned. You have my thanks. Oren can supply you for your next journey.",
                    [1],
                ),
                line(
                    "Agreed. Take care in the mine, and speak to Oren if you need supplies.",
                    [1],
                ),
                line(
                    "A promise kept. Here is your reward, and the watch's thanks.", [1]
                ),
            ],
            [
                line(
                    "I will recover the ledger.",
                    [4],
                    entry=False,
                    script="pwt_accept",
                    params=(("quest", "pwt_ledger"),),
                ),
                line("Farewell.", entry=False),
                line("Here is the ledger.", [5], entry=False, script="pwt_reward"),
            ],
            [
                link(3, "pwt_c_done"),
                link(2, "pwt_c_ready"),
                link(1, "pwt_c_active"),
                link(0),
            ],
        ),
        "pwt_oren": dialogue(
            [
                line(
                    "Oren, quartermaster. Blades, shields and light for the road. What do you need?",
                    [0, 1, 2],
                ),
                line(
                    "I kept caravan accounts before Mira hired me. I prefer honest stock to grand promises.",
                    [0, 2],
                ),
            ],
            [
                line("Show me your supplies.", entry=False, script="pwt_store"),
                line("How did you come to Briarford?", [1], entry=False),
                line("Farewell.", entry=False),
            ],
        ),
        "pwt_rusk": dialogue(
            [
                line(
                    "These dispatches are my insurance. Mira can come for them herself. Leave, or draw your blade.",
                    [0, 1],
                )
            ],
            [
                line(
                    "The ledger goes back to the watch. Defend yourself.",
                    entry=False,
                    script="pwt_attack",
                ),
                line("I am leaving.", entry=False),
            ],
        ),
    }
    for name, greeting in {
        "pwt_tessa": "Good day. I am Tessa. The bees are calmer company than soldiers, but Mira keeps this place safe.",
        "pwt_pell": "Guard Pell. The east door leads to the old mine. Captain Mira is at the north end of the hall.",
        "pwt_jory": "Jory, road runner and collector of bad weather. A cup of tea and a friendly face improve any journey.",
    }.items():
        result[name] = dialogue(
            [line(greeting, [0])], [line("Good day to you.", entry=False)]
        )
    return result


def item(ref, name, base, cost, description, plot=False):
    return node(
        0xFFFFFFFF,
        TemplateResRef=(11, ref.encode()),
        Tag=(10, ref.encode()),
        LocalizedName=(12, text(name)),
        Description=(12, text(description)),
        DescIdentified=(12, text(description)),
        BaseItem=(5, base),
        ModelPart1=(0, 1),
        ModelPart2=(0, 1),
        ModelPart3=(0, 1),
        Cost=(4, cost),
        AddCost=(4, 0),
        StackSize=(2, 1),
        Charges=(0, 0),
        Identified=(0, 1),
        Plot=(0, int(plot)),
        Stolen=(0, 0),
        Cursed=(0, 0),
        PropertiesList=(15, []),
        PaletteID=(0, 0),
        Comment=(10, b"Authored test-world item"),
    )


def inventory_item(blueprint, x=0, y=0):
    value = copy.deepcopy(blueprint)
    value = (0, value[1])
    value[1].update(Repos_PosX=(2, x), Repos_PosY=(2, y))
    return value


def creature(spec):
    ref, name, conversation, appearance, x, y, background = spec
    root = read((ROOT / "assets/rw_base.utc").read_bytes())[1]
    f = root[1]
    f.update(
        TemplateResRef=(11, ref.encode()),
        Tag=(10, ref.encode()),
        FirstName=(12, text(name)),
        LastName=(12, text("")),
        Description=(12, text(background)),
        Conversation=(11, conversation.encode()),
        Appearance_Type=(2, appearance),
        Gender=(0, int(ref == "pwt_tessa")),
        FactionID=(2, 2),
        Plot=(0, int(ref != "pwt_rusk")),
        IsImmortal=(0, int(ref != "pwt_rusk")),
        Interruptable=(0, 1),
        Lootable=(0, int(ref == "pwt_rusk")),
        ChallengeRating=(8, 1.0),
        ClassList=(15, [node(2, Class=(5, 4), ClassLevel=(3, 2))]),
        HitPoints=(3, 18),
        CurrentHitPoints=(3, 18),
        MaxHitPoints=(3, 18),
        VarTable=(15, []),
        ItemList=(15, []),
        Equip_ItemList=(15, []),
        ScriptHeartbeat=(11, b"" if ref != "pwt_rusk" else b"nw_c2_default1"),
        ScriptSpawn=(11, b"nw_c2_default9"),
        Comment=(10, b"Native PW conversion fixture; no AI bindings"),
    )
    if ref == "pwt_rusk":
        f["ScriptDeath"] = (11, b"pwt_dead")
        f["ItemList"] = (
            15,
            [
                inventory_item(
                    item("pwt_dagger", "Watch Dagger", 22, 2, "A serviceable dagger.")
                )
            ],
        )
    if x is not None:
        f.update(
            XPosition=(8, x),
            YPosition=(8, y),
            ZPosition=(8, 0.0),
            XOrientation=(8, 0.0),
            YOrientation=(8, -1.0),
        )
        return 4, f
    return root


def native_resources(template=DEFAULT_TEMPLATE):
    """Use only our own demo's geometry/templates; copy no old NPCs or scripts."""
    reference = {(n, k): b for n, k, b in resources(Path(template).read_bytes())}
    result = {}
    module = read(reference["module", 2014])[1]
    f = module[1]
    for key in list(f):
        if key.startswith("Mod_On"):
            f[key] = (11, b"")
    f.update(
        Mod_Name=(12, text(TITLE)),
        Mod_Tag=(10, b"pwt_briarford"),
        Mod_Description=(
            12,
            text(
                "An original two-area PW conversion fixture. Recover Captain Mira's patrol ledger from Rusk in the old mine. Native quest, stock merchant and per-character progress. Recommended level 3; no HAKs."
            ),
        ),
        Mod_ID=(13, hashlib.sha256(b"BriarfordWatchTestV1").digest()[:16]),
        Mod_Entry_Area=(11, b"pwt_hall"),
        Mod_Entry_X=(8, 25.0),
        Mod_Entry_Y=(8, 19.0),
        Mod_Entry_Z=(8, 0.0),
        Mod_Entry_Dir_X=(8, 0.0),
        Mod_Entry_Dir_Y=(8, 1.0),
        Mod_OnModLoad=(11, b"pwt_load"),
        Mod_OnClientEntr=(11, b"pwt_enter"),
        Mod_OnPlrDeath=(11, b"pwt_deathpc"),
        Mod_OnSpawnBtnDn=(11, b"pwt_respawnpc"),
        Mod_HakList=(15, []),
        Mod_CustomTlk=(10, b""),
        Mod_GVar_List=(15, []),
        VarTable=(15, []),
        Mod_Area_list=(
            15,
            [node(6, Area_Name=(11, n.encode())) for n in ("pwt_hall", "pwt_mine")],
        ),
    )
    result["module", 2014] = write(b"IFO V3.2", module)
    # Keep the stock faction table needed by creature combat.
    result["repute", 2038] = reference["repute", 2038]
    furniture_template = read(reference["throne_room", 2023])[1][1]["Placeable List"][
        1
    ][0]
    areas = {}
    for old, ref, name in (
        ("throne_room", "pwt_hall", "Briarford Watch Hall"),
        ("rw_cave", "pwt_mine", "Briarford Old Mine"),
    ):
        area = read(reference[old, 2012])[1]
        area[1].update(
            Tag=(10, ref.encode()),
            ResRef=(11, ref.encode()),
            Name=(12, text(name)),
            Comments=(10, b"Briarford Watch test geometry; standard NWN tiles"),
            PlayerVsPlayer=(0, 3),
        )
        for event in ("OnEnter", "OnExit", "OnHeartbeat", "OnUserDefined"):
            area[1][event] = (11, b"")
        placed = empty_objects(read(reference[old, 2023])[1], outdoor=False)
        areas[ref] = (area, placed)
    hall, placed = areas["pwt_hall"]
    # Close the unused western doorway; retain the matching east doorway tile.
    set_value(hall[1]["Tile_List"][1][16], "Tile_ID", 149)
    placed[1]["Door List"][1].append(
        door("pwt_to_mine", "Old Mine", "pwt_mine_arr", 37.49, 35.0, 270)
    )
    placed[1]["WaypointList"][1].extend(
        [
            waypoint("pwt_hall_arr", "Briarford Watch", 34.0, 33.0, 180, True),
            waypoint("pwt_start", "Watch hall entrance", 25.0, 19.0, 90, True),
            waypoint("pwt_jory_spawn", "Courier waiting place", 28.0, 25.0),
        ]
    )
    for spec in NPCS:
        obj = creature(spec)
        if spec[4] is None:
            result[spec[0], 2027] = write(b"UTC V3.2", obj)
        else:
            placed[1]["Creature List"][1].append(obj)

    def furniture(ref, name, appearance, x, y, use="", static=True):
        obj = copy.deepcopy(furniture_template)
        obj[1].update(
            Tag=(10, ref.encode()),
            LocName=(12, text(name)),
            Appearance=(4, appearance),
            X=(8, x),
            Y=(8, y),
            Z=(8, 0.0),
            Bearing=(8, 0.0),
            Static=(0, int(static)),
            Useable=(0, int(bool(use))),
            HasInventory=(0, 0),
            OnUsed=(11, use.encode()),
            VarTable=(15, []),
        )
        return obj

    placed[1]["Placeable List"][1].extend(
        [
            furniture("pwt_table", "Watch Table", 97, 25.0, 49.0),
            furniture("pwt_bench", "Waiting Bench", 178, 18.0, 28.0),
            furniture("pwt_brazier1", "Brazier", 57, 18.0, 21.0),
            furniture("pwt_brazier2", "Brazier", 57, 32.0, 47.0),
        ]
    )
    stock = [
        item("pwt_dagger", "Watch Dagger", 22, 2, "A serviceable dagger."),
        item("pwt_sword", "Watch Short Sword", 0, 10, "A plain short sword."),
        item("pwt_shield", "Watch Small Shield", 14, 3, "A plain small shield."),
        item("pwt_torch", "Watch Torch", 15, 1, "A torch for the mine."),
    ]
    store = read((ROOT / "assets/rw_shop.utm").read_bytes())[1]
    store[1].update(
        ResRef=(11, b"pwt_store"),
        Tag=(10, b"pwt_store"),
        LocName=(12, text("Oren's Watch Supplies")),
        MarkUp=(5, 100),
        MarkDown=(5, 50),
        StoreGold=(5, 0xFFFFFFFF),
        MaxBuyPrice=(5, 10000),
        IdentifyPrice=(5, 10),
    )
    # Native store categories: armour, miscellaneous, potions, rings, weapons.
    categories = [[], [], [], [], []]
    for blueprint, category, position in zip(stock, [4, 4, 0, 1], [0, 2, 0, 0]):
        obj = inventory_item(blueprint, position)
        obj[1]["Infinite"] = (0, 1)
        categories[category].append(obj)
    store[1]["StoreList"] = (
        15,
        [node(i, ItemList=(15, values)) for i, values in enumerate(categories)],
    )
    result["pwt_store", 2051] = write(b"UTM V3.2", store)
    store[1].update(
        XPosition=(8, 31.0),
        YPosition=(8, 38.0),
        ZPosition=(8, 0.0),
        XOrientation=(8, 0.0),
        YOrientation=(8, -1.0),
    )
    placed[1]["StoreList"][1].append((11, store[1]))
    for blueprint in stock + [
        item(
            "pwt_ledger",
            "Sealed Patrol Ledger",
            24,
            0,
            "Mira's missing patrol dispatches, recovered from Rusk's coffer.",
            True,
        )
    ]:
        result[blueprint[1]["TemplateResRef"][1].decode(), 2025] = write(
            b"UTI V3.2", blueprint
        )
    _, mine = areas["pwt_mine"]
    mine[1]["Door List"][1].append(
        door(
            "pwt_to_hall", "Watch Hall", "pwt_hall_arr", 25.0, 14.5, 180, appearance=52
        )
    )
    mine[1]["WaypointList"][1].extend(
        [
            waypoint("pwt_mine_arr", "Return to watch hall", 25.0, 18.0, 90, True),
            waypoint("pwt_rusk_spawn", "Rusk's camp", 24.0, 29.0),
        ]
    )
    mine[1]["Placeable List"][1].append(
        furniture(
            "pwt_coffer", "Sealed Dispatch Coffer", 7, 24.0, 36.0, "pwt_claim", False
        )
    )
    for ref, (area, objects) in areas.items():
        for kind, signature, value in (
            (2012, b"ARE V3.2", area),
            (2023, b"GIT V3.2", objects),
            (2046, b"GIC V3.2", comments_for(objects)),
        ):
            result[ref, kind] = write(signature, value)
    for ref, raw in dialogues().items():
        result[ref, 2029] = raw
    stages = [
        (
            10,
            "Captain Mira asked me to recover the patrol ledger. Rusk guards a dispatch coffer in the old mine. The east door of the watch hall leads there. Reward: 150 gold and 100 XP.",
        ),
        (
            20,
            "I recovered the sealed patrol ledger from the coffer. Return it to Captain Mira in the watch hall.",
        ),
        (
            30,
            "I returned the patrol ledger to Captain Mira and received 150 gold and 100 XP. Briarford's patrol routes are safe again.",
        ),
    ]
    result["module", 2056] = write(
        b"JRL V3.2",
        node(
            0xFFFFFFFF,
            Categories=(
                15,
                [
                    node(
                        0,
                        Name=(12, text("The Missing Patrol Ledger")),
                        Tag=(10, b"pwt_ledger"),
                        Priority=(4, 1),
                        XP=(4, 100),
                        Picture=(2, 65535),
                        Comment=(10, b"Per-character native quest"),
                        EntryList=(
                            15,
                            [
                                node(
                                    0,
                                    ID=(4, stage),
                                    Text=(12, text(value)),
                                    End=(2, int(stage == 30)),
                                )
                                for stage, value in stages
                            ],
                        ),
                    )
                ],
            ),
        ),
    )
    return result


def archive(entries):
    header = bytearray(160)
    header[:8] = b"MOD V1.0"
    # No localized ERF description; module.ifo holds the actual module title.
    return pack_module(bytes(header), dict(sorted(entries.items())))


def compile_scripts(compiler, runtime, includes, source, names):
    for name in names:
        print("Compiling " + name, flush=True)
        file = source / (name + ".nss")
        completed = subprocess.run(
            [
                str(compiler),
                "-n",
                str(runtime),
                "-i",
                str(source) + ";" + includes,
                str(file),
            ],
            capture_output=True,
            timeout=90,
        )
        if completed.returncode:
            raise ValueError(
                (completed.stdout + completed.stderr).decode(errors="replace")[-4000:]
            )
        if not file.with_suffix(".ncs").read_bytes().startswith(b"NCS V1.0"):
            raise ValueError("Invalid compiled script: " + name)


def integrated_copy(source, target, bridge):
    """Explicit base-Addon integration AFTER conversion; no native handler lost."""
    entries = {(n, k): b for n, k, b in resources(source.read_bytes())}
    module = read(entries["module", 2014])[1]
    if module[1]["Mod_OnModLoad"] != (11, b"pwt_load"):
        raise ValueError("Unexpected native load hook")
    module[1]["Mod_OnModLoad"] = (11, b"pwt_ai_load")
    changes = {("module", 2014): write(b"IFO V3.2", module)}
    for file in sorted(bridge.glob("*.ncs")):
        if (file.stem, 2010) in entries:
            raise ValueError("Bridge script collision: " + file.stem)
        changes[file.stem, 2010] = file.read_bytes()
    for name, kind in (
        ("rw_base.utc", 2027),
        ("rw_shop.utm", 2051),
        ("rw_tr_demo.dlg", 2029),
        ("rw_tr_guide.utc", 2027),
    ):
        changes[Path(name).stem, kind] = (ROOT / "assets" / name).read_bytes()
    pack(source, target, changes)


def build(
    output, compiler, runtime, includes, template=DEFAULT_TEMPLATE, engine_header=None
):
    output = Path(output)
    if output.exists():
        raise ValueError(
            "Choose a new output directory; existing builds are never overwritten"
        )
    compiler, runtime = Path(compiler).resolve(), Path(runtime).resolve()
    if not compiler.is_file():
        raise ValueError("NWScript compiler not found")
    entries = native_resources(template)
    output.mkdir(parents=True)
    source = output / "source"
    shutil.copytree(SOURCE, source)
    names = sorted(p.stem for p in source.glob("*.nss") if p.stem != "pwt_inc")
    compile_scripts(compiler, runtime, includes, source, names)
    for p in source.glob("*.nss"):
        entries[p.stem, 2009] = p.read_bytes()
    for p in source.glob("*.ncs"):
        entries[p.stem, 2010] = p.read_bytes()
    native = output / "pwt_native.mod"
    native.write_bytes(archive(entries))
    compiled = output / "pwt_nosource.mod"
    compiled.write_bytes(archive({k: v for k, v in entries.items() if k[1] != 2009}))
    # Prepare a full matching bridge, isolated from the live world's settings.
    bridge = output / "test-bridge"
    shutil.copytree(ROOT / "bridge", bridge)
    (bridge / "rw_settings.nss").write_text(
        f'const string RW_WORLD = "{WORLD}";\nconst string RW_REDIS_PREFIX = "{PREFIX}";\n'
        "const int RW_OWNS_PLACEMENTS = FALSE;\nconst int RW_REGISTERS_CHAT = TRUE;\n",
        encoding="utf-8",
    )
    (bridge / "pwt_ai_load.nss").write_text(
        'void main() { ExecuteScript("pwt_load", OBJECT_SELF); ExecuteScript("rw_init", GetModule()); }\n',
        encoding="utf-8",
    )
    # build_addon is a CLI module with a legacy sibling import.
    sys.path.insert(0, str(ROOT / "tools"))
    from tools.build_addon import ENTRY_SCRIPTS

    compile_scripts(
        compiler,
        runtime,
        includes,
        bridge,
        [n for n in ENTRY_SCRIPTS if n != "rw_load"] + ["pwt_ai_load"],
    )
    checks = {"world_id": WORLD, "redis_prefix": PREFIX, "variants": {}}
    for label, original, target_name in (
        ("source", native, "pwt_ai.mod"),
        ("compiled-only", compiled, "pwt_ai_nosrc.mod"),
    ):
        print("Analysing and converting " + original.name, flush=True)
        report, review, details = analyse(original, {})
        bundle = output / ("conversion-" + label)
        export_bundle(original, review, {}, bundle, print)
        shutil.copy2(ROOT / "bridge/rw_import.nss", bundle / "scripts/rw_import.nss")
        compile_bundle(bundle, compiler, runtime, str(bridge) + ";" + includes, print)
        integrated_copy(bundle / "ai_world.mod", output / target_name, bridge)
        (bundle / "report.json").write_text(
            json.dumps(report, indent=2), encoding="utf-8"
        )
        (bundle / "script-analysis.json").write_text(
            json.dumps(details, indent=2), encoding="utf-8"
        )
        if engine_header:
            header = Path(engine_header).read_bytes()
            resolved, _ = build_report(original, {}, actions=prototypes(header))
            (bundle / "resolved-script-analysis.json").write_text(
                json.dumps(
                    {
                        "header_sha256": hashlib.sha256(header).hexdigest(),
                        "scripts": resolved["scripts"],
                    },
                    indent=2,
                ),
                encoding="utf-8",
            )
        before = {(n, k): b for n, k, b in resources(original.read_bytes())}
        after = {
            (n, k): b for n, k, b in resources((output / target_name).read_bytes())
        }
        protected = [
            key
            for key in before
            if key[1] in (2009, 2010, 2012, 2025, 2038, 2051, 2056)
        ]
        if any(before[key] != after[key] for key in protected):
            raise ValueError("Original script, map, journal, store or item changed")
        checks["variants"][label] = {
            "native": original.name,
            "converted": target_name,
            "counts": report["counts"],
            "preserved_resources": len(protected),
            "npc_profiles": len(review["npcs"]),
            "engine_playtest": "pending",
        }
    config = json.loads((ROOT / "config.example.json").read_text())
    config.update(
        world_id=WORLD,
        world_name=TITLE,
        redis_prefix=PREFIX,
        placement_owner="world",
        provider="offline",
    )
    (output / "service-config.example.json").write_text(
        json.dumps(config, indent=2) + "\n", encoding="utf-8"
    )
    (output / "verification.json").write_text(
        json.dumps(checks, indent=2) + "\n", encoding="utf-8"
    )
    shutil.copy2(ROOT / "docs/PW-CONVERSION-TEST-WORLD.md", output / "READ-ME.md")
    (output / "SHA256SUMS.txt").write_text(
        "".join(
            hashlib.sha256(file.read_bytes()).hexdigest() + "  " + file.name + "\n"
            for file in sorted(output.glob("*.mod"))
        ),
        encoding="utf-8",
    )
    # Ready-to-test ZIP excludes compiler/headers, generated .ncs scratch files and source server data.
    with zipfile.ZipFile(
        output / "Briarford-Watch-PW-Test.zip", "x", compression=zipfile.ZIP_DEFLATED
    ) as z:
        for file in sorted(output.rglob("*")):
            if (
                not file.is_file()
                or file.suffix in (".zip", ".ncs")
                or "test-bridge" in file.parts
            ):
                continue
            z.write(file, file.relative_to(output))
    print(json.dumps(checks, indent=2))
    return checks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--compiler", type=Path, required=True)
    parser.add_argument("--runtime", type=Path, required=True)
    parser.add_argument(
        "--includes",
        required=True,
        help="Semicolon-separated matching NWN and NWNX include directories",
    )
    parser.add_argument("--template", type=Path, default=DEFAULT_TEMPLATE)
    parser.add_argument(
        "--engine-header",
        type=Path,
        help="Trusted compiler nwscript.nss for a supplemental resolved disassembly",
    )
    args = parser.parse_args()
    build(
        args.output,
        args.compiler,
        args.runtime,
        args.includes,
        args.template,
        args.engine_header,
    )


if __name__ == "__main__":
    main()
