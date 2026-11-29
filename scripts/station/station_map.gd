class_name StationMap
extends Control
## The station's tactical map, drawn only from the role-filtered snapshot:
## runner seats see their aircraft, jobs, boats, bales and intel; the task force
## sees radar circles, tracks with 60 s velocity leaders, tips, units and the
## boats someone has eyes on; HQ seats see the three zones.
## Left-click / right-click are reported through `clicked(button, world_xy)`.

signal clicked(button: int, world_xy: Vector2)
signal view_changed

const ZOOM := [1.0, 2.0, 4.0]
var zoom_level := 0
var view_center := Vector2.ZERO
var _panning := false

const LAYERS := {"operations": "Operations", "people": "People / logistics", "intelligence": "Intelligence", "heat": "Heat"}
const ITEM_LAYER := {"jobs": "operations", "units": "operations", "boats": "people", "bales": "people", "stashes": "people", "trucks": "people", "people": "people",
	"intel": "intelligence", "spotters": "intelligence", "radars": "intelligence", "df": "intelligence", "jammed": "intelligence", "tips": "intelligence", "tracks": "intelligence"}
var layers := {"operations": true, "people": true, "intelligence": true, "heat": true}
var snap = null
var role := ""
var sel_unit = null
var sel_squad = null  ## the ground-war squad the commander has selected
var tex: ImageTexture
var font: Font
var world: World


func setup(world_: World) -> StationMap:
	world = world_
	tex = ImageTexture.create_from_image(Models.minimap_image(world, 512))
	font = UIStyle.mono()
	clip_contents = true
	resized.connect(_on_resized)
	return self


func set_layer(key: String, enabled: bool) -> void:
	if layers.has(key):
		layers[key] = enabled
		queue_redraw()

func visible_items(key: String) -> Array:
	if not (snap is Dictionary) or not bool(layers.get(ITEM_LAYER.get(key, "operations"), false)):
		return []
	var items = snap.get(key, [])
	return items if items is Array else []

func side() -> float:
	return minf(size.x, size.y)


## The square map is centred in whatever rectangle the desk gives it.
func origin() -> Vector2:
	return (size - Vector2(side(), side())) / 2


func w2m(x: float, y: float) -> Vector2:
	var scale := side() * float(ZOOM[zoom_level]) / (2.0 * World.HALF)
	return size / 2.0 + Vector2(x - view_center.x, view_center.y - y) * scale


func m2w(p: Vector2) -> Vector2:
	var scale := maxf(0.001, side() * float(ZOOM[zoom_level]) / (2.0 * World.HALF))
	var offset := (p - size / 2.0) / scale
	return view_center + Vector2(offset.x, -offset.y)


func set_zoom(level: int, anchor := Vector2(-1, -1)) -> void:
	var anchored := anchor.x >= 0.0 and anchor.y >= 0.0
	var before := m2w(anchor) if anchored else view_center
	zoom_level = clampi(level, 0, ZOOM.size() - 1)
	if anchored:
		view_center += before - m2w(anchor)
	_clamp_center()
	view_changed.emit()
	queue_redraw()


func reset_view() -> void:
	view_center = Vector2.ZERO
	set_zoom(0)


func _clamp_center() -> void:
	var span := maxf(0.001, side() * float(ZOOM[zoom_level]))
	var limit_x := maxf(0.0, World.HALF * (1.0 - size.x / span))
	var limit_y := maxf(0.0, World.HALF * (1.0 - size.y / span))
	view_center.x = clampf(view_center.x, -limit_x, limit_x)
	view_center.y = clampf(view_center.y, -limit_y, limit_y)


func _on_resized() -> void:
	_clamp_center()
	view_changed.emit()
	queue_redraw()


func _chart_rect() -> Rect2:
	var extent := Vector2.ONE * side() * float(ZOOM[zoom_level])
	return Rect2(w2m(-World.HALF, World.HALF), extent)


