extends TestCase
class Land extends World:
	var water := false
	var bridge := false
	var grade := 0.0
	func ground(x: float, _y: float) -> float: return x * grade
	func is_water(x: float, _y: float) -> bool: return water and x > 4 and x < 12
	func travel_surface(x: float, y: float) -> float: return 2.65 if bridge else ground(x, y)

func _world() -> Land:
	var world := Land.new()
	world.airfields = []
	return world

func after_each() -> void: World.use_map(0)

func test_vehicle_connector_skips_node_inside_a_building() -> void:
	var world := _world()
	var obstacle := SiteLayout.record(world, "road-end", "stash", SiteLayout.frame(Vector2(8, 0), 0), Vector3(4, 3, 4))
	var access := SiteAccess.new(world, [obstacle])
	var graph := RoadGraph.new([[[8, 0], [16, 0], [32, 0]]])
	var route := access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(32, 0))
	check(route.reachable, "another nearby authored node supplies a clear access leg")
	for i in route.points.size() - 1:
		check_eq(access.segment_reason(route.points[i], route.points[i + 1], true), "", "alternate connector never crosses the building")
	check(not access.checked_vehicle_route(graph, Vector2(-500, 0), Vector2(32, 0)).reachable, "candidate search does not expand the local access limit")

func test_connector_uses_nearby_connected_road_after_dead_end() -> void:
	var world := _world()
	var access := SiteAccess.new(world, [])
	var graph := RoadGraph.new([[[0,0],[0,20]], [[0,50],[500,50]], [[500,0],[500,20]]])
	var legacy := graph.route(Vector2.ZERO, Vector2(500,0))
	var route := access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(500,0))
	check(route.reachable, "a disconnected nearest road does not hide a usable authored road")
	check(route.points.has(Vector2(0,50)) and route.points.has(Vector2(500,50)), "trip uses the connected public road")
	check_eq(route, access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(500,0)), "choice is deterministic")
	check_eq(graph.route(Vector2.ZERO, Vector2(500,0)), legacy, "legacy API behavior is unchanged")
	world.water = true
	access.invalidate_geometry()
	check(not access.checked_vehicle_route(graph,Vector2.ZERO,Vector2(500,0)).reachable, "fallback cannot cross unbridged water")


func test_connector_may_share_a_connected_road_node_but_not_an_isolated_one() -> void:
	var world := _world()
	var access := SiteAccess.new(world, [])
	var from := Vector2(0, 0)
	var to := Vector2(160, 0)
	# Each endpoint's nearest node is its own disconnected dead end; one connected road node is within 120 m of both.
	var graph := RoadGraph.new([[[0,10],[0,20]], [[160,10],[160,20]], [[80,60],[80,500]]])
	var route := access.checked_vehicle_route(graph, from, to)
	check(route.reachable, "a connected road node near both endpoints is a valid shared access")
	check(route.points.has(Vector2(80,60)), "the trip passes through that road node")
	# The same geometry with a node that has no road edges must stay unreachable.
	var isolated := RoadGraph.new([[[0,10],[0,20]], [[160,10],[160,20]], [[80,60],[80,60]]])
	check(not access.checked_vehicle_route(isolated, from, to).reachable, "an isolated shared node is not a road journey")
	# A node whose only road edge runs through a building has no usable road either (the access legs stay clear).
	var blocked_world := _world()
	var building := SiteLayout.record(blocked_world, "on-the-road", "stash", SiteLayout.frame(Vector2(80, 200), 0), Vector3(10, 3, 10))
	var blocked := SiteAccess.new(blocked_world, [building])
	var cut := RoadGraph.new([[[0,10],[0,20]], [[160,10],[160,20]], [[80,60],[80,500]]])
	check(blocked.checked_vehicle_route(cut, from, to).reachable == false, "a shared node whose every edge is blocked is not a road journey")

func test_vehicle_loading_leg_uses_checked_building_detour() -> void:
	var world := _world()
	var obstacle := SiteLayout.record(world, "loading-wall", "stash", SiteLayout.frame(Vector2(8, 0), 0), Vector3(4, 3, 4))
	var access := SiteAccess.new(world, [obstacle])
	var graph := RoadGraph.new([[[16, 0], [32, 0]]])
	var route := access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(32, 0))
	check(route.reachable, "a real clear detour connects loading to the road")
	check(route.points.size() > 3, "route retains local detour corners")
	check_eq(route.points[0], Vector2.ZERO, "starts at loading point")
	check_eq(route.points[-1], Vector2(32, 0), "ends at requested destination")
	for i in route.points.size() - 1:
		check_eq(access.segment_reason(route.points[i], route.points[i + 1], true), "", "every segment is checked")
	check_eq(route, access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(32, 0)), "detour is deterministic")
	var reverse := access.checked_vehicle_route(graph, Vector2(32, 0), Vector2.ZERO)
	check(reverse.reachable, "arrival leg also detours")
	world.water = true
	access.invalidate_geometry()
	check(not access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(32, 0)).reachable, "detour never bypasses missing water access")


func test_short_access_rejects_buildings_water_and_steep_ground() -> void:
	var world := _world()
	var site := SiteLayout.record(world, "wall", "stash", SiteLayout.frame(Vector2(8, 0), 0), Vector3(4, 3, 4))
	var access := SiteAccess.new(world, [site])
	check("wall" in access.segment_reason(Vector2.ZERO, Vector2(16, 0)), "short trips do not bypass footprints")
	access = SiteAccess.new(world, [])
	world.water = true
	check("water" in access.segment_reason(Vector2.ZERO, Vector2(16, 0)))
	world.bridge = true
	check_eq(access.segment_reason(Vector2.ZERO, Vector2(16, 0)), "", "shared deck makes water crossing legal")
	world.water = false
	world.bridge = false
	world.grade = 0.3
	check("grade" in access.segment_reason(Vector2.ZERO, Vector2(16, 0), true))
	check_eq(access.segment_reason(Vector2.ZERO, Vector2(16, 0)), "", "walkers have different slope constraints")

