"""Regional Frozen North integration helpers. Reads only administrator resources."""

import hashlib
import json
from collections import Counter, defaultdict
from roleweaver.module_reader.analysis_formats import gff
from roleweaver.module_export import literal


def selected_areas(resources, scope):
    if scope == "academy":
        return ("acad_lobby", "acad_train")
    if scope == "world":
        return tuple(
            sorted(name for name, kind in resources.module.index if kind == 2012)
        )
    if scope != "city":
        raise ValueError("Choose academy, city or world scope")
    return tuple(
        sorted(
            name
            for name, kind in resources.module.index
            if kind == 2012
            and (
                name in ("nw_ruraln", "nw_sgate")
                or resources.text(
                    gff(resources.module.get(name, kind)).get("Name")
                ).startswith("Neverwinter - ")
            )
        )
    )


def city_profile(row, node, resources, area_name, world=False):
    """Use own description and unconditional introduction, never hidden branches."""
    profile = row["profile"]
    name = row["name"].lower()
    variables = {v["Name"]: v.get("Value") for v in node.get("VarTable", [])}
    role = "Resident"
    personality = "Grounded and observant. Let your own description and observed conversations guide your manner. Do not invent an established personal history."
    if "guard" in name or "gaoler" in name or "captain" in name:
        role, personality = (
            "Guard or officer",
            "Watchful, practical and disciplined. Brief professional speech, with concern for local safety.",
        )
    elif variables.get("merchant"):
        role, personality = (
            "Merchant",
            "Practical and attentive to customers. Discuss only verified current stock. Your own description and dialogue determine your individual manner.",
        )
    elif any(v.startswith("quest") for v in variables):
        role = "Local quest contact"
    if (
        name in ("cat", "dog", "horse", "cow", "chicken", "ox", "rat")
        or node.get("Race") == 8
    ):
        profile.update(
            role="Animal",
            personality="React through natural animal behaviour, posture and simple sounds.",
            voice="Brief nonverbal descriptions only. No human speech or quest explanations.",
            lore="An animal in "
            + area_name
            + ". Its own appearance and senses guide its behaviour.",
        )
        return
    if node.get("Race") in (9, 10, 12, 24):
        role = "Creature"
        personality = "Use the creature's established nature, intelligence and motives. Do not invent a friendly civilian identity. Mindless creatures use behaviour and simple sounds. Intelligent creatures can speak in character when conversation is possible."
    description = resources.text(node.get("Description"))[:2400]
    introduction = ""
    if row["conversation"]:
        doc = gff(resources.get(row["conversation"], 2029)[0])
        for start in doc.get("StartingList", []):
            if start.get("Active"):
                continue
            entry = doc.get("EntryList", [])[start["Index"]]
            text = resources.text(entry.get("Text"))
            if (
                not entry.get("Script")
                and not entry.get("Quest")
                and "<" not in text
                and "[unresolved" not in text
            ):
                introduction = text[:900]
                break
    profile.update(
        role=role + " in " + area_name,
        personality=personality,
        voice="Natural spoken phrasing, concise and in character. No semicolons or double dashes.",
        lore=(
            "You are "
            + row["name"]
            + " in "
            + area_name
            + (
                ". Your knowledge is local to this place and your own established background. "
                if world
                else ". Neverwinter is under quarantine because of the Wailing Death. "
            )
            + "Your own established description: "
            + description
            + (
                " Your unconditional native introduction, as character evidence rather than a required greeting: "
                + introduction
                if introduction
                else ""
            )
        )[:6000],
    )


def review_merchant(row, node, resources, report):
    """Explicit TFN adapter for its native, unique, variable-selected merchants."""
    tag = next(
        (
            v.get("Value")
            for v in node.get("VarTable", [])
            if v["Name"] == "merchant" and v.get("Type") == 3
        ),
        "",
    )
    if not tag or not row["conversation"]:
        return False
    counts = Counter(s["tag"] for s in report["native_stores"])
    # TFN creates numbered merchant blueprints during native startup, then uses
    # their tags for its restocking scripts. They are not placed GIT stores.
    if not counts[tag]:
        for ref, kind in resources.module.index:
            if kind == 2051 and ref.startswith("merchant") and ref[8:].isdigit():
                store = gff(resources.module.get(ref, kind))
                if store.get("Tag") == tag:
                    counts[tag] += 1
    doc = gff(resources.get(row["conversation"], 2029)[0])
    scripts = {
        n.get("Script", "")
        for key in ("EntryList", "ReplyList")
        for n in doc.get(key, [])
    }
    if counts[tag] != 1 or "merchant" not in scripts:
        from roleweaver.module_merchants import EMPTY

        row["merchant"] = dict(
            verified=False,
            settings=dict(EMPTY),
            scripts=sorted(scripts - {""}),
            note="Custom shop or ambiguous store mapping. Keep this character's original shop dialogue; AI does not bypass its access rules or custom transactions.",
        )
        warning = (
            "Native shop retained for manual review: " + row["name"] + " (" + tag + ")"
        )
        if warning not in report["warnings"]:
            report["warnings"].append(warning)
        return False
    row["merchant"] = dict(
        verified=True,
        settings=dict(enabled=True, tag=tag, buy_adjust=0, sell_adjust=0),
        scripts=["merchant"],
        note="Reviewed Frozen North native merchant adapter. Native appraisal, restocking and store hooks retained.",
    )
    return True


