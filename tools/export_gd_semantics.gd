extends SceneTree
## The engine's own number semantics, printed by Godot, for the C# port (docs/UNITY_PORT.md section 5): rounding,
## snapping, wrapping, modulo, truncation, the float formatting the message log and saves are written with, and float
## parsing. The C# helpers (skyrunner-unity: sim/Skyrunner.Sim/Gd/) are tested against this table, and tests/test_gd_semantics.gd
## checks that the committed table is still what the engine prints, so on CI it is Linux Godot's behaviour, not a guess.
##
##   godot --headless --script res://tools/export_gd_semantics.gd     # rewrites tests/fixtures/gd_semantics.json
##
## The table is Linux's (glibc), the platform CI and the parity runs use. Float printing (str, %f) goes through the C
## library's printf, which on Windows (msvcrt) works from 17 significant digits and rounds ties up, where glibc rounds
## the exact value with ties to even ("%.1f" % 0.25 is "0.3" on Windows, "0.2" on Linux). So regenerate on Linux; on
## another platform the PRINTF_OPS cases come out as that platform's and must not be committed.
##
## Floats are written as their IEEE-754 bit patterns (16 hex digits): exact, and -0.0 survives. Each case is
## [operation, arguments, result]; the operation fixes the argument types (see the C# reader).

const OUT := "res://tests/fixtures/gd_semantics.json"
## The operations whose answer is the platform C library's printf (see above).
const PRINTF_OPS := ["str", "format", "format_multi"]

## Only values every platform's round() agrees on. Godot calls the C library's round, and they differ just below a
## half: on Linux (glibc, what CI runs) round(0.49999999999999994) is 0, on the official Windows build (MinGW, which
## computes ceil(x) - x and loses the last bit) it is 1. The C# port follows C and Linux: see GdExtraTests.
const ROUND := [0.5, 1.5, 2.5, -0.5, -1.5, -2.5, 0.4999999999999999, 2.675, -2.675, 123.456,
	-123.5, 4503599627370497.0, 1e300, 0.0, -0.0, -0.4, 2.4999999999999996]
const SNAPPED := [[2.5, 1.0], [-2.5, 1.0], [0.15, 0.1], [0.25, 0.1], [-0.25, 0.1], [1234.5678, 0.01], [7.0, 0.0],
	[-7.3, 0.5], [1e-7, 0.001], [33.333, 5.0], [0.35, 0.1], [-0.35, 0.1], [99.95, 0.1]]
const SNAPPEDI := [[17.0, 5], [-12.0, 5], [7.5, 5], [-7.5, 5], [12.0, 0]]
const POSMOD := [[-7, 3], [7, -3], [-7, -3], [7, 3], [0, 5], [-6, 3], [-1, 360]]
const FPOSMOD := [[-7.5, 3.0], [7.5, -3.0], [5.0, 2.5], [-1e-20, 360.0], [-0.0, 3.0], [725.0, 360.0], [-0.5, 1.0]]
const FMOD := [[-7.5, 3.0], [7.5, -3.0], [725.0, 360.0], [-725.0, 360.0]]
const WRAPF := [[370.0, 0.0, 360.0], [-10.0, 0.0, 360.0], [360.0, 0.0, 360.0], [190.0, -180.0, 180.0],
	[-180.0, -180.0, 180.0], [180.0, -180.0, 180.0], [359.9999999, 0.0, 360.0], [5.0, 3.0, 3.0], [-540.0, -180.0, 180.0],
	[179.999999999, -180.0, 180.0]]
const WRAPI := [[370, 0, 360], [-10, 0, 360], [360, 0, 360], [-1, 0, 3], [5, 3, 3], [-7, -3, 3]]
const TRUNC := [2.9, -2.9, 0.5, -0.5, 1e18, -1e18, 4503599627370495.5, -0.0]
const LERPF := [[0.0, 10.0, 0.3], [1.0, 3.0, 0.5], [-5.0, 5.0, 1.0], [0.1, 0.7, 0.9], [1e16, 1.0, 0.5]]
const APPROX := [[1.0, 1.000001], [1.0, 1.00001], [0.0, 0.000009], [0.0, 0.00001], [100000.0, 100000.5],
	[100000.0, 100001.5], [-3.0, -3.0]]