func _on_map(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(p) and _chart_rect().has_point(p)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and _panning:
		var scale := maxf(0.001, side() * float(ZOOM[zoom_level]) / (2.0 * World.HALF))
		view_center += Vector2(-ev.relative.x, ev.relative.y) / scale
		_clamp_center()
		view_changed.emit()
		queue_redraw()
		accept_event()
	elif ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = ev.pressed and _on_map(ev.position)
			accept_event()
		elif ev.pressed and _on_map(ev.position):
			if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				set_zoom(zoom_level + (1 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else -1), ev.position)
			elif ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				clicked.emit(ev.button_index, m2w(ev.position))
			accept_event()


func mouse_world():
	var p := get_local_mouse_position()
	if not _on_map(p):
		return null
	return m2w(p)


func _process(_dt: float) -> void:
	queue_redraw()


func _circle(x: float, y: float, r: float, col: Color, w := 1.5) -> void:
	draw_arc(w2m(x, y), r / (2 * World.HALF) * side() * float(ZOOM[zoom_level]), 0, TAU, 48, col, w)


func _arrow(x: float, y: float, hdg: float, col: Color, size_px := 12.0) -> void:
	var c := w2m(x, y)
	var h := deg_to_rad(hdg)
	var f := Vector2(sin(h), -cos(h))
	var r := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([c + f * size_px, c - f * size_px * 0.6 + r * size_px * 0.6, c - f * size_px * 0.6 - r * size_px * 0.6, c + f * size_px])
	draw_polyline(pts, col, 2.0)


func _cross(x: float, y: float, col: Color, s := 6.0) -> void:
	var c := w2m(x, y)
	draw_line(c - Vector2(s, s), c + Vector2(s, s), col, 2.0)
	draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, 2.0)


func _text(x: float, y: float, t: String, col: Color) -> void:
	draw_string(font, w2m(x, y) + Vector2(8, -6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)


func _draw() -> void:
	var s := side()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.25, 0.42))  # open sea round the square chart
	draw_texture_rect(tex, _chart_rect(), false)
	for af in World.AIRFIELDS:
		var a: Array = af.threshold(0)
		var b: Array = af.threshold(1)
		draw_line(w2m(a[0], a[1]), w2m(b[0], b[1]), Color.WHITE, 2.0)
		_text(af.x + 300, af.y + 200, af.code, Color(1, 1, 1, 0.9))
	if not (snap is Dictionary):
		return
	if role in [Roles.BOSS, Roles.CHIEF] and layers.operations:
		for z in HQ.ZONE_CENTRE:
			var c: Array = HQ.ZONE_CENTRE[z]
			_circle(c[0], c[1], 4500, Color(0.9, 0.8, 0.3, 0.6), 2.0)
			_text(c[0], c[1], z.to_upper(), Color(1, 0.9, 0.4))
		var ss = snap.get("season")
		if ss is Dictionary:
			var route = ss.get("org", {}).get("route") if ss.has("org") else null
			var patrol = ss.get("law", {}).get("patrol") if ss.has("law") else ss.get("patrol_leak")
			if route != null:
				var c: Array = HQ.ZONE_CENTRE[route]
				_circle(c[0], c[1], 5200, Color(0.4, 1, 0.4), 3.0)
			if patrol != null:
				var c: Array = HQ.ZONE_CENTRE[patrol]
				_circle(c[0], c[1], 5600, Color(0.4, 0.6, 1), 3.0)
	_draw_turf()
	_draw_heat()
	if snap.get("side") == "law":
		_draw_law()
	else:
		_draw_runner()
	_draw_ground()
	_draw_people()


## Only the host-filtered own-worker records reach this presentation layer.
func _draw_people() -> void:
	for person in visible_items("people"):
		var at := w2m(person.x, person.y)
		var color := UIStyle.CYAN if snap.get("side") == "law" else UIStyle.ACCENT
		if person.get("car", false):
			draw_rect(Rect2(at - Vector2(4, 3), Vector2(8, 6)), color, false, 1.5)
		else:
			draw_circle(at, 3.0, color)
		if person.get("moving", false): draw_arc(at, 5.5, 0, TAU, 12, color, 1.0)
		if get_local_mouse_position().distance_to(at) < 10.0:
			var description := "%s (%s): %s" % [person.name, person.role, person.doing]
			if person.get("blocked_reason", "") != "": description += " — " + str(person.blocked_reason)
			_text(person.x, person.y, description, color)


