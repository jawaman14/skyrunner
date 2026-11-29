extends SceneTree
## The 32 km map's profiling pass (D-110): is there a wall the engine can't get past? Two parts, one report.
##
##   sim     headless: an open game (every system live, the AI flying) stepped at the game's 30 Hz; the cost of
##           Session.update per tick (mean, p50, p95, p99, max) and the build time of the world and the session.
##   render  a fixed camera route over the whole map (downtown at street level and from above, the four quarters,
##           an overview from 3 km); per stop the frame time and the renderer's counters (draw calls, primitives,
##           objects), then the scene's node count and memory.
##
## Also an exact number: the float32 spacing at the map's edge and corner, the jitter a 32 km world costs a
## single-precision engine.
##
##   godot --headless --path . --script res://tools/map_profile.gd -- sim [--seconds 600] [--out report.json]
##   xvfb-run godot --path . --rendering-method gl_compatibility --script res://tools/map_profile.gd -- render [--quality high] [--out r.json]
##
## Counters (draw calls, primitives, objects, nodes, ticks) are the machine-independent part; milliseconds are the
## machine's, so compare a run only with one made on the same machine and settings. Not a CI gate.

const DT := 1.0 / 30.0
const WARM := 60
const SAMPLE := 120

var _args := {"mode": "sim", "seconds": 600.0, "quality": "high", "out": ""}
var _report := {}
# render state
var _stops: Array = []  ## [name, position (Godot), look target (Godot)]
var _stop := 0
var _frame := 0
var _prev := 0
var _ms: Array = []
var _counters := {}
var _camera: Camera3D
var _scene: Node3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		match a[i]:
			"sim", "render":
				_args.mode = a[i]
			"--seconds":
				i += 1
				_args.seconds = float(a[i])
			"--quality":
				i += 1
				_args.quality = a[i]
			"--out":
				i += 1
				_args.out = a[i]
		i += 1
	_report = {"mode": _args.mode, "map": "Costa Brava", "world_size_m": World.SIZE_M, "precision": precision(),
		"engine": Engine.get_version_info().string, "cpu": OS.get_processor_name(), "threads": OS.get_processor_count()}
	if _args.mode == "sim":
		_sim()
		_finish()
	else:
		call_deferred("_render_setup")


## Float32 spacing (one unit in the last place) at a coordinate: the smallest step a single-precision position can
## take there, which is the jitter a camera or a vertex shows that far from the origin.
static func ulp32(v: float) -> float:
	var e: int = int(floor(log(absf(v)) / log(2.0)))
	return pow(2.0, e - 23)


static func precision() -> Dictionary:
	var edge := World.HALF
	var corner := World.HALF * sqrt(2.0)
	return {"edge_m": edge, "corner_m": corner, "ulp_edge_mm": ulp32(edge) * 1000.0, "ulp_corner_mm": ulp32(corner) * 1000.0,
		"note": "World is centred on the origin, so the furthest point is the corner. Under about 1 cm is not visible as jitter in a cockpit or at walking height."}


static func stats(samples: Array) -> Dictionary:
	var s := samples.duplicate()
	s.sort()
	var total := 0.0
	for v in s:
		total += float(v)
	var n := s.size()
	return {"n": n, "mean": snappedf(total / n, 0.001), "p50": snappedf(float(s[n / 2]), 0.001),
		"p95": snappedf(float(s[int(n * 0.95)]), 0.001), "p99": snappedf(float(s[int(n * 0.99)]), 0.001), "max": snappedf(float(s[n - 1]), 0.001)}


