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
## The operations whose answer is the platform C library's printf (see above). JSON.stringify prints floats the same way.
const PRINTF_OPS := ["str", "format", "format_multi", "json_stringify_f", "json_roundtrip"]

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

## Array.sort_custom is Godot's introsort (SortArray): unstable, with a tie order of its own, and many of the sim's 21
## comparators compare one key that ties (a.skill > b.skill, a.loyalty > b.loyalty). Each case sorts the integers
## 0..n-1, laid out in a pattern, by the key v % m, so the tie order shows in the result. Sizes cross the insertion
## sort threshold (16) and the introsort recursion.
const SORT_SIZES := [0, 1, 2, 3, 5, 8, 15, 16, 17, 24, 32, 33, 64, 100, 257]
const SORT_PATTERNS := ["random", "sorted", "reversed", "organ"]
const SORT_MODS := [3, 10]
## Array.sort() (Variant's <, through the same introsort): the sim sorts ids, names and keys. Values that are equal but
## not the same (1 and 1.0, 0.0 and -0.0) keep an order of their own; strings compare by code point, not UTF-16 unit.
## StringNames are left out: their < compares the interned pointers, not the text, so an array holding them sorts by
## where they happen to sit in memory (a mixed StringName/String array came out as &"c", &"a", &"b", "a", ...).
const SORTS := [
	[5, 3, 9, 3, -1, 0, 7, -1, 2],
	[0.5, -0.0, 0.0, -1.5, 0.0, -0.0, 1e300, -1e300, 2.5, INF, -INF],
	[2, 1.0, 1, 0.5, 2.0, 1, 1.0, 0, -0.0, 0.0],
	["b", "a", "B", "A", "", "ab", "aB", "é", "e", "z", "Ñ", "N", "🙂", "～", "10", "9", "1", "a"],
]
## Dictionary keeps insertion order, and which keys are the same key (1 and 1.0? "a" and &"a"? 0.0 and -0.0? NaN?)
## decides what a run of writes leaves. Each case is [op, key, value] steps and the dictionary they leave, in order.
const DICT_SEQS := [
	[["set", "b", 1], ["set", "a", 2], ["set", "c", 3], ["erase", "a", null], ["set", "a", 4], ["set", "b", 5]],
	[["set", 1, "i"], ["set", 1.0, "f"], ["set", "1", "s"], ["set", &"1", "sn"], ["set", true, "b"]],
	[["set", 0.0, "z"], ["set", -0.0, "nz"], ["set", NAN, "n1"], ["set", NAN, "n2"]],
	[["set", Vector2i(1, 2), "a"], ["set", Vector2i(2, 1), "b"], ["set", Vector2(1, 2), "c"], ["set", Vector2i(1, 2), "d"]],
	[["set", "x", 1], ["set", "y", 2], ["merge", {"z": 3, "x": 9}, false]],
	[["set", "x", 1], ["set", "y", 2], ["merge", {"z": 3, "x": 9}, true]],
	[["set", "k1", 1], ["set", "k2", 2], ["clear", null, null], ["set", "k2", 3], ["set", "k1", 4]],
	[["set", &"a", 1], ["set", "a", 2], ["set", "b", 3], ["set", &"b", 4]],
]
## Rect2 (float32, like Vector2): the road network's segment bounds, the districts' outlines, the corridor tests. The
## pairs are each rect with the next. Rects with a negative size get only the methods that don't check for one (the
## others print an error in a debug build).
const R2 := [[0.0, 0.0, 10.0, 10.0], [5.0, 5.0, 10.0, 10.0], [10.0, 0.0, 5.0, 5.0], [-4400.0, -10800.0, 1600.0, 1500.0],
	[0.1, 0.2, 0.3, 0.4], [3.0, 4.0, -2.0, -1.0], [0.0, 0.0, 0.0, 0.0], [0.001, -7.77, 123456.789, 0.001]]
## Vector2i holds 32-bit ints: a GDScript int is cut to its low 32 bits on the way in. The sim keys grids by it.
const V2I := [[0, 0], [1, -1], [2147483647, -2147483648], [2147483648, -2147483649], [4294967301, -4294967301],
	[9223372036854775807, -9223372036854775807 - 1]]
