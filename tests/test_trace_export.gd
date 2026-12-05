extends TestCase
## The differential trace (tools/trace_export.gd, docs/UNITY_PORT.md section 5) that the C# port is checked against
## (skyrunner-unity ROADMAP A4/A5). Its canonical form is a contract both engines write, so its rules are pinned here;
## the committed trace must be what this engine runs. The whole 60 s trace is checked by CI's "parity fixtures (Linux)"
## job; this checks its first second, on Linux against the committed file, elsewhere against a second run.

const FIXTURE := "res://tests/fixtures/trace_open.txt"


class Node2:
	var name := "a"
	var next: Node2 = null
	var w := 0.5


func test_the_canonical_form() -> void:
	var c := TraceExport.Canon.new(Session.new({"location": "HAR"}))
	c.begin_tick()
	check_eq(c.value(null, []), "n")
	check_eq(c.value(true, []), "t")
	check_eq(c.value(-7, []), "i-7")
	check_eq(c.value(0.1, []), "f3fb999999999999a")
	check_eq(c.value(-0.0, []), "f8000000000000000")
	check_eq(c.value("Ñandú", []), "s7:Ñandú", "a string's length is its UTF-8 bytes")
	check_eq(c.value(Vector2(0.1, 2), []), "v2(3fb99999a0000000,4000000000000000)", "Vector2 is float32")
	check_eq(c.value(Vector2i(3, -4), []), "v2i(3,-4)")
	check_eq(c.value([1, "x", [2.0]], []), "[i1,s1:x,[f4000000000000000]]")
	var d := {"b": 1, "a": 2}
	d.erase("b")
	d["b"] = 3
	check_eq(c.value(d, []), "{s1:a=i2,s1:b=i3}", "a Dictionary in its own order")
	var a := Node2.new()
	var b := Node2.new()
	b.name = "b"
	a.next = b
	b.next = a
	check_eq(c.value(a, []), "o(name=s1:a,next=o(name=s1:b,next=@0,w=f3fe0000000000000),w=f3fe0000000000000)",
		"fields sorted by name, a cycle as @<depth>")


func test_the_trace_is_what_this_engine_runs() -> void:
	var text := TraceExport.trace("open", 1, 1.0)
	var got := text.split("\n")
	check(got.size() > 30, "a trace was written")
	check(got[1].begins_with("switches ") and got[1].contains(" Jobs.ISLAND_BOARD=t "), "the switches")
	check(got[2].begins_with("systems ") and got[2].contains(" police ") and got[2].contains(" statics "), "the systems")
	if OS.get_name() == "Linux":
		var want := FileAccess.get_file_as_string(FIXTURE).replace("\r\n", "\n").split("\n")
		check(want.size() > got.size(), "trace_open.txt is the longer run")
		var wrong := 0
		for i in range(1, mini(got.size() - 1, want.size())):
			if got[i] != want[i]:
				wrong += 1
				if wrong <= 3:
					print("  line %d\n    file:   %s\n    engine: %s" % [i + 1, want[i].left(300), got[i].left(300)])
		check_eq(wrong, 0, "lines of trace_open.txt differ from this engine's run; regenerate it from CI's parity fixtures artifact")
	else:
		check_eq(TraceExport.trace("open", 1, 1.0), text, "the same scenario traces the same twice")