func _draw_runner() -> void:
	for j in visible_items("jobs"):
		_circle(j.x, j.y, 600, Color(0.3, 1, 0.3), 2.0)
		_text(j.x, j.y, str(j.dest), Color(0.4, 1, 0.4))
		var pts: Array = j.get("points", []) if j is Dictionary else []
		for k in pts.size():  # a side gig's points, in order: the remote crew navigates them too
			_circle(float(pts[k][0]), float(pts[k][1]), 400, Color(0.35, 0.9, 1.0), 2.0 if k == 0 else 1.0)
			_text(float(pts[k][0]), float(pts[k][1]), str(k + 1), Color(0.35, 0.9, 1.0))
	for b in visible_items("boats"):
		var destination = b.get("dest")
		if destination is Array and destination.size() >= 2:
			_destination(b.x, b.y, float(destination[0]), float(destination[1]), str(b.get("dest_name", "destination")), Color(0.3, 0.8, 1))
		_arrow(b.x, b.y, b.heading, Color(0.3, 0.8, 1), 9)
		_text(b.x, b.y, "%s %s [%d]" % [b.id, b.state, int(b.cargo)], Color(0.5, 0.85, 1))
	for bl in visible_items("bales"):
		_cross(bl.x, bl.y, Color(1, 0.9, 0.3), 3)
	for it in visible_items("intel"):
		_cross(it.x, it.y, Color(1, 0.3, 0.3) if it.age < 10 else Color(0.6, 0.3, 0.3))
		_text(it.x, it.y, "%s %s %.0fs" % [it.unit, it.source, it.age], Color(1, 0.5, 0.5))
	for sp in visible_items("spotters"):
		var af := World.airfield(sp.code)
		_circle(af.x, af.y, 5000, Color(1, 1, 0.4, 0.5))
	for sh in visible_items("stashes"):
		var sc: Color = Color(0.5, 0.5, 0.5) if sh.burned else Color(0.95, 0.4, 0.75)
		draw_rect(Rect2(w2m(sh.x, sh.y) - Vector2(5, 5), Vector2(10, 10)), sc, false, 2.0)
		_text(sh.x, sh.y, sh.name, sc)
	for t in visible_items("trucks"):
		var col: Color = TRUCK_COL.get(str(t.get("kind", "load")), TRUCK_COL.load)
		if t.has("tx"):
			draw_line(w2m(t.x, t.y), w2m(t.tx, t.ty), Color(col, 0.35), 1.0)
		draw_circle(w2m(t.x, t.y), 4.5, col)
		if t.get("waiting", false):
			draw_arc(w2m(t.x, t.y), 7.0, 0, TAU, 12, Color(1, 0.3, 0.3), 1.5)  # pulled over: police ahead
		if get_local_mouse_position().distance_to(w2m(t.x, t.y)) < 10.0:
			# hovered: what it carries, where to, how long
			_text(t.x, t.y, "%s -> %s, %d min%s" % [str(t.get("title", "truck")).trim_prefix("Truck: "), str(t.get("to", t.get("stash", ""))),
				int(ceil(float(t.get("eta", 0)) / 60.0)), "  (pulled over)" if t.get("waiting", false) else ""], col)
	var ac = snap.get("aircraft") if layers.operations else null
	if ac is Dictionary:
		_arrow(ac.x, ac.y, ac.heading, Color(1, 1, 0), 16)


## Our trucks by what they carry (the task force's map shows them all alike).
const TRUCK_COL := {"cash": Color(0.35, 0.95, 0.45), "product": Color(0.95, 0.95, 0.95), "guns": Color(1.0, 0.3, 0.25),
	"buyer": Color(1.0, 0.7, 0.2), "load": Color(1, 0.85, 0.3)}
const SQUAD_COL := {"org": Color(1.0, 0.45, 0.8), "rival": Color(1.0, 0.6, 0.15), "police": Color(0.35, 0.65, 1.0)}


## Who holds a district, from its public control numbers (the ground war's own share rule: police count half).
## {leader: "org" | "rival" | "police" | "", share: 0..1}; no leader below LEAD_SHARE or when nobody is there.
const LEAD_SHARE := 0.4
const TURF_NAME := {"org": "the organisation", "rival": "Los Cuervos", "police": "the law"}


## The holder as the viewer says it: "ours" for the viewer's own side (`own`: "org" for the runner's desks, "police" for the law's).
static func turf_name(leader: String, own: String) -> String:
	return "ours" if leader == own else str(TURF_NAME.get(leader, leader))
static func turf_leader(control: Dictionary) -> Dictionary:
	var best := ""
	var best_share := 0.0
	for f in ["org", "rival", "police"]:
		var share := GroundWar.held_share(control, f)
		if share > best_share:
			best = f
			best_share = share
	if best_share < LEAD_SHARE:
		return {"leader": "", "share": maxf(best_share, 0.0)}
	return {"leader": best, "share": best_share}