## JSON as the saves read and write it (session_state.gd; save_vars.gd's through_json is JSON.parse_string(JSON.stringify(d))).
const JSON_TEXTS := ["1", "1.0", "-0", "-0.0", "1e3", "1E-2", "0.1", "2.675", "9007199254740993", "123456789012345678901",
	"-1", "[1, 2.5, -3, 1e2]", "{\"b\": 1, \"a\": [true, false, null], \"c\": {\"z\": 0, \"y\": \"s\"}}",
	"\"\\u00e9\\n\\t\\\"\\\\/\"", "\"\\ud83d\\ude00\"", "\"🙂\"", "  [ ]  ", "{}", "{\"a\": 1, \"a\": 2, \"b\": 3}", "true", "null"]
## Values without floats, whose text is the same on every platform. Floats go through printf (json_stringify_f).
const JSON_VALUES := [0, -1, 9223372036854775807, -9223372036854775807 - 1, true, false, null, "",
	"a\"b\\c/d\n\t\r\b\f", "é", "🙂", "<>&'", [], {}, [1, [2, [3]]], {"b": 1, "a": 2, "c": {"z": [1, 2], "y": {}}},
	{1: "x", 2: "y"}, {&"k": 1}, [{"b": [], "a": {}}]]
const JSON_FLOAT_VALUES := [[1.0, 0.5, -0.0], {"b": 2.5, "a": 1.0}]
const JSON_INDENTS := ["", "  ", "\t"]

## The prototype's helpers (scripts/util/py.gd, py_math.gd, big_nat.gd): GDScript, not the engine, but run by it, and
## nothing else pins them down. Their maths is exact (BigNat) or plain IEEE arithmetic, so none of these cases goes
## through printf: every platform prints the same rows. Finite values of 2^1023 and above are left out: PyMath.frexp
## divides by pow(2, 1024), which is inf, and never returns. Subnormals are built by multiplying: the literal parser
## reads 5e-324 or 1e-310 as 0.
## sorted_by (stable merge sort), min_by and max_by (the first best) over items 0..n-1 keyed by these lists.
const PY_KEYS := [
	[3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5, 8, 9, 7, 9, 3, 2, 3, 8, 4, 6, 2, 6, 4, 3, 3, 8, 3, 2, 7, 9, 5, 0, 2, 8, 8, 4, 1, 9, 7],
	[3, 1.0, 1, 2.5, -0.0, 0.0, 1, 3.0, 2, -0.0],
	[2.0, NAN, 1.0, NAN, 0.5, 3.0, -1.0],
	["b", "a", "B", "", "ab", "é", "e", "🙂", "～", "a", "b"],
	[-1e300, 1e300, INF, -INF, 0.30000000000000004, 0.3, (1e-300 * 5e-24), 0.0, -INF, 1e300],
	[7], [],
]
const PY_SUMS := [[0.1, 0.2, 0.3], [1e16, 1.0, -1e16], [1, 2.5, 3], [], [1e308, 1e308, -1e308]]
const PY_IDIV := [[7, 2], [-7, 2], [7, -2], [-7, -2], [6, 3], [-6, 3], [0, 5], [-1, 360], [9223372036854775807, 2],
	[-9223372036854775807 - 1, 2], [1, 9223372036854775807], [-1, -9223372036854775807 - 1]]
const PY_WRAP180 := [0.0, 180.0, -180.0, 190.0, -190.0, 360.0, 540.0, -540.0, 179.9999, 1e-20, -1e-20, 720.5, -0.0,
	359.0, 1e10, NAN]
const PY_CLAMP := [[5.0, 0.0, 10.0], [-1.0, 0.0, 10.0], [11.0, 0.0, 10.0], [5.0, 10.0, 0.0], [NAN, 0.0, 1.0],
	[-0.0, 0.0, 1.0], [0.0, -0.0, 1.0]]
