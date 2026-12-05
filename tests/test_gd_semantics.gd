extends TestCase
## tests/fixtures/gd_semantics.json is the engine's number semantics (rounding, wrapping, float formatting and parsing,
## String.hash, sorting, JSON) and the prototype's Py, PyMath and BigNat helpers, which the C# port is tested against
## (skyrunner-unity, docs/UNITY_PORT.md section 5). It must be what this engine prints. The table is Linux's
## (CI, the parity platform): there every case is compared. Float printing
## (str, %f) goes through the C library's printf, which answers differently on Windows (msvcrt) and other platforms, so
## elsewhere those cases are skipped and the rest compared.
## After an engine upgrade, or to add cases: godot --headless --script res://tools/export_gd_semantics.gd (on Linux).

const TOOL := "res://tools/export_gd_semantics.gd"
const FIXTURE := "res://tests/fixtures/gd_semantics.json"


func _op(line: String) -> String:
	var t := line.strip_edges()
	if not t.begins_with("[\""):
		return ""
	return t.substr(2, t.find("\"", 2) - 2)


func test_the_committed_table_is_what_the_engine_prints() -> void:
	var tool_script: GDScript = load(TOOL)
	var printf_ops: Array = tool_script.PRINTF_OPS
	var linux := OS.get_name() == "Linux"
	var got_lines: PackedStringArray = (tool_script.text(tool_script.table()) as String).split("\n")
	var want_lines := FileAccess.get_file_as_string(FIXTURE).replace("\r\n", "\n").split("\n")
	check_eq(got_lines.size(), want_lines.size(), "gd_semantics.json has a different number of lines from the engine's table")
	var wrong := 0
	var skipped := 0
	for i in mini(got_lines.size(), want_lines.size()):
		var g := got_lines[i]
		var w := want_lines[i]
		if not linux and _op(w) in printf_ops:
			skipped += 1
			continue
		if g != w:
			wrong += 1
			if wrong <= 200:  # each in the file's own line format, so the fix is a paste
				print("  line %d\n    file:   %s\n    engine: %s" % [i + 1, w.strip_edges(), g.strip_edges()])
	check_eq(wrong, 0, "lines of gd_semantics.json differ from what this engine prints")
	if skipped > 0:
		print("  gd_semantics: %d float-printing cases not compared on %s (the table is Linux's)" % [skipped, OS.get_name()])


## Sorting StringNames compares their interned pointers, not their text, and a String never compares with one, so an
## array of them sorts by where they sit in memory: not reproducible, and not something the C# port could match. The
## sim holds none. This keeps it that way: no &"..." literals, no StringName(), and no Lua-style {a = 1} dictionaries,
## whose keys are StringNames.
func test_the_sim_holds_no_string_names() -> void:
	var lua_style := RegEx.create_from_string("\\{\\s*[A-Za-z_][A-Za-z0-9_]*\\s*=[^=]")
	var hits: Array = []
	for dir in ["res://scripts/sim", "res://scripts/bots", "res://scripts/balance", "res://scripts/util", "res://scripts/net"]:
		for path in _gd_files(dir):
			var lines := FileAccess.get_file_as_string(path).split("\n")
			for i in lines.size():
				var code := lines[i].strip_edges()
				if code.begins_with("#"):
					continue
				if code.contains("&\"") or code.contains("StringName(") or lua_style.search(code) != null:
					hits.append("%s:%d: %s" % [path, i + 1, code.left(100)])
	check_eq(hits.size(), 0, "StringNames in the sim:\n  " + "\n  ".join(hits))


func _gd_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out


func test_the_table_covers_every_operation_the_port_checks() -> void:
	var tool_script: GDScript = load(TOOL)
	var ops := {}
	for c: Array in tool_script.table().cases:
		ops[c[0]] = true
	for op in ["round", "snappedf", "snappedi", "posmod", "fposmod", "fmod", "wrapf", "wrapi", "int", "lerpf", "clampf",
			"is_equal_approx", "is_zero_approx", "str", "format", "format_int", "format_str", "format_multi", "to_float",
			"json_float", "string_hash", "hash", "v2_length", "v2_distance_to", "v2_normalized", "v2_move_toward", "v3_length",
			"v3_cross", "v3_lerp", "rng_seq", "v2_min", "v2_max", "sort_custom", "sort", "dict_ops", "rect2_xywh", "rect2_end",
			"rect2_grow", "rect2_has_point", "rect2_intersects", "rect2_merge", "rect2_intersection", "v2i_xy", "json_parse",
			"json_stringify", "json_stringify_f", "json_roundtrip", "py_sorted_by", "py_min_by", "py_max_by", "py_sum_by",
			"py_idiv", "py_imod", "py_wrap180", "py_clamp", "py_degrees", "py_radians", "py_round_n", "py_round_int", "py_f",
			"py_money", "py_f0", "pymath_repr", "py_float_repr", "pymath_parse", "pymath_hypot", "pymath_hypot3",
			"pymath_log1p", "pymath_frexp", "py_truthy", "py_json", "py_keep_last", "bignat", "bignat_pair"]:
		check(ops.has(op), "no %s cases" % op)
