# How Vanagear is put together

Written 2026-08-23.

## The premise

Gear swapping in FFXI is a solved problem *for programmers*. LuAshitacast,
Ashitacast, kupocast and miniswap all work, and all of them ask the player to
author a file outside the game. The result is that most players run a stranger's
job file they cannot read.

Vanagear's bet is that the profile is an implementation detail. The player's
interface is the macro bar, which is where they already are. The addon owns the
file; the player owns the gear on their body.

Two things fall out of that bet, and both shaped the code:

1. **Capture, not authoring.** `/vgear save tp` reads the 16 equipped slots and
   writes them down. There is no syntax to get wrong.
2. **Layering, not repetition.** `/vgear save ws.sturmwind over ws` stores only the
   slots that differ from what `ws` already resolves to. Sets stay two lines
   instead of sixteen, so editing one in game with `/vgear set` stays practical.

## Slash command

`/vgear`, aliased `/vanagear` and `/gs`. Ashita gives no warning when two addons
register the same command — the second one simply never fires — and `/vg` is
already Vanaguide's. Anything added here has to be checked against what else the
player is likely to be running.

## Module map

| file | responsibility |
| --- | --- |
| `vanagear.lua` | Ashita event wiring, the session (which profile is loaded), job-change detection |
| `modules/compat.lua` | every call into Ashita. Nothing else touches `AshitaCore` |
| `modules/slots.lua` | slot ids, aliases, the containers gear can be equipped from |
| `modules/profile.lua` | the on-disk document: serialize, read, write, normalize |
| `modules/rules.lua` | pure. event + mode state in, ordered set names out |
| `modules/gear.lua` | bag snapshot, item resolution, diffing, equip packets |
| `modules/engine.lua` | when to swap: action interception, the base tick |
| `modules/commands.lua` | the macro surface |
| `modules/hud.lua` | the optional panel. Reads the same document; owns no state the macros cannot reach |

`compat.lua` exists because this addon cannot be tested in the game it runs in.
Every Ashita call is wrapped in `pcall` and returns a default on failure, so API
drift degrades into "the wrong gear" rather than "a Lua error mid-fight". It is
also what makes the head-less test suite possible: swap `AshitaCore` for a fake
and the whole addon runs on macOS under LuaJIT.

The panel is deliberately last in that list and optional. It reads `session.doc`
live and writes through the same fields the commands do, so there is no view
model to keep in sync and no way for the window to hold a set the macros cannot
see. `require('imgui')` is resolved lazily inside a `pcall`, which is what lets
the head-less suite load the module at all.

## Conditions are one mechanism, not fifteen

Real Lua profiles condition swaps on HP, MP, TP, movement, sub-job, day,
weather, buffs and zone, each with its own hand-written `if`. Vanagear has no
place to put an `if` — the player only has macros — so all of it collapses into
the set *name*: `tp:hp25` applies only below 25% HP, `ws.rampage:acc:tp3000`
only with the acc mode on and a full TP bar.

The resolution algorithm matters. The obvious implementation enumerates every
subset of the active tokens and looks each one up, which is 2^n lookups and puts
a hard ceiling on how many conditions can ever exist — the first version of this
did exactly that, and capped out around three modes. `rules.select` walks the
sets the player has actually saved instead and keeps the ones whose tokens all
hold. Cost is the number of saved sets; the size of the token vocabulary stops
mattering. Forty simultaneous conditions against 201 saved sets resolve in
0.1 ms, which `tests/corpus.lua` asserts.

## The three decisions worth knowing

**Aftercast is a tick, not a packet.** Every other swapper decodes the incoming
`0x28` action packet to know when to put idle gear back on. Vanagear re-asserts
the base set every half second and sends nothing when no slot differs. It is a
few lines instead of a packet parser, and it self-heals after zoning, death, a
manual swap from the menu, or any packet it missed. The cost is up to half a
second of latency returning to idle, which nothing in the game cares about.

**Failed checks demote, they do not eliminate.** Job, level, race and slot
bitmasks are read out of the item resource and used to rank candidates. If every
candidate fails, the first one the player physically owns is equipped anyway and
flagged `unverified`. A bitmask convention this project has read but never
verified against a live server must not be able to strip a player naked in a
fight.

**Two of the same item.** Bag entries are reserved as they are consumed within a
single swap, and the slots already worn are reserved before the swap starts.
That is what makes two Sniper's Rings resolve to two different bag indices, and
what stops a slot that is not changing having its item stolen by one that is.

## The precast window

`packet_out` fires for `0x1A`. Vanagear blocks it, queues the equip packets, and
re-sends the identical action bytes through `AddOutgoingPacket` in the same
frame. Outgoing order is preserved, so the server applies the swap and then the
action. Midcast is applied on the next `d3d_present`.

This is the one genuinely risky thing in the addon: a bug here eats an action
instead of mis-equipping. `/vgear precast off` skips the block entirely and swaps
after the action goes out — everything still works, only fast cast and
weaponskill gear stop counting.

## Set naming

Names are lowercase, space-normalized, `.`-separated, with an optional
`:mode` suffix chain. The engine builds the candidate list in
`rules.expand()` and nothing else is allowed to guess at names — which means
adding a new trigger is one entry in `rules.chain()` plus one call in
`engine.describeAction()`.