const PY_ANGLES := [0.0, 1.0, PI, -PI / 2.0, 0.5, 1e-10, 123.456, TAU, -1e300, 57.29577951308232]
const PY_ROUND_N := [[2.675, 2], [0.125, 2], [0.375, 2], [1.005, 2], [2.5, 0], [-2.5, 0], [3.5, 0], [-0.4, 0],
	[0.5, 0], [1234.5678, -2], [1250.0, -2], [1350.0, -2], [-1250.0, -2], [15.0, -1], [7.0, -1], [0.0, 3], [-0.0, 3],
	[1e300, 2], [1e-300, 2], [123456789.987654321, 5], [1.0 / 3.0, 10], [2.0 / 3.0, 16], [0.1 + 0.2, 17],
	[0.1 + 0.2, 15], [1e22, 0], [123456789.123456789, 10], [9.995, 2], [99.995, 2], [0.045, 2], [(1e-300 * 5e-24), 22],
	[1.5, 23], [NAN, 2], [INF, 1], [-INF, 1], [4503599627370497.0, 0], [0.285, 2], [1.15, 1], [2.25, 1], [-2.25, 1],
	[1e15 + 0.5, 0], [-1e-20, 5], [12345.6789, 4], [0.5, 22], [1e-5, 22]]
const PY_ROUND_INT := [0.5, 1.5, 2.5, -0.5, -1.5, -2.5, 0.49999999999999994, 2.4999999999999996, 1e15 + 0.5,
	4503599627370495.5, -0.0, 0.0, 123.456, -7.5, 1e18, -0.6]
const PY_FMT_DECIMALS := [0, 1, 2, 3, 6, 25]
const PY_MONEY := [0.0, -0.0, 5.0, 999.0, 999.5, 1000.0, 1234567.891, -1234567.891, 1e15, 12345.678, -0.4, 100000.0,
	0.125, -999.999, 1e21]
const PY_F0 := [[7.0, 3], [123.0, 3], [1234.0, 3], [-7.0, 3], [359.6, 3], [0.4, 2], [5.5, 0]]
const PY_REPR := [(1e-300 * 5e-24), (1e-300 * 1e-10), (1e-300 * 2.2250738585072014e-8), 1e16, 1e22, 1e23, 123456789.0, 0.1 * 3.0, 100.0, 1e-7,
	1.5e-5, 9007199254740993.0, 0.1, 1e21, 1e-4, 12345678.9, 4.35, 0.29, 2.0 / 3.0, -1.0 / 7.0, 1.7e307]
const PY_PARSE := ["0.1", "2.675", "1e23", "9007199254740993", "2.2250738585072014e-308", "4.9e-324", "5e-324",
	"1e-400", "1.7976931348623157e308", "1e308", "1e309", "123.456e-7", "-0.0", "0", "  12.5  ", "+3.25",
	"1.0000000000000002", "123456789.123456789", "0.000000000000000000001234", "12345678901234567890123", "nan", "-inf",
	"Infinity", "1e5", "1E5", "1e+5", "1.5e", "6.02214076e23", "99.95", ".5", "5.", "0.30000000000000004", "8.3e-5",
	"1e-5", "1_000.5", "1,5", "-7"]
const PY_HYPOT := [[3.0, 4.0], [0.1, 0.2], [1.0, 1.0], [-3.0, 4.0], [0.0, 0.0], [0.0, -5.0], [-0.0, 0.0],
	[1e-200, 1e-200], [1e200, 1e200], [1e300, 1e-300], [INF, NAN], [NAN, 1.0], [NAN, INF], [-INF, 2.0],
	[(1e-300 * 5e-24), (1e-300 * 5e-24)], [(1e-300 * 1e-10), (1e-300 * 3e-10)], [0.0, (1e-300 * 1e-20)], [16000.5, -12000.25], [1e10, 1.0], [123.456, 0.001],
	[1.0, 1e-8], [6.0, 8.0], [0.7, 0.7], [-22627.4, 0.7]]
