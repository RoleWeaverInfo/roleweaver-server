"""Build an isolated regional or whole-world conversion from an administrator's Frozen North repo.

No third-party module, database, NPC dialogue or compiled content is bundled with
Role Weaver. Original scripts, maps, journals and store blueprints are preserved.
This tool never connects to or deploys to a server.
"""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from roleweaver.module_import import analyse
from roleweaver.module_export import (
    export_bundle,
    compile_bundle,
    pack,
    literal,
    set_local,
)
from roleweaver.module_reader.analysis import Resources, sha256
from roleweaver.module_reader.analysis_formats import gff, Archive
from roleweaver.module_reader.gff_writer import read, write
from tools.build_pw_conversion_test import compile_scripts
from tools.frozen_north_city import (
    selected_areas,
    city_profile,
    review_merchant,
    prepare_external_dialogues,
    write_bindings,
)

AREAS = ("acad_lobby", "acad_train")
WORLD = "frozen_north_test"
LORE = (
    "Neverwinter is under quarantine because of the Wailing Death. Ordinary healing has not cured it. "
    "Lady Aribeth has called adventurers to the Neverwinter Academy. Sedos oversees initiation in the lobby; "
    "Herban trains recruits downstairs. Berna supplies adventurers. Do not invent the cause or cure of the plague."
)
NOTES = {
    "sedos": (
        "Academy administrator and quest giver",
        "Composed, brisk and encouraging; values preparation and practical service.",
        "Initiate recruits, send them to Herban for training, and give assignments after they report back. Use current quest context to distinguish these stages.",
    ),
    "berna": (
        "Academy quartermaster",
        "Friendly, practical and candid about the limits of her stock.",
        "Sells basic supplies. Olgerd in the Docks usually pays better for goods; Eltoora in the Cloaktower can provide magical services. Use the live stock snapshot for actual wares.",
    ),
    "pavel": (
        "Academy recruit",
        "An earnest, worried farmer newly arrived in the city; plain, modest speech.",
        "You and your brother Bim came from a nearby farm after Aribeth's call for heroes. You arrived before the quarantine. Bim gives adventuring advice and can sometimes join expeditions; he does not know a cure.",
    ),
    "bim": (
        "Recruitable Academy adventurer",
        "Helpful, eager for field experience, a little pleased with his own expertise.",
        "Pavel is your brother. You offer adventuring advice and an extra sword arm. Recruitment eligibility and party size are decided by your existing conversation choices. Never claim to have joined before the native recruitment succeeds.",
    ),
    "geldar": (
        "Advisor on retraining",
        "Patient, reflective and careful about consequential choices.",
        "You help adventurers reconsider their training. Retraining fees and irreversible choices must use your original conversation. Never perform or promise character deletion through AI.",
    ),
    "herban": (
        "Academy training instructor",
        "Blunt, disciplined and impatient with carelessness, but invested in recruits surviving.",
        "Sedos sends recruits downstairs for training. After successful training they should report to Sedos. The current quest record tells you whether this player has completed training.",
    ),
}


def node_for(resources, row, cache=None):
    if row["kind"] == "blueprint":
        return gff(resources.module.get(row["source"].removesuffix(".utc"), 2027))
    match = re.fullmatch(r"([^.:]+)\.git/Creature List\[(\d+)\]", row["source"])
    if cache is None:
        cache = {}
    if match[1] not in cache:
        cache[match[1]] = gff(resources.module.get(match[1], 2023))["Creature List"]
    return cache[match[1]][int(match[2])]


def function_body(source, name):
    """Extract a reviewed native function for an explicit-customer adapter."""
    match = re.search(r"void " + re.escape(name) + r"\([^;]+?\)\s*\{", source)
    if not match:
        raise ValueError("Unsupported Frozen North merchant function")
    depth = 1
    end = match.end()
    while end < len(source) and depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    if depth:
        raise ValueError("Unclosed merchant function")
    body = source[match.start() : end]
    shadow = "object oPC = GetLastSpeaker();"
    if (
        body.count(shadow) != 1
        or "OpenStore(oStore, oPC, -nBonusMarkUp, nBonusMarkDown);" not in body
    ):
        raise ValueError(
            "Frozen North merchant implementation changed; review the adapter"
        )
    return body.replace("void OpenMerchant(", "void RWTFNOpenMerchant(", 1).replace(
        shadow, "// Use the validated initiating customer, not a previous speaker."
    )


