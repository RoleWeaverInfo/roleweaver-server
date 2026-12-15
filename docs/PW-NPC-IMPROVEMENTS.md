# NPCs and companions in converted worlds

These features are part of the shared Server Addon. Install the matching bridge
scripts and restart the game server when upgrading; a dashboard update alone does
not update scripts already loaded by NWN.

## Finding NPCs

In **NPCs**, choose an **Area** and optionally search by name or profile ID.
Connected creatures use their current area. Disconnected imported profiles use
their source assignment; this does not prove the creature is currently spawned.
**Unlocated / templates** includes profiles without a known assignment.

## How NPCs remember people

Introduce yourself in character. For example, say **“Call me Raven.”** The NPC
can recognise you on later visits, even when your introduction has dropped out
of recent chat. You can give a different alias later. An NPC can recognise an
old travelling companion without knowing their name. It cannot read a nameplate.

Role Weaver keeps the most recent 16 messages in the usual player conversation
and adds a short reminder when relevant. The first conversation after upgrading
can recover details from retained history for that pair. There is no bulk AI
job. The addon picks short excerpts locally, so memory adds a small amount of
context to a normal request and makes no extra provider call.

- Confirmed party travel adds up to five recent area names for that companion
  and leader. A proposed invitation alone establishes nothing.
- Each conversation can keep a name, a count of previous exchanges and up to
  18 short excerpts about promises, personal details, feelings or adventures.
  At most four excerpts go into a direct reply and two into NPC chatter.
  Recognition of introductions and themes works best with English phrasing.
  It can miss details. Use a DM note for something an NPC must remember.
- Earlier statements are recollections. Current quest stages, transactions,
  ownership and action permissions still come from the game. An old order
  cannot trigger a new action.
- The NPC and character must have the same saved identities. A new character,
  a renamed character or a different NPC spawned from the same template can
  have a separate history. Familiar owners, visitors, public NPC conversations
  and party conversations have separate records. Party chatter keeps its own
  history for each leader and pair.
- Automatic memory survives dismissal, death, server restarts and trimming
  of old chat. It is included in new backups. An older backup can recover
  only the conversations and notes it still contains.

In **Knowledge**, select the NPC and a conversation under **Player context**.
**Remembered together** shows the learned details for that pair. Use
**Clear automatic memory** and confirm to discard them. The recent transcript,
DM notes and older backups remain. Clearing prevents old lines from rebuilding
the automatic record. Future conversations and party travel can teach it again.

This update runs in the Server Addon. Worlds already running the party-aware
bridge need no new module or game scripts for memory.

## Clothing

After binding, dynamic humanoids with no chest-slot equipment first try their
existing carried armour, then ordinary clothing. Existing equipped gear, static
creature appearances, player-owned companions, combatants and possessed creatures
are left alone. This runs once, not on every heartbeat. Fallback clothing is
not free loot and adds no magical bonuses or weapons.

Set the creature integer local `rw_allow_unclothed=1` for an intentional appearance,
or its string local `rw_clothing_resref` to a suitable clothing blueprint. Fix any
missing native equipment resources as well: fallback clothing does not recreate
the world's intended weapons or loot tables.

## Recruitable companions

On the **NPCs** dashboard, open a Role Weaver NPC, check **Recruitable companion**
and select **Save profile and direction**. The option starts off. Use the personality
and guidance fields to describe why the NPC might agree or refuse. For example,
“Happy to travel with anyone helping the refugees. Declines while on watch.”

1. Enable companion AI on the server and use a configured AI provider. Spawn the
   character with **Spawn at DM** if needed, then choose **Resume AI**.
2. As a player, stand within five metres in sight of the idle NPC, outside combat.
   Click the character and ask in **Talk**, “Would you join our party?”
3. If the NPC agrees, choose **Recruit** in the private invitation within 30 seconds.
   Choose **Cancel** or close it to leave the party unchanged. Only the player who
   received the invitation can confirm it. Wait for the game to confirm the change.
