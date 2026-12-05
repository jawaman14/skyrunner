# Skyrunner: notes for the coding agent (Claude Code)

This is the single rules file. `CLAUDE.md` only imports it.

**Working mode: Claude alone** (owner, 12 November 2026, D-98). Claude Code is the only agent: it plans, builds, tests,
reviews its own diff and merges its own PRs, the risk class included (D-91). Human release gates stay the owner's. The
Claude and Codex era's board, the skyrunner MCP, the agent lanes and the review tiers were retired on 5 December 2026
(D-115); their record is [docs/archive/PIPELINE.md](docs/archive/PIPELINE.md) and the HANDOFF Log.

**Start of a session:** read [HANDOFF.md](HANDOFF.md)'s baton and its "Taking over" checklist, then `gh pr list` for open
PRs. Keep the baton current in every commit you push.

**Risk class** (read your own diff twice, and say what you checked in the PR body): any change to saves (`StrategicSave`,
save formats), a new random draw or RNG stream, goldens or frozen fixtures, the `Session` layers
(`scripts/sim/session_*.gd`), the flight model, or balance numbers.

**Merging.** One PR at a time, squash-merged. Before a PR merges:
1. merge current `main` into it (merge, not rebase, so review history survives), rerun the focused tests and regenerate
   `docs/PROJECT_STATUS.md` last;
2. CI is green on that exact head (`gh pr checks <n>`), and every review comment and thread has a reply (the Codex bot
   may still post usage-limit notices; they need no answer);
3. merge with `gh pr merge <n> --squash --match-head-commit <sha>`, so a push after the check cannot slip in.

Keep PRs short-lived: anything more than about a day or 20 commits behind `main` merges `main` before more work goes on it.
Closing issues and anything published still need the owner's word, or a standing rule in docs/DECISIONS.md.

**Heavy jobs.** One full suite, cold import or balance run on the machine at a time (Windows has run out of commit
memory running two). Run Godot directly: `./tools/test.sh`, or the pinned exe in `.tools/` on the owner's PC. Reuse CI
results for a SHA instead of rerunning them locally.

Pure GDScript on Godot 4.7.2. No native code, no plug-ins to build. See README.md for the game,
docs/DESIGN.md for the systems, and docs/ROADMAP.md for the work queue. See HANDOFF.md for the baton, and
docs/README.md for every document; dated reports and old plans are in docs/archive/ (records, not instructions).

## Owner decisions: the ledger (owner, 18 October 2026)

Every owner decision goes into [docs/DECISIONS.md](docs/DECISIONS.md) in the session it is made, with where its work is
tracked (a `ROADMAP: <section>` or a PR/issue); `tests/test_docs.gd` fails a row with no tracker. Read the ledger before
planning or rewriting the roadmap. Before a session's final report, check the owner's messages for decisions not yet in
it. Work items also go on #328.

## Commands
```bash
GODOT=$(./tools/get_godot.sh)                 # pinned 4.7.2 into .tools/ (Linux); elsewhere use your own 4.7.2
$GODOT --headless --import                    # after adding scripts/assets (refreshes the class cache)
./tools/test.sh [filter]                      # the suite; generated inventory and verification evidence: docs/PROJECT_STATUS.md
godot --headless --script res://tools/project_status.gd -- --write  # refresh source facts after adding tests/chapters/exports
$GODOT --path . -- --unlocks open             # play, open mode
$GODOT --headless --path . -- --unlocks open --watch --new --smoke 1800   # CI's headless smoke run
$GODOT --headless --path . --script res://tools/playtest.gd -- --seed 3 --seconds 900 --every 300   # a repeatable playtest digest (the AI flies; same seed, same digest)
$GODOT --headless --script res://scripts/balance/cli.gd -- feasibility|tactical|strategic|report [--seeds N --workers N --n N]
$GODOT --headless --script res://tools/regen_flight_golden.gd   # after a deliberate flight-model change
$GODOT --headless --script res://tools/bake_terrain.gd          # after a terrain generator change
```
On Windows, run the same through Git Bash or WSL, or call the Godot exe directly.

## Conventions
- **Warnings are errors** (project setting). Give variables an explicit type whenever the right
  side is a Variant (`var fl: float = floor(y)`, `var vp: Window = ...`); an untyped inference
  makes the whole script fail to parse, which looks like a hang in headless runs.
- An Array used as a `%` format argument must be wrapped: `"%s" % [arr]`.
- **Determinism:** the sim is seeded and replayable. New random draws go on their own RNG stream
  (see the stream table, docs/DESIGN.md §56, and add your row there), never on an existing one, or the parity/golden
  fixtures shift. New systems sit behind a static `ENABLED`-style switch that the parity tests
  turn off. Register every new switch in `scripts/sim/switches.gd` (`tests/test_switches.gd` fails if one is
  missing, and also scans the sim for global random draws and clock reads).
- **Fixtures:** tests/fixtures/README.md says which are frozen from the Python prototype
  (the `python-prototype-archive` tag, archival; never regenerate casually) and which are Godot golden files
  (`T.golden()`, regenerate only for an intended behaviour change and say so in the commit).
- Balance changes get a BALANCE entry via `cli.gd -- report` (docs/BALANCE.md is generated).
- Scratch scripts go outside the repo, never `tools/zz_*`.
- Content stays fictional: no real people, organisations or brands.
- Evidence goes in the PR body, not new dated files under `docs/`.
- Work on a feature branch and open a PR into `main`, one slice per PR, branched from current `main` (never stack drafts); CI (.github/workflows/skyrunner-beta.yml)
  runs the suite, exports Linux/Windows/macOS and smoke-tests them.

## Layout
- `scripts/sim/` headless simulation (Session, world, police, economy, ground war, logistics...). `Session` is a
  chain of layers, each extending the one below: `session_state` (constants, members, helpers, persistence) <
  `session_rules` < `session_ops` < `session_tick` < `session_commands` (`command()`: permissions, preview gate, outcome
  messages) < `session` (construction). A layer may only call down. The `_cmd_*` handlers are static functions in six
  domain modules, `scripts/sim/cmds_{air,crew,ground,trade,court,org}.gd`, taking the Session as an argument; a new
  one goes in the right module, is registered in `command_domains.gd` and permitted in `roles.gd`;
  `scripts/sim/flight/` the 6-DOF flight model reading JSBSim-format XML in `data/jsbsim/`.
- `scripts/bots/` PilotBot and route planning; `scripts/balance/` the balance simulators.
- `scripts/game/` the 3D pilot app, walker, HUD; `scripts/station/` the 2D desks; `scripts/ui/`.
- `scripts/net/` multiplayer (protocol v3, seats). `tests/` one file per system.
