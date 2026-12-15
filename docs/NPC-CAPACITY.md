# NPC capacity

Open **NPC Capacity** in the dashboard. Role Weaver keeps **32 active world NPC
slots**. The limit applies across the server, not separately to each area. Saved
profiles, memories and relationships do not occupy slots. Player familiars and
summons use the separate companion channel. Recruited world NPCs use normal slots.

## Settings

| Control | Default | Behaviour |
| --- | --- | --- |
| Reserved slots | 4 | Background enrolment stops at 28 occupied slots. Direct player interactions may use all 32. |
| Background NPCs per area | 4 | Caps automatically enrolled residents in each area instance. |
| Distant idle time | 30 seconds | Eligible imported NPCs release their bindings after this idle time when their area is empty. |
| Background rotation | 60 seconds | Idle background residents release their slots, then cool down for half this interval. Protected activity can extend a binding. |
| Conversation wait | 20 seconds | Maximum wait for a protected slot to become available. |
| Background enrolment | On | Works only in Village Life areas explicitly enabled for imported NPCs. Turning this off does not disable direct conversations. |

Background activation follows **Conversation settings → Hearing range**, up to
20 metres, with the existing visibility checks. The per-area cap still limits how
many residents can be active. Increasing that cap can require a longer rotation
interval so residents have time to join and speak before yielding their slots.

Save applies to the running game after bridge confirmation. The page distinguishes
applied, pending, offline and bridge-update-required states. Settings persist and
are included in portable backups. Unsaved edits survive status refreshes.

## Player priority and protection

Clicking **Talk freely with AI**, or addressing an unambiguous nearby converted NPC
by name, can reclaim an idle background slot immediately. Older idle direct
bindings are the next choice. Active native/AI conversations, pending AI work,
open native stores, combat, running actions, recruited companions and
administrator bindings are protected. Paused or DM-controlled NPCs are not
automatically resumed or removed. Protected bindings can fill the whole pool.

If no slot can be released, up to 32 players can wait, one request per player.
Eligible waiting requests are served in arrival order. The player must remain
nearby and close the dialogue menu. Walking away, entering combat, disconnecting,
switching the NPC to original dialogue or typing `/rw end` cancels the request.
On admission, a message asks the player to say their question again. Unanswered
chat is not stored for automatic replay. Native quest dialogue remains available.

Releasing a slot leaves the creature, equipment, native scripts and conversion
identity intact. Saved memories and relationships stay in the service. The
dashboard shows each occupied slot, its area, allocation type and protection
reason. Waiting rows show the target NPC and remaining time, without player IDs.

## Performance and upgrades

Background selection rotates between players, admits at most one resident per
area per pass and at most four overall every ten ticks. It checks bounded nearby
candidates and the 32-slot table, never the world's full creature population.
Inventory and merchant refreshes are staggered across NPCs. Idle refreshes run
less often, and inventory/stock are captured again when a player asks a question.
Provider request limits remain independent of slot capacity.

The game schedules the next one-second heartbeat before it starts player and
NPC updates. Each actor runs in a separate callback with its own NWScript
instruction budget. If one update exceeds the limit, other NPCs and the next
heartbeat can still run. A travelling NPC refreshes its view on changing areas.
The bridge processes up to 16 commands per heartbeat in four batches, then
checks which slots can be reassigned.

These changes are shared by **all PW conversions**, with no dependence on a
particular world's module. Existing converted modules need their generated
conversation wrappers and Role Weaver bridge scripts rebuilt with the updated
Addon. Review and deploy that update while players are disconnected. Updating
the Python service alone cannot replace already compiled game scripts. After
the bridge upgrade, capacity settings can be changed without another restart.

For multiplayer acceptance, fill capacity across two occupied areas, keep one
NPC trading and another answering a player, then request a third conversation.
Check that idle background NPCs yield first, protected work continues, waiting
requests expire/cancel correctly, and reactivated NPCs remember previous chats.
