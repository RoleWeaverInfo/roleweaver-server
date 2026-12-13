"""NPC small talk stays brief, local and interruptible."""

import json
import unittest
from unittest.mock import patch

from roleweaver import ambient, guardrails, party_banter, provider
from tests import test_audible_chatter, test_party_banter


class AmbientDialogueTests(unittest.TestCase):
    setUp = test_audible_chatter.AudibleChatterTests.setUp
    tearDown = test_audible_chatter.AudibleChatterTests.tearDown
    ready = test_audible_chatter.AudibleChatterTests.ready
    start = test_audible_chatter.AudibleChatterTests.start

    def line(self, item, text):
        with patch("roleweaver.checkins.provider.reply", return_value=text) as reply:
            self.app.generate_checkin(item)
        reply.assert_called_once()
        command = self.app.redis.last()
        self.assertEqual(command["kind"], "checkin_say")
        self.assertEqual(item["request"], command["request"])
        return command, reply.call_args.args

    def ack(self, command, extra=True, ok=1):
        with (
            patch.object(self.app.pool, "submit") as submit,
            patch(
                "roleweaver.checkins.secrets.randbelow", return_value=0 if extra else 1
            ),
        ):
            self.app.event(dict(command, kind="ack", ok=ok))
        return submit.call_count

    def test_third_line_responds_to_delivered_words_and_stops(self):
        self.ready()
        item = self.start()
        first, _ = self.line(item, "Guard, save me a heel of that loaf?")
        self.assertEqual(first["text"], "Save me a heel of that loaf?")
        self.assertEqual(self.ack(first), 1)
        second, (_, p, _, rows) = self.line(item, "Only if you take the burnt bit.")
        self.assertEqual(rows[-2]["text"], first["text"])
        self.assertFalse(p["checkin"]["name_known"])
        self.assertEqual(self.ack(second), 1)
        self.assertEqual(self.ack(second), 0)
        third, (_, p, _, rows) = self.line(item, "That's the best bit!")
        self.assertEqual(
            [c["npc"] for c in (first, second, third)], ["mira", "guard", "mira"]
        )
        self.assertEqual(
            [r["text"] for r in rows[:-1]], [first["text"], second["text"]]
        )
        self.assertIn("End here", rows[-1]["text"])
        self.assertEqual(self.ack(third), 0)
        self.assertIsNone(self.app.checkin)
        self.assertEqual(self.app.checkin_working, 0)
        self.assertEqual(len(self.app.village_visit_times), 1)
        for who, peer in (("mira", "guard"), ("guard", "mira")):
            self.assertEqual(len(self.app.store.transcript(who, "npc:" + peer)), 3)

    def test_pair_recalls_words_without_leaking_another_conversation(self):
        self.ready()
        store = self.app.store
        store.message("mira", "npc:guard", "npc", "Which pie did you like?")
        store.message(
            "mira", "npc:guard", "player", "Guard reported (unverified): The plum one."
        )
        store.message("mira", "npc:other", "player", "OTHER REPORT")
        store.message("mira", "traveller", "player", "PRIVATE CHAT")
        self.app.states["mira"]["surroundings"] = [
            dict(kind="door", label=str(i), distance=i) for i in range(12)
        ]
        item = self.start()
        first, (_, p, mem, rows) = self.line(item, "You'd still pick plum over apple?")
        self.assertNotIn("OTHER REPORT", json.dumps([p, mem, rows]))
        self.assertNotIn("PRIVATE CHAT", json.dumps([p, mem, rows]))
        self.assertEqual(len(p["perception"]["objects"]), 8)
        self.assertTrue(p["perception"]["truncated"])
        self.assertEqual(rows[-2]["text"], "The plum one.")
        self.assertIn("loose end", rows[-1]["text"])
        self.ack(first)
        second, _ = self.line(item, "Depends. Is there cream?")
        self.assertEqual(self.ack(second, extra=False), 0)
        self.assertIsNone(self.app.checkin)

    def test_name_requires_an_introduction_or_repeated_mutual_talk(self):
        def heard(line):
            return dict(speaker="player", text="Bim reported (unverified): " + line)

        def known(rows, turn=0):
            return ambient.conversation(rows, turn, "Bim")[1]

        pair = [dict(speaker="npc", text="Hello! *smiles at Bim*"), heard("Morning!")]
        self.assertFalse(known(pair))
        self.assertFalse(known(pair + pair, 2))
        self.assertTrue(known(pair + pair))
        self.assertTrue(known([heard("Call me Bim.")], 1))
        self.assertFalse(known([heard("Bim's the one who sent me.")]))
        self.assertFalse(known([heard("*I'm Bim*")]))
        for raw, result in (
            ("Hello, Bim! *smiles at Bim*", "Hello! *smiles at Bim*"),
            ("*nods at Bim* Bim, seen the loaves?", "*nods at Bim* Seen the loaves?"),
            ("Try the pears, Bim.", "Try the pears."),
            ("Hey Bim, try this!", "Hey, try this!"),
            ("That's Bimble's hat.", "That's Bimble's hat."),
            ("I asked Bim about the pears.", "I asked Bim about the pears."),
        ):
            self.assertEqual(ambient.omit_address(raw, "Bim"), result)
        self.assertEqual(
            ambient.omit_address("Mira, still here?", "Captain Mira"), "Still here?"
        )

    def test_third_line_yields_to_players_and_never_replays(self):
        self.ready()
        item = self.start()
        first, _ = self.line(item, "Any left?")
        self.ack(first)
        second, _ = self.line(item, "One.")
        self.app.busy.add("someone_else")
        self.assertEqual(self.ack(second), 0)
        self.assertIsNone(self.app.checkin)
        self.assertEqual(self.ack(second), 0)

    def test_no_third_line_without_audience(self):
        self.ready()
        item = self.start()
        first, _ = self.line(item, "Want one?")
        self.ack(first)
        second, _ = self.line(item, "Two!")
        self.assertEqual(self.ack(second), 1)
        self.app.states["guard"]["nearby_players"] = 0
        with patch("roleweaver.checkins.provider.reply") as reply:
            self.app.generate_checkin(item)
        reply.assert_not_called()
        self.app.checkin_tick()
        self.assertIsNone(self.app.checkin)
        self.assertEqual(len(self.app.store.transcript("mira")), 2)

    def test_tight_budget_allows_pair_but_skips_extra_line(self):
        self.ready()
        self.app.request_budget = guardrails.RequestBudget(3, 3)
        item = self.start()
        first, _ = self.line(item, "Where next?")
        self.ack(first)
        second, _ = self.line(item, "Home.")
        self.assertEqual(self.ack(second), 0)
        self.assertEqual(len(self.app.request_budget.total), 2)
        self.assertFalse(self.app.request_budget.admit("npc-checkins", reserve=1))
        self.assertTrue(self.app.request_budget.admit("player"))

    def test_party_uses_only_shared_thread_and_journal(self):
        self.ready()
        scope = party_banter.identity("test", self.app.salt, "party:one")
        for who in ("guard", "mira"):
            self.app.states[who].update(
                player_companion=1,
                party_context_protocol=1,
                party_owner="owner",
                party_identity=scope,
            )
        self.app.store.message("mira", "npc:guard", "player", "OUTSIDE PARTY")
        self.app.store.message(
            "mira", party_banter.thread("other", "guard"), "player", "OTHER PARTY"
        )
        self.app.store.message(
            "mira", party_banter.thread(scope, "guard"), "player", "I miss the orchard."
        )
        item = self.start()
        cmd = self.app.redis.last()
        with patch.object(self.app.pool, "submit"):
            self.app.event(
                dict(cmd, kind="ack", ok=1, party_story=test_party_banter.journal())
            )
        first, (_, p, mem, rows) = self.line(item, "Ever get back to the orchard?")
        wire = json.dumps([p, mem, rows])
        self.assertIn("Herban", wire)
        self.assertIn("I miss the orchard", wire)
        self.assertNotIn("UNREACHED", wire)
        self.assertNotIn("OUTSIDE PARTY", wire)
        self.assertNotIn("OTHER PARTY", wire)
        self.assertEqual(first["party"], 1)
        self.ack(first)
        second, _ = self.line(item, "Not since spring.")
        self.assertEqual(self.ack(second, ok=0), 0)
        self.assertEqual(
            len(self.app.store.transcript("mira", party_banter.thread(scope, "guard"))),
            2,
        )

    def test_ambient_prompt_allows_gestures_without_relaxing_patrol_rules(self):
        self.ready()
        item = self.start()
        _, (_, profile, mem, rows) = self.line(item, "Morning! *smiles at Guard*")

        def system():
            with patch.object(
                provider, "complete", return_value="Morning!"
            ) as complete:
                provider.reply(
                    dict(
                        provider="openai-compatible",
                        model="test",
                        base_url="https://example.invalid",
                    ),
                    profile,
                    mem,
                    rows,
                )
            return json.loads(complete.call_args.args[1])["messages"][0]["content"]

        self.assertIn("never speak the name", system())
        self.assertIn("gesture", system())
        self.assertNotIn("ONE short sentence", system())
        profile["checkin"] = dict(partner="Guard")
        self.assertIn("ONE short sentence", system())
