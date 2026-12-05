class_name TraceExport
extends SceneTree
## The differential trace for the C# port (docs/UNITY_PORT.md section 5; skyrunner-unity ROADMAP A4): run a scenario
## headless and write, every tick, a hash of each system's state, so the port can find the first tick and the first
## system where it differs. A system is one of the Session's object members (police, econ, ground, payroll, ...);
## "session" is the Session's own plain fields, and "statics" the sim's static variables that hold game state (STATICS).
## The header's "switches" line lists every registered switch (scripts/sim/switches.gd) and its value. Every FULL_EVERY ticks the trace also carries every system's full
## canonical state, so a difference can be read, not only located.
##
##   godot --headless --path . --script res://tools/trace_export.gd -- [--scenario open] [--seed 1] [--seconds 60]
##       [--out res://tests/fixtures/trace_open.txt]
##
## The canonical form (both engines write it; see canon()):
##   null n | bool t / f | int i<decimal> | float f<16 hex digits of the IEEE-754 bits> | String s<UTF-8 bytes>:<text>
##   Vector2 v2(<x bits>,<y bits>), Vector2i v2i(<x>,<y>), Vector3 v3(...), Rect2 r2(x,y,w,h), Color c(r,g,b,a),
##   Quaternion q(x,y,z,w), Basis b(<x column>,<y column>,<z column>): float32 components, as the bits of their doubles
##   Array and packed arrays [a,b,...] | Dictionary {k=v,...} in its own (insertion) order
##   an object o(<name>=<value>,...): its script variables sorted by name (code point order); one already open on the
##   current path is @<depth>, the Session @session, another system @<system>, a Node, Callable or Signal <node> etc.
## A system's hash is the first 16 hex digits of the SHA-256 of its canonical text (UTF-8).
##
## The trace is Linux's, the parity platform: the flight model calls the C library's sin, cos and atan2, which differ in
## the last bit between platforms, and a trace carries any such bit forward. CI's "parity fixtures (Linux)" job runs this
## tool and uploads its output; commit that file, not one made on Windows.

const DT := 1.0 / 30.0
const FULL_EVERY := 900  ## ticks between full states (30 s of game time)
## Members that are not state: the event bus and radio route calls, the mapper reads input devices.
const NOT_STATE := ["bus", "radio", "mapper"]
## The map's static data and the caches built from it: the terrain (7 MB of canonical text), the street layout, the road
## graph, the road surface (8 MB once built) and the workers' site access. Each is a system of its own, hashed at tick 0
## and in every full state but not every tick (that would take seconds a tick), and written as @<path> where the others
## hold it. A change to one shows at the next full state.
const STATIC: PackedStringArray = ["world.terrain", "world.map", "world._road_surface", "ground.graph",
	"payroll.people._access"]

## The sim's static variables that are game state, not caches or switches: they outlive a Session, so the scenario
## resets them as a fresh process has them, and the trace carries them as the "statics" system.
const STATICS: PackedStringArray = ["HQ.ZONE_CENTRE", "HQ.ZONE_FIELDS", "Island._strip", "Jobs._next_id",
	"SensorNet.AEROSTAT_POS"]

var _args := {"scenario": "open", "seed": 1, "seconds": 60.0, "out": "res://tests/fixtures/trace_open.txt"}


func _initialize() -> void:
	call_deferred("_run")


func _parse() -> void:
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		match a[i]:
			"--scenario":
				i += 1
				_args.scenario = a[i]
			"--seed":
				i += 1
				_args.seed = int(a[i])
			"--seconds":
				i += 1
				_args.seconds = float(a[i])
			"--out":
				i += 1
				_args.out = a[i]
		i += 1


