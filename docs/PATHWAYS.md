# What is done, what is not, and where to go next

Written 2026-08-23, for whoever picks this up — human or AI.

## State of the thing

Complete and tested offline: rule chain, set merging, capture, item resolution,
packet construction, slot locks, modes, every macro command, precast
block-and-resend ordering, the base tick. `luajit tests/run.lua` — 92
assertions, all passing.

**Never run in the game.** Not once. Nothing below has been observed against a
live server or even a local one. That is the single most important fact about
this repo, and no claim of "it works" belongs anywhere until somebody has done
the run in the next section.

Why it stopped there: this Mac has no path to the Ashita install from a shell
(the FFXI prefix lives on a volume Terminal is denied by macOS TCC), the client
runs under Wine, and the project's standing rule is that the playable
`/Applications/FFXI-on-Mac.app` is never disturbed for an experiment.

## The verification run, in order

Do these against the **local LandSandBoat world**, never a private server —
Vanagear is on no server's addon allowlist, and loading an unlisted addon is a
bannable offence on most of them.

1. `/addon load vanagear` — check it loads and prints its profile path.
2. `/vgear save idle` while wearing anything, then `/vgear show idle`. Confirms
   capture and the resource names actually come back as expected.
3. `/vgear list`, relog, `/vgear list` again. Confirms the file round-trips and the
   job-change reload works.
4. Take off a piece by hand, wait a second. The base tick should put it back.
   This single test exercises the whole diff-and-apply path.
5. `/vgear debug on`, then engage something with a `tp` set saved. Watch the log
   lines for the chain that matched.
6. Cast a spell with `precast` and `midcast.<spell>` saved. **This is the test
   that matters**: confirm the spell actually goes off (the re-sent packet is
   accepted) and that the gear changed twice. If the action is eaten, the block
   path is wrong — fall back to `/vgear precast off` and fix it from there.
7. Weaponskill with `ws.<name>` saved.
8. `/vgear mode offense acc` and confirm `tp:acc` takes over.
9. `/vgear hud` — the panel. Check it draws, that the rows line up, that clicking a
   set then Equip actually swaps, and that `worn` writes the right item. This is
   the step most likely to need real work; nothing about it has been seen.

Capture screenshots of 4, 6 and 7. Until those exist, the README's "in-game
verification status: none" line stays exactly as it is.

## Known gaps, roughly in value order

- **Augments and item variants.** A set stores a name. Two Rajas Rings with
  different augments are indistinguishable. LuAshitacast solves this with an
  extended item table; the equivalent here would be `/vgear set <set> <slot> <item>
  aug <text>` and a match in `gear.pick`.
- **Pet actions.** No `pet` triggers at all. `engine.describeAction` would need
  the pet branch of `0x1A`.
- **Sub-job in the profile key.** Profiles are per main job, so WAR/NIN and
  WAR/DNC share sets. A `:sub` mode group is the cheap workaround; a
  `Char_WAR_NIN.lua` fallback chain is the real fix.
- **Skill-name resolution for weaponskills** goes through `GetString('skills',
  ...)`, which is guarded but unverified. If `ws.great axe` never matches in
  game, that is where to look.
- **Job/race/level bitmask conventions** (`2^job`, `2^(race-1)`) are read from
  other addons' source, not confirmed. They are only advisory — see
  `docs/DESIGN.md` — but if `/vgear debug` shows everything flagged `unverified`,
  they are wrong and worth correcting.
- **The panel has never been looked at.** `/vgear hud` builds a full ImGui window —
  set list, per-slot ownership colouring, `worn`/`x` row editing, mode buttons,
  lock grid — and not one pixel of it has been rendered. Column offsets
  (`SameLine(70)`, `SameLine(330)`) are guesses that want a screenshot. It is
  wrapped in a `pcall` that closes the window and prints once on a fault, so the
  worst case is a panel that will not open rather than a dead addon. Note also
  that ImGui windows in this project's Wine setup needed the fixes in the
  launcher's `docs/MOUSE.md` before they were clickable at all.
- **Latency of the base tick** is fixed at 0.5s. Worth exposing as a setting if
  anybody complains.

## Things not to do

- Do not move the interface into a config file. The moment the player has to
  open a `.lua`, the project has become the thing it was written to replace.
- Do not enable it by default in the HorizonXI-on-Mac launcher's addon list. It
  is not allowlisted anywhere; that would hand somebody a one-click ban.
- Do not "fix" the demote-never-eliminate behaviour in `gear.usable`. It looks
  like a bug and is the safety property the whole resolver rests on.