4. To part ways, the recruiting player can say “You can leave our party now”
   and choose **Dismiss**. Switching off recruitment blocks new hires and leaves
   the current one in the party until dismissed.

This uses NWN's henchman slots and the world's existing limit. Asking someone to
follow briefly is a separate request. Recruitment works for temporary and
persistent Role Weaver spawns outside encounters. Patrols pause while recruited.
The saved profile keeps the permission across restarts. Imported or manually
bound world characters keep their own recruitment dialogue.

If you disconnect, log back in with the **same character and account** within
about ten minutes. Allow a few seconds for the world to restore its own party
members. Role Weaver then reattaches your existing recruits, including their
gear, when there is room and you are out of combat. Check your party portraits
for confirmation. If the party is full, make room before the reservation expires.
Recruits who time out return to their original homes.

This reservation lasts 600 game bridge updates and ends on a server restart.
It uses the character's persistent UUID and account in the running game.
A new character with the same name cannot claim a reservation. Intentional
dismissal ends recruitment immediately.

**Updating an existing world** requires both the updated service and a rebuilt game
bridge. Include `rw_party` and both compiled handlers (`rw_party_evt` and
`rw_party_death`). Rebuild `rw_cp_event` for disconnect handling and `rw_tick`
for roster checks along with the other bridge entry points, including any custom
chat wrapper. An older bridge cannot issue invitations. No additional AI call
is needed to confirm one.

When your character dies, your recruits stay with you while you wait for help.
The world's usual rules determine whether an ally can revive you. Being raised
in place keeps your party together.

- Disconnect while dead and your recruits return to their original homes.
- Choose **Respawn** and companions who travel with you stay in the party.
  The bridge gives each recruit about eight seconds after you revive to reach
  your area and get within 30 metres. Those left behind return home.

You can recruit them again there. They keep their inventory and current health.
Other players' recruits, summons, familiars and the world's own scripted
henchmen follow their usual rules. Ordinary dismissal leaves the NPC in place.

Persistent spawns save their home separately from their
current location. Older placements use their last saved location as home
on first load. The bridge observes the player death and Respawn
button events and leaves the world's own death and respawn scripts in charge.
Rebuild `rw_init` and the bridge handlers so both events are registered.

## Companion quests and equipment

Ask an AI companion about your current objectives or what to try next. The shared
story-context hook now also serves familiars. A world adapter must supply only the
speaking owner's reached journal entries. The Frozen North adapter reads native
per-character SQL quest state when a message arrives, includes only the exact
reached entry, and bounds context size. Missing context means unknown; it does not
grant knowledge of future objectives or secret quest definitions. Other worlds
need an adapter for their own quest storage.

For an AI-enabled recruited henchman, ask **“Show me your inventory”** or
**“Let me change your equipment.”** The reply can open NWN's native associate
inventory panel. Use its normal transfer and equipment controls. The bridge
rechecks ownership, distance, current conversation and combat state before opening.
Native item restrictions still apply. Familiar satchels remain available for
familiars. Administrators can disable a henchman's inventory opening with the
integer local `rw_party_inventory_disabled=1`.

### Party orders

Address an active companion by name or select them for conversation. The
current party leader can ask a recruited NPC for help, including native
henchmen with Role Weaver conversations. Other players can still chat.

- **“Pick the lock on that chest.”** Leaves it closed. **“Open the chest”**
  attempts the lock if necessary, then opens it and reports eligible contents.
  Follow with **“Bring me the potion”** or **“Pick up that book.”**
- **“Disarm the trap on the chest.”** This singles out the chest even
  beside a floor trap. Your companion can use your discovery or try Search
  if the trap is still hidden. Ask **“Pick the lock”** and **“Open it”**
  to continue with the same nearby chest. Use **“Disarm the floor trap”**
  for a detected ground trap. Use **“Open the door”** separately. The companion needs the relevant
  skills and can fail. Ordinary locks can use thieves' tools. Key-only locks,
  plot objects and area transitions are excluded. For scripted treasure,
  stand next to the chest so NWN can run the normal player interaction.
  Some scripts still require you to click it.