## The turf overlay rows from a ground snapshot: [{name, center, bounds (Rect2 or null), leader, share}].
static func turf_rows(g: Dictionary) -> Array:
	var out: Array = []
	var areas = g.get("territories", {})
	if not (areas is Dictionary):
		return out
	for key in areas:
		var a: Dictionary = areas[key]
		var lead := turf_leader(a.get("control", {}))
		var b = a.get("bounds")
		var c: Array = a.get("center", [0.0, 0.0])
		out.append({"id": key, "name": str(a.get("name", key)), "center": Vector2(float(c[0]), float(c[1])),
			"bounds": Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3])) if b is Array and b.size() >= 4 else null,
			"leader": lead.leader, "share": lead.share})
	return out


## The heat map (D-62: "heat visualisation" on the boss's desk): each district glows by the heat its market carries (the district
## heat the Heat page shows), and every warm stash house wears a halo as wide and red as it is hot. The runner's desks only: the
## law sees its own case files. Its own layer, "Heat".
const HEAT_HALO_M := 1800.0  ## a stash's halo at heat 100


## The heat rows: [{center, bounds, heat 0..100}] from a snapshot's district heat over the turf outlines (by the district's market).
static func heat_rows(s: Dictionary) -> Array:
	var out: Array = []
	var dh = s.get("district_heat")
	var g = s.get("ground")
	if not (dh is Dictionary) or not (g is Dictionary) or not (g.get("territories") is Dictionary):
		return out
	for key in g.territories:
		var a: Dictionary = g.territories[key]
		var h := float(dh.get(str(a.get("market", "")), 0.0))
		if h <= 0.0:
			continue
		var b = a.get("bounds")
		var c: Array = a.get("center", [0.0, 0.0])
		out.append({"name": str(a.get("name", key)), "center": Vector2(float(c[0]), float(c[1])), "heat": h,
			"bounds": Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3])) if b is Array and b.size() >= 4 else null})
	return out


func _draw_heat() -> void:
	if not layers.heat or snap.get("side") == "law":
		return
	for row in heat_rows(snap):
		if row.bounds == null:
			continue
		var r: Rect2 = row.bounds
		var a := w2m(r.position.x, r.end.y)
		var b := w2m(r.end.x, r.position.y)
		var t := clampf(float(row.heat) / 100.0, 0.0, 1.0)
		draw_rect(Rect2(a, b - a).abs(), Color(1.0, 0.45 - 0.35 * t, 0.1, 0.06 + 0.30 * t), true)
		_text(row.center.x, row.center.y - 600.0, "heat %d%%" % int(round(float(row.heat))), Color(1.0, 0.55, 0.3, 0.9))
	for sh in (snap.get("stashes", []) as Array):
		var h := float(sh.get("heat", 0.0))
		if bool(sh.get("burned", false)) or h < 10.0:
			continue
		var t := clampf(h / 100.0, 0.0, 1.0)
		var rad := HEAT_HALO_M * (0.35 + 0.65 * t)
		var px := rad / (2 * World.HALF) * side() * float(ZOOM[zoom_level])
		for k in 4:  # a soft glow: rings fading outward
			var f := 1.0 - float(k) / 4.0
			draw_circle(w2m(float(sh.x), float(sh.y)), px * (0.4 + 0.6 * (1.0 - f)), Color(1.0, 0.25, 0.1, 0.07 + 0.12 * t * f))


## Districts tinted by who holds them: a faint fill and outline in the holder's colour, the name and the share.
func _draw_turf() -> void:
	var g = snap.get("ground") if layers.people else null
	if not (g is Dictionary):
		return
	var own := "police" if snap.get("side") == "law" else "org"
	for row in turf_rows(g):
		var col: Color = SQUAD_COL.get(row.leader, Color(0.8, 0.8, 0.8))
		if row.bounds != null:
			var r: Rect2 = row.bounds
			var a := w2m(r.position.x, r.end.y)  # north-west corner on screen (w2m turns y up)
			var b := w2m(r.end.x, r.position.y)
			var screen := Rect2(a, b - a).abs()
			if row.leader != "":
				draw_rect(screen, Color(col, 0.10 + 0.15 * float(row.share)), true)
			draw_rect(screen, Color(col, 0.45), false, 1.0)
		var label := "%s  %s %d%%" % [row.name, turf_name(row.leader, own), int(round(float(row.share) * 100.0))] if row.leader != "" \
			else "%s  contested" % row.name
		_text(row.center.x, row.center.y, label, Color(col, 0.85))


