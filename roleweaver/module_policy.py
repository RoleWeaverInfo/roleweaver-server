"""Validated imported-profile policy, portable with ordinary server backups."""

import re
from .module_merchants import config as merchant_config


def registry(value, profiles=None):
    if not isinstance(value, dict) or len(value) > 1000:
        raise ValueError("Invalid module conversion registry")
    clean = {}
    for npc, item in value.items():
        if (
            not isinstance(npc, str)
            or not re.fullmatch(r"mi_[0-9a-f]{8}", npc)
            or not isinstance(item, dict)
        ):
            raise ValueError("Invalid imported character identity")
        item = dict(item, merchant=merchant_config(item.get("merchant")))
        if set(item) != {
            "build",
            "mode",
            "enabled",
            "safe",
            "revision",
            "conversation",
            "template",
            "merchant",
        }:
            raise ValueError("Incomplete module conversion policy")
        if any(type(item[key]) is not bool for key in ("enabled", "safe", "template")):
            raise ValueError("Invalid imported character flags")
        if item["mode"] not in ("original", "ai", "both") or (
            item["mode"] == "ai" and not item["safe"]
        ):
            raise ValueError("Unsafe imported conversation mode")
        if not isinstance(item["build"], str) or not re.fullmatch(
            r"[0-9a-f]{64}", item["build"]
        ):
            raise ValueError("Invalid source checksum")
        if not isinstance(item["revision"], str) or not re.fullmatch(
            r"[0-9a-f]{24}", item["revision"]
        ):
            raise ValueError("Invalid conversation revision")
        if not isinstance(item["conversation"], str) or not re.fullmatch(
            r"[a-z0-9_]{0,16}", item["conversation"]
        ):
            raise ValueError("Invalid dialogue identity")
        if profiles is not None and item["enabled"] and npc not in profiles:
            raise ValueError("Imported policy has no matching NPC profile")
        clean[npc] = dict(item)
    return clean
