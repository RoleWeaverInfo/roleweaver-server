# Briarford Watch: PW conversion test world

An original, two-area NWN:EE module for testing the **Server Addon** converter.
It is not a Solo Studio module or a replacement for a live persistent world.
All characters, dialogue and quest scripts are authored for this fixture. Geometry
uses the Addon's existing stock-tile demo templates. No HAKs, custom TLK or
third-party adventure are required. Use a level-3 character; resting is allowed.

## What is in the world?

**Watch Hall → east doorway → Old Mine → return to the Watch Hall.**

| Character | Native behavior and conversion check |
| --- | --- |
| Captain Mira | Offers **The Missing Patrol Ledger**. Conditional greetings, an action parameter, per-character journal stages, item hand-in, 150 gold and 100 XP. Both/Original modes only. |
| Oren the Quartermaster | Background conversation and a real store: dagger, short sword, small shield and torch. Both/Original modes only. |
| Tessa Reed | Beekeeper with inert social dialogue. Use her to test Original, Both and AI-only. |
| Guard Pell | Directions to the mine and other NPCs; inert social dialogue. |
| Jory the Runner | Friendly courier spawned from a UTC blueprint on module load. Exercises imported blueprint instances. |
| Rusk the Deserter | Talkable opponent. Challenge him through his original dialogue, defeat him, then use the dispatch coffer. His native death script schedules a respawn. |

The coffer gives each eligible character their own ledger. A second player need
not compete for a single shared quest item. The native campaign database
`BriarfordTestV1` stores each character's stage and one starter purse of 75 gold.
The hand-in rejects missing items and repeat rewards. Journal entries are restored
on login. Rusk respawns after 120 seconds, waiting until no player is in the mine;
occupied-mine retries occur every 30 seconds. This is a **scripted encounter**, not
a native encounter-polygon resource; the analyser's encounter count may be zero.

## Files and which one to load

| File | Purpose |
| --- | --- |
| `pwt_native.mod` | Native baseline with original `.nss` and compiled `.ncs`; import this to test source-backed conversion. |
| `pwt_nosource.mod` | Identical native resources except all `.nss` are removed; tests compiled-only import. |
| `pwt_ai.mod` | Converted source-backed world, with the matching Server Addon bridge integrated. Start here for AI playtesting. |
| `pwt_ai_nosrc.mod` | Converted compiled-only world. Apply the compiled-only import's profiles before testing this variant. |
| `conversion-source/`, `conversion-compiled-only/` | Production converter exports, saved review, report, disassembly and preservation manifests. Their `ai_world.mod` is the intermediate conversion **without** base bridge integration. |
| `source/` | Editable native NWScript for the quest, merchant, spawn and login events. |
| `verification.json` | Build results; engine playtesting is explicitly pending. |
| `service-config.example.json` | Isolated test identity and Redis prefix; no credentials, offline provider by default. |

All four top-level modules are editable in Aurora. Keep edits in a separate copy;
the builder creates a fresh directory and does not merge Aurora changes.

## Start an isolated PW test

1. Use a separate **NWN:EE dedicated server user directory**, separate campaign
   databases and the Server Addon code containing Module Conversion. Do not copy
   the test configuration over a production configuration.
2. For a native baseline, place `pwt_native.mod` in that server's `modules/`
   directory and host it normally. No AI service or NWNX is needed for the native
   quest and shop. Follow the quest and record the dialogue/reward behavior first.
3. For the converted world, use the Addon's documented NWNX/Redis prerequisites.
   The prebuilt bridge expects world ID **`briarford_test`**, Redis prefix
   **`roleweaver:briarford_test`**, and world-owned placements. It registers its
   chat handler directly: use it only in this test world. The supplied service
   config starts offline; configure your provider/key locally for real AI replies.
   Keep passwords and keys out of the test ZIP.
4. In **Server Addon → Module Conversion**, import the exact `pwt_native.mod`
   supplied in this package. Supply your NWN installation path to resolve engine
   action names in compiled scripts. Review the six characters and quest; save
   and **Apply profiles and modes to service**. Import the native baseline,
   rather than re-importing the already AI-enabled copy.