## The ground war: squads as chevrons (a bar per man), our own with their
## routes and orders, firefights as starbursts.
func _draw_ground() -> void:
	var g = snap.get("ground") if layers.people else null
	if not (g is Dictionary) or g.is_empty():
		return
	var own := "police" if snap.get("side") == "law" else "org"
	for d in g.get("squads", []):
		var col: Color = SQUAD_COL.get(d.faction, Color.WHITE)
		if d.get("hidden", false):
			col.a = 0.55
		var c := w2m(d.x, d.y)
		if d.faction == own and d.route.size() >= 2:
			var pts := PackedVector2Array()
			for p in d.route:
				pts.append(w2m(p[0], p[1]))
			draw_polyline(pts, Color(col.r, col.g, col.b, 0.35), 1.0)
			var destination = d.get("destination", [])
			if destination is Array and destination.size() >= 2:
				_cross(float(destination[0]), float(destination[1]), col, 4.0)
		var r := 7.0 if d.kind == "foot" else 9.0
		if d.kind == "foot":
			draw_polyline(PackedVector2Array([c + Vector2(-r, 3), c + Vector2(0, -r + 2), c + Vector2(r, 3)]), col, 2.5)
		else:
			draw_rect(Rect2(c - Vector2(r, r * 0.6), Vector2(2 * r, 1.2 * r)), col, false, 2.0)
		for k in int(d.men):
			draw_line(c + Vector2(-r + k * 2.2, r), c + Vector2(-r + k * 2.2, r + 4), col, 1.5)
		if d.id == sel_squad:
			draw_arc(c, r + 6, 0, TAU, 20, Color.WHITE, 2.0)
		if d.faction == own:
			var what: String = d.tactic if d.tactic != "" else d.order
			_text(d.x, d.y, "%s %s%s" % [d.id, what, " (routed)" if d.state == "routed" else ""], col)
	for f in g.get("fights", []):
		var c := w2m(f.x, f.y)
		for k in 8:
			var a := TAU * k / 8.0 + float(Time.get_ticks_msec() % 1000) / 1000.0
			draw_line(c + Vector2(cos(a), sin(a)) * 4, c + Vector2(cos(a), sin(a)) * 11, Color(1, 0.9, 0.3), 2.0)


## Coverage overlay: cells no active radar sees at `coverage_agl` m above the
## ground are shaded - the valleys a smuggler flies. Computed locally from the
## same terrain (it never crosses the network).
var coverage_agl := 0.0
var _cov_net: SensorNet
var _cov_img: ImageTexture
var _cov_key := ""


func _draw_coverage() -> void:
	var active: Array = visible_items("radars").filter(func(r): return r.active).map(func(r): return r.code)
	var key := "%d/%s" % [int(coverage_agl), ",".join(active)]
	if key != _cov_key:
		_cov_key = key
		if _cov_net == null:
			_cov_net = SensorNet.new(world)
		var n := 48
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for j in n:
			for i in n:
				var seen := false
				for code in active:
					if _cov_net.coverage(code, coverage_agl, n)[j * n + i]:
						seen = true
						break
				img.set_pixel(i, j, Color(0, 0, 0, 0) if seen else Color(0.05, 0.05, 0.1, 0.55))
		_cov_img = ImageTexture.create_from_image(img)
	var sd := side()
	draw_texture_rect(_cov_img, _chart_rect(), false)
	draw_string(font, origin() + Vector2(8, sd - 10), "blind below %d m AGL shaded" % int(coverage_agl),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.9, 1))


