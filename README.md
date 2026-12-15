# Role Weaver Server Add-on

A Linux service connecting AI NPCs, an AI DM encounter assistant and cached
world-text translation to **Neverwinter Nights: Enhanced Edition servers running
NWNX:EE**. It runs alongside your game server. Server owners and DMs use its browser
dashboard; players interact through the normal NWN:EE client.

**Version 1.2.0** adds [recruitable adventurers, party orders and lasting NPC
memories](docs/PW-NPC-IMPROVEMENTS.md). Companions can use their own supplies,
attempt locks and traps, and stay with fallen players while they wait for help.
The game bridge splits work across smaller jobs on busy servers.

Use [Module Conversion](docs/MODULE-CONVERSION.md) to test a copy of your world.
[World settings](docs/WORLD-SETTINGS.md) explains how to keep custom loot, quests
and stores under your existing scripts. Upgrade the service and game bridge together.

## Choose a download

| Package | Purpose | Instructions |
| --- | --- | --- |
| [RoleWeaver-Server-Addon-1.2.0.tar.gz](https://github.com/RoleWeaverInfo/roleweaver-server/releases/download/v1.2.0/RoleWeaver-Server-Addon-1.2.0.tar.gz) | Install directly on an existing Linux NWN/NWNX host | [Server add-on setup](START_ADDON.md) |
| [RoleWeaver-Remote-Installer-1.2.0.zip](https://github.com/RoleWeaverInfo/roleweaver-server/releases/download/v1.2.0/RoleWeaver-Remote-Installer-1.2.0.zip) | Configure the Linux host from Windows with the bundled Add-on | `README.txt` inside the ZIP |
| [RoleWeaver-Demo-1.2.0.tar.gz](https://github.com/RoleWeaverInfo/roleweaver-server/releases/download/v1.2.0/RoleWeaver-Demo-1.2.0.tar.gz) | Explore the editable Linux demo | [Demo setup](START_DEMO.md) |

[All 1.2.0 downloads and checksums](https://github.com/RoleWeaverInfo/roleweaver-server/releases/tag/v1.2.0)

On Linux, extract the archive and follow **START_HERE.md**. Run **bash setup.sh**
for terminal setup or **bash setup.sh gui** for guided server setup. On Windows,
extract the entire ZIP and follow **README.txt** to connect over SSH.

The demo includes Crown Hall, forest robbery and cave hostage encounters, the
caravan investigation, Royal Guide, merchants and authored character lore.
Fresh instances contain no previous conversations, memories, player profiles or
translation cache. Developer installation databases are never shipped.

The reference environment is **Ubuntu 24.04 x86-64 / Python 3.12**.
NWN dedicated-server files, matching NWNX plugins/headers, Redis and a compiler
are separate dependencies. Guides cover installation and reuse of existing folders.
This is not a native Windows server package; players use their usual NWN:EE client.

## Features

- **Module Conversion** reads an existing module, with optional NWScript source.
  Review the default non-hostile dialogue filter, edit profiles, then choose Original,
  Both or AI conversations where safe. NPCs can remember reached dialogue and open
  supported native stores. Scripted choices still control quest rewards.
  [Conversion guide](docs/MODULE-CONVERSION.md) · [Briarford Watch test project](docs/PW-CONVERSION-TEST-WORLD.md)
- **Village Life** lets nearby players overhear residents continuing earlier conversations.
  DMs can set each area's pace and hourly limit. [Chatter settings](docs/VILLAGE_LIFE.md)
- **Party support** lets DMs mark Role Weaver spawns as [recruitable companions](docs/PW-NPC-IMPROVEMENTS.md#recruitable-companions).
  Players can invite them in Talk and confirm in game. Other features include
  familiar AI on summon, conversations with nearby players,
  inventory access for supported recruits and journal context from world-specific adapters.
  [Player commands](docs/COMMANDS.md) · [LLM settings](docs/LLM_SETTINGS.md)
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

- [Documentation index](docs/README.md), [release notes](docs/releases/1.2.0.md)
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

Source is under the
[MIT license](LICENSE); [asset/third-party notes](THIRD_PARTY_NOTICES.md) apply
separately. Historical documentation remains available through Git history and tags.
