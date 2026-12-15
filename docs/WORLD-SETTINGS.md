# Adapting Role Weaver to your world

The Server Add-on runs alongside an NWN:EE persistent world using NWNX:EE.
The shared bridge works with ordinary NWN objects. Your module supplies any rules
for private loot, journals, special merchants or custom party systems.
Crownbridge is an optional example. It does not replace your live module.

## Choose a chest policy

Edit the existing `companion_inventory` section in the instance's `config.json`.
Keep your other settings. Restart the service and allow the updated bridge to
receive its configuration. A bridge from a previous release needs to be rebuilt
first. Start with **off** on a world with custom storage until you have tested
a few examples.

| `container_access` | Effect on recruits and familiar errands |
| --- | --- |
| `standard` (default) | With field orders on and an empty tag list, allow ordinary usable chests. A nonempty list limits access to matching tags. |
| `tagged` | Only allow listed tags. An empty list permits no chests. |
| `off` | Block chest interactions, including registered personal loot. Other field orders such as healing and opening ordinary doors remain available. |

An ordinary chest has inventory, is not plot protected and has no OnOpen,
OnUsed or OnInventoryDisturbed script. A tag never bypasses these checks.
When upgrading, check previously tagged chests with event handlers. They no
longer qualify for direct inventory access on the strength of a tag alone.
Keep housing, bank, crafting and quest objects outside the list. To exclude
a specific object, set its integer local `rw_no_companion` to 1. Use up to 30
exact, case-sensitive tags. A tag shared by several objects covers every match.

This example allows ordinary supply crates and a personal cache that uses a
reviewed `my_loot` script. Replace the example names with your own.

```json
{
  "companion_inventory": {
    "enabled": true,
    "field_orders": true,
    "radius": 20,
    "max_value": 10000,
    "container_access": "tagged",
    "containers": ["SupplyCrate", "PersonalCache"],
    "personal_loot_handlers": ["my_loot"]
  }
}
```

For standard chests, leave `personal_loot_handlers` empty. Invalid policy
settings disable inventory actions. Turning off `field_orders` disables recruit
field orders and restores familiar errands limited to approved tags.
See [companion permissions](COMPANIONS.md) and [personal item use](INVENTORY_TASKS.md)
for separate abilities and player preferences.

## Keep per-player loot under module control

Only register a handler if a nearby player normally interacts with that
placeable to receive loot. Use up to 30 distinct script resrefs of 1–16 ASCII
letters, digits or underscores, without extensions. Check both **OnUsed** and
**OnOpen**, including handlers swapped in after unlocking. Every nonempty
handler on those two events must be approved. Without a tag list this
approval can cover every usable object with that handler, including a plot
placeable. Avoid shared quest, puzzle and key scripts.

Existing modules can still set the integer module local
`rw_party_use_my_loot` to 1 for `my_loot`. This independently grants the same
approval. Remove that local as well as the config entry to revoke it, or use
`off` to block all chest access.

A recruit can attempt skill checks. For a personal cache the idle leader must
be in sight and within two metres to trigger the normal player interaction.
The world decides whether to grant anything. Companions cannot inspect or
fetch private rewards. A custom UI or script may still require a player click.
If your world grants loot through another mechanism, leave that chest excluded.

## Connect journals and shops

- Keep native quest dialogue available using **Both** during [conversion](MODULE-CONVERSION.md).
  An NPC's recollections help conversation. Only the world confirms quest stages.
- To share progress from a custom journal, set the module string
  `rw_story_context_hook` to your read-only script resref. The bridge runs it
  on the module, supplying `rw_story_pc`, `rw_story_npc` and the turn token
  `rw_story_event`. Return a JSON object in `rw_story_context` before the
  script ends. Use protocol 1, echo the token as `token`, set `read_only_quests`
  to true and supply only reached `quests` for the authorised character.
  Keep the payload within 15,000 characters. Omit private progress for visitors.
  With no hook, custom journal state is unavailable to the AI.
- Check shop eligibility, discounts and stock changes with a real character.
  Keep conditional shops on their native dialogue until a world-specific
  integration can preserve those checks. Imported henchmen also keep their
  native hiring rules. The recruitable setting applies to Role Weaver spawns.

## Upgrade and test on a copy

1. Back up the module, bridge wrappers, configuration and Role Weaver instance
   data. Use a separate world ID, Redis prefix and database for testing.
2. Follow [existing-server setup](../START_ADDON.md). Update the service and
   rebuild the complete bridge with matching NWNX headers. Merge your event
   hooks, including load, chat and disconnect. Include `rw_init`, `rw_cp_event`,
   `rw_party_evt`, `rw_party_death` and `rw_tick`. Keep native death and respawn
   scripts. Rebuild converted copies before switching the live module.
3. Restart the test server. Verify the bridge, native quests, shops and
   recruitment. Check a normal chest, an excluded chest, and a locked or
   trapped one. Compare an approved personal cache with a normal player click
   using two different characters. Confirm their rewards and cooldowns stay
   separate, including repeat attempts.
4. Disconnect and reconnect with the same living character. Test revival in
   place, then respawn and check any stragglers return home. A server restart
   ends the short reconnect reservation. Persistent NPC memories use saved
   identities and survive restarts.
5. If a check fails, keep the live installation unchanged. For a rollback,
   restore the matching module, scripts, service, configuration and data together.
