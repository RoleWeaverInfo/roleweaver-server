# Persistent-world module conversion

See [NPC and companion improvements](PW-NPC-IMPROVEMENTS.md) for area filtering,
clothing fallback, quest-aware companions, native party inventory and Village Life.

Module Conversion is an administrator workflow in the **Server Addon**. The
world remains a persistent world running NWN:EE, NWNX, Redis and Role Weaver.
It does not become a single-player Studio adventure. Existing areas, creatures,
encounters, journals, quest scripts, campaign databases and server systems remain
owned by the world.

## Before you start

Use a separate test instance with the matching [Server Add-on and bridge](../START_ADDON.md).
Back up your module, server data and scripts. If this is your first conversion,
try the [Briarford Watch test project](PW-CONVERSION-TEST-WORLD.md) first. The
editable demo already has Role Weaver hooks.

After conversion, check [NPC Capacity](NPC-CAPACITY.md) while moving between
areas. A saved character can have a profile without using an active slot.
[Village Life](VILLAGE_LIFE.md) can activate nearby residents for ambient
exchanges in selected areas. Give quest givers their native choices in Both mode.

## Import and review

1. Open **Module Conversion** in the Addon dashboard. Upload an extracted `.mod`
   or enter its path on the server. Optional paths identify the NWN installation,
   NWN user/HAK folder and a folder of NWScript `.nss` files. A browser upload
   transfers the module; optional resource paths refer to the server computer.
2. Choose **Characters to convert**. The dashboard defaults to NPCs with authored
   dialogue who are not hostile to the player faction. Marked random spawns and
   unknown faction relationships are excluded, with reasons shown in the review.
   **Review all characters individually** retains the broader selection workflow.
   Normal civilian respawns can still qualify. Then select **Import and review**.
   Progress reports resource reading and script
   analysis. You can leave the panel and return. Completed reviews survive a
   restart; interrupted analysis can be retried. A second import/export waits for
   the current job to finish. Analysis makes no provider requests.
3. Review the story evidence, characters, journal entries, dependencies, warnings,
   source scripts and compiled disassembly. Source may be absent or out of date:
   supplied `.nss` files are evidence, never automatically substituted for `.ncs`.
   Static calls and string matches do not prove runtime quest order or eligibility.
4. Select characters and edit name, role, personality, voice, approved knowledge
   and secrets. Drafts initially use the creature's description; dialogue branches
   are separate review evidence. Add background deliberately rather than granting
   every NPC knowledge of every ending. **Save review and profiles** persists edits.

No imported module code runs during analysis. HAK/TLK resources can help resolve
evidence, but this milestone only patches creatures and dialogues embedded in the
module. External dialogues/blueprints and existing Role Weaver bindings are
flagged for manual integration. Override precedence, NWSync, external databases,
custom spawn frameworks and NWNX-dependent state are not simulated.

The dialogue filter uses the module's faction standings toward players and its
random spawn markers. It also skips the generic labels **Random Creature Spawn**,
**Mustard Jelly** and **Zombie**, including numbered variants. A named character
such as **Zombie Hunter** can still qualify. For exceptions, start a fresh import
with **Review all characters individually** and check the selection before applying.
Runtime checks still respect changes in hostility during play.

Excluded characters and their spawned copies leave the dashboard roster.
Their saved profiles and memories remain in backups. In **Module Conversion**,
choose **Show excluded characters and why they were skipped** to inspect them.
Reviews created before the selection filter respect current exclusions for the
same source module, even if a previous pilot had those characters checked.
Rebuild from the original module to remove their AI wrappers from the exported
copy. Custom merchants retain their native shop choices when automatic store
integration cannot establish the correct stock or transaction rules.

Start with one area and use the [world settings guide](WORLD-SETTINGS.md)
to check scripted loot, quest context and shop conditions. Conversion preserves
native progression. A server that tracks quests in a custom database needs its
own read-only hook to share reached objectives with AI companions.

## Three conversation modes

Choose an import-wide default and individual character overrides:

| Mode | Behavior |
| --- | --- |
| Original dialogue | The existing OnConversation handler and dialogue tree handle interaction. Freeform AI replies are disabled. Reached dialogue can still be remembered. |
| Both (default) | Native dialogue handles scripted choices. Safe exit points offer **Talk freely with AI**. After closing the dialogue, use the Talk channel; `/rw end` ends AI conversation. Once bound, ordinary Addon name-addressing also works. |
| AI conversations | Talk To selects freeform AI without opening the native dialogue. Available only when analysis finds no conditional greetings/branches, quest/actions, alternate speakers, end/abort scripts, unresolved text or custom OnConversation handler. |

The converter refuses AI-only where bypassing dialogue could remove gameplay.
Use Both or Original for those characters. Complete native quests through their
original choices. A world-specific quest adapter can supply the player's reached
objectives to AI characters. The general importer leaves progress and rewards
under the world's own scripts.

Select **Apply profiles and modes to service** after saving. Mode/profile changes
invalidate old AI replies without erasing memories or quest progress. The game
confirms the policy when a converted character is bound. Original-mode characters
do not issue AI conversation replies or NPC check-ins. These settings are separate
from the existing AUTO / Paused / DM controls.

## Build and install a separate test copy

### Native AI merchants

