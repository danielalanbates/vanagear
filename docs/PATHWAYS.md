# What is done, what is not, and where to go next

Written 2026-08-23, for whoever picks this up — human or AI.

## State of the thing

Complete and tested offline: rule chain, set merging, capture, item resolution,
packet construction, slot locks, modes, every macro command, precast
block-and-resend ordering, the base tick. `luajit tests/run.lua` — 92
assertions, all passing.

**Run in the game 2026-08-23**, on a local LandSandBoat server, Ashita v4 under
Wine. Steps 1-5 and 9 of the run below are done and are recorded in the README
with screenshots. Steps 6-8 — a real cast, a weaponskill, a mode switch — are
not, because the client and the local server went down mid-session (another job
on the machine was rebuilding `xi_map`; no crash dump, and nothing in the loader
log but routine DXVK warnings).

Six bugs came out of that first run that no amount of head-less testing would
have found, all now fixed:

1. `/vg` was already Vanaguide's slash command. Ashita gives no warning; the
   second addon to claim one simply never fires. It is `/vgear` now.
2. `imgui.BeginChild(id, size, border)` is not bound on this build — a third
   argument is a hard sol error. Two arguments only.
3. `res.Name` is **userdata**, not a table, and `LogName` does not exist. A
   `type(value) == 'table'` guard silently emptied the whole bag index, so every
   item in every set showed as "not in your bags".
4. `GetString('jobs_abbr', id)` returns nil for every spelling tried, so the
   profile filename came out `Test_JOB1.lua`. The job table is hard-coded now.
5. `ashita.file` does not exist and `os.execute` does nothing, so the config
   directory was never created and every profile write failed.
   `ashita.fs.create_dir` is the one that works.
6. Item `Races` is a bitmask on the race id itself, not `id - 1`.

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
9. `/vgear hud` — the panel. **Done**: it draws, the rows line up, slot colouring
   is correct, and clicking works (see the README). Still to click through:
   `worn`, `From worn`, `Equip`, the mode buttons and the lock grid.

Capture screenshots of 4, 6 and 7. Until those exist, the README's "in-game
verification status: none" line stays exactly as it is.

## What "every variety of gear swap" means here

The condition-token mechanism was added after auditing what LuAshitacast
profiles actually condition on (`gData.GetPlayer`, `GetEnvironment`,
`GetAction`). One naming rule now covers most of that surface, and
`tests/corpus.lua` section I asserts each variety individually:

| variety | how it is written | state |
| --- | --- | --- |
| idle / resting / engaged | `idle`, `resting`, `tp` | done |
| precast, midcast, by skill, by spell | `precast.elemental`, `midcast.fire iv` | done |
| weaponskill, by weapon, by name | `ws`, `ws.great axe`, `ws.rampage` | done |
| job ability, by name | `ja`, `ja.berserk` | done |
| ranged, item | `preshot`, `midshot`, `item.<name>` | done |
| user modes, stacked | `tp:acc:dt` | done |
| HP / MP thresholds | `tp:hp25`, `idle:mp25` | done |
| TP thresholds | `ws:tp3000` | done |
| movement gear | `idle:moving` | done |
| sub-job | `tp:sub-nin` | done |
| slot locks, fallback lists, empty slot | `/vgear lock`, `/vgear add`, `remove` | done |
| day / weather element (elemental obi) | `midcast:firesday` | **name works, token never fires** |
| pet actions | — | not modelled |
| augment matching | — | not modelled |
| buff-conditional sets | — | not modelled |
| zone / area sets | — | not modelled |

The token vocabulary is open: `rules.select` matches whatever tokens
`engine.tokens()` publishes, so adding a condition is one entry there and
costs nothing at resolution time.

## Known gaps, roughly in value order

- **Augments and item variants.** A set stores a name. Two Rajas Rings with
  different augments are indistinguishable. LuAshitacast solves this with an
  extended item table; the equivalent here would be `/vgear set <set> <slot> <item>
  aug <text>` and a match in `gear.pick`.
- **Day and weather never fire.** `midcast:firesday` is a legal set name and
  will simply never apply, because `compat.dayElement()` and
  `weatherElement()` return nil. Both live behind a memory signature scan in
  every addon that has them, and this project has not done that scan and will
  not copy another project's signature bytes. Doing it properly is the single
  highest-value gap left — elemental obi and gorget swaps are a whole class of
  real profiles.
- **Buff-conditional sets.** No token for "Composure is up" or "I am asleep".
  Ashita exposes the buff array; this is a small addition to
  `engine.tokens()` and probably the cheapest real win after day/weather.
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
- **Half the panel has been clicked, half has not.** Selecting a set and the
  Copy and Delete buttons have been exercised; `worn`, `From worn`, `Equip`, the
  mode buttons and the lock grid have not. Note that clicking any ImGui window
  under this project's Wine wrapper needed a fix of its own, made the same day —
  see the launcher's `docs/MOUSE.md`.
- **ImGui here lays out in a 640x480 space** while the wine client rect is
  1564x848. That is why the window opened wider than the game window until it
  was given an explicit size, and it is worth remembering before adding any
  fixed pixel offset to this UI.
- **Latency of the base tick** is fixed at 0.5s. Worth exposing as a setting if
  anybody complains.

## Things not to do

- Do not move the interface into a config file. The moment the player has to
  open a `.lua`, the project has become the thing it was written to replace.
- Do not enable it by default in the HorizonXI-on-Mac launcher's addon list. It
  is not allowlisted anywhere; that would hand somebody a one-click ban.
- Do not "fix" the demote-never-eliminate behaviour in `gear.usable`. It looks
  like a bug and is the safety property the whole resolver rests on.