const PY_HYPOT3 := [[1.0, 2.0, 2.0], [0.1, 0.2, 0.3], [1e-200, 1e-200, 1e-200], [0.0, 0.0, 0.0], [3.0, 0.0, 4.0],
	[INF, 1.0, NAN], [NAN, 1.0, 2.0], [-1.5, 2.25, -3.125], [16000.0, 120.5, -16000.0], [(1e-300 * 1e-10), 1.0, 0.0]]
const PY_LOG1P := [0.0, -0.0, 1e-30, 1.862645149230957e-09, 1e-10, -1e-10, 1e-5, 0.1, -0.1, 0.41421, 0.41422, 0.5,
	-0.29, -0.2929, -0.3, 1.0, 2.0, 10.0, 1e10, 1e300, -0.5, -0.99, -0.999999, -1.0, -2.0, INF, -INF, NAN, 3e-17,
	1e-300, 9007199254740992.0, 1e17, (1e-300 * 5e-24), 0.0625, -0.0625, 0.25]
const PY_FREXP := [1.0, 0.5, 3.0, -3.0, 0.1, 1e300, 1e-300, (1e-300 * 5e-24), (1e-300 * 2.2250738585072014e-8), (1e-300 * 1e-10), 1024.0, 0.75,
	-0.0001, 4.49423283715579e307]
const PY_TRUTHY := [null, true, false, 0, 1, -5, 0.0, -0.0, NAN, 0.5, "", " ", "0", [], [0], {}, {0: 0},
	Vector2(0, 0), Vector2i(0, 0)]
## No float dictionary keys and no vectors: str() prints those through printf.
const PY_JSON := [null, true, false, 0, -7, 9223372036854775807, 0.1, -0.0, 1e16, 1e22, 1e-7, 123.0, NAN, INF, -INF,
	"", "a\"b\\c\n\t/", "é🙂", [], [1, 2.5, "x", null, [true]], {}, {"b": 1, "a": [0.5, {"z": -0.0}], "c": "s"},
	{1: "x", 2: 2.0}, {true: 1, null: [], "k": {}}]
const PY_KEEP_LAST := [[[1, 2, 3, 4, 5], 3], [[1, 2], 5], [[], 0], [[1, 2, 3], 0], [[1, 2, 3], 3]]
## BigNat: a start value, then operations in turn. After each, the number in decimal, what the call returned (the
## sticky bit, a remainder or null) and its bit length.
const BIGNAT_SEQS := [
	[123456789, [["mul_pow10", 30], ["shl", 77], ["div_pow10_sticky", 12], ["shr_sticky", 5], ["div_small", 7],
		["add_small", 16777215], ["mul_small", 999999937], ["shr_sticky", 24], ["shr_sticky", 23], ["div_pow10_sticky", 40],
		["shl", 0], ["shr_sticky", 0]]],
	[0, [["mul_pow10", 5], ["shl", 9], ["add_small", 1], ["shl", 48], ["shr_sticky", 49], ["shr_sticky", 1], ["add_small", 3]]],
	[9223372036854775807, [["add_small", 1], ["mul_small", 1073741823], ["div_pow10_sticky", 6], ["shr_sticky", 200],
		["add_small", 16777215], ["shl", 24], ["div_small", 16777216]]],
	[1, [["mul_pow10", 400], ["div_pow10_sticky", 399], ["shl", 1000], ["shr_sticky", 999], ["mul_pow10", 3],
		["div_small", 1000000]]],
]
## divmod and cmp over pairs, and sub when the first is not smaller.
const BIGNAT_PAIRS := [[[1, 40], [3, 0]], [[7, 0], [7, 0]], [[5, 0], [9, 0]], [[123456789, 30], [987654321, 12]],
	[[1, 100], [1, 50]], [[16777216, 0], [16777215, 0]], [[999999999999, 24], [1, 24]], [[0, 0], [5, 3]]]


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


