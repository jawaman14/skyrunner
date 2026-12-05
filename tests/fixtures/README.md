# Parity fixtures (frozen)

These JSON files are reference values produced once by the Python prototype (the git tag
`python-prototype-archive`, archival) through `tools/reference/gen_*.py`. The parity tests (`test_*_parity.gd`, `test_police.gd`)
replay the same seeds in Godot, with the Godot-only rules switched off, and require bit-identical
results. They are frozen: the Godot game is the only game, and nothing here is regenerated in normal
work. Regenerate only if you deliberately change a rule the prototype shares, using the matching
`tools/reference/gen_*.py`.

## Flight golden (`flight_golden.json`)

One exception: everything that *flies* (the take-off roll in `test_core_parity.gd`, the seeded bot
flight in `test_bots_parity.gd`, the tactical and feasibility trials in `test_trials_parity.gd`) is
checked against `flight_golden.json` instead. The Python prototype flew JSBSim; the game now flies
its own flight model (`scripts/sim/flight/`), which can't match JSBSim bit for bit. These values
come from the Godot game itself (`godot --headless --script tools/regen_flight_golden.gd`) and pin
the flight model and the bot down as a determinism check. Regenerate them only when you
deliberately change the flight model, the aircraft data or the pilot bot, and say so in the commit.
The trial inputs still come from `trials_ref.json`, and the Python `fm`/`flight` entries in
`core_ref.json` and `bots_ref.json` are kept as history.

## Strategic golden (`strategic_golden.json`)

The HQ season simulator's values (seasons, the win matrix, equilibrium, dominance, summary, action values, the calibration from
`tactical_sample.json`), from the game itself (`godot --headless --script tools/regen_strategic_golden.gd`). It replaced the
Python `strategic_ref.json` on 8 November (F-6, D-74), written from a build that matched Python exactly, so the numbers carried
over unchanged. Regenerate it only for a deliberate change to the season rules, and say so in the commit.

## Strategic save v1 (`strategic_save_v1.json`)

A v1 `StrategicSave.capture` written once by the game itself (not the Python prototype) and never regenerated. `test_strategic_save.gd`
restores it and requires every block back as written, so a `VERSION` bump must add a step to `StrategicSave.STEPS` that carries it forward.

## The differential trace (`trace_open.txt`)

The open game (solo, the city map, at HAR, seed 1, the AI pilot flying) for 60 s of game time, as `tools/trace_export.gd`
writes it: the switches, then a hash of every system's state each tick and every system's full canonical state every 900
ticks. The C# port (`Skyrunner.Trace` in `skyrunner-unity`, skyrunner-unity ROADMAP A5) runs the same scenario and reports
the first tick and system that differ. It is Linux's (the flight model calls the C library's sin, cos and atan2): CI's
"parity fixtures (Linux)" job regenerates it on every run, fails if the committed file differs, and uploads its own as the
`parity-fixtures` artifact. After a deliberate change to the sim, commit that artifact (`gh run download <run> -n
parity-fixtures`), never a file made on Windows, and say so in the commit. `tests/test_trace_export.gd` checks the canonical
form and, on Linux, the first second against this file.

## Godot semantics (`gd_semantics.json`)

The engine's own answers for the GDScript built-ins whose C# equivalents differ (docs/UNITY_PORT.md section 5): rounding,
snapping, modulo and wrapping, `int()` of a float, float formatting (`str`, `%`), `to_float` and JSON number parsing,
`String.hash()`, `Vector2`/`Vector3`/`Vector2i`/`Rect2`, `RandomNumberGenerator`, `sort_custom` and `sort()` tie orders,
`Dictionary` order and key equality, and JSON parsing and writing. Floats are stored as their bit patterns. Written by the engine (`godot --headless --script
tools/export_gd_semantics.gd`); `tests/test_gd_semantics.gd` fails if the committed file is not what the engine prints, and
the C# port's `GdSemanticsTests` (in `skyrunner-unity`, which reads this file through its pinned `godot/` submodule, D-113)
must match it case for case, once its pin is bumped to the commit that changes it. Regenerate after an engine upgrade or to add cases,
and keep out any value `round()` answers differently by platform. The table is Linux's: float printing (`str`, `%f`) is the C
library's printf, which differs on Windows, so those cases are compared only on Linux (CI); regenerate there. JSON's float
output (`json_stringify_f`, `json_roundtrip`) goes through the same printf. On another platform the exporter keeps the
committed Linux line for each of these; a new one comes out as that platform's, and the Linux CI run prints the lines to
paste in its place.
