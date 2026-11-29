extends TestCase
## tests/fixtures/gd_semantics.json is the engine's number semantics (rounding, wrapping, float formatting and parsing,
## String.hash) that the C# port's Gd helpers are tested against (sim-cs/, docs/UNITY_PORT.md section 5). It must be
## what this engine prints: run on CI's Linux build, this proves the committed table is Linux Godot's behaviour.
## After an engine upgrade, or to add cases: godot --headless --script res://tools/export_gd_semantics.gd

const TOOL := "res://tools/export_gd_semantics.gd"
const FIXTURE := "res://tests/fixtures/gd_semantics.json"


func test_the_committed_table_is_what_the_engine_prints() -> void:
	var tool_script: GDScript = load(TOOL)
	var t: Dictionary = tool_script.table()
	var want := FileAccess.get_file_as_string(FIXTURE).replace("\r\n", "\n")
	var got: String = tool_script.text(t)
	if not check(got == want, "gd_semantics.json differs from what this engine prints"):
		# name each case that moved, in the file's own line format, so the fix is a paste
		var got_lines := got.split("\n")
		var want_lines := want.split("\n")
		var shown := 0
		for i in maxi(got_lines.size(), want_lines.size()):
			var g := got_lines[i] if i < got_lines.size() else "<none>"
			var w := want_lines[i] if i < want_lines.size() else "<none>"
			if g != w and shown < 20:
				print("  line %d\n    file:   %s\n    engine: %s" % [i + 1, w.strip_edges(), g.strip_edges()])
				shown += 1


func test_the_table_covers_every_operation_the_port_checks() -> void:
	var tool_script: GDScript = load(TOOL)
	var ops := {}
	for c: Array in tool_script.table().cases:
		ops[c[0]] = true
	for op in ["round", "snappedf", "snappedi", "posmod", "fposmod", "fmod", "wrapf", "wrapi", "int", "lerpf", "clampf",
			"is_equal_approx", "is_zero_approx", "str", "format", "format_int", "format_str", "format_multi", "to_float",
			"json_float", "string_hash", "hash"]:
		check(ops.has(op), "no %s cases" % op)