const STR := [0.0, -0.0, 1.0, -1.0, 0.1, 0.5, 1.0 / 3.0, 2.0 / 3.0, 10.0, 10.5, 100.25, 123456.789, 1234567.891, 1e14,
	1e15, 1e16, 1e17, 1e20, 1e-5, 1e-10, 0.000123456, 3.14159265358979, 9.999999999999999, 99.99999999999, 1e300,
	12345678901234.5, -2.5, 2.675, 0.30000000000000004, 1e-4, 123.0, -45.125, 7e22, 0.1 + 0.2, 1.0 / 7.0, 98765.4321,
	1e-20, -1e-20, 5e-15, 1e15 + 0.25, 1e15 + 0.375, 4503599627370495.5, 1e19, -1e19, 9.5e18, 1e-300,
	999.9999999999999, 1e3 - 1e-13, 10.000000000000002, 9.223372036854775807e18, -9.223372036854775808e18,
	1e14 + 0.5, 123456789012345.67, 1e14 + 0.25, 3e15 + 0.5]
## Built by arithmetic, not as literals: GDScript's literal parser (the same one as to_float, below) is not exact.
## 1e15 + 0.25 has 18 significant digits ending in 5, a tie at the 17th digit.
const FORMATS := ["%.0f", "%.1f", "%.2f", "%.3f", "%f", "%s", "%d", "%6.1f", "%06.2f", "%+.1f", "%-7.2f|", "%.1f%%"]
const FORMATTED := [0.0, -0.0, 0.5, 1.5, 2.5, -2.5, 0.125, 0.375, 2.675, 0.05, 0.15, 0.25, 0.35, 0.45, -0.04,
	1234567.891, 1e20, 99.95, 99.995, 1.0 / 3.0, -1.0 / 3.0, 1e-7, 12.0, -0.6, 1000000.5, 0.0049999,
	1e15 + 0.25, 1e15 + 0.375, 1e15 + 0.125, 1e15 + 0.625, 3e15 + 0.5, 4503599627370495.5, 1e300, -1e-20, 5e-15]
const PARSE := ["1.1", "0.1", "3.14159265358979", "123.456e-7", "2.675", "1e23", "0.30000000000000004", "-0.0",
	"12.5", "  12.5", "12.5abc", "-7", "1234567.891", "9007199254740993", "0.000001", "2.2250738585072014e-308",
	"1.7976931348623157e308", "4.35", "0.29", "1.15", "8.3e-5", "6.02214076e23", "99.95", "0.1e1", ".5", "5.",
	"1.0000000000000002", "123456789.123456789", "1.5e", "1.5e+", "2.5E-x", "-", "", "+3.25", "1e-400", "1e400",
	"0.000000000000000000001234", "12345678901234567890123", "1_000.5", "\t\n7.5", "1,5", "0x1A", "inf", "nan"]
const INT_FORMATS := ["%d", "%3d", "%03d", "%-4d|", "%+d", "%x", "%X", "%o", "%ux", "%5d", "%s", "%c"]
const INTS := [0, 5, -5, 42, 65, 1234567, -1234567, 255, -255, 9223372036854775807, -9223372036854775807 - 1]
const STR_FORMATS := ["%s", "%5s|", "%-5s|", "[%s]", "%c"]
const STRS := ["", "z", "ab", "abcdefg", "Ñandú", "🙂"]
## Mixed arguments, the way the message log formats: [format, [arguments]].
const MULTI := [["%s: %d / %.1f%%", ["HAR", 3, 2.25]], ["%s|%s|%s", [true, false, null]], ["%*d|%-*d|", [5, 42, 4, 7]],
	["%.*f", [2, 3.14159]], ["$%d (%s)", [1500, "paid"]], ["%s %s", [7, 0.5]], ["%5.1f%%", [-12.25]]]