## A value with its type: ["f", bits], ["i", n], ["s", text], ["sn", text] (StringName), ["b", flag], ["n"] (null),
## ["v2", [x, y]] (bits), ["v2i", [x, y]], ["a", [items]] or ["d", [[key, value], ...]] (in the dictionary's order).
static func _typed(v: Variant) -> Array:
	match typeof(v):
		TYPE_NIL:
			return ["n"]
		TYPE_FLOAT:
			return ["f", bits(v)]
		TYPE_INT:
			return ["i", v]
		TYPE_STRING:
			return ["s", v]
		TYPE_STRING_NAME:
			return ["sn", str(v)]
		TYPE_BOOL:
			return ["b", v]
		TYPE_VECTOR2:
			var u: Vector2 = v
			return ["v2", _v2(u)]
		TYPE_VECTOR2I:
			var w: Vector2i = v
			return ["v2i", [w.x, w.y]]
		TYPE_ARRAY:
			return ["a", (v as Array).map(_typed)]
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var pairs: Array = []
			for k: Variant in d:
				pairs.append([_typed(k), _typed(d[k])])
			return ["d", pairs]
	return ["?", type_string(typeof(v))]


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
	_sort_cases(cases)
	_dict_cases(cases)
	_rect_cases(cases)
	_json_cases(cases)
	_py_cases(cases)
	return {"engine": Engine.get_version_info().string, "cases": cases}


## 0..n-1 laid out as `kind`: "sorted", "reversed", "organ" (the evens up, then the odds down) or "random" (a fixed
## shuffle by a small LCG; the inputs are written into the table, so the C# side needs no generator).
static func _pattern(kind: String, n: int) -> Array:
	var a: Array = range(n)
	match kind:
		"reversed":
			a.reverse()
		"organ":
			var up: Array = []
			var down: Array = []
			for i in n:
				if i % 2 == 0:
					up.append(i)
				else:
					down.push_front(i)
			a = up + down
		"random":
			var x := 12345 + n
			for i in range(n - 1, 0, -1):
				x = (x * 1103515245 + 12345) % 2147483648
				var j := x % (i + 1)
				var t: int = a[i]
				a[i] = a[j]
				a[j] = t
	return a


static func _sort_cases(cases: Array) -> void:
	for kind: String in SORT_PATTERNS:
		for n: int in SORT_SIZES:
			var input := _pattern(kind, n)
			for m: int in SORT_MODS:
				var lt := input.duplicate()
				lt.sort_custom(func(a: int, b: int) -> bool: return a % m < b % m)
				cases.append(["sort_custom", ["lt", m, input], lt])
			if kind == "random":
				var gt := input.duplicate()
				gt.sort_custom(func(a: int, b: int) -> bool: return a % 3 > b % 3)
				cases.append(["sort_custom", ["gt", 3, input], gt])
	for s: Array in SORTS:
		var sorted := s.duplicate()
		sorted.sort()
		cases.append(["sort", [s.map(_typed)], sorted.map(_typed)])
	# a longer run of ids with repeats, past the insertion sort threshold
	var ids: Array = []
	for i in 40:
		ids.append("car-%d" % ((i * 7) % 13))
	var sorted_ids := ids.duplicate()
	sorted_ids.sort()
	cases.append(["sort", [ids.map(_typed)], sorted_ids.map(_typed)])


static func _dict_cases(cases: Array) -> void:
	for seq: Array in DICT_SEQS:
		var d := {}
		var steps: Array = []
		for step: Array in seq:
			match step[0]:
				"set":
					d[step[1]] = step[2]
				"erase":
					d.erase(step[1])
				"merge":
					d.merge(step[1], step[2])
				"clear":
					d.clear()
			steps.append([step[0], _typed(step[1]), _typed(step[2])])
		cases.append(["dict_ops", [steps], _typed(d)])


static func _r2(r: Rect2) -> Array:
	return [bits(r.position.x), bits(r.position.y), bits(r.size.x), bits(r.size.y)]


