# After version 1.1

## Release maintenance

Version 1.1 coordinates the Linux Add-on, Windows Remote Installer and editable
Linux demo. Keep conversion compatible with native dialogue and quest scripting.
Extend support for custom stores and journal adapters as owners provide test cases.

Prioritize installation reliability, compatibility with modified worlds, recovery,
bounded LLM usage and clear troubleshooting. Use server-owner feedback and the
[release checklist](RELEASE_CHECKLIST.md) to guide maintenance releases.
Deferred clean-machine, extended multiplayer and real interruption/recovery
checks remain open until performed; a version number does not mark them passed.

## Developer preparation

Keep tagged source available to contributors. Refactor larger Python, browser and
NWScript components incrementally, document interfaces and add extension examples.
A dedicated developer bundle should offer more than the source checkout.

## Further development

Expand the demo after its current examples are reliable. Keep live and persistent
encounters distinct. Additional companion frameworks and translation of custom
journals, quests, boards and menus remain separate integrations because worlds
implement these differently.
