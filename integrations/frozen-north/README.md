# Optional Frozen North adapter

Use these commands from the repository root. The separate build tools and tests are available in the source checkout.

The local Frozen North build tool accepts `--scope world` with
`--npc-filter dialogue_nonhostile` to review the full module, including its supplied templates.
It preserves native resources and repairs eligible database-respawned residents
near players. Frozen North content is supplied separately by the administrator;
no module, seed database or third-party dialogue is included with the Addon.

## Frozen North Academy pilot

`tools/build_frozen_north_test.py` creates a separate `rw_tfn_academy.mod` from an
administrator's matching, built Frozen North checkout. It covers the Academy
lobby and training facility, their residents, Berna's store, Bim and militia
companion blueprints. Original quest scripts, journals, store definitions and
area geometry are retained. Frozen North content and databases are not included
in Server Addon packages.

Pass `--scope city` to include Neverwinter's city districts, gates and attached
dungeons. Scope comes from the built module's area names and the two gate resource
names. In the tested checkout this covers 49 areas, 1,687 placed creatures and 89
reusable blueprints. The default remains `--scope academy`.

The city adapter reviews native merchant variables against the world's numbered
store blueprints and retains its appraisal/restocking function. Native dialogue
still controls quest actions and special services. City profiles use each
creature's own description and unconditional introduction, with animals using
nonverbal behaviour. Hidden dialogue branches are not added to profiles.

Database-restored residents receive the reviewed metadata through area-specific
lookup tables. A bounded nearby check visits occupied areas every five seconds,
without enrolling the whole population in AI or querying quest databases.
Identical conversation handlers share compiled wrappers. Base-game horse
saddlebag dialogue is embedded only after recording and verifying its checksum.
Its original choices and scripts remain intact.

The dashboard's optional **Pilot areas** accepts area resource names such as
`acad_lobby,acad_train`; **Additional spawned NPC blueprints** can include
`hen_bim,militia`. The full evidence report remains available, while profiles are
limited to the selected cast. Matching blueprints activate in the selected areas
or when travelling as a player's companion. A scope alone does not integrate an
arbitrary quest framework or database.

The Frozen North adapter reads the speaking character's persistent quest stage
for each actual AI message and supplies only the current journal entry. Sedos
and Herban can discuss initiation, training and subsequent assignments; companions
can discuss their owner's supplied progress. This does not add background quest
database polling. Native dialogue still accepts quests, recruits companions,
completes objectives and awards rewards. AI chat does not grant those actions.

Berna's reviewed merchant adapter preserves Frozen North's stock, appraisal and
restocking behavior, using the actual initiating customer. Stock questions stay
conversational; asking to browse opens her native store. This is an explicit
integration, not permission to bypass arbitrary conditional shops.

Converted, bound NPCs retain AI access when recruitment or dismissal replaces
their conversation handler; interaction still forwards to the new native
handler. The Academy adapter also attaches reviewed identities to residents
restored from the world's seeded spawn data.

First build Frozen North using its own instructions, then run:

```sh
python tools/build_frozen_north_test.py \
  --repo /srv/tfn-module --output /srv/builds/tfn-academy-01 \
  --compiler /srv/tools/nwnsc --runtime /srv/nwn \
  --includes /srv/nwnx-headers
```

The include folder must contain the matching `nwscript.nss` and NWNX headers.
Frozen North checkouts may contain older NWNX headers. With a current NWNX
runtime, update those headers and recompile the entire original module first;
compiling only Role Weaver's new scripts leaves native world calls incompatible.
The pilot builder rejects compiled scripts containing the legacy NWNX ABI.
Use a fresh output folder after source or bridge changes. `--resume` retries
integration compilation after failure, reusing the verified converted module.
Retain `verification.json`. Install the saved profiles on the corresponding Addon
instance with world ID `frozen_north_test` and Redis prefix
`roleweaver:frozen_north_test`. Use the world's overrides, fresh seeded databases,
matching plugins and separate character storage; keep production data separate.

Test with a new level-one character: accept initiation from Sedos through native
dialogue, then ask her through AI what to do next. Train with Herban and ask again;
the answer should reflect the new stage. Ask Berna about stock and then request
her store. Recruit Bim through his original choices and test AI conversation,
area transitions, dismissal and recruitment again. Compare a second character at
a different stage and test reconnecting before production use.