static func _rect_cases(cases: Array) -> void:
	for i in R2.size():
		var p: Array = R2[i]
		var q: Array = R2[(i + 1) % R2.size()]
		var a := Rect2(p[0], p[1], p[2], p[3])
		var b := Rect2(q[0], q[1], q[2], q[3])
		var pa := _fbits(p)
		var ab := _fbits(p + q)
		cases.append(["rect2_xywh", pa, _r2(a)])
		cases.append(["rect2_end", pa, _v2(a.end)])
		cases.append(["rect2_center", pa, _v2(a.get_center())])
		cases.append(["rect2_area", pa, bits(a.get_area())])
		cases.append(["rect2_has_area", pa, a.has_area()])
		cases.append(["rect2_abs", pa, _r2(a.abs())])
		for g: float in [0.05, 0.001, 50.0, -1.0]:
			cases.append(["rect2_grow", pa + _fbits([g]), _r2(a.grow(g))])
		var signed := a.size.x < 0 or a.size.y < 0 or b.size.x < 0 or b.size.y < 0
		if signed:
			continue
		for pt: Vector2 in [a.position, a.end, a.position + Vector2(a.size.x, 0), a.get_center(),
				a.position - Vector2(0.001, 0), Vector2.ZERO]:
			cases.append(["rect2_has_point", pa + _v2(pt), a.has_point(pt)])
		var touching := Rect2(a.end.x, a.position.y, 1.0, 1.0)
		for other: Rect2 in [b, touching]:
			var ao := pa + _r2(other)
			cases.append(["rect2_intersects", ao + [false], a.intersects(other)])
			cases.append(["rect2_intersects", ao + [true], a.intersects(other, true)])
		cases.append(["rect2_encloses", ab, a.encloses(b)])
		cases.append(["rect2_merge", ab, _r2(a.merge(b))])
		cases.append(["rect2_intersection", ab, _r2(a.intersection(b))])
		cases.append(["rect2_expand", pa + _fbits([q[0], q[1]]), _r2(a.expand(Vector2(q[0], q[1])))])
	for v: Array in V2I:
		var w := Vector2i(v[0], v[1])
		cases.append(["v2i_xy", v, [w.x, w.y]])


static func _json_cases(cases: Array) -> void:
	for s: String in JSON_TEXTS:
		cases.append(["json_parse", [s], _typed(JSON.parse_string(s))])
	for v: Variant in JSON_VALUES:
		var has_dict := JSON.stringify(v).contains("{")
		for indent: String in JSON_INDENTS:
			for sort_keys: bool in ([true, false] if has_dict else [true]):
				cases.append(["json_stringify", [_typed(v), indent, sort_keys], JSON.stringify(v, indent, sort_keys)])
	for x: float in STR:
		for full: bool in [false, true]:
			var text := JSON.stringify(x, "", true, full)
			cases.append(["json_stringify_f", [_typed(x), full], text])
			cases.append(["json_roundtrip", [_typed(x), full], _typed(JSON.parse_string(text))])
	for v: Variant in JSON_FLOAT_VALUES:
		for full: bool in [false, true]:
			cases.append(["json_stringify_f", [_typed(v), full], JSON.stringify(v, "", true, full)])


