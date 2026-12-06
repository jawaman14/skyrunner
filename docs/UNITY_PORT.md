# Porting Skyrunner to Unity: the plan

> **Superseded in part by D-116 (owner, 6 December 2026).** The Unity version is now a focused empire game in the
> style of Mount & Blade's strategy map, written fresh in C# from this game's design, numbers and map data, not a
> bit-for-bit port. Sections 5 (determinism by transliteration), 8 (phases 2, 3 and 6) and 9's feature freeze no longer
> apply; the graphics reasoning (section 7) and the architecture's split (sim in plain .NET, Unity as a client) still do.
> The current plan is skyrunner-unity's `DESIGN.md` and `ROADMAP.md`.

Owner, 29 November 2026 (D-111): "start the unity port but first think about and plan what you can leverage in graphics
mechanics and other things make a porting plan indepth". The reason given: graphics the Godot beta's look can't reach.
This is the plan; nothing below is built yet. It supersedes D-39 (18 October: stay on Godot) and builds on the 12 October
proposal (commit `3f5b661`, not merged), whose option B, a C# simulation proved against the fixtures with the presentation
rebuilt in Unity, is the approach taken here. The Godot build stays the shipping, playable game until the cutover gate
(phase 6) passes.

## 1. What the port is for, and what it is not

**For:** a visibly better game: lighting, materials, characters, vehicles, water, night city, weather, cinematics. Every
phase below is ordered so that the graphics gain is proved before most of the cost is spent (phase 1 is a graphics
slice with an owner gate, and it runs before the simulation port is committed to).

**Not for:** new mechanics. During the port the game's rules are a fixed specification: the port is correct when it
plays the same as the Godot game, seed for seed, and only then gets new work.

**Honest framing.** Most of the beta's look comes from procedural low-poly art, not from Godot's renderer. Unity gives a
better pipeline, tooling, asset ecosystem and performance features (below), but the look still needs an art budget:
authored vehicles, buildings, characters and materials. The plan assumes that budget exists (section 7).

## 2. What exists to port (measured on main, 29 November)

| Layer | Files | Lines | Port strategy |
|---|---:|---:|---|
| `scripts/sim/` headless simulation (Session layers, 129 systems, `cmds_*` modules) | 129 | 36,708 | **Transliterate** to a plain C# library, verified seed for seed |
| `scripts/util/` (PyRandom, NpRandom, BigNat, Py helpers, terrain) | 6 | 2,028 | Transliterate first: everything rests on them |
| `scripts/sim/flight/` (JSBSim-format reader, 6-DOF model; inside sim) | 2 | (in sim) | Transliterate; `flight_golden.json` pins it |
| `scripts/bots/`, `scripts/balance/` | 15 | 4,166 | Transliterate with the sim (balance runs get much faster) |
| `scripts/net/` (protocol v3, seats, host, voice) | 19 | 2,698 | Protocol and host: transliterate. Sockets and voice: **rewrite** on Unity/.NET APIs |
| `scripts/render/` (world, terrain, city, vehicles, wardrobe, FX) | 30 | 7,214 | **Rewrite** for URP; procedural generators ported where the content is generated |
| `scripts/ui/`, `scripts/station/` (HUD, menus, desks, phone) | 48 | 11,972 | **Rewrite** in UI Toolkit, same screens and flows |
| `scripts/game/` (pilot app, walker, car, gunplay, sound) | 16 | 5,387 | **Rewrite** as Unity components over the sim |
| `tests/` | 233 | 36,388 | Sim tests (most): transliterate to NUnit. Presentation tests: Unity Test Framework |
| Godot add-ons: controller_icons, dialogue_manager, input_helper, debug_menu, crt_shader, gato_screen_filters | 6 | | Replace (section 6) |
| Dialogue files (`.dialogue`) | 10 | 913 | Convert (section 6) |
| Shaders (`.gdshader`) | 13 | | Rewrite in Shader Graph / HLSL |