func _draw_law() -> void:
	if coverage_agl > 0 and layers.intelligence:
		_draw_coverage()
	for r in visible_items("radars"):
		_circle(r.x, r.y, r.range, Color(1, 0.25, 0.25, 0.6) if r.active else Color(0.4, 0.2, 0.2, 0.4))
		if r.active and r.has("beam"):
			# the rotating beam, with a fading wake behind it like a PPI scope
			var a := deg_to_rad(float(r.beam))
			for k in 6:
				var ak := a - deg_to_rad(4.0 * k)
				draw_line(w2m(r.x, r.y), w2m(r.x + sin(ak) * r.range, r.y + cos(ak) * r.range),
					Color(0.4, 1, 0.5, 0.5 - 0.08 * k), 2.0 if k == 0 else 1.0)
	for d in visible_items("df"):
		# DF: every bearing line, and the fix's 2-sigma error ellipse
		var fade := clampf(1.0 - float(d.age) / 120.0, 0.2, 1.0)
		for b in d.bearings:
			var a := deg_to_rad(float(b[3]))
			draw_line(w2m(b[1], b[2]), w2m(b[1] + sin(a) * 30000.0, b[2] + cos(a) * 30000.0), Color(0.6, 0.8, 1, 0.55 * fade), 1.0)
		if d.fix != null and d.ellipse != null:
			var e: Array = d.ellipse
			var pts := PackedVector2Array()
			var th := deg_to_rad(float(e[2]))
			for k in 33:
				var u := TAU * k / 32.0
				var ax: float = e[0] * cos(u)
				var bx: float = e[1] * sin(u)
				# major axis along bearing th (from north)
				pts.append(w2m(d.fix[0] + ax * sin(th) + bx * cos(th), d.fix[1] + ax * cos(th) - bx * sin(th)))
			draw_polyline(pts, Color(0.6, 0.85, 1, 0.9 * fade), 2.0)
			_text(d.fix[0], d.fix[1], "DF %.0fs" % float(d.age), Color(0.7, 0.9, 1))
	for z in visible_items("jammed"):
		_circle(z[0], z[1], z[2], Color(1, 0.3, 0.9, 0.85), 2.0)
		_text(z[0], z[1], "JAMMED", Color(1, 0.45, 0.95))
	for sh in visible_items("stashes"):
		var sc: Color = Color(0.5, 0.5, 0.5) if sh.burned else Color(1, 0.55, 0.2).lerp(Color(1, 0.15, 0.1), clampf(float(sh.heat) / 60.0, 0, 1))
		var sp := w2m(sh.x, sh.y)
		draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), sc, false, 2.0)
		_text(sh.x, sh.y, "%s%s" % [sh.name, " (burned)" if sh.burned else ""], sc)
	for t in visible_items("trucks"):
		draw_circle(w2m(t.x, t.y), 4.0, Color(1, 0.85, 0.3))
	for tip in visible_items("tips"):
		_circle(tip.x, tip.y, tip.r, Color(1, 0.8, 0.2, 0.8), 2.0)
		_text(tip.x, tip.y, str(tip.text).substr(0, 28), Color(1, 0.85, 0.3))
	for t in visible_items("tracks"):
		var c := w2m(t.x, t.y)
		var stale: bool = t.age >= 6
		var col := Color(1, 0.3, 0.3) if t.age < 6 else Color(0.6, 0.3, 0.3)
		var trail: Array = t.get("trail", [])
		for k in trail.size():
			draw_circle(w2m(trail[k][0], trail[k][1]), 2.0, Color(col.r, col.g, col.b, 0.15 + 0.5 * k / maxf(1.0, trail.size())))
		if stale:  # coasting: dead-reckoned, drawn open
			draw_arc(c, 7, 0, TAU, 12, col, 1.5)
		else:
			draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), col, false, 2.0)
		draw_line(c, w2m(t.x + t.vx * 60, t.y + t.vy * 60), col, 1.5)
		var nm: String = t.squawk if t.squawk else "TRK %s" % t.id
		var mode := ""
		if t.has("code"):
			# Mode A code and Mode C altitude in hundreds of feet, as a real data block shows them
			mode = (" %s A%03d" % [t.code, int(float(t.alt) / 0.3048 / 100)]) if t.get("alt") != null else " no alt"
		var emergency: bool = t.get("code") in ["7500", "7600", "7700"]
		_text(t.x, t.y, "%s%s %s %.0fs" % [nm, mode, t.source, t.age], Color(1, 0.2, 0.9) if emergency else Color(1, 0.5, 0.5))
	for b in visible_items("boats"):
		_arrow(b.x, b.y, b.heading, Color(1, 0.6, 0.2), 9)
		_text(b.x, b.y, "go-fast %s" % b.state, Color(1, 0.7, 0.3))
	for u in visible_items("units"):
		var col := Color(0.4, 0.7, 1) if u.id != sel_unit else Color.WHITE
		if u.state == "crashed":
			_cross(u.x, u.y, Color(0.5, 0.5, 0.5))
			continue
		_arrow(u.x, u.y, u.heading, col, 11)
		_text(u.x, u.y, "%s %s%s" % [u.id, u.state, " EYES ON" if u.sees else ""], col)


## Draw only an already disclosed destination; no simulation lookup or inference.
func _destination(x: float, y: float, tx: float, ty: float, label: String, color: Color) -> void:
	draw_line(w2m(x, y), w2m(tx, ty), Color(color, 0.4), 1.5)
	_cross(tx, ty, color, 4.0)
	if get_local_mouse_position().distance_to(w2m(x, y)) < 12.0:
		_text(tx, ty, label, color)