5. Host **`pwt_ai.mod`** on the test server. Enable/resume AUTO for the imported
   characters through the normal NPC controls; applying a new profile initially
   leaves it Paused. Bindings are created on interaction, so talk to each NPC.
6. Select **Talk freely with AI** at a safe exit from the native dialogue, close
   the dialogue and use the Talk channel. `/rw end` ends freeform conversation.
   Complete quest decisions through their native choices. For Oren, test both
   his original store choice and asking the AI “What swords do you sell?” followed
   by “Show me your wares.” The AI must use the same original store and stock.
7. Repeat with `pwt_nosource.mod` imported and its profiles applied, then host
   `pwt_ai_nosrc.mod`. Its source hash/profile identities differ from the first
   variant. Use separate test characters or a separate test directory when you
   need fresh quest progress; changing modules does not reset the campaign DB.

These builds exercise native AI merchant mapping as well as conversation modes.
Oren's **AI merchant** checkbox should be enabled automatically in source-backed
and compiled-only imports. **Natural-language quest hand-ins and mission takeover
are not added by this fixture.** Oren's original shop and Mira's scripted quest remain authoritative.
Public descriptions seed NPC lore; unreached quest branches are not granted to
every NPC. Dialogue memory should record what that player actually heard.

## Acceptance checks

- Open both areas in Aurora. Check the east doorway and mine return door, stock,
  placed NPCs and source scripts; save a separate copy if desired.
- In the native module, accept Mira's task, visit Oren, challenge Rusk, use the
  coffer, return the ledger and receive exactly 150 gold/100 XP. Repeated hand-in
  and a player without a ledger must not grant rewards.
- In the converted module, repeat the same route. The native greetings,
  conditions, shop stock and rewards must behave identically.
- Ask Oren about his background without opening a store, ask about stock, then
  request to browse. Expect the four original goods (dagger, short sword, small
  shield and torch), with native prices and trading. Disable AI merchant support
  and apply: AI must stop opening the store while its native dialogue still works.
- Use two distinct characters at different quest stages. Both must be able to
  recover a ledger after the encounter. Neither should inherit the other's
  journal, reward or conversation memory.
- After Mira's native offer, ask what she just asked you to do. Ask Tessa about
  bees; she must not acquire another player's private quest conversation.
- Change Tessa between Original, Both and AI-only; apply the saved review each
  time. Original must suppress AI. Both must retain her native greeting. AI-only
  should enter freeform conversation directly. Mira/Oren's AI-only option must
  stay unavailable because their native actions are required.
- Speak to spawned Jory and Rusk to exercise blueprint conversion. Defeat Rusk,
  leave the mine, wait for respawn, and verify the new instance still converses.
- Reconnect, then restart the test server/service. Check native quest persistence,
  no duplicate starter purse/reward, and memory isolation. A freshly respawned
  creature instance is a new identity; it should not inherit a dead one's memory.
- Check server logs and frame pacing. No AI should execute hidden native branches
  or award items, gold or XP by merely describing them in chat.

## Rebuild from source

From a full Server Addon source checkout (including `demo/world/YourWorld_Fixed.mod`):

```sh
python tools/build_pw_conversion_test.py \
  --output builds/briarford-test \
  --compiler /srv/tools/nwnsc --runtime /srv/nwn \
  --includes '/srv/nwn/includes;/srv/nwnx/nwscripts' \
  --engine-header /srv/nwn/includes/nwscript.nss
```

On Windows, use the Windows `nwnsc.exe` and corresponding local paths. The
semicolon-separated include directories must contain the engine's `nwscript.nss`,
stock includes and NWNX headers matching the target server. The optional
`--engine-header` produces a supplemental resolved disassembly and records the
header checksum; ordinary dashboard analysis still uses the configured game files.
The source-only Addon distribution may omit the demo geometry; use the full
checkout or pass `--template` pointing to that authored demo module.

The builder compiles all native scripts and the current bridge, makes both native
variants, runs the production importer/exporter for each, compiles their generated
wrappers and checks byte preservation of original scripts, area tiles, journal,
items and store. Base integration changes only the module-load hook to a wrapper
that calls the native `pwt_load` once before `rw_init`; native quest scripts are
never replaced. The ZIP excludes tool binaries, include dependencies, live data
and credentials. Compilation and resource checks do not replace an NWN playtest.