func test_connector_checks_both_legs_without_mutating_authoring_records() -> void:
	var world := _world()
	var site := SiteLayout.record(world, "one", "stash", SiteLayout.frame(Vector2.ZERO, 0), Vector3(8, 3, 8))
	site.connector = Vector2(0, 20)
	var before := site.duplicate(true)
	var access := SiteAccess.new(world, [site])
	var verified := access.verify(site)
	check(verified.connection_verified and verified.connection_reason == "")
	check_eq(site, before, "validation does not rewrite placement")
	site.connector = Vector2(0, 500)
	check(not access.verify(site).connection_verified, "remote sites do not acquire imaginary roads")
	site.connector = Vector2(0, -20)
	var detour := access.verify(site)
	check(detour.connection_verified, "access routes around the building instead of crossing it")
	check(detour.walking_connector.size() > 2)
	for i in detour.walking_connector.size() - 1:
		check_eq(access.segment_reason(detour.walking_connector[i], detour.walking_connector[i + 1]), "")

func test_runway_access_and_checked_network_failure_are_explicit() -> void:
	var world := _world()
	var af := Airfield.new("TEST", "Test", 8, 0, 90, 12, 4, 0, "grass", "bush")
	world.airfields = [af]
	var access := SiteAccess.new(world, [])
	check("runway" in access.segment_reason(Vector2.ZERO, Vector2(16, 0)))
	world.airfields = []
	var graph := RoadGraph.new([])
	graph.nodes = [Vector2.ZERO, Vector2(16, 0)]
	graph.adj = [[], []]
	graph.road_nodes = 2
	var route := access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(16, 0))
	check(not route.reachable and route.points.is_empty(), "disconnected short network never becomes a straight trip")

func test_costa_brava_and_generated_validation_is_deterministic() -> void:
	for seed in [MapCity.SEED, 82]:
		World.use_map(seed)
		var world := World.new()
		var records := world.site_records()
		var access := SiteAccess.new(world, records)
		check_eq(access.verified_records(), access.verified_records())
		check(records.all(func(site): return not site.connection_verified), "authoring candidates remain unchanged")

func test_visibility_route_is_deterministic_and_blocked_water_stays_failed() -> void:
	var world := _world()
	var obstacle := SiteLayout.record(world, "middle", "stash", SiteLayout.frame(Vector2(8, 0), 0), Vector3(4, 3, 4))
	var access := SiteAccess.new(world, [obstacle])
	var route := access.path(Vector2.ZERO, Vector2(16, 0))
	check(route.reachable and route.points.size() > 2)
	check_eq(route, access.path(Vector2.ZERO, Vector2(16, 0)))
	check(RoadGraph.length(route.points) > 16, "detour does not cut through the obstacle")
	world.water = true
	access = SiteAccess.new(world, [])
	check(not access.path(Vector2.ZERO, Vector2(16, 0)).reachable, "no water fallback")

func test_geometry_invalidation_rechecks_edges_and_penalties_remain_live() -> void:
	var world := _world()
	var access := SiteAccess.new(world, [])
	var graph := RoadGraph.new([[[0, 0], [16, 0]]])
	check(access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(16, 0)).reachable)
	world.water = true
	access.invalidate_geometry()
	check(not access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(16, 0)).reachable, "changed authoring geometry requires fresh edge checks")
	world.water = false
	access.invalidate_geometry()
	var calls := {"n": 0}
	var penalty := func(_a: Vector2, _b: Vector2, _m: float) -> float:
		calls.n += 1
		return 0.0
	access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(16, 0), penalty)
	var first: int = calls.n
	access.checked_vehicle_route(graph, Vector2.ZERO, Vector2(16, 0), penalty)
	check(calls.n > first, "dynamic penalty hook is evaluated despite cached static geometry")

func test_warming_the_edges_ahead_changes_no_route() -> void:
	var world := _world()
	var obstacle := SiteLayout.record(world, "mid-road", "stash", SiteLayout.frame(Vector2(250, 50), 0), Vector3(6, 3, 6))
	var graph := RoadGraph.new([[[0, 0], [0, 50], [250, 50], [500, 50], [500, 0]], [[0, 0], [250, -60], [500, 0]]])
	var cold := SiteAccess.new(world, [obstacle])
	var warm := SiteAccess.new(world, [obstacle])
	var steps := 0
	while not warm.warm_vehicle_edges(graph, 1):
		steps += 1
		check(steps < 50, "a budget of one edge a call still finishes")
		if steps >= 50: return
	check(steps > 1, "the work is spread over calls, one budget at a time")
	var before := _edges(warm)
	var a := cold.checked_vehicle_route(graph, Vector2(0, -10), Vector2(500, -10))
	var b := warm.checked_vehicle_route(graph, Vector2(0, -10), Vector2(500, -10))
	check(a.reachable, "the road round the obstacle is found")
	check_eq(b, a, "a warmed network routes exactly as a cold one")
	check_eq(_edges(warm), before, "the route checked no road edge the warm-up had not (end-point checks are zero-length)")
	warm.invalidate_geometry()
	check(not warm.warm_vehicle_edges(graph, 1), "new geometry starts the warm-up again")


static func _edges(access: SiteAccess) -> int:
	var n := 0
	for k in access._vehicle_edges:
		if Vector2(k.x, k.y) != Vector2(k.z, k.w): n += 1
	return n