func _run() -> void:
	_parse()
	var text := trace(str(_args.scenario), int(_args.seed), float(_args.seconds))
	var f := FileAccess.open(str(_args.out), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("trace: %s, %d lines, %d bytes, on %s" % [_args.out, text.count("\n"), text.length(), OS.get_name()])
	quit()


## The scenario's session. "open": the open game (every system live), solo, the city map, at HAR, the AI pilot flying.
static func scenario(name: String, seed_: int) -> Array:
	assert(name == "open", "trace_export: unknown scenario " + name)
	Jobs._next_id = 1
	Island._strip = null
	var opts: Dictionary = GameSetup.options(Roles.SOLO, seed_, false)
	opts["map_seed"] = MapCity.SEED
	opts["location"] = "HAR"
	var s := Session.new(opts)
	return [s, AutoRunner.new(s)]


## The whole trace as text: a header, then one line a tick ("<tick> <system>=<hash> ..." with only the systems whose hash
## changed since the tick before; tick 0 lists all), and every FULL_EVERY ticks a "full <tick> <system> <canonical>" line
## per system. A static system's full line carries its hash, not its text (megabytes, and the same on every run).
static func trace(name: String, seed_: int, seconds: float) -> String:
	var sr := scenario(name, seed_)
	var s: Session = sr[0]
	var runner: AutoRunner = sr[1]
	var c := Canon.new(s)
	var lines := PackedStringArray()
	var ticks := int(round(seconds / DT))
	lines.append("trace 1 scenario=%s seed=%d dt=1/30 ticks=%d full_every=%d engine=%s" % [name, seed_, ticks, FULL_EVERY,
		Engine.get_version_info().string])
	var sw := PackedStringArray()
	for n: String in Switches.PARITY + Switches.OPT_IN:
		sw.append("%s=%s" % [n, c.value(static_value(n), [])])
	sw.sort()
	lines.append("switches " + " ".join(sw))
	lines.append("systems " + " ".join(c.systems))
	lines.append("static " + " ".join(STATIC))
	var last := {}
	for t in ticks + 1:
		if t > 0:
			s.update(DT, null, runner.step(DT))
		var full := t % FULL_EVERY == 0
		c.begin_tick()
		var changed := PackedStringArray()
		for n: String in (c.systems + STATIC if full else c.systems):
			var text := c.system(n)
			var h := text.sha256_text().left(16)
			if last.get(n, "") != h:
				changed.append("%s=%s" % [n, h])
				last[n] = h
			if full:
				lines.append("full %d %s %s" % [t, n, ("#" + h) if n in STATIC else text])
		lines.append(str(t) + (" " + " ".join(changed) if not changed.is_empty() else ""))
	s.dispose()
	return "\n".join(lines) + "\n"


## A class's static variable by its name ("Jobs._next_id").
static func static_value(n: String) -> Variant:
	var p := n.split(".")
	for c: Dictionary in ProjectSettings.get_global_class_list():
		if c["class"] == p[0]:
			return (load(c["path"]) as Script).get(p[1])
	assert(false, "trace_export: no class " + p[0])
	return null


static func bits(x: float) -> String:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_double(0, x)
	return "%08x%08x" % [b.decode_u32(4), b.decode_u32(0)]


## The canonical form of one Session's state (see the header).
class Canon:
	var s: Session
	## The systems, in code point order: "session", "statics" and every object-typed script variable of the Session (null ones too:
	## a system can come and go), minus NOT_STATE.
	var systems: PackedStringArray
	var _session_fields: Array = []  ## the Session's own plain fields, sorted
	var _fields := {}  ## Script -> its script variables' names, sorted
	var _roots := {}  ## instance id -> the system name it is written as, this tick

	func _init(s_: Session) -> void:
		s = s_
		systems = PackedStringArray(["session", "statics"])
		var plain: Array = []
		for p: Dictionary in s.get_property_list():
			if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or p.name in NOT_STATE:
				continue
			if p.type == TYPE_OBJECT or (p.type == TYPE_NIL and s.get(p.name) is Object):
				systems.append(p.name)
			else:
				plain.append(p.name)
		systems.sort()
		plain.sort()
		_session_fields = plain

	## Who is a reference this tick: the Session, its systems and the static data (systems come and go).
	func begin_tick() -> void:
		_roots = {s.get_instance_id(): "session"}
		for n in systems:
			if n != "session":
				var v: Variant = s.get(n)
				if v is Object:
					_roots[v.get_instance_id()] = n
		for n: String in STATIC:
			var o: Variant = _static(n)
			if o is Object:
				_roots[o.get_instance_id()] = n

	## A static system's object, by its path from the Session ("payroll.people._access"); null while any step is.
	func _static(n: String) -> Variant:
		var o: Variant = s
		for part in n.split("."):
			if not (o is Object):
				return null
			o = (o as Object).get(part)
		return o

	## One system's canonical text; "session" is the Session's plain fields.
	func system(n: String) -> String:
		if n == "statics":
			var sp := PackedStringArray()
			for k: String in STATICS:
				sp.append(k + "=" + value(TraceExport.static_value(k), []))
			return "o(" + ",".join(sp) + ")"
		if n == "session":
			var parts := PackedStringArray()
			var path := [s.get_instance_id()]
			for k: String in _session_fields:
				parts.append(k + "=" + value(s.get(k), path))
			return "o(" + ",".join(parts) + ")"
		var v: Variant = _static(n) if n in STATIC else s.get(n)
		if not (v is Object):
			return value(v, [])
		var id: int = v.get_instance_id()
		var was: Variant = _roots.get(id)
		_roots.erase(id)  # the system itself is expanded, not referenced
		var text := value(v, [])
		if was != null:
			_roots[id] = was
		return text

	func fields(o: Object) -> Array:
		var scr: Variant = o.get_script()
		if _fields.has(scr):
			return _fields[scr]
		var names: Array = []
		for p: Dictionary in o.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				names.append(p.name)
		names.sort()
		_fields[scr] = names
		return names

	## `path`: the instance ids of the objects open above this one, so a cycle is written as @<depth>.
	func value(v: Variant, path: Array) -> String:
		match typeof(v):
			TYPE_NIL:
				return "n"
			TYPE_BOOL:
				return "t" if v else "f"
			TYPE_INT:
				return "i" + str(v)
			TYPE_FLOAT:
				return "f" + TraceExport.bits(v)
			TYPE_STRING, TYPE_STRING_NAME:
				var t := str(v)
				return "s%d:%s" % [t.to_utf8_buffer().size(), t]
			TYPE_VECTOR2:
				return "v2(%s,%s)" % [TraceExport.bits(v.x), TraceExport.bits(v.y)]
			TYPE_VECTOR2I:
				return "v2i(%d,%d)" % [v.x, v.y]
			TYPE_VECTOR3:
				return "v3(%s,%s,%s)" % [TraceExport.bits(v.x), TraceExport.bits(v.y), TraceExport.bits(v.z)]
			TYPE_RECT2:
				return "r2(%s,%s,%s,%s)" % [TraceExport.bits(v.position.x), TraceExport.bits(v.position.y),
					TraceExport.bits(v.size.x), TraceExport.bits(v.size.y)]
			TYPE_COLOR:
				return "c(%s,%s,%s,%s)" % [TraceExport.bits(v.r), TraceExport.bits(v.g), TraceExport.bits(v.b),
					TraceExport.bits(v.a)]
			TYPE_QUATERNION:
				return "q(%s,%s,%s,%s)" % [TraceExport.bits(v.x), TraceExport.bits(v.y), TraceExport.bits(v.z),
					TraceExport.bits(v.w)]
			TYPE_BASIS:
				var m: Basis = v
				return "b(%s,%s,%s)" % [value(m.x, path), value(m.y, path), value(m.z, path)]
			TYPE_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
					TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, \
					TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
				var parts := PackedStringArray()
				for x: Variant in v:
					parts.append(value(x, path))
				return "[" + ",".join(parts) + "]"
			TYPE_DICTIONARY:
				var parts := PackedStringArray()
				for k: Variant in v:
					parts.append(value(k, path) + "=" + value(v[k], path))
				return "{" + ",".join(parts) + "}"
			TYPE_CALLABLE:
				return "<callable>"
			TYPE_SIGNAL:
				return "<signal>"
			TYPE_OBJECT:
				return _object(v, path)
		return "<%s>" % type_string(typeof(v))

	func _object(o: Object, path: Array) -> String:
		if o == null or not is_instance_valid(o):
			return "n"
		var id := o.get_instance_id()
		var root: Variant = _roots.get(id)
		if root != null:
			return "@" + str(root)
		var at := path.find(id)
		if at >= 0:
			return "@%d" % at
		if o is Node:
			return "<node>"
		if o.get_script() == null:
			return "<%s>" % o.get_class()
		path.append(id)
		var parts := PackedStringArray()
		for k: String in fields(o):
			parts.append(k + "=" + value(o.get(k), path))
		path.pop_back()
		return "o(" + ",".join(parts) + ")"