New imports detect simple native shop scripts, including compiled-only scripts,
and associate them with a unique store already placed in the module. The character
review shows the store tag and an **AI merchant** checkbox, enabled by default
where verified. Save and apply the review, then export using the updated bridge.
Use **Both** for merchants whose native dialogue performs shop or quest actions.

Players can select **Talk freely with AI**, ask “What swords do you sell?”, then
“Show me your wares.” The NPC describes a live stock snapshot and opens its original
store for the speaking player. Ordinary story questions should stay conversational.
Stock snapshots are capped at 100 entries and identify when more goods are omitted.
Exact prices appear in the native store window; the original store retains its
stock, infinite-item flags, markups, buy/sell rules, hooks and transactions. This
integration does not restock, replace or edit native stores, or add AI discounts.

Automatic mapping requires a simple compiled opener and an unconditional dialogue
path without intervening quest actions. Conditional access, custom handlers,
dynamic stores, multiple/ambiguous tags and unresolved scripts stay on native
dialogue and are flagged for manual integration. Supplied source alone does not
grant store access. Disabling the checkbox or selecting Original mode prevents AI
store access without removing the original shop. Older saved imports must be
reimported to discover merchants; preserve/export profile edits before doing so.

### Export and test

1. Update the Addon service and rebuild/install its bridge scripts using your
   server's matching NWNX headers and world-specific `rw_settings.nss`. The new
   include is `bridge/rw_import.nss`; changes to shared includes also require
   rebuilding the normal bridge entry scripts. Keep your existing module-load,
   chat and other integration hooks. The converter does not install NWNX or add
   the base Server Addon integration to an otherwise unconfigured world.
2. Apply the saved profiles to the same Addon service that will run the test world.
3. Select **Export converted copy / review bundle**, then download the ZIP. It
   includes `original.mod`, `review.json`, `manifest.json`, prepared resources,
   generated wrapper sources and these instructions. Treat this as private world
   content; no third-party module is added to the project's release packages.
4. Without a configured compiler, the ZIP is a **review bundle, not a playable
   compiled conversion**. Extract it on the server and run, from the Addon folder:

   ```sh
   python tools/build_module_conversion.py /srv/review-bundle \
     --compiler /srv/tools/nwnsc --runtime /srv/nwn \
     --includes '/srv/roleweaver-bridge;/srv/nwnx/nwscripts'
   ```

   To compile directly during dashboard export, set `module_conversion` in the
   service configuration with `compiler`, `runtime` and `includes` paths. Restart
   the service after changing configuration. Paths and compiler must be local to
   the service host. Only generated wrappers compile; original NSS/NCS stay intact.
5. After successful compilation, `ai_world.mod` is the new module. The manifest
   records source/output checksums and each modified resource. Copy it to an
   isolated test server with the original dependencies and a separate test campaign
   database. Keep the live module and database unchanged.
6. Test original greetings, conditions, action parameters, quest choices, repeat
   hand-ins and two players at different stages. Then test native dialogue followed
   by freeform AI, all allowed modes, server restart and memory isolation. Review
   transcripts in **Conversations**. Do not deploy until these checks pass.

Dialogue conditions and journal fields are retained. Generated node-action
wrappers forward existing script parameters and execute the original action once.
They record the reached line rather than evaluating hidden branches. Tokenized or
alternate-speaker lines are left unrecorded when the converter cannot establish
their displayed text. Maps, door links and untouched resources are preserved; a
completed build verifies every unchanged resource byte-for-byte.

## Memory, performance and limits

Conversation memory uses the existing per-player-character identity and survives
service restarts. Spawned blueprint instances receive separate stored identities;
respawned creatures do not inherit a previous instance's personal conversations.
The original spawn, faction, combat and quest handlers remain installed.

Characters bind when interacted with, rather than adding a whole world to a
heartbeat scan. The existing bridge limit is **32 concurrent bound characters**.
Player interactions can reclaim idle background bindings immediately. Active
conversations, AI work, trades, combat, errands, recruited companions and
administrator bindings stay protected. Fair background rotation and a bounded
waiting queue share capacity across player areas. Native dialogue remains
available. **NPC Capacity** on the dashboard shows occupied slots and waiting
requests, with editable reserve, area cap and timing controls. See
[NPC capacity](NPC-CAPACITY.md) for defaults and bridge upgrade instructions.

The converter supports **1 GB module uploads, 5,000 enabled profiles per conversion
and 10,000 stored NPC profiles**, including spawned instances. Portable backups
retain their 32 MB size limit. Analysis has separate budgets and
reports incomplete inspection; do not treat a partial inventory as full coverage.

JSON backups include imported profile policies and conversation memory. Back up
`data/module-imports/` separately for source modules, evidence, reviews and exports.
Old backups without import policies restore imported AI to an unverified state;
reapply the reviewed profiles before using the converted module. Game campaign
database backups remain the server administrator's responsibility.

Rollback: during maintenance, restore the original module and the bridge files
from before deployment. Existing quest scripts and campaign data were never
rewritten by conversion. Saved imported profiles can remain inactive for review.

## Authored PW test world

[Briarford Watch](PW-CONVERSION-TEST-WORLD.md) provides two connected areas,
six characters, a native quest, a stocked merchant and a respawning opponent.
Its builder produces source-backed and compiled-only originals plus converted
copies, with a multiplayer acceptance checklist. Use this isolated fixture to
check native quest preservation, dialogue memory and the three conversation modes
before converting an existing persistent world.
