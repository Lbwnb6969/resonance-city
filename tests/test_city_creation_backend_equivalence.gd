extends SceneTree
const State := preload("res://scripts/world/city_creation_state.gd")
const Network := preload("res://scripts/world/city_creation_network.gd")
const History := preload("res://scripts/world/city_creation_paused_counter_history.gd")
const Terrain := preload("res://scripts/world/city_creation_terrain.gd")
const Shoulder := preload("res://scripts/world/city_creation_road_shoulder.gd")
const Footprint := preload("res://scripts/world/city_creation_road_footprint_query.gd")
const FIXTURE := "res://tests/fixtures/regression_baselines/quiet_street_300.json"
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func run() -> void:
	var out := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="): out = arg.trim_prefix("--out-dir=")
	if not OS.get_cmdline_user_args().has("--isolated-session") or not out.begins_with("res://验证记录/") or DirAccess.dir_exists_absolute(out):
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var started := Time.get_ticks_usec()
	var city := State.new()
	check(city.restore(JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))).ok and city.houses.size() == 300, "restore production 300-house fixture")
	var network := sync(city)
	probe_support(city)
	var anchor := Vector2(-38,38)
	for road: Dictionary in city.roads:
		for point: Array in road.points:
			if is_equal_approx(float(point[0]), -38.): anchor.y = minf(anchor.y, float(point[1]))
	var edit := city.add_road([anchor, Vector2(-38,-38.5), Vector2(16,-38.5)] as Array[Vector2], "promenade", "none")
	check(edit.ok and city.roads.back().bridge, "same public bridge placement as live probe")
	var history: Dictionary = city.Serializer.snapshot(city, false)
	var retained := {"world":history, "region":city._region_network.duplicate(true),
		"region_revision":city._region_network_revision}
	var seeded := retained.duplicate()
	seeded.height_seed = History.height_seed(city)
	seeded.lane_seed = preload("res://scripts/world/city_creation_lane_prepared.gd").capture(city)
	check(History.derive(seeded) == History.derive(retained), "every paused high-water counter equals independent cold history")
	network = compare(city, network.connected_houses, "bridge")
	check(city.undo().ok, "undo actual new bridge")
	network = compare(city, network.connected_houses, "undo")
	check(city.redo().ok, "redo actual new bridge")
	compare(city, network.connected_houses, "redo")

	var terrain := Terrain.new()
	var empty_water := func(_at: Vector2) -> float: return 10.
	var pads := [
		{"id":"activity", "rect":Rect2(-2,-2,4,4), "target_y":.6},
		{"id":"core", "a":Vector2(-2,0), "b":Vector2(2,0), "radius":.5, "transition":.25, "priority":3., "target_y":.3},
		{"id":"old", "a":Vector2(-3,-1), "b":Vector2(3,-1), "radius":.6, "target_y":-.3, "cut_only":true},
		{"id":"natural", "a":Vector2(0,-3), "b":Vector2(0,3), "radius":.9, "transition":1.7, "target_y":-.7, "cut_only":true, "natural_cut":true}]
	terrain.prepare([], empty_water, [], pads)
	var exhaustive := true
	for x in range(-12,13):
		for z in range(-12,13):
			var at := Vector2(x,z)*.5
			var key := Vector2i((at / Terrain.BIN_SIZE).floor())
			exhaustive = exhaustive and terrain._protected_height(at,.18) == reference_height(terrain, at, .18, terrain._protection_bins.get(key,[]))
	check(exhaustive, "grouped protection exactly matches the original ordered blend and both cuts")
	var report := {"ok":failures.is_empty(), "checks":checks, "failures":failures,
		"persistence":false, "elapsed_ms":(Time.get_ticks_usec()-started)/1000.}
	FileAccess.open(out.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	print("BACKEND_EQUIVALENCE ", JSON.stringify(report))
	quit(0 if report.ok else 1)

func sync(city: RefCounted, prior := {}) -> RefCounted:
	city.prepare_ground_height()
	var net := Network.new()
	net.state = city
	net.connected_houses = prior.duplicate()
	net._build_graph()
	city.prepare_regional_echo(net)
	city.functional_zones()
	return net

func compare(city: RefCounted, prior: Dictionary, label: String) -> RefCounted:
	var authored: Dictionary = city.snapshot()
	var live := sync(city, prior)
	var fresh := State.new()
	check(fresh.restore(authored).ok, "independent restore " + label)
	var cold := sync(fresh, prior)
	for field: String in ["vertices","offsets","raw_vertices","raw_offsets","_previous_protection"]:
		check(city._ground_terrain.get(field) == fresh._ground_terrain.get(field), "entire terrain %s %s" % [field,label])
	for field: String in ["profiles","_bins","_query_bins","_constant_bins"]:
		check(city._road_heights.get(field) == fresh._road_heights.get(field), "entire road field %s %s" % [field,label])
	for field: String in ["graph","positions","road_edges","connected_houses","selected_entrances","component_of"]:
		check(live.get(field) == cold.get(field), "entire network field %s %s" % [field,label])
	check(city.courtyard_plans() == fresh.courtyard_plans(), "all courtyard plans " + label)
	check(city.functional_zones() == fresh.functional_zones(), "all spatial membership, entry evidence and eligibility " + label)
	check(city.snapshot() == authored and fresh.snapshot() == authored, "schema and authored snapshot unchanged " + label)
	return live

func probe_support(city: RefCounted) -> void:
	var all_match := true
	var tiles: Dictionary = city._road_heights._constant_bins
	for tile: Vector2i in tiles:
		for offset: Vector2 in [Vector2(.01,.01), Vector2(.25,.25), Vector2(.49,.49)]:
			var at: Vector2 = Vector2(tile)*city._road_heights.QUERY_BIN_SIZE+offset
			var exact: Dictionary = city._road_heights.surface_at(at)
			var fast: Dictionary = Footprint.surface(city,at)
			all_match = all_match and fast.y == exact.get("y") and fast.kind == exact.get("kind") and not exact.has("top_y") and exact.get("supported",true)
	check(not tiles.is_empty() and all_match, "constant-tile shortcut matches exact deck height, kind and support")
	var road: Dictionary = city.roads[0]
	var query := Footprint.new(road.points,float(road.width)*.5+.002,Rect2(-40,-40,80,80))
	var footprint_match := true
	for point: Array in road.points:
		for offset: Vector2 in [Vector2.ZERO,Vector2(0,.1),Vector2(.3,1.),Vector2(-2.,.5)]:
			var at := Vector2(point[0],point[1])+offset
			footprint_match = footprint_match and query.contains(at) == (city._water_stroke_distance(at,road.points)<=query.radius)
	check(footprint_match, "bounded road footprint agrees with original distance predicate")

func reference_height(terrain: RefCounted, at: Vector2, raw: float, rows: Array) -> float:
	var height := raw
	for core: bool in [false,true]:
		var weight := 0.0
		var strength := 0.0
		var target := 0.0
		for row: Dictionary in rows:
			if row.get("cut_only",false) or (float(row.get("priority",1.0))>=3.0)!=core: continue
			var amount: float = terrain._pad_influence(at,row)
			weight += amount
			target += float(row.get("target_y",Terrain.BASE_HEIGHT))*amount
			strength = maxf(strength,amount)
		if weight > 0.0: height = lerpf(height,target/weight,strength)
	var natural := false
	for row: Dictionary in rows:
		if not row.get("cut_only",false): continue
		if row.get("natural_cut",false):
			natural = true
			continue
		height = lerpf(height,minf(height,float(row.target_y)),terrain._pad_influence(at,row))
	return Shoulder.height(at,height,rows,terrain._pad_influence) if natural else height