const CLAMPF := [[5.0, 0.0, 10.0], [-1.0, 0.0, 10.0], [11.0, 0.0, 10.0], [5.0, 10.0, 0.0], [-0.0, 0.0, 1.0]]
## String.hash() seeds the map layout's parcels (costa_brava_plan.gd) and a few sim streams; hash(String) the races.
const HASH := ["", "a", "abc", "port/0/0/0/0", "car-HAR", "air-QRY", "Ñandú", "日本", "🙂x", "a long id, with spaces and 123"]
## Vector2 and Vector3 hold float32 components (real_t): a double is rounded on the way in, and every operation runs in
## float32. Only the operations the sim calls, all exact IEEE arithmetic and sqrt (no sin, cos or atan2, which are the
## platform's). The pairs are each vector with the next.
const V2 := [[0.1, 0.2], [3.0, 4.0], [-1.5, 2.25], [0.001, -7.77], [123456.789, -0.001], [0.0, 0.0], [16000.0, -16000.0],
	[1e-20, 1e-20], [0.3, 0.3], [-22627.4, 0.7]]
const V3 := [[0.1, 0.2, 0.3], [1.0, 2.0, 2.0], [-1.5, 2.25, -3.125], [16000.0, 120.5, -16000.0], [0.0, 0.0, 0.0],
	[0.001, -0.001, 7.77], [1e-20, 0.0, 1e-20]]
## RandomNumberGenerator (PCG32), which draws the map layout's parcels, seeded as costa_brava_plan.gd does with a hash.
const RNG_SEEDS := [0, 1, 42, 12345, -1, 9223372036854775807, 1804151494, 1112201459]


func _initialize() -> void:
	var t := table()
	var out := text(t)
	var kept := 0
	if OS.get_name() != "Linux" and FileAccess.file_exists(OUT):
		# the float-printing cases must stay Linux's: keep the committed line for each one that is already there
		var res := keep_linux_printf(out, FileAccess.get_file_as_string(OUT).replace("\r\n", "\n"))
		out = res[0]
		kept = res[1]
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(out)
	f.close()
	print("gd_semantics: wrote %d cases to %s" % [(t.cases as Array).size(), OUT])
	if OS.get_name() != "Linux":
		print("gd_semantics: on %s, kept the committed Linux line for %d %s cases; any new ones are this platform's printf, so fill them from a Linux run before committing" % [OS.get_name(), kept, PRINTF_OPS])
	quit()


## The key of a case line: everything before its result ("[op,[args],").
static func _key(line: String) -> String:
	var t := line.strip_edges().trim_suffix(",")
	var depth := 0
	for i in t.length():
		var c := t[i]
		if c == "[":
			depth += 1
		elif c == "]":
			depth -= 1
			if depth == 1:
				return t.substr(0, i + 1)
	return t


## [text, count]: new_text with each PRINTF_OPS line replaced by old_text's line for the same case, where it has one.
static func keep_linux_printf(new_text: String, old_text: String) -> Array:
	var old := {}
	for line in old_text.split("\n"):
		old[_key(line)] = line
	var lines := new_text.split("\n")
	var kept := 0
	for i in lines.size():
		var t := lines[i].strip_edges()
		for op: String in PRINTF_OPS:
			if t.begins_with("[\"%s\"," % op) and old.has(_key(lines[i])):
				var comma := lines[i].ends_with(",")
				lines[i] = (old[_key(lines[i])] as String).trim_suffix(",") + ("," if comma else "")
				kept += 1
	return ["\n".join(lines), kept]


## The committed file's exact text: one case a line, so a diff shows which case moved.
static func text(t: Dictionary) -> String:
	var lines := PackedStringArray()
	for c: Array in t.cases:
		lines.append("    " + JSON.stringify(c))
	return "{\n  \"engine\": %s,\n  \"cases\": [\n%s\n  ]\n}\n" % [JSON.stringify(t.engine), ",\n".join(lines)]


## A float as its IEEE-754 bit pattern, high word first.
static func bits(x: float) -> String:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_double(0, x)
	return "%08x%08x" % [b.decode_u32(4), b.decode_u32(0)]


static func _fbits(xs: Array) -> Array:
	return xs.map(func(x: float) -> String: return bits(x))


