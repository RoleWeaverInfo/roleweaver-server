"""Conservative, read-only NPC selection. Native scripts remain authoritative."""

from .module_reader.analysis_formats import gff

FILTERS = ("all", "dialogue_nonhostile")


class Eligibility:
    def __init__(self, resources, rule="all"):
        if rule not in FILTERS:
            raise ValueError("Choose all characters or non-hostile dialogue NPCs")
        self.rule = rule
        self.factions = []
        self.reputations = {}
        if ("repute", 2038) in resources.module.index:
            document = gff(resources.module.get("repute", 2038))
            self.factions = document.get("FactionList", [])
            # BioWare FAC specification: FactionRep is how FactionID2 regards
            # FactionID1. The reverse PC->NPC entry is not meaningful to AI.
            self.reputations = {
                row["FactionID2"]: row.get("FactionRep")
                for row in document.get("RepList", [])
                if row.get("FactionID1") == 0 and "FactionID2" in row
            }

    def classify(self, node, conversation):
        faction = node.get("FactionID")
        reputation = self.reputations.get(faction)
        if not self.factions and faction in (1, 2, 3, 4):
            reputation = 0 if faction == 1 else 50
        known = type(reputation) is int and 0 <= reputation <= 100
        variables = {v.get("Name"): v.get("Value") for v in node.get("VarTable", [])}
        reasons = []
        if not conversation:
            reasons.append("No authored dialogue")
        if not known:
            reasons.append("Attitude to the player faction could not be established")
        elif reputation <= 10:
            reasons.append("Hostile to the player faction by default")
        if variables.get("random_spawn"):
            reasons.append("Marked as a random spawn")
        return dict(
            rule=self.rule,
            eligible=self.rule == "all" or not reasons,
            reasons=reasons,
            faction_id=faction,
            faction_name=(
                self.factions[faction].get("FactionName", "")
                if type(faction) is int and 0 <= faction < len(self.factions)
                else ""
            ),
            reputation_to_players=reputation if known else None,
            note="Static selection only. Runtime hostility and random-spawn checks still apply; scripts can change a creature's attitude.",
        )
