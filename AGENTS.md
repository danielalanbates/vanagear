# AGENTS.md — vanagear

Copyright (c) 2026 Daniel Bates / Bates LLC. All rights reserved.
https://batesai.org · help@batesai.org

Vanagear: macro-driven gear swapping addon for Ashita v4.
Part of one project with the launcher. **Read [FFXI-on-Mac/AGENTS.md](https://github.com/danielalanbates/FFXI-on-Mac/blob/master/AGENTS.md)
first**: layout, rules, how to hand work back, and what cannot be done away from the owner's Mac.

## Tests (no game needed)

```bash
luajit tests/run.lua
```

Design and open pathways: `docs/DESIGN.md`, `docs/PATHWAYS.md`.

## Never

- Never test this addon on a hosted server.
- Never create releases or tags, push to the default branch, force-push, or add GitHub Actions.
- Never commit game files, accounts, keys or character data.
- Open a pull request from a `muse/*` or `claude/*` branch and say what you ran.