def quest_library(resources, tags):
    categories = gff(resources.module.get("module", 2056)).get("Categories", [])
    known = [
        c["Tag"]
        for c in categories
        if re.fullmatch(r"[a-z0-9_]{1,64}", c.get("Tag", ""))
    ]
    read_query = (
        "SELECT varname,value FROM sqlocalsplayer_table WHERE type=1 AND CAST(value AS INTEGER)>0 AND varname IN ("
        + ",".join("'" + tag + "'" for tag in known)
        + ") ORDER BY varname;"
    )
    lines = [
        "// Generated from the selected world's journal. No quest state is written.",
        "json RWTFNQuestEntry(string tag,int stage){json q=JsonObject();",
    ]
    for cat in categories:
        if not re.fullmatch(r"[a-z0-9_]{1,64}", cat.get("Tag", "")):
            continue
        lines += [
            f'if(tag=={literal(cat["Tag"])}){{',
            'q=JsonObjectSet(q,"title",JsonString('
            + literal(resources.text(cat.get("Name")))
            + "));",
        ]
        for entry in cat.get("EntryList", []):
            # Only the exact current entry is ever sent to the service.
            lines += [
                f'if(stage=={int(entry["ID"])}){{',
                'q=JsonObjectSet(q,"journal",JsonString('
                + literal(resources.text(entry.get("Text"))[:2400])
                + "));",
                f'q=JsonObjectSet(q,"completed",JsonInt({int(bool(entry.get("End")))}));}}',
            ]
        lines += ["}"]
    lines += [
        "return q;}",
        'int RWTFNKnowsQuest(object npc,string tag){int i;for(i=1;i<=20;i++){string v=GetLocalString(npc,"quest"+IntToString(i));if(GetSubString(v,3,64)==tag)return TRUE;}return FALSE;}',
        "int RWTFNQuestStage(object pc,string tag){",
        'sqlquery q=SqlPrepareQueryObject(pc,"SELECT value FROM sqlocalsplayer_table WHERE type=1 AND varname=@tag;");',
        'SqlBindString(q,"@tag",tag);if(SqlStep(q))return SqlGetInt(q,0);return 0;}',
        "json RWTFNQuests(object pc,object npc){json result=JsonArray();int stage;json q;",
    ]
    for tag in sorted(tags):
        # The main Academy quest is common context; other quests are exposed
        # only to an explicitly associated quest giver or the player's companion.
        eligibility = (
            "TRUE"
            if tag == "q_wailing"
            else f"RWTFNKnowsQuest(npc,{literal(tag)}) || GetMaster(npc)==pc"
        )
        lines += [
            f"if({eligibility}){{stage=RWTFNQuestStage(pc,{literal(tag)});if(stage>0){{",
            f'q=RWTFNQuestEntry({literal(tag)},stage);q=JsonObjectSet(q,"stage",JsonInt(stage));',
            f'q=JsonObjectSet(q,"tag",JsonString({literal(tag)}));result=JsonArrayInsert(result,q);}}}}',
        ]
    lines += ["return result;}"]
    # Read the owner's reached journal on demand for a reply or scheduled party exchange.
    # Never send unreached entries or raw quest definitions to the language model.
    lines += [
        "json RWTFNCompanionQuests(object pc){json result=JsonArray();int scanned=0;int used=0;",
        "int pass;for(pass=0;pass<2;pass++){"
        + f"sqlquery rows=SqlPrepareQueryObject(pc,{literal(read_query)});",
        "while(SqlStep(rows) && scanned<256){scanned++;string tag=SqlGetString(rows,0);int stage=SqlGetInt(rows,1);",
        'json q=RWTFNQuestEntry(tag,stage);string entry=JsonGetString(JsonObjectGet(q,"journal"));',
        'if(entry!="" && JsonGetInt(JsonObjectGet(q,"completed"))==pass){q=JsonObjectSet(q,"tag",JsonString(tag));q=JsonObjectSet(q,"stage",JsonInt(stage));',
        "int size=GetStringLength(JsonDump(q));if(used+size<=11000){result=JsonArrayInsert(result,q);used+=size;}}}",
        "}return result;}",
    ]
    return "\n".join(lines) + "\n"


