# Role Weaver Server Add-on

A Linux service connecting AI NPCs, an AI DM encounter assistant and cached
world-text translation to **Neverwinter Nights: Enhanced Edition servers running
NWNX:EE**. It runs alongside your game server. Server owners and DMs use its browser
dashboard; players interact through the normal NWN:EE client.

The development branch adds [NPC and companion improvements](docs/PW-NPC-IMPROVEMENTS.md):
area filtering, clothing fallback, player-visible quest context, recruited companion
inventory, public companion conversations, quiet Village Life and Claude API support.

## Choose a download

**Version 1.0.1** — the coordinated Server Add-on and Windows remote-installer update.
The existing editable demo remains available from the 1.0.0 release.

| Package | Purpose | Instructions |
| --- | --- | --- |
| [RoleWeaver-Server-Addon-1.0.1.tar.gz](https://github.com/RoleWeaverInfo/roleweaver-server/releases/download/v1.0.1/RoleWeaver-Server-Addon-1.0.1.tar.gz) | Install directly on an existing Linux NWN/NWNX host | [Server add-on setup](START_ADDON.md) |
| [RoleWeaver-Remote-Installer-1.0.1.zip](https://github.com/RoleWeaverInfo/roleweaver-server/releases/download/v1.0.1/RoleWeaver-Remote-Installer-1.0.1.zip) | Configure the Linux host remotely from Windows; includes the matching add-on archive | `README.txt` inside the ZIP |
| [RoleWeaver-Demo-1.0.0.tar.gz](https://github.com/RoleWeaverInfo/roleweaver-server/releases/download/v1.0.0/RoleWeaver-Demo-1.0.0.tar.gz) | Explore the editable Linux demo | [Demo setup](START_DEMO.md) |

Each download has its own **START_HERE.md** and **`bash setup.sh`** launcher.
The Server Add-on also includes a localhost graphical installer: run
**`bash setup.sh gui`** on Linux and use its printed SSH-tunnel URL from Windows.
The demo includes Crown Hall, forest robbery and cave hostage encounters, the
caravan investigation, Royal Guide, merchants and authored character lore.
Fresh instances contain no previous conversations, memories, player profiles or
translation cache. Developer installation databases are never shipped.

The reference environment is **Ubuntu 24.04 x86-64 / Python 3.12**.
NWN dedicated-server files, matching NWNX plugins/headers, Redis and a compiler
are separate dependencies. Guides cover installation and reuse of existing folders.
This is not a native Windows server package; players use their usual NWN:EE client.

## Features

- **PW module conversion (in development):** import and review existing modules,
  edit NPC profiles, remember reached native dialogue and choose Original, AI or
  Both conversation modes. Verified merchants describe live stock and open their
  original stores on request. Native quests and trading rules remain authoritative.
  [Conversion guide and limits](docs/MODULE-CONVERSION.md).
  The [Briarford Watch test world](docs/PW-CONVERSION-TEST-WORLD.md) includes native
  and compiled-only import cases, a quest, a merchant and a multiplayer checklist.
  A scoped [Frozen North Academy or city conversion](docs/MODULE-CONVERSION.md#frozen-north-academy-pilot)
  adds per-player quest awareness, native merchant integration and companion
  conversation support while retaining the world's original quest scripts.

- **AI NPCs:** personalities, persistent memories, scoped lore, perception,
  approved movement, patrols, NPC visits, inventory tasks and assistance.
- **DM control:** pause/resume, possession priority, spawning, movement and persistence.
- **Merchants:** real stock and prices, shop access, configurable haggling and
  game-validated payment/exchange requests.
- **AI DM encounters:** separate live and persistent panels; proposals, stages,
  outcomes, optional social rolls and bounded automated direction. Live scenes
  last until cleanup or module reset; armed persistent scenes can recover after
  restart. Game scripts validate actions and handle combat.
- **Player familiars:** player-controlled chat, commands, remembered identity, inventory/errands
  and visits. Editable personality templates and controls are in [Companions](docs/COMPANIONS.md).
- **Translation:** players choose a language with `/rw language`. Supported world
  text is translated on demand and cached; source changes need a new translation.
  Chat, tells, logs and player names are excluded. Public player descriptions may
  be translated. Independent multiplayer dialogue translation uses the optional
  [native adapter](extensions/nwnx_translation/README.md).
- **Administration:** OpenAI, Gemini, Anthropic Claude and LM Studio; safeguards; knowledge inspection;
  token, latency and estimated-cost monitoring; translation diagnostics; verified
  database recovery; filtered health/support reports.

The dashboard initially uses password **roleweaver**, settable on the server.
Keep it and Redis private; use SSH for remote access. See [Dashboard login](docs/DASHBOARD_LOGIN.md)
and [security/limits](docs/SECURITY_AND_LIMITS.md). Dialogue and translation need a
configured provider or local model. Costs, availability and model behavior vary.

The **NPC Capacity** dashboard manages the shared 32-slot pool across converted worlds.
Player interactions take priority over idle background residents, with protected
activities, fair area rotation and a bounded waiting queue. See [NPC capacity](docs/NPC-CAPACITY.md).

## Documentation and feedback

- [Documentation index](docs/README.md), [release notes](docs/releases/1.0.1.md)
- [Demo walkthrough](demo/PLAYTEST.md), [editing the demo](demo/CUSTOMIZE.md)
- [Guided setup and upgrades](docs/GUIDED_SETUP.md)
- [Developer setup](docs/DEVELOPMENT.md), [architecture](docs/ARCHITECTURE.md), [contributing](CONTRIBUTING.md)
- [Packaging](docs/DISTRIBUTIONS.md), [release checklist](docs/RELEASE_CHECKLIST.md), [roadmap](docs/ROADMAP.md)

Test on a staging copy before integrating a modified persistent world.
Report problems in [GitHub Issues](https://github.com/RoleWeaverInfo/roleweaver-server/issues)
with package/runtime versions, NWN/NWNX build, model and reproduction steps.
Use filtered support reports; do not post databases, keys, raw logs or private
conversations. Separate optional model-evaluation notes are for administrators;
they are not part of the in-game walkthrough.

Application and current Server Add-on version: **1.0.1**. Source is under the
[MIT license](LICENSE); [asset/third-party notes](THIRD_PARTY_NOTICES.md) apply
separately. Historical documentation remains available through Git history and tags.