static func _py_cases(cases: Array) -> void:
	for keys: Array in PY_KEYS:
		var items: Array = range(keys.size())
		var key := func(i: int) -> Variant: return keys[i]
		var tk: Array = keys.map(_typed)
		for rev: bool in [false, true]:
			cases.append(["py_sorted_by", [tk, rev], Py.sorted_by(items, key, rev)])
		cases.append(["py_min_by", [tk], _typed(Py.min_by(items, key))])
		cases.append(["py_max_by", [tk], _typed(Py.max_by(items, key))])
	for xs: Array in PY_SUMS:
		cases.append(["py_sum_by", [xs.map(_typed)], bits(Py.sum_by(xs, func(x: Variant) -> Variant: return x))])
	for a: Array in PY_IDIV:
		cases.append(["py_idiv", a, Py.idiv(a[0], a[1])])
		cases.append(["py_imod", a, Py.imod(a[0], a[1])])
	for x: float in PY_WRAP180:
		cases.append(["py_wrap180", _fbits([x]), bits(Py.wrap180(x))])
	for a: Array in PY_CLAMP:
		cases.append(["py_clamp", _fbits(a), bits(Py.clamp(a[0], a[1], a[2]))])
	for x: float in PY_ANGLES:
		cases.append(["py_degrees", _fbits([x]), bits(Py.degrees(x))])
		cases.append(["py_radians", _fbits([x]), bits(Py.radians(x))])
	for a: Array in PY_ROUND_N:
		cases.append(["py_round_n", [bits(a[0]), a[1]], bits(Py.round_n(a[0], a[1]))])
	for x: float in PY_ROUND_INT:
		cases.append(["py_round_int", _fbits([x]), Py.round_int(x)])
	for x: float in FORMATTED + [NAN, INF, -INF]:
		for d: int in PY_FMT_DECIMALS:
			cases.append(["py_f", [bits(x), d], Py.f(x, d)])
	for x: float in PY_MONEY:
		for d: int in [0, 2]:
			cases.append(["py_money", [bits(x), d], Py.money(x, d)])
	for a: Array in PY_F0:
		cases.append(["py_f0", [bits(a[0]), a[1]], Py.f0(a[0], a[1])])
	for x: float in STR + PY_REPR + [NAN, INF, -INF]:
		cases.append(["pymath_repr", _fbits([x]), PyMath.repr(x)])
	for x: float in [NAN, INF, -INF, 0.1, -0.0, 1e22]:
		cases.append(["py_float_repr", _fbits([x]), Py.float_repr(x)])
	for s: String in PY_PARSE:
		cases.append(["pymath_parse", [s], bits(PyMath.parse(s))])
	for a: Array in PY_HYPOT:
		cases.append(["pymath_hypot", _fbits(a), bits(PyMath.hypot(a[0], a[1]))])
	for a: Array in PY_HYPOT3:
		cases.append(["pymath_hypot3", _fbits(a), bits(PyMath.hypot3(a[0], a[1], a[2]))])
	for x: float in PY_LOG1P:
		cases.append(["pymath_log1p", _fbits([x]), bits(PyMath.log1p(x))])
	for x: float in PY_FREXP:
		var fe := PyMath.frexp(x)
		cases.append(["pymath_frexp", _fbits([x]), [bits(fe[0]), fe[1]]])
	for v: Variant in PY_TRUTHY:
		cases.append(["py_truthy", [_typed(v)], Py.truthy(v)])
	for v: Variant in PY_JSON:
		cases.append(["py_json", [_typed(v)], Py.json(v)])
	for a: Array in PY_KEEP_LAST:
		var kept: Array = (a[0] as Array).duplicate()
		Py.keep_last(kept, a[1])
		cases.append(["py_keep_last", a, kept])
	for seq: Array in BIGNAT_SEQS:
		var n := BigNat.of(seq[0])
		var steps: Array = []
		for op: Array in seq[1]:
			var ret: Variant = null
			match op[0]:
				"mul_pow10":
					n.mul_pow10(op[1])
				"shl":
					n.shl(op[1])
				"mul_small":
					n.mul_small(op[1])
				"add_small":
					n.add_small(op[1])
				"div_pow10_sticky":
					ret = n.div_pow10_sticky(op[1])
				"shr_sticky":
					ret = n.shr_sticky(op[1])
				"div_small":
					ret = n.div_small(op[1])
			steps.append([n.to_decimal(), ret, n.bit_length()])
		cases.append(["bignat", seq, steps])
	for p: Array in BIGNAT_PAIRS:
		var a := BigNat.of(p[0][0]).shl(p[0][1])
		var b := BigNat.of(p[1][0]).shl(p[1][1])
		var dm := BigNat.divmod(a, b)
		var c := BigNat.cmp(a, b)
		var diff: Variant = a.copy().sub(b).to_decimal() if c >= 0 else null
		cases.append(["bignat_pair", p, [a.to_decimal(), b.to_decimal(), c, (dm[0] as BigNat).to_decimal(),
			(dm[1] as BigNat).to_decimal(), diff]])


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
		cases.append(["v2_min", ab, _v2(a.min(b))])
		cases.append(["v2_max", ab, _v2(a.max(b))])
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