def build(args):
    repo = args.repo.resolve()
    original = repo / ".build/modules/TFN.mod"
    output = args.output.resolve()
    if output.exists() and not args.resume:
        raise ValueError("Choose a new output folder; existing builds are retained")
    if not original.is_file():
        raise ValueError("Build the original Frozen North repository first")
    original_archive = Archive(original)
    legacy = [
        name
        for name, kind in original_archive.index
        if kind == 2010 and b"NWNXEE!ABIv2!" in original_archive.get(name, kind)
    ]
    if legacy:
        raise ValueError(
            "Frozen North contains legacy NWNX ABI scripts ("
            + ", ".join(legacy[:5])
            + "). Replace its NWNX headers with the headers matching this server, "
            "then recompile all original scripts before building the Academy pilot."
        )
    source_dir = repo / "src/nss"
    merchant_source = (source_dir / "inc_merchant.nss").read_text(encoding="cp1252")
    merchant_function = function_body(merchant_source, "OpenMerchant")
    if not (args.includes / "nwscript.nss").is_file():
        raise ValueError(
            "Include folder must contain nwscript.nss matching the server engine and NWNX headers"
        )
    output.mkdir(parents=True, exist_ok=args.resume)
    config = dict(
        game_root=str(args.runtime),
        source_dir=str(source_dir),
        blueprint_scope="hen_bim,militia",
    )
    resources = Resources(original, config)
    scope = getattr(args, "scope", "academy")
    areas = selected_areas(resources, scope)
    config["area_scope"] = ",".join(areas) if scope != "world" else ""
    config["npc_filter"] = getattr(args, "npc_filter", "all")
    if args.resume and (output / "report.json").is_file():
        report, review, details = [
            json.loads((output / (n + ".json")).read_text(encoding="utf-8"))
            for n in ("report", "review", "script-analysis")
        ]
        if review["module_sha256"] != sha256(original):
            raise ValueError("Original module changed; use a fresh build folder")
        if review.get("scope_name", scope) != scope or (
            scope != "world"
            and sorted(report.get("conversion_scope", {}).get("areas", []))
            != sorted(areas)
        ):
            raise ValueError("Cached analysis has a different area scope")
        if review.get("npc_filter", "all") != config["npc_filter"]:
            raise ValueError("Cached analysis has a different NPC selection rule")
    else:
        report, review, details = analyse(
            original, config, lambda s: print(s, flush=True)
        )
        for name, value in (
            ("report", report),
            ("review", review),
            ("script-analysis", details),
        ):
            (output / (name + ".json")).write_text(
                json.dumps(value, indent=2), encoding="utf-8"
            )
    prepare_external_dialogues(review, resources, config)
    review["scope_name"] = scope
    nodes = {}
    node_cache = {}
    quest_tags = {"q_wailing"}
    for row in review["npcs"]:
        node = node_for(resources, row, node_cache)
        if row["kind"] == "placed":
            area_ref = row["source"].split(".")[0]
            row["area"] = resources.text(
                gff(resources.module.get(area_ref, 2012)).get("Name")
            )
        nodes[row["id"]] = node
        if not row["enabled"]:
            continue
        variables = {v["Name"]: v.get("Value") for v in node.get("VarTable", [])}
        for key, value in variables.items():
            if (
                re.fullmatch(r"quest\d+(?:_prereq\d+)?", key)
                and isinstance(value, str)
                and re.fullmatch(r"\d\d_[a-z0-9_]+", value)
            ):
                quest_tags.add(value[3:])
        name = row["name"].lower()
        note = next((v for k, v in NOTES.items() if k in name), None)
        profile = row["profile"]
        if note:
            profile.update(role=note[0], personality=note[1], lore=LORE + " " + note[2])
        elif scope in ("city", "world"):
            city_profile(
                row,
                node,
                resources,
                row.get("area") or "the Sword Coast",
                world=scope == "world",
            )
        else:
            if not profile["lore"].startswith(LORE):
                profile["lore"] = (LORE + " " + profile["lore"])[:6000]
            profile["personality"] = (
                "An Academy resident with practical local concerns. Speak naturally and briefly. "
                "Students are curious and a little nervous; guards are watchful and professional; instructors are patient specialists. "
                "Do not claim important deeds or secret knowledge without evidence."
            )
        if scope == "academy" and name in ("cat", "dog"):
            profile.update(
                role="Academy animal",
                personality="An ordinary animal; curious about food, familiar people and noises.",
                lore="Use natural animal behavior and very short nonverbal descriptions. You cannot speak human language or explain quests.",
                voice="Nonverbal actions only, no spoken words.",
            )
        boundary = "Never invent a reward, recruitment, sale or quest advancement. Live quest state overrides earlier conversation."
        if boundary not in profile["boundaries"]:
            profile["boundaries"] += " " + boundary
        # These reviewed mappings can also identify clones restored by TFN's
        # seeded spawn database. Static placements retain their stable IDs.
        row["spawn_instances"] = True
        row["area_scope"] = list(areas) if scope != "world" else []
        review_merchant(row, node, resources, report)
    selected_placed = [r for r in review["npcs"] if r["kind"] == "placed"]
    expected = sum(
        len(gff(resources.module.get(a, 2023)).get("Creature List", [])) for a in areas
    )
    if len(selected_placed) != expected or any(
        r["issues"] for r in review["npcs"] if r["enabled"]
    ):
        (output / "issues.json").write_text(json.dumps(review, indent=2))
        raise ValueError(
            "Selected scope has missing or unresolved NPCs; see issues.json"
        )
    bridge = output / "bridge"
    shutil.copytree(ROOT / "bridge", bridge, dirs_exist_ok=args.resume)
    (bridge / "rw_settings.nss").write_text(
        f'const string RW_WORLD="{WORLD}";\nconst string RW_REDIS_PREFIX="roleweaver:{WORLD}";\nconst int RW_OWNS_PLACEMENTS=FALSE;\nconst int RW_REGISTERS_CHAT=FALSE;\n'
    )
    (bridge / "rw_tfn_qlib.nss").write_text(
        quest_library(resources, quest_tags), encoding="cp1252", errors="replace"
    )
    for file in (ROOT / "integrations/frozen-north").glob("*.nss"):
        shutil.copy2(file, bridge / file.name)
    (bridge / "rw_tfn_shop.nss").write_text(
        '#include "inc_merchant"\n' + merchant_function + """
void main(){object m=GetModule();object pc=GetLocalObject(m,"rw_native_customer");object npc=GetLocalObject(m,"rw_native_merchant");
object shop=GetLocalObject(m,"rw_native_store_object");
if(!GetIsPC(pc) || !GetIsObjectValid(npc) || !GetIsObjectValid(shop))return;
string expected=GetLocalString(npc,"rw_native_store");
if(expected=="" || GetLocalString(npc,"merchant")!=expected || GetTag(shop)!=expected)return;
RWTFNOpenMerchant(npc,shop,pc);}
""",
        encoding="cp1252",
        errors="replace",
    )
    # Runtime seeding restores creatures from its database. Prepare nearby clones
    # through area-local lookup tables rather than scanning the whole population.
    binding_scripts = write_bindings(bridge, review, nodes, areas)
    bundle = output / "conversion"
    for name, value in [
        ("report", report),
        ("review", review),
        ("script-analysis", details),
        ("inputs", config),
    ]:
        (output / (name + ".json")).write_text(
            json.dumps(value, indent=2), encoding="utf-8"
        )
    if not bundle.exists():
        export_bundle(original, review, config, bundle, print)
    # Native handler wrappers and dialogue additions compile against the updated bridge.
    includes = str(bridge) + ";" + str(args.includes)
    manifest = json.loads((bundle / "manifest.json").read_text())
    compiled = bundle / "ai_world.mod"
    if (
        args.resume
        and manifest.get("compiled")
        and compiled.is_file()
        and sha256(compiled) == manifest.get("output_sha256")
    ):
        print(
            "Reusing verified compiled conversion; retrying integration scripts",
            flush=True,
        )
    else:
        if compiled.exists():
            raise ValueError(
                "Unverified partial compiled module; use a fresh output directory"
            )
        compile_bundle(bundle, args.compiler, args.runtime, includes, print)
    sys.path.insert(0, str(ROOT / "tools"))
    from tools.build_addon import ENTRY_SCRIPTS

    compile_scripts(
        args.compiler,
        args.runtime,
        includes + ";" + str(source_dir) + ";" + str(repo / "nwn-base-scripts"),
        bridge,
        [n for n in ENTRY_SCRIPTS if n != "rw_load"]
        + [
            "rw_tfn_load",
            "rw_tfn_chat",
            "rw_tfn_nui",
            "rw_tfn_story",
            "rw_tfn_shop",
            "rw_tfn_bind",
            "rw_tfn_talk",
            "rw_tfn_enter",
            "rw_tfn_pulse",
        ]
        + binding_scripts,
    )
    converted = bundle / "ai_world.mod"
    archive = Archive(converted)
    sig, ifo = read(archive.get("module", 2014))
    if ifo[1]["Mod_OnModLoad"][1] != b"on_mod_load":
        raise ValueError("Frozen North load hook changed; review integration")
    ifo[1]["Mod_OnModLoad"] = (11, b"rw_tfn_load")
    changes = {("module", 2014): write(sig, ifo)}
    for area in areas:
        sig, root = read(archive.get(area, 2012))
        old = root[1].get("OnEnter", (11, b""))[1].decode()
        set_local(root[1], "rw_tfn_area_enter", old)
        root[1]["OnEnter"] = (11, b"rw_tfn_enter")
        changes[area, 2012] = write(sig, root)
    for file in bridge.glob("*.ncs"):
        if (file.stem, 2010) in archive.index:
            raise ValueError("Integration script collision: " + file.stem)
        changes[file.stem, 2010] = file.read_bytes()
    for file, kind in [
        ("rw_base.utc", 2027),
        ("rw_shop.utm", 2051),
        ("rw_tr_demo.dlg", 2029),
        ("rw_tr_guide.utc", 2027),
    ]:
        changes[Path(file).stem, kind] = (ROOT / "assets" / file).read_bytes()
    target = output / "rw_tfn_academy.mod"
    pack(converted, target, changes)
    after = Archive(target)
    protected = [
        k for k in resources.module.index if k[1] in (2009, 2010, 2056, 2051, 2025)
    ]
    if any(resources.module.get(*k) != after.get(*k) for k in protected):
        raise ValueError("An original script, quest journal or store changed")
    for area in areas:
        before = gff(resources.module.get(area, 2012))
        current = gff(after.get(area, 2012))
        if before.get("Tile_List") != current.get("Tile_List"):
            raise ValueError("Area geometry changed")
    for name, value in [
        ("report", report),
        ("review", review),
        ("script-analysis", details),
        ("inputs", config),
    ]:
        (output / (name + ".json")).write_text(
            json.dumps(value, indent=2), encoding="utf-8"
        )
    (output / "verification.json").write_text(
        json.dumps(
            dict(
                source_sha256=sha256(original),
                output_sha256=sha256(target),
                scope=list(areas),
                scope_name=scope,
                npc_filter=config["npc_filter"],
                merchants=sum(
                    r["enabled"] and bool(r.get("merchant", {}).get("verified"))
                    for r in review["npcs"]
                ),
                embedded_dialogues=config.get("reviewed_external_dialogues", {}),
                placed_npcs=sum(r["enabled"] for r in selected_placed),
                profiles=sum(r["enabled"] for r in review["npcs"]),
                excluded_profiles=sum(not r["enabled"] for r in review["npcs"]),
                native_resources_preserved=len(protected),
                quest_tags=sorted(quest_tags),
                merchant_source_sha256=sha256(source_dir / "inc_merchant.nss"),
                quest_authority="native scripts; AI has read-only per-speaker context",
                engine_playtest="pending",
            ),
            indent=2,
        )
    )
    print("READY: " + str(target), flush=True)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    for key in ("repo", "output", "compiler", "runtime", "includes"):
        p.add_argument("--" + key, type=Path, required=True)
    p.add_argument("--scope", choices=("academy", "city", "world"), default="academy")
    p.add_argument(
        "--npc-filter",
        choices=("all", "dialogue_nonhostile"),
        default="dialogue_nonhostile",
    )
    p.add_argument(
        "--resume",
        action="store_true",
        help="Retry compilation in this same build folder",
    )
    build(p.parse_args())
