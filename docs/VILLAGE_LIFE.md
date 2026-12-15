# Village Life

For noticeable ambience during short visits, choose **Lively** under **Controlled
Actions → Village Life by area** and raise that area's hourly cap as needed (up to
150). Nearby residents can chat without first walking. The first
attempt is scheduled 2–3 seconds after eligible NPCs are connected, followed by an
area-wide pause of at least 18 seconds. There is one ambient exchange at a time,
at least 4 seconds between starts across areas, and at most 300 attempts per hour
across the server. Hearing-range player counts are checked before generation and
before each line, so ambient replies are discarded when listeners leave. Existing
individual conversation permissions, combat, native duties and player dialogue
still take priority. Lively speakers wait at least one minute between automatic
conversation starts, regardless of partner. Both participants get a 30-second
break, and the same pair waits a minute even if the other NPC initiates. Among
eligible speakers, those who have waited longest to start get priority; quieter
partners are preferred. Travelling and slot rotation do not reset these timers.
Player-requested exchanges use their existing rules. These are minimum delays;
enrollment, provider latency and
request budgets can make exchanges less frequent.

Most conversations last two short lines. After the second line, the opener has
a one-in-five chance to add a closing remark if no player or familiar is waiting
and the request budget can still cover another pair. This costs one extra dialogue
turn. A third line never starts another exchange or resets the timers.

Residents can pick up a detail from their last ten delivered lines together.
They can recognize a name after an introduction or repeated two-way conversation.
Before then, a gesture such as `*smiles at Tomas*` can show who is listening.
The service reuses saved dialogue and needs no separate AI call to track familiarity.
Private party discussions stay with that player's party.

The dashboard also offers [area activity controls](PW-NPC-IMPROVEMENTS.md#village-life),
including quiet pacing, conversation caps and optional setup for converted NPCs.
With the updated bridge, opted-in areas enroll nearby converted residents without
requiring a player conversation first. Lively enrollment uses stationary chatter
and consumes no saved home locations. Other activity levels capture a home when
available, falling back to stationary chatter if the 100-location limit is reached. Recruited NPCs stay with their party and
can exchange occasional stationary remarks under the same area limits; village
wandering never replaces their party orders.

Village Life is an optional idle routine, disabled by default. It does not manage
an economy, inventory, combat, or occupation schedules.

1. In Controlled Actions, select an NPC and enable controlled actions.
2. Choose a saved **Home location**. Use the existing DM location capture controls
   to record one if needed. The home stays fixed across server restarts. For
   stationary chatter, leave Home blank, enable Nearby talk/receive permissions,
   and enable imported routines for the area instead.
3. Enable **Village Life**, choose a 2–12 metre radius, and select an activity level.
4. Save permissions and leave the NPC in AUTO.

Quiet selects an activity every 120–240 seconds; Normal every 60–120; Lively every
30–60. Startup has a random 15–45 second delay. Idle breaks are intentional.
The NPC may walk locally, stand quietly, use an approved chair, wave to a nearby
player, visit a willing NPC, or return home after several activities. Wandering
uses normal game pathfinding, never teleportation. Failed activities back off.

Greetings are nonverbal waves, not LLM requests. Each NPC waits at least five
minutes between attempts, and each player has a two-minute village-wide greeting
cooldown. Visits require the existing Nearby talk/receive permissions and use the
same short exchanges. Conversations can incur LLM usage. Movement, resting and
waves do not. Disable visits for a routine with no LLM calls.
Chairs require the existing approved chair tags; otherwise resting means standing.

Player conversations, DM possession, pause mode, combat, patrol duties and
encounters take priority. Actions check the home-area boundary in game, including
visits and seating. NPCs do not transition areas or follow players. If moved out
of their village boundary, they wait for DM intervention or an explicit return-home
instruction. The routine does not move them back across arbitrary terrain.

**Stop current action** halts the routine too. Save permissions again to resume.
Runtime timers and pending jobs are not replayed after restart. Live status appears
under Village Life in Controlled Actions. New scripts require a server restart.

The first activity is a walk. Completed walks alternate with a rest, greeting,
seat or visit; the next activity after a rest is another walk. Failed movement
backs off before retrying. Home locations must be near the NPC when enabling.

Testing pace uses 5-second activity intervals and a 20-second visit cooldown,
favouring available visits between walks. An idle recipient waits for an
approaching NPC visitor rather than wandering away. Conversations remain limited
to three lines and subject to the existing request budget and player interruptions.
Testing increases LLM usage; use the slower paces for normal play.

Village social visits may discuss interests, opinions and information from permitted
lore and memories. Five-second Testing pauses start after an action completes. Movement and LLM
response time are additional. Failed actions retain a longer retry backoff.

Recruited party members can also exchange stationary remarks in opted-in areas.
Their topics include the shared player's reached quest journal, visible surroundings
and their own personal backgrounds. Delivered conversation is remembered separately
for each player's party, allowing familiarity and friendships to develop over time.
See [Party conversations and familiarity](PW-NPC-IMPROVEMENTS.md#party-conversations-and-familiarity)
for context requirements, memory boundaries and familiar visits.
