"""Short-lived party orders. Only the game knows the actual targets."""

import re

from . import companion_inventory, party_magic

# Common, unambiguous orders shouldn't depend on a model deciding to cooperate.
# Other phrasing can still select a relevant offer through normal dialogue.
_PREFIX = r"(?:(?:please|go|and|now|try to|can you|could you|will you|would you) +)*"
_DIRECT = re.compile(
    _PREFIX
    + r"(open|unlock|inspect|check|disarm|pick the lock on) (?:the |that |this |nearest |nearby |closest )*"
    r"(chest|box|container|door|gate)(?: for me)?(?: please)?"
)
_NEGATIVE = re.compile(
    r"\b(?:never|don't|dont|not|stop|avoid|unless|if|without|wait|should|why|when|how)\b"
)
_ACCESS = re.compile(
    r"\b(?:open|unlock|pick|inspect|check|look|search|examine|disarm|disable|clear|remove|untrap|inside|get into|deal with|take care of)\b"
)
_COLLECT = re.compile(
    r"\b(?:fetch|bring|grab|retrieve|collect|gather|take|get|pick up|carry|hand|pass|deliver|give|pick .{1,60} up)\b"
)


def allowed(app, state, combat=False):
    settings = companion_inventory.configured(app.config)
    return (
        app.companions_enabled()
        and settings["enabled"]
        and settings["field_orders"]
        and state.get("player_companion") == 1
        and state.get("mode") == "auto"
        and (combat or not state.get("combat"))
        and not any(state.get(k) for k in ("dead", "possessed"))
    )


def label(value, limit=64):
    if not isinstance(value, str):
        return ""
    return "".join(c for c in value[:limit] if c.isprintable()).strip()


def choices(app, profile, state, turn, speech, combat=False):
    view = turn.get("field_orders")
    if (
        not turn.get("event_id")
        or not isinstance(view, dict)
        or not allowed(app, state, combat)
    ):
        return [], ""
    if result := label(view.get("result"), 550):
        profile["field_result"] = result
    spells = party_magic.book(view, profile)
    rows = view.get("targets", [])
    if not isinstance(rows, list) or len(rows) > 35:
        return [], ""
    line = speech.casefold().replace("’", "'").strip(" .!?,")
    name = profile["name"].casefold()
    line = re.sub(
        r"^(?:" + re.escape(name) + "|" + re.escape(name.split()[0]) + r")[\s,:]+",
        "",
        line,
    )
    if _NEGATIVE.search(line) or any(c in line for c in ';"\n'):
        return [], ""
    magic, cast = party_magic.match(view, spells, line)
    if magic or combat or view.get("combat"):
        return magic, cast
    direct = _DIRECT.fullmatch(line)
    access, collect = _ACCESS.search(line), _COLLECT.search(line)
    offered, matches = [], []
    for i, row in enumerate(rows):
        if not isinstance(row, dict):
            continue
        kind, metres = row.get("kind"), row.get("metres")
        name = label(row.get("name"))
        if type(metres) is not int or not 0 <= metres <= 40 or not name:
            continue
        where = f"{name} ({metres} m)"
        if kind in ("chest", "door", "trap") and access:
            if row.get("trap") != 1 and re.search(
                r"\b(?:disable|disarm|clear|untrap|remove|traps?)\b", line
            ):
                continue
            desired = ""
            if row.get("trap") == 1 and not re.search(
                r"\b(?:disable|disarm|clear|untrap|remove|deal with|take care of)\b",
                line,
            ):
                profile["field_warning"] = (
                    "A trap has been detected. Ask before attempting to disarm it."
                )
                continue
            if direct:
                verb, noun = direct.groups()
                if ("door" if noun in ("door", "gate") else "chest") != kind:
                    continue
                desired = {
                    "unlock": "unlock",
                    "pick the lock on": "unlock",
                    "disarm": "disarm",
                }.get(verb, "open")
            if row.get("trap") == 1:
                verbs = {"disarm": "Attempt to disarm the detected trap on"}
            else:
                verbs = {
                    "open": "Try the lock if needed, then open and inspect",
                    "unlock": "Try to unlock without opening",
                }
            for verb, task in verbs.items():
                if desired and desired != verb:
                    continue
                key = f"order:{i}:{verb}"
                offered.append(dict(id=key, description=f"{task} {kind} {where}"))
                if desired:
                    matches.append((metres, key))
        elif kind in ("inside", "ground") and collect and not direct:
            source = "the ground" if kind == "ground" else label(row.get("container"))
            if not source:
                continue
            for verb, task in (("fetch", "Bring me"), ("take", "Put in your own pack")):
                offered.append(
                    dict(
                        id=f"order:{i}:{verb}",
                        description=f"{task} {where} from {source}",
                    )
                )
    planned = ""
    if (
        len(offered) == 1
        and offered[0]["id"].endswith(":disarm")
        and re.fullmatch(
            _PREFIX
            + r"(?:disarm|disable|remove|clear) (?:the |this |that )?(?:floor )?trap",
            line,
        )
    ):
        return offered, offered[0]["id"]
    matches.sort()
    if len(matches) == 1 or (
        len(matches) > 1
        and matches[0][0] < matches[1][0]
        and re.search(r"\b(?:nearest|closest)\b", line)
    ):
        planned = matches[0][1]
    return offered, planned