def prepare_external_dialogues(review, resources, config):
    """Pin reviewed base-game dialogue for embedding into this local copy."""
    approved = {}
    for row in review["npcs"]:
        if not row["conversation"] or not row.get("eligibility", {}).get(
            "eligible", True
        ):
            continue
        if (
            row["issues"]
            in (
                [],
                [
                    "Dialogue comes from an external resource; embed it in a working module copy first"
                ],
            )
            and (row["conversation"], 2029) not in resources.module.index
        ):
            raw, origin = resources.get(row["conversation"], 2029)
            if origin != "game:" + row["conversation"] + ".dlg":
                raise ValueError("External dialogue needs resource-provider review")
            approved[row["conversation"]] = hashlib.sha256(raw).hexdigest()
            row["issues"] = []
            row["enabled"] = True
    config["reviewed_external_dialogues"] = approved


def write_bindings(bridge, review, nodes, areas):
    """Area-local lookup tables, with bounded nearby repair for database spawns."""
    tables = defaultdict(dict)
    enabled = [r for r in review["npcs"] if r["enabled"]]
    allow_scripts = []
    for offset in range(0, len(enabled), 250):
        name = "rta_" + str(offset // 250)
        allow_scripts.append(name)
        lines = ["void main(){object m=GetModule();"]
        lines.extend(
            f'SetLocalInt(m,{literal("rw_tfna_" + row["id"])},TRUE);'
            for row in enabled[offset : offset + 250]
        )
        lines.append("}")
        (bridge / (name + ".nss")).write_text("\n".join(lines))
    social = int(review.get("npc_filter") == "dialogue_nonhostile")
    (bridge / "rw_tfn_allow.nss").write_text(
        'void main(){SetLocalInt(GetModule(),"rw_tfn_social",'
        + str(social)
        + ");"
        + "".join(f'ExecuteScript("{name}",GetModule());' for name in allow_scripts)
        + "}"
    )
    for row in review["npcs"]:
        if row["kind"] != "placed" or not row["enabled"]:
            continue
        node = nodes[row["id"]]
        area = row["source"].split(".")[0]
        key = (
            node.get("TemplateResRef", "")
            + "|"
            + node.get("Tag", "")
            + "|"
            + row["name"]
        )
        tables[area].setdefault(key, row)
    entry = [
        '#include "rw_tfn_place"',
        "void main(){object area=OBJECT_SELF;string ref=GetResRef(area);",
    ]
    scripts = ["rw_tfn_allow", *allow_scripts]
    for area in areas:
        script = "rtb_" + hashlib.sha256(area.encode()).hexdigest()[:12]
        scripts.append(script)
        lines = [
            'void main(){object area=OBJECT_SELF;if(GetLocalInt(area,"rw_tfn_table"))return;'
        ]
        for key, row in tables[area].items():
            value = json.dumps(
                dict(
                    id=row["id"],
                    dialog=row["conversation"],
                    safe=int(not row["ai_only_blockers"]),
                    social=int(
                        row.get("eligibility", {}).get("rule") == "dialogue_nonhostile"
                    ),
                ),
                separators=(",", ":"),
                ensure_ascii=False,
            )
            lines.append(
                f'SetLocalString(area,{literal("rw_tfn_" + key)},{literal(value)});'
            )
        lines += [
            f'SetLocalString(area,"rw_tfn_scope",{literal("," + ",".join(areas) + "," if review.get("scope_name") != "world" else "")});',
            f'SetLocalString(area,"rw_tfn_build",{literal(review["module_sha256"])});',
            'SetLocalInt(area,"rw_tfn_table",TRUE);}',
        ]
        (bridge / (script + ".nss")).write_text(
            "\n".join(lines), encoding="cp1252", errors="replace"
        )
        entry.append(
            f"if(ref=={literal(area)}){{ExecuteScript({literal(script)},area);RWTFNNearby(area);return;}}"
        )
    entry.append("}")
    (bridge / "rw_tfn_bind.nss").write_text("\n".join(entry))
    return scripts