func _sim() -> void:
	var t0 := Time.get_ticks_usec()
	World.use_map(MapCity.SEED)
	var world := World.new()
	var t1 := Time.get_ticks_usec()
	var opts: Dictionary = GameSetup.options(Roles.SOLO, 3, false)
	opts["world"] = world
	opts["location"] = "HAR"
	var s := Session.new(opts)
	var t2 := Time.get_ticks_usec()
	var runner := AutoRunner.new(s)
	var ms: Array = []
	var spikes: Array = []  ## ticks over a 60 fps frame: [game time, ms, the last message]
	var ticks := int(float(_args.seconds) / DT)
	for k in ticks:
		var c := runner.step(DT)
		var a := Time.get_ticks_usec()
		s.update(DT, null, c)
		var took := (Time.get_ticks_usec() - a) / 1000.0
		ms.append(took)
		if took > 1000.0 / 60.0:
			spikes.append([snappedf(s.time, 0.1), snappedf(took, 0.1), str(s.messages[-1][1]) if not s.messages.is_empty() else ""])
	var tick := stats(ms)
	# The frame budget at 60 fps is 16.7 ms; the sim's share of it is what the renderer can't have.
	tick["share_of_60fps_frame_p95"] = snappedf(float(tick.p95) / (1000.0 / 60.0), 0.001)
	_report["sim"] = {"seconds": _args.seconds, "ticks": ticks, "world_build_ms": (t1 - t0) / 1000.0, "session_build_ms": (t2 - t1) / 1000.0,
		"update_ms": tick, "spikes_over_16ms": spikes.size(), "worst_spikes": _worst(spikes), "buildings": _count_buildings(world), "roads": world.map.roads.size(), "static_memory_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1)}
	s.dispose()


static func _worst(spikes: Array) -> Array:
	var w := spikes.duplicate()
	w.sort_custom(func(p, q): return float(p[1]) > float(q[1]))
	return w.slice(0, 10)


static func _count_buildings(world: World) -> int:
	return world.map.buildings.size()


func _render_setup() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var t0 := Time.get_ticks_usec()
	World.use_map(MapCity.SEED)
	var world := World.new()
	var t1 := Time.get_ticks_usec()
	var ws := WorldScene.new().setup(world, Quality.get_preset(str(_args.quality)))
	root.add_child(ws)
	ws.hour = 14
	ws.time_scale = 0
	_scene = ws
	var t2 := Time.get_ticks_usec()
	_report["render"] = {"quality": _args.quality, "resolution": "1280x720", "world_build_ms": (t1 - t0) / 1000.0, "scene_build_ms": (t2 - t1) / 1000.0, "stops": {}}
	var c := MapCity.CITY_C
	var q := World.HALF * 0.6
	_add_stop("downtown_street", c.x, c.y, 2.0, c.x + 200.0, c.y + 30.0, world)
	_add_stop("downtown_300m", c.x, c.y - 900.0, 300.0, c.x, c.y + 400.0, world)
	_add_stop("harbour_80m", MapCity.LAW_AT.x, MapCity.LAW_AT.y + 400.0, 80.0, MapCity.LAW_AT.x - 1200.0, MapCity.LAW_AT.y - 200.0, world)
	for quarter in [["ne", 1, 1], ["nw", -1, 1], ["se", 1, -1], ["sw", -1, -1]]:
		var x: float = q * float(quarter[1])
		var y: float = q * float(quarter[2])
		_add_stop("quarter_" + str(quarter[0]) + "_150m", x, y, 150.0, x * 0.5, y * 0.5, world)
	_add_stop("overview_3km", 0.0, -World.HALF, 3000.0, 0.0, 0.0, world)
	_camera = Camera3D.new()
	_camera.far = 40000.0
	ws.add_child(_camera)
	_camera.current = true
	_place()
	_prev = Time.get_ticks_usec()
	process_frame.connect(_on_frame)


## A stop: the camera `alt` metres above the ground at (x, y) in sim coordinates, looking at the ground at (lx, ly).
func _add_stop(id: String, x: float, y: float, alt: float, lx: float, ly: float, world: World) -> void:
	var from := MeshBuilder.to_godot([x, y, world.ground(x, y) + alt])
	var to := MeshBuilder.to_godot([lx, ly, world.ground(lx, ly) + 2.0])
	_stops.append([id, from, to])


func _place() -> void:
	var st: Array = _stops[_stop]
	_camera.global_position = st[1]
	_camera.look_at(st[2])
	_frame = 0
	_ms = []
	_counters = {"draw_calls": 0, "primitives": 0, "objects": 0}


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _frame >= WARM:
		_ms.append((now - _prev) / 1000.0)
		_counters.draw_calls = maxi(_counters.draw_calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_counters.primitives = maxi(_counters.primitives, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		_counters.objects = maxi(_counters.objects, int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
	_prev = now
	_frame += 1
	if _frame < WARM + SAMPLE:
		return
	var r: Dictionary = _report.render
	var entry := {"frame_ms": stats(_ms)}
	entry.merge(_counters)
	r.stops[_stops[_stop][0]] = entry
	_stop += 1
	if _stop < _stops.size():
		_place()
		return
	process_frame.disconnect(_on_frame)
	r["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	r["video_memory_mb"] = snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)
	r["static_memory_mb"] = snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1)
	r["renderer"] = RenderingServer.get_video_adapter_name()
	_finish()


func _finish() -> void:
	var line := JSON.stringify(_report)
	print("MAP_PROFILE_JSON ", line)
	if str(_args.out) != "":
		var f := FileAccess.open(str(_args.out), FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  "))
	quit()