## A format argument with its type: ["f", bits], ["i", n], ["s", text], ["b", flag] or ["n"] for null.
static func _typed(v: Variant) -> Array:
	match typeof(v):
		TYPE_FLOAT:
			return ["f", bits(v)]
		TYPE_INT:
			return ["i", v]
		TYPE_STRING:
			return ["s", v]
		TYPE_BOOL:
			return ["b", v]
	return ["n"]


static func table() -> Dictionary:
	var cases: Array = []
	for x: float in ROUND:
		cases.append(["round", _fbits([x]), bits(round(x))])
	for a: Array in SNAPPED:
		cases.append(["snappedf", _fbits(a), bits(snappedf(a[0], a[1]))])
	for a: Array in SNAPPEDI:
		cases.append(["snappedi", [bits(a[0]), a[1]], snappedi(a[0], a[1])])
	for a: Array in POSMOD:
		cases.append(["posmod", a, posmod(a[0], a[1])])
	for a: Array in FPOSMOD:
		cases.append(["fposmod", _fbits(a), bits(fposmod(a[0], a[1]))])
	for a: Array in FMOD:
		cases.append(["fmod", _fbits(a), bits(fmod(a[0], a[1]))])
	for a: Array in WRAPF:
		cases.append(["wrapf", _fbits(a), bits(wrapf(a[0], a[1], a[2]))])
	for a: Array in WRAPI:
		cases.append(["wrapi", a, wrapi(a[0], a[1], a[2])])
	for x: float in TRUNC:
		cases.append(["int", _fbits([x]), int(x)])
	for a: Array in LERPF:
		cases.append(["lerpf", _fbits(a), bits(lerpf(a[0], a[1], a[2]))])
	for a: Array in APPROX:
		cases.append(["is_equal_approx", _fbits(a), is_equal_approx(a[0], a[1])])
		cases.append(["is_zero_approx", _fbits([a[1] - a[0]]), is_zero_approx(a[1] - a[0])])
	for x: float in STR:
		cases.append(["str", _fbits([x]), str(x)])
	for fmt: String in FORMATS:
		for x: float in FORMATTED:
			cases.append(["format", [fmt, bits(x)], fmt % x])
	var json_number := RegEx.create_from_string("^-?(0|[1-9][0-9]*)(\\.[0-9]+)?([eE][+-]?[0-9]+)?$")
	for s: String in PARSE:
		cases.append(["to_float", [s], bits(s.to_float())])
		if json_number.search(s) != null:
			var parsed: Array = JSON.parse_string("[" + s + "]")
			cases.append(["json_float", [s], bits(float(parsed[0]))])
	for fmt: String in INT_FORMATS:
		for v: int in INTS:
			if fmt != "%c" or (v >= 32 and v < 0xd800):  # Godot's JSON writer leaves control characters raw
				cases.append(["format_int", [fmt, v], fmt % v])
	for fmt: String in STR_FORMATS:
		for s: String in STRS:
			if fmt != "%c" or s.length() == 1:
				cases.append(["format_str", [fmt, s], fmt % s])
	for m: Array in MULTI:
		cases.append(["format_multi", [m[0], (m[1] as Array).map(_typed)], m[0] % m[1]])
	for a: Array in CLAMPF:
		cases.append(["clampf", _fbits(a), bits(clampf(a[0], a[1], a[2]))])
	for s: String in HASH:
		cases.append(["string_hash", [s], s.hash()])
		cases.append(["hash", [s], hash(s)])
	_vector_cases(cases)
	for seed_: int in RNG_SEEDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_
		var seq: Array = []
		for i in 4:
			seq.append(["f", bits(rng.randf())])
		for r: Array in [[20, 24], [14, 20], [0.7, 1.0], [-3.5, 3.5]]:
			seq.append(["f", bits(rng.randf_range(r[0], r[1]))])
		seq.append(["i", rng.randi()])
		seq.append(["i", rng.randi()])
		for r: Array in [[0, 9], [0, 9], [-5, 5], [3, 3], [10, 1], [-2147483648, 2147483647], [0, 1]]:
			seq.append(["i", rng.randi_range(r[0], r[1])])
		seq.append(["f", bits(rng.randf())])
		cases.append(["rng_seq", [seed_], seq])
	return {"engine": Engine.get_version_info().string, "cases": cases}