- **“How many healing potions do you carry?”** and **“What spells have you
  got left?”** use a fresh, bounded view of that companion's usable gear and
  spellbook. Spontaneous casters share uses by spell level. Spent slots require
  normal rest or preparation. A request never grants a spell or replenishes uses.
- **“Heal me”** prefers a kit outside combat, then a healing spell. **“Cast
  Cure Light Wounds on Bim”** requests a particular spell. Potions are for
  the drinker. Use the inventory panel to take a potion for yourself.
- **“Cast Magic Missile on the skeleton.”** Choose a visible, unambiguous
  enemy creature. Harmful spells cannot be ordered against a player or
  another player's companion. Friendly targets must be in the party. In combat,
  give an explicit order with the target's name. Only a matching available
  action can run, without waiting for a conversational reply.

The server and compiled game bridge must both be updated. The same checks
apply to converted worlds and Role Weaver spawns. See [companion settings](COMPANIONS.md)
for radius, container tags and the `companion_inventory.field_orders` switch.

The party leader can also ask an AI recruit to use an item it carries. Try
“Drink a healing potion” or “Use your potion of speed.” Automatic healing,
remedies and combat buffs are enabled by default. Other NPCs can choose
whether to agree to requests. See [Personal item use](INVENTORY_TASKS.md#personal-item-use)
for permissions, cooldowns and supported powers.

Use the world's original dialogue choices for scripted recruitment, quest
acceptance and rewards.

## Talking to another player's companion

Nearby players can address an enabled familiar by its full or unambiguous name in
Talk, then continue nearby conversation. Use `/rw end` or say goodbye to finish.
Owners' pending replies and directed errands take priority. Public visitors get
their own conversation history and no owner quest context, private memories,
inventory permissions or commands. Recruited AI NPCs use the existing per-player
NPC conversation system. Server administrators can set
`companion_public_conversations=false` in their configuration to disable familiar
visitor conversations.

## Village Life

Open **Controlled Actions → Village Life by area**. Choose Quiet, Normal, Lively,
Off, or inherit each NPC's setting. The optional converted-NPC switch captures a
home position and enables short nearby visits. In enabled areas, the updated
bridge connects nearby converted residents automatically, without requiring a
player to click each one first. Enrollment is limited to four residents per
ten-second pass and leaves four of the 32 NPC slots for player conversations.
It preserves existing individual permissions. Automatic home capture shares the
existing 100-destination limit.

Newly connected recruited NPCs receive conversation permissions by default,
without a home anchor or automatic wandering. Existing saved permissions remain
unchanged. In opted-in areas, party members can exchange brief stationary remarks
with nearby AI NPCs using the same area budget. Following, combat, player dialogue
and DM control still take priority. Disable **Talk** or **Receive conversations**
per NPC, or set the area to Off to stop ambient chatter.

For a directed exchange, try “Ask Bim how he is doing” or “Please speak with Bim.”
The approved visit carries the requested topic to the speaker; the recipient
receives the spoken question, not the player's private history. Familiars use
their existing bounded ask-and-report visits. Simply speaking another NPC's name
in an AI reply does not trigger recursive conversations. These changes require
both the updated service and a rebuilt game bridge/module.

Quiet allows at least five minutes between social attempts in an area; Normal
uses three minutes and Lively eighteen seconds. The default area cap is six attempted
conversations per hour, with a server-wide ceiling of 300 and at least four
seconds between starts across areas. NPCs can continue a previous conversation
from their shared history. Most exchanges last two short lines. An occasional
third line lets the first speaker respond when the server has capacity.
The normal request budgets apply. Failed attempts count too.
Runtime counters reset on service restart. Player conversations, combat and DM
control take priority. The service checks fresh engine-reported player hearing
range for both speakers before ambient generation and again before each line.
If the audience leaves, undelivered lines are discarded without conversation replay.
Walking, resting and waves do not call an LLM.

In Lively areas, eligible residents can start a stationary exchange after an initial
2–3 second wait, without first completing a walk. Automatic NPC enrollment and
provider response time add to that delay. Later exchanges share the eighteen-second
area cooldown and the saved hourly cap (up to 150). Empty areas do not generate
ambient conversations. Recruited companions can participate without changing their
following orders. Directed errands and scripted patrol check-ins remain independent
of this ambient audience requirement. Automatic Lively chatter allows the same
speaker to initiate again after one minute, even with a different partner. Both
participants get a 30-second break and the same pair cannot reverse roles to skip
the one-minute pair cooldown. Eligible NPCs who last initiated longest ago get
priority, with quieter partners preferred; this avoids native heartbeat order
letting a companion dominate. Travel and slot rotation retain the recent-turn
history. Directed player requests retain their existing rules. Lively imported residents do not
consume saved home locations. Other activity levels use stationary chatter when
the navigation-location list is full, keeping the 100-location limit for movement.

### Party conversations and familiarity

Recruited AI companions following the same player can discuss a reached quest,
comment on visible surroundings, or share a small detail of their own established
background. Topics rotate between exchanges. Their current journal is requested
only when an exchange starts and checked again before each line is delivered.
The Frozen North adapter supplies this information. Other worlds need a
read-only story-context adapter. Progression remains under the original scripts.

Both speakers remember delivered lines in a persistent conversation history scoped
to that player's party. They can refer back to shared interests, personal stories
and disagreements, allowing friendship to develop through conversation. Familiarity
does not force affection or change factions, loyalty, stats or quest outcomes.
Private player conversations, another companion's unspoken biography and later
quest stages are not shared. History uses the normal bounded message retention
and portable backups. Dismissal or an ownership change cancels pending party speech.

Familiars also remember these shared exchanges when sent to speak with a recruited
companion. Automatic stationary party banter currently uses recruited AI NPCs.
The existing area frequency settings and request limits still apply, with no extra
LLM request for relationship tracking.

All generated chat is instructed to sound spoken, without semicolons or double
dashes. Final speech cleanup also replaces those marks and typographic dashes.
Ordinary hyphens in words and player-authored chat are preserved.

## Claude

Choose **Anthropic Claude** in **LLM Settings**, add your own API key, fetch models,
test the connection and save. Keys are stored separately from other providers and
excluded from portable backups. NPC replies, companion replies, authoring requests
and AI safeguard reviews share the provider adapter, usage tracking and existing
validation. Claude requires its own API access; no key is supplied with the Addon.

## Playtest checklist

- Recruit two NPCs, move into another area and let their owner die.
  Check both NPCs at their original positions, their equipment and a fresh
  invitation. A second player's recruit should still be following them.
  Dismiss a recruit normally and confirm it stays where dismissed.

- Enable recruitment on a new spawn and ask it to join. Cancel once, then accept.
  Verify one new henchman, travel and inventory access. Have a second player try
  to hire or dismiss the same NPC. Turn recruitment off, dismiss as the original
  leader and check that a fresh invitation is unavailable.

- Check clothing on Academy residents and that original gear is retained.
- Recruit Bim through his original dialogue, then ask about a reached quest and
  request his inventory. Test transfers, equipment changes, dismissal and distance.
- Summon a familiar and ask about the same quest before and after native progress.
- Use a second player to speak to the familiar by name. Verify social replies,
  private quest boundaries and refusal of inventory/owner commands.
- Observe Quiet Village Life, interrupt it with player conversation, then set the
  area to Off and confirm routines stop.
- Test Claude with your own key before making it the active provider.

Automated tests and native fixtures do not replace a two-player playtest of the
client inventory UI and dialogue behavior.
