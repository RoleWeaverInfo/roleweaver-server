# Role Weaver Server Addon commands

Use **Talk** in game. Close any dialogue window and stand near the character.
To begin, try `Agathos, what can you see?` with your familiar's name.
You can keep talking nearby without repeating the name when follow-ups are enabled.
Nearby players can hear spoken replies.

## Player commands

| Type in Talk | What it does |
| --- | --- |
| `Name, message` or `Name: message` | Address a nearby AI character by name where direct conversation is enabled. |
| `/rw end` | End the current conversation and leave the waiting queue. Saying `bye`, `goodbye` or `farewell` also works. |
| `/rw companion` or `/rw companion help` | Show familiar help. |
| `/rw companion settings` or `/rw companion menu` | Check status and set tone, reply length, follow-ups, movement, inventory, errands and local listening. |
| `/rw companion on` | Turn AI back on for your summoned familiar. |
| `/rw companion off` | Turn AI off for this login, including resummons. |
| `/rw companion <message>` | Speak directly to your familiar without using its name. Replace `<message>` with your words. |
| `/rw companion follow me` | Follow you. The shorter `/rw companion follow` also works. |
| `/rw companion stay here` | Stay in place. You can also use `stay` or `stand your ground` after `/rw companion`. |
| `/rw companion inventory` | Open the familiar satchel exchange. You can also use `show your inventory` or `open exchange` after `/rw companion`. |
| `/rw companion recover` | Retrieve satchel items even if the familiar is dismissed. |
| `/rw companion cancel` | Stop the current errand or visit. |
| `/rw companion reply <message>` | Answer a visiting familiar aloud when it asks you a question. |
| `/rw companion decline` | Decline a visiting familiar's request. |
| `/rw language` | Open language settings on servers with translation support. |
| `/rw dialogue` | Start the translation demo with a nearby supported NPC. |

To invite a [recruitable NPC](PW-NPC-IMPROVEMENTS.md#recruitable-companions),
stand nearby and ask in Talk, “Would you join our party?” If they agree, select
**Recruit**. To part ways, ask “Would you leave the party now?” and select
**Dismiss**. Only the recruiting player can dismiss them this way. You need a
free henchman slot. World-authored companions use their original dialogue.

Standard wizard and sorcerer familiars start with AI on when the server allows it.
Wait for preferences to load after summoning. Combat, possession, an open conversation
or separation can pause AI. Local listening is a separate option and starts off.
For examples of fetch and delivery requests, see the [familiar guide](COMPANIONS.md).

## DM commands

Use the Role Weaver profile ID for `ID`, the in-game object's tag for `TAG` and
the creature blueprint resref for `RESREF`. Pick one of the listed options.

| Type in chat | What it does |
| --- | --- |
| `!rw bind ID TAG` | Bind a creature within 10 metres to a profile. |
| `!rw pause ID` | Pause AI control. |
| `!rw dm ID` | Switch to manual DM control. |
| `!rw resume ID` | Restore AI control after releasing possession. |
| `!rw spawn ID RESREF` | Spawn and bind a creature where Role Weaver manages placements. |
| `!rw name TAG auto`, `preserve` or `translate` | Set the name translation policy for a nearby object. |
| `!rw translate TAG on` or `off` | Set text translation for a nearby item, door or placeable. |