static func _v2(v: Vector2) -> Array:
	return [bits(v.x), bits(v.y)]


static func _v3(v: Vector3) -> Array:
	return [bits(v.x), bits(v.y), bits(v.z)]


static func _vector_cases(cases: Array) -> void:
	var lo := Vector2(-1, -1)
	var hi := Vector2(1, 1)
	for i in V2.size():
		var p: Array = V2[i]
		var q: Array = V2[(i + 1) % V2.size()]
		var a := Vector2(p[0], p[1])
		var b := Vector2(q[0], q[1])
		var ab := _fbits([p[0], p[1], q[0], q[1]])
		cases.append(["v2_xy", _fbits(p), _v2(a)])
		cases.append(["v2_length", _fbits(p), bits(a.length())])
		cases.append(["v2_length_squared", _fbits(p), bits(a.length_squared())])
		cases.append(["v2_normalized", _fbits(p), _v2(a.normalized())])
		cases.append(["v2_abs", _fbits(p), _v2(a.abs())])
		cases.append(["v2_orthogonal", _fbits(p), _v2(a.orthogonal())])
		for s: float in [2.5, 0.1, -3.0]:
			cases.append(["v2_mul_s", _fbits([p[0], p[1], s]), _v2(a * s)])
			cases.append(["v2_div_s", _fbits([p[0], p[1], s]), _v2(a / s)])
		cases.append(["v2_limit_length", _fbits([p[0], p[1], 1.0]), _v2(a.limit_length(1.0))])
		cases.append(["v2_clamp", _fbits([p[0], p[1], lo.x, lo.y, hi.x, hi.y]), _v2(a.clamp(lo, hi))])
		cases.append(["v2_add", ab, _v2(a + b)])
		cases.append(["v2_sub", ab, _v2(a - b)])
		cases.append(["v2_mul", ab, _v2(a * b)])
		cases.append(["v2_dot", ab, bits(a.dot(b))])
		cases.append(["v2_cross", ab, bits(a.cross(b))])
		cases.append(["v2_distance_to", ab, bits(a.distance_to(b))])
		cases.append(["v2_distance_squared_to", ab, bits(a.distance_squared_to(b))])
		cases.append(["v2_lerp", ab + _fbits([0.3]), _v2(a.lerp(b, 0.3))])
		cases.append(["v2_move_toward", ab + _fbits([0.5]), _v2(a.move_toward(b, 0.5))])
		cases.append(["v2_move_toward", ab + _fbits([1e9]), _v2(a.move_toward(b, 1e9))])
	for i in V3.size():
		var p: Array = V3[i]
		var q: Array = V3[(i + 1) % V3.size()]
		var a := Vector3(p[0], p[1], p[2])
		var b := Vector3(q[0], q[1], q[2])
		var ab := _fbits([p[0], p[1], p[2], q[0], q[1], q[2]])
		cases.append(["v3_xyz", _fbits(p), _v3(a)])
		cases.append(["v3_length", _fbits(p), bits(a.length())])
		cases.append(["v3_length_squared", _fbits(p), bits(a.length_squared())])
		cases.append(["v3_normalized", _fbits(p), _v3(a.normalized())])
		for s: float in [2.5, 0.1]:
			cases.append(["v3_mul_s", _fbits([p[0], p[1], p[2], s]), _v3(a * s)])
			cases.append(["v3_div_s", _fbits([p[0], p[1], p[2], s]), _v3(a / s)])
		cases.append(["v3_add", ab, _v3(a + b)])
		cases.append(["v3_sub", ab, _v3(a - b)])
		cases.append(["v3_dot", ab, bits(a.dot(b))])
		cases.append(["v3_cross", ab, _v3(a.cross(b))])
		cases.append(["v3_distance_to", ab, bits(a.distance_to(b))])
		cases.append(["v3_lerp", ab + _fbits([0.3]), _v3(a.lerp(b, 0.3))])