Totals: about 70,500 lines of game GDScript and 36,400 of tests (1,796 test functions). Roughly 60% of the code (sim,
util, bots, balance, net protocol) is engine-independent logic that ports by transliteration; 40% (render, UI, game) is
engine-bound and is rewritten, which is where the graphics gain is made.

## 3. What carries over unchanged (the leverage)

1. **The method that already worked once.** The game was ported from a Python prototype to Godot with bit-identical
   parity: `PyRandom` reproduces CPython's MT19937 bit for bit, and the frozen fixtures in `tests/fixtures/` (core, bots,
   session, trials, flight golden, strategic golden, the v1 save) were the yardstick. The same fixtures, and new goldens
   exported from the Godot game, are the specification for the C# port. This is the plan's biggest asset: correctness is
   checked by machine, not by playing.
2. **The design record.** DESIGN.md's 106 sections, DECISIONS.md, FEATURES.md, BALANCE.md, the RNG stream table (DESIGN
   §56) and the switches registry describe every rule. They stay the source of truth.
3. **Data.** `data/jsbsim/` (aircraft, engines, systems; LGPL XML, read by our own parser), `data/maps/` (the authored
   strips and roads, JSON), `data/terrain/*.bin` (the baked terrain; a plain binary format our code defines), balance
   numbers. All engine-neutral; read by the ported code as they are.
4. **Assets.** 850 models from Kenney, KayKit and Quaternius (CC0 / permissive; licences in the folders) are glTF/OBJ and
   import into Unity directly (glTFast); fonts and audio import as is. They are placeholders for the authored art, but they
   keep the Unity build complete from day one.
5. **Saves and the network protocol.** Both are JSON-shaped and defined by our code, so a C# build can read Godot saves and
   talk protocol v3. That gives a strong cross-check (phase 4): a Godot client playing against a C# host.
6. **CI and tooling shape.** GitHub Actions lanes (tests sharded, exports, smoke), the playtest digest
   (`tools/playtest.gd`: same seed, same digest), the map profiling pass (`tools/map_profile.gd`, D-110) and the balance
   CLI all have direct equivalents.

## 4. Target architecture

```
skyrunner-unity/               the Unity version's own repository (D-113)
  godot/                       this repository as a submodule, pinned to the commit the port is proved against
  sim/                         plain .NET, no UnityEngine reference
    Skyrunner.Sim/             the simulation: Session chain, systems, cmds, flight, bots, balance, protocol, saves
    Skyrunner.Sim.Tests/       NUnit: the transliterated sim tests + the parity fixtures (read from godot/)
    Skyrunner.Server/          dedicated server: a .NET console host over Skyrunner.Sim (no Unity at all)
    Skyrunner.Trace/           the differential harness (section 5)
  unity/                       the Unity project (URP)
    Packages/                  Skyrunner.Sim as a local package (source or DLL)
    Assets/Skyrunner/
      Presentation/            world, terrain, city, vehicles, people, aircraft, FX: views over sim state
      UI/                      UI Toolkit: HUD, menus, station desks, phone
      Game/                    pilot app, walker, driving, gunplay, cameras, audio, input
skyrunner/                     this repository: the Godot game, the reference until cutover (then tagged and archived),
                               and the exporters that print the fixtures and traces the port is proved against
```

A fix to the rules lands here first, regenerates the affected fixtures, and reaches the port when `skyrunner-unity` bumps
its `godot/` pin to the merged commit.

Rules:

- **The sim knows nothing of Unity.** It targets .NET Standard 2.1 and C# 9, the ceiling Unity's player supports today
  (Unity's CoreCLR player is still experimental in 6.7 LTS, and .NET 10 / C# 14 is tied to Unity 7.0, which has no date).
  It builds and tests with the plain `dotnet` CLI, so the agent can develop and verify phases 2 to 4 entirely in the cloud
  container, with no Unity licence or GPU.
- **Presentation is just another client of the sim.** It reads the same views the network seats read (the snapshot and
  `view()` functions in `scripts/net/snapshot.gd` and each system), and sends commands through `Session.command()`. That is
  the boundary the Godot game already mostly has; the port makes it strict.
- **The dedicated server is pure .NET.** It's cheap to host, starts in milliseconds and needs no Unity build or licence.
- **One fixed tick.** The sim steps at 30 Hz (`DT = 1/30`) exactly as now; Unity's frame loop interpolates the view.

## 5. Determinism: where a transliteration silently diverges

The sim must match the Godot game bit for bit on the fixtures and the trace harness. GDScript semantics differ from C#
in specific, known places; each gets a helper in `Skyrunner.Sim.Gd` and a unit test against values printed by Godot:

| GDScript | C# trap | Rule in the port |
|---|---|---|
| `float` is 64-bit; `Vector2/3` components are **32-bit** (`real_t`) | `System.Numerics.Vector2` is float32 too, but its methods differ | `GVec2`/`GVec3` in float32 with the engine's own formulas and order of operations (`length`, `distance_to`, `normalized`, `dot`, `cross`, `lerp`, `move_toward`, `limit_length`, `clamp`), bit for bit; `angle`, `rotated` and the like call the platform's `sinf`/`atan2f` and wait until the sim needs them |
| `round()` rounds half away from zero (111 calls in the sim); it is the C library's, so the Windows build (MinGW) and Linux (glibc) disagree just below a half | `Math.Round` defaults to banker's rounding | `Gd.Round`, written out as C's exact round (Linux, what parity runs on) |
| `Dictionary` keeps insertion order (870 `.get("...")` reads in the sim). Measured: an erased key comes back at the end; `merge` appends new keys in the other's order and keeps an overwritten key's place; `1` and `1.0` are different keys, but `"a"` and `&"a"`, `0.0` and `-0.0`, and every NaN are one key each, which keeps the type it was first written with | `Dictionary<,>` order is unspecified, and its key equality is .NET's | An insertion-ordered dictionary with Godot's key equality everywhere a GDScript `Dictionary` is iterated or saved |
| `sort_custom` (21 calls) and `sort()` (18) are Godot's introsort: unstable, with its own tie order, and many of the sim's comparators tie on one key (`a.skill > b.skill`). Strings sort by code point. StringNames sort by their interned pointer, not their text: not reproducible, so the sim holds none (`tests/test_gd_semantics.gd` checks) | `List.Sort` is also unstable, but ties fall differently; `string.CompareOrdinal` orders by UTF-16 unit | Port Godot's `SortArray` verbatim, proved on tie-heavy inputs from 0 to 257 elements |
| `"%.1f" % x` and `str(x)` (486 format sites) hand the digits to the C library's printf, so Godot itself prints differently by platform: glibc (Linux, CI) rounds the exact value with ties to even (`"%.1f" % 0.25` is "0.2"), the Windows build's msvcrt works from 17 digits and rounds ties up ("0.3") | `ToString("F1")` and `double.ToString()` round and print differently, and differently again under Mono and IL2CPP | `Gd.Format` and `Gd.Str` follow Linux with their own digit generator (BigInteger), not .NET formatting; the message log and saves depend on it |
| `String.to_float()`, JSON numbers and GDScript float literals share the engine's strtod (after Tcl's): not correctly rounded, 18 digits at most, 2.2250738585072014e-308 parses as 0, "1.5e" as 15 | `double.Parse` is correctly rounded | `Gd.ToFloat`, a transliteration, for every number read from data (JSON maps, JSBSim XML) |
| `int(x)` truncates, and an out-of-range float is `INT64_MIN` on x86; `%` on negative ints follows C; `posmod`, `fposmod`, `wrapf`; `clampf` with lo > hi | casts and `%` match, but .NET 9 saturates out-of-range casts, there is no posmod, and `Math.Clamp` throws when lo > hi | `Gd.Int`, `Gd.Posmod`, `Gd.Fposmod`, `Gd.Wrapf`, `Gd.Clampf`, tested at the edges |
| `sin`, `cos`, `atan2`, `exp`, `pow` call the platform's C library | .NET calls the C runtime too: identical on the same OS, not guaranteed across OSes | Parity is checked on Linux CI (as now); cross-OS multiplayer keeps the host authoritative, as it already is |
| `String.hash()` and `hash(String)` (djb2) seed the map layout's parcels (`costa_brava_plan.gd`), the races and a few streams | `string.GetHashCode()` is randomised per process | `Gd.Hash`, over code points |
| `RandomNumberGenerator` (PCG32 with Godot's seeding) draws the map layout's parcels | no equivalent | `GdRng`, its own stream class (`randf` and `randf_range` are float32), bit for bit with the engine |
| JSON, as saves and `save_vars.through_json` use it. `JSON.parse_string` makes every number a float (`"1"` is 1.0, `"-0"` is -0.0). `JSON.stringify` prints floats through printf with 15 significant digits by default (1/3 comes back as 0.333333333333333, -0.0 as 0.0), keeps ints exact, sorts keys by default and escapes only `"`, `\` and the named controls | `System.Text.Json` keeps ints, prints the shortest round-trip float, and escapes more | `GdJson`, a parser and writer that match, float digits included (Linux's, like `Gd.Format`) |

**The differential trace harness (built first, phase 0).** A Godot tool (`tools/trace_export.gd`) runs a scenario
(seed, game options, scripted or bot inputs) and writes, every tick, a hash per system (police, economy, ground war,
payroll, logistics...) plus the full state every N ticks. `Skyrunner.Trace` runs the same scenario in C# and reports the
**first tick and the first system that differ**, with both states. A port bug becomes a precise diff instead of a
behaviour someone notices weeks later. The exit gate for the sim (phase 3) is zero divergence over a scenario matrix (open
game, story chapters, police seat, multiplayer seats) at 30 minutes of game time each.

**Faithful first, idiomatic later.** Phase 3 transliterates structure as it is (the Session layer chain, the static
`_cmd_*` handlers in six domain modules, Dictionary-shaped records where saves and the protocol use them). Refactoring to
idiomatic C# (typed records, events) happens only after parity, under the same harness, so it can never change a rule
unnoticed.

## 6. Mechanics and systems: what Unity gives, what stays ours

| Area | Now (Godot) | In Unity | Decision |
|---|---|---|---|
| Rules, economy, police, war, logistics, story | GDScript sim | — | **Stays ours**, in C#; Unity never owns a rule |
| Flight | our 6-DOF model on JSBSim XML | Unity physics is not a flight model | Ours, ported; Unity only draws it |
| Driving | `car.gd` over the sim's road surface | WheelCollider / Vehicle physics | Ours for anything the sim needs (positions, chases); Unity physics only for presentation (suspension bob, debris) |
| Walking, people, agents | `walker.gd`, the sim's Agent/People with our route checks | CharacterController, NavMesh, Animator | Movement authority stays in the sim (it is saved, networked, deterministic); Unity's CharacterController for the player's feet, Mecanim and Animation Rigging for how people move |
| Gunplay | `gunplay.gd` | Physics raycasts, VFX Graph | Hit rules in the sim; feel (recoil, muzzle flash, decals, impacts) in Unity |
| Cameras | hand-written | **Cinemachine** | Adopt: chase, cockpit, desk overviews, and the endings' scenes (DESIGN 104 lists "a scene for each ending" as not yet built) |
| Cutscenes | none | **Timeline** | Adopt for the story beats and endings |
| Input and controller glyphs | input_helper and controller_icons add-ons | **Input System** (device glyphs via its control paths) | Replace; keeps the existing rebinding |
| Dialogue | dialogue_manager add-on, 10 files | Yarn Spinner or Ink (both have Unity runtimes) | Convert the 10 files (913 lines) with a small script; or port our own reader if the syntax used is small. Decide in phase 5 after reading them |
| UI | Godot Control nodes | **UI Toolkit** (UXML/USS) | Rewrite; the station desks (tables, maps, buttons) suit it well; the theme becomes one USS file |
| Audio | Godot buses | Audio Mixer, spatial audio | Port the bus layout and the radio/voice chain |
| Networking | ENet via Godot, protocol v3 | Unity Transport (UTP), or .NET sockets | Keep protocol v3 and host authority; the transport changes underneath. The server is plain .NET (section 4) |
| Voice | Godot capture and our codec | Microphone API, or a voice service | Rewrite on Unity's Microphone with our codec first; a hosted voice service only if the owner wants one |
| Saves | JSON, versioned (`StrategicSave` steps) | — | Same format; the C# build loads Godot saves |
| Debug menu, screen filters, CRT shader | add-ons | Unity's own Rendering Debugger, Volume overrides, a CRT Renderer Feature | Replace |

## 7. Graphics: what Unity's URP buys, and the plan for the look

**Pipeline: URP, not HDRP.** Unity's 2026 strategy keeps HDRP in maintenance (stability and platform reach only) and
moves high-end features into URP: physical light units, auto-exposure, a physical sky and real-time global illumination.
The Built-in pipeline is being deprecated from 6.5. A new project in 2026 that wants to look good for years picks URP.

**Unity version.** Pin the current LTS at project creation (6.3 LTS is the latest one confirmed released; 6.7 LTS is
expected at the end of 2026) and move to 6.7 LTS when it ships, since it is where the URP high-end features land. The pin
lives in `unity/ProjectSettings/ProjectVersion.txt` and CI reads it.

**What the look gains, feature by feature:**

| What the player sees | Godot beta now | Unity URP plan |
|---|---|---|
| Daylight and sky | basic sky, fixed exposure | physical sky and sun, physical light units, auto-exposure across the day |
| Indirect light | little or none | Adaptive Probe Volumes (baked per time-of-day set, blended); real-time GI as URP gains it |
| Night city (San Telmo's windows, lamps, the club's neon) | emissive boxes, a few real lights | emissive materials with bloom, light probes, Forward+ for many lights, light cookies, wet-street reflections |
| 6,900 buildings, a 32 km map | not a limit on the owner's PC (D-110 pass: 500–930 draw calls, at most 3.5 ms a frame at p95 at 720p on high); about 17 million primitives a frame at high is the first wall on a weaker GPU | GPU Resident Drawer and GPU occlusion culling, LOD groups, impostors at distance, SRP Batcher |
| Terrain | baked mesh, vertex colours | Unity Terrain tiles from `data/terrain`, layered triplanar materials, holes for tunnels, detail instancing for grass |
| Vegetation (jungle, palms, mangroves) | instanced low-poly | GPU-instanced vegetation with wind; SpeedTree-class assets |
| Sea and the estuary | custom ocean shader | a URP water shader (URP has no built-in water system; HDRP's is not available in URP), with foam, depth colour and shoreline |
| Weather (sea fog, storms, rain) | WeatherFX | volumetric fog via a renderer feature, VFX Graph rain, wet-surface materials |
| Vehicles (D-107's era dimensions) | procedural shells | authored period cars at the same dimensions, PBR paint and chrome, decals for wear |
| People (D-108's Miami-crime look) | procedural low-poly | rigged characters with faction wardrobes as material and mesh variants, Mecanim animation |
| The Cessna and the other aircraft | procedural | authored models with cockpit interiors, prop blur, gear and flap animation |
| Image quality | MSAA/FXAA | Spatial-Temporal Post-processing (STP) upscaling and TAA, colour grading per area and time |

**Art pipeline.** Phase 5 first ports the procedural generators (vehicles, wardrobe, architecture) so the Unity build
has full content on day one. Authored art then replaces them class by class, in the order the player sees most: the
player's aircraft, the period cars, downtown buildings, people, then props. Every authored asset stays fictional (no real
brands, D-107 and AGENTS.md), and Asset Store purchases are checked against that and their licence. Blender is the
modelling tool; the era dimensions already gathered for D-107 are the reference sheet.

**Precision on a 32 km map.** The world is 32 km square, centred on the origin, so the furthest point is the corner at
22.6 km. At that distance a float32 position steps by 1.95 mm (measured by `tools/map_profile.gd`: 0.98 mm at the edge).
That is below visible jitter, so Unity needs **no floating origin** and no double-precision build. Terrain and the city
stream in tiles for memory and culling, not for precision.

## 8. Phases, gates and estimates

Estimates are for this agent working with the owner, at the pace of the last months. They are estimates, not facts; the
largest uncertainties are the presentation rewrite and the art budget.

| Phase | Work | Exit gate | Estimate |
|---|---|---|---|
| **0. Foundations** | Decisions recorded; the `skyrunner-unity` repository (`sim/`, `unity/`, this one as `godot/`); `dotnet` CI lane; the Godot trace exporter; Unity project created at the pinned LTS with URP; GameCI lane for Unity builds (needs the owner's Unity licence as a CI secret) | CI green on both lanes; a trace file from Godot read back in C# | 1–2 weeks |
| **1. Graphics slice** (the reason for the port; runs alongside 0 and 2) | One downtown block, the HAR airfield, one period car, the Cessna and a few people, at 14:00, dusk and night, with sea and fog; the same cameras as Godot screenshots for side-by-side | **Owner gate: is the look worth the port?** If not, stop here: the sunk cost is a few weeks | 2–3 weeks |
| **2. Core and flight** | `PyRandom`, `NpRandom`, `BigNat`, the Py helpers, `Gd` semantics (section 5), terrain sampling, the JSBSim reader and flight model | `core_ref`, `flight_golden` and the trials fixtures bit-identical | 2–3 weeks |
| **3. The simulation** | The Session chain in layer order (state, rules, ops, tick, commands, session), then the systems module by module with their tests; bots and balance | Every parity fixture bit-identical; the trace harness at zero divergence over the scenario matrix; the sim tests ported and green | 6–10 weeks |
| **4. Saves and network** | The save reader/writer (loads Godot saves); protocol v3; the .NET dedicated server; host and seats | A Godot client plays against the C# host and the reverse; Godot saves load and play on in C# | 2–3 weeks |
| **5. Presentation** | World, terrain, city, sea, vegetation, vehicles, people, aircraft, FX and weather; pilot app, walker, driving, gunplay; UI Toolkit screens and desks; audio; input; dialogue; then the authored art, class by class | Every FEATURES.md row marked Built works in Unity; a screenshot tour matches or beats Godot's at every stop | 8–14 weeks (art in parallel, open-ended) |
| **6. Parity and cutover** | The playtest digest equal between builds; smoke runs; exports for Windows, Linux and macOS; the profiling pass re-run on Unity; the owner's playtest gates | Owner signs off; Godot is tagged and archived | 3–4 weeks |

Total before cutover: roughly **6 to 9 months**. Phases 2–4 need no Unity licence or GPU and run in the cloud container;
phases 1 and 5 need the Unity editor with a GPU, which means the owner's Windows PC (or CI with the licence secret for
batch builds; screenshots need a real GPU).

## 9. Working rules during the port

- **Feature freeze in the sim.** Once phase 3 starts, the Godot sim takes no new mechanics: every change would have to be
  made twice and would move the parity target. Bug fixes still land in Godot first, regenerate the affected goldens, and
  are ported. The mechanics tree's remaining items (D-62's worker control and area marking, worker schedules, story
  ventures, the map rebuild's layers) resume in C# after parity.
- **No graphics work in Godot.** From now on it would be thrown away.
- **The map rebuild (D-86, D-106)** continues as data: the authored layout (`data/maps/`) is engine-neutral, so its layers
  L2–L10 are built against the C# sim and the Unity presentation, not the Godot renderer.
- **One slice per PR, as now.** The C# side lands in reviewable slices (one system and its tests per PR), each with its
  parity evidence in the PR body.
- **No MCP server.** The skyrunner MCP was retired (D-115); `dotnet test`, the trace harness and Unity batch builds run
  directly and in CI.

## 10. Risks

| Risk | Likelihood | Effect | Mitigation |
|---|---|---|---|
| The graphics gain doesn't justify the cost | medium | months spent for a modest look | Phase 1's owner gate comes before the sim port is committed |
| Silent rule drift in the transliteration | high without tooling | bugs found late in play | The trace harness finds the first differing tick and system; the fixtures gate every phase |
| Godot-specific semantics (float32 vectors, rounding, ordering, formatting) | certain | parity failures | Section 5's `Gd` helpers, each tested against values printed by Godot |
| Dual maintenance while Godot still ships | high | double work | Sim feature freeze from phase 3; no Godot graphics work |
| Unity licensing or pricing changes | low–medium | cost | Personal is free below $200K revenue/funding; Pro is $2,310 a seat a year above it. The sim and server are plain .NET and owe nothing to Unity |
| Unity's .NET is old (C# 9, .NET Standard 2.1) | certain | some modern C# unavailable | Write to that ceiling; it's enough for this code |
| The art budget is open-ended | high | the look plateaus at placeholder art | Phase 5 order: the most-seen assets first; procedural fallbacks keep the game complete |
| Agent workflow: the Unity editor needs a GPU machine and a licence | certain | phases 1 and 5 can't run in the cloud | Phases 2–4 in the cloud; 1 and 5 on the owner's PC; CI batch builds with a licence secret |
| Build and iteration times grow | certain | slower loops | The sim's tests run in seconds under `dotnet test`, outside Unity |

## 11. Defaults taken (the owner can change any of them)

1. URP, Unity 6.3 LTS now, 6.7 LTS when it ships.
2. The C# sim and the Unity project live in their own repository, `jawaman14/skyrunner-unity` (`sim/`, `unity/`), with
   this one as its `godot/` submodule (the owner's D-113; the first default had them here, beside the Godot project).
3. Unity Personal (below the $200K threshold).
4. The dedicated server is a plain .NET console app.
5. Sim feature freeze from phase 3; no further graphics work in Godot.
6. Phase 1 (graphics slice) is a hard owner gate before phase 3 starts.

## 12. Phase 0, first steps

1. **Done.** Record D-110 (the profiling pass) and D-111 (this port) in DECISIONS.md, with this document as the tracker.
2. **Done.** `tools/trace_export.gd`: per-tick system hashes and periodic full states from a scripted Godot run; the
   open game's 60 s trace is `tests/fixtures/trace_open.txt`, Linux's, checked by CI's "parity fixtures (Linux)" job.
3. **Done.** The `skyrunner-unity` repository (D-113): `sim/` with the solution, `Skyrunner.Sim` and
   `Skyrunner.Sim.Tests`, a CI lane running `dotnet test`, and this repository as its pinned `godot/` submodule.
4. **Started.** `PyRandom`, `NpRandom` and the scalar `Gd` semantics (rounding, wrapping, `int()`, float formatting and
   parsing, `String.hash`), `GVec2`/`GVec3` and `RandomNumberGenerator` (`GdRng`) are in C#, proved against
   `tests/fixtures/gd_semantics.json`, a table the engine prints (`tools/export_gd_semantics.gd`). The table also
   holds the second batch (skyrunner-unity's A1): `sort_custom` and `sort()` tie orders, `Dictionary` order and key
   equality, `Rect2`, `Vector2i` and JSON both ways. Next: their C# helpers, then `BigNat`/`PyMath`; the slice queue
   is skyrunner-unity's `ROADMAP.md`.
5. On the owner's PC: create the Unity project (`skyrunner-unity/unity/`) at the pinned LTS with URP, and start the
   phase 1 graphics slice. The
   .NET 10 SDK and Unity Hub are installed there (D-112).
