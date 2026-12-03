extends RefCounted
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
## Target-elevation building/activity pads, followed by terrain-height roads.
const CafePlans = preload("res://scripts/world/city_creation_cafe_layout_context.gd")
const RoadHeights = preload("res://scripts/world/city_creation_road_heights.gd")
const Roundabouts = preload("res://scripts/world/city_creation_roundabouts.gd")
const RoadShoulder = preload("res://scripts/world/city_creation_road_shoulder.gd")
const Deck=preload("res://scripts/world/city_creation_tea_deck_plan.gd")
var cafes := CafePlans.new()
var _layout_signature: Variant = null
var _house_pads: Array = []
var _court_pads: Array = []
var _road_pad_cache: Dictionary = {}
var _last_fast_sig: int = 0
var layout_rebuilds := 0

func copy_cache_from(source: RefCounted) -> void:
	# Independent worker values, with no City weakrefs or cafe visibility graph.
	_layout_signature = source._layout_signature
	# _prepare_layout replaces both arrays, and build only reads their records.
	_house_pads = source._house_pads
	_court_pads = source._court_pads
	_road_pad_cache = source._road_pad_cache.duplicate(false)
	_last_fast_sig = source._last_fast_sig
	layout_rebuilds = source.layout_rebuilds

func fast_signature() -> int:
	return _last_fast_sig

func build(city: RefCounted,road_profiles: Dictionary = {}) -> Array:
	_prepare_layout(city)
	# Keep immutable layout records in their original order around road cuts:
	# the height solver's floating-point accumulation stays exact.
	var result: Array = _house_pads.duplicate()
	for landmark:Dictionary in city.placed_landmarks:result.append({"id":landmark.id,"rect":load("res://scripts/world/city_creation_placed_landmarks.gd").footprint(landmark,-.1),"target_y":float(landmark.base_y)-.015,"transition":.15,"priority":3.})
	var next_road_cache: Dictionary = {}
	var policy: int = city.terrain_policy
	var terrain: RefCounted = city._ground_terrain
	for road: Dictionary in city.roads:
		var id := str(road.id)
		var profile: Dictionary = road_profiles.get(id,{})
		var samples: Array = profile.get("samples",[])
		var pad_key := 0
		if not samples.is_empty():
			var rbounds := Rect2(Vector2(road.points[0][0], road.points[0][1]), Vector2.ZERO)
			for pt: Array in road.points: rbounds = rbounds.expand(Vector2(pt[0], pt[1]))
			var raw_sig: int = terrain.raw_region_signature(rbounds.grow(float(road.width) * 0.5 + 1.4)) if policy == RoadShoulder.VERSION else 0
			pad_key = hash([profile.get("signature", 0), float(road.width), policy, raw_sig])
		var cached: Dictionary = _road_pad_cache.get(id, {})
		var rows: Array
		if not cached.is_empty() and int(cached.key) == pad_key:
			rows = cached.rows
		else:
			rows = []
			for index in range(samples.size()-1):
				if samples[index].bridge or samples[index+1].bridge: continue
				var axz: Vector2 = samples[index].xz
				var bxz: Vector2 = samples[index+1].xz
				var y0 := float(samples[index].y)
				var y1 := float(samples[index+1].y)
				var low := minf(y0, y1)
				var high := maxf(y0, y1)
				var steep := (high-low)/maxf(0.000001,axz.distance_to(bxz))>RoadHeights.MAX_GRADE
				rows.append({"id":id+"/"+str(index),"a":axz,"b":bxz,"radius":float(road.width)*0.5+0.72,"target_y":low-(0.24 if steep else 0.075),"transition":0.65,"cut_only":true})
			if policy == RoadShoulder.VERSION and not rows.is_empty():
				RoadShoulder.protect(city, rows)
		next_road_cache[id] = {"key": pad_key, "rows": rows}
		result.append_array(rows)
	_road_pad_cache = next_road_cache
	result.append_array(_court_pads)
	var rb_markers: Array = Roundabouts.all(city.roads)
	for marker: Dictionary in rb_markers:
		result.append({"id":"roundabout/"+marker.owner_id+str(marker.center),"a":marker.center,"b":marker.center,"radius":marker.radius,"target_y":terrain.raw_height_at(marker.center),"transition":1.2,"priority":4.0})
	var road_keys: Array = []
	for road: Dictionary in city.roads: road_keys.append(int(_road_pad_cache[str(road.id)].key))
	_last_fast_sig = hash([_layout_signature, city.placed_landmarks, road_keys, rb_markers])
	return result

func _prepare_layout(city: RefCounted) -> void:
	# Layout depends on buildings, doors, roads (only for non-policy cafes/courts) and water, not sculpted height.
	# Road beds still use this revision's newly computed profile in build().
	var policy_on: bool = city.TerrainPolicy.enabled(city)
	var geometry:Array=preload("res://scripts/world/city_creation_frontage.gd").ground_geometry(city.houses,true)
	var courts_sig := hash(city.courtyard_plans())
	var road_dep: Variant = [] if policy_on else city.roads
	var signature := hash([geometry,road_dep,city.waters,city.terrain_policy,Deck.all(city),courts_sig])
	if signature==_layout_signature: return
	var frontages: Dictionary = city.get_meta("prepared_frontages", {})
	var result: Array = []
	for house: Dictionary in city.houses:
		var hid := str(house.id)
		var target := float(house.get("base_y",0.0))-0.02
		for cell: Dictionary in house.cells:
			if int(cell.level)!=0: continue
			# Shoulder ends at the wall face; downhill stone remains visible.
			result.append({"id":str(cell.id),"rect":Frame.footprint(house,cell,-.18),"target_y":target,"transition":0.18,"priority":3.0})
		for entry: Dictionary in (frontages[hid] if frontages.has(hid) else city.house_entrances(hid)):
			var end: Vector2 = entry.wall_at+Frame.normal(entry)*0.65
			result.append({"id":hid+str(entry.cell_id)+str(entry.side),"a":Vector2(entry.wall_at),"b":end,"radius":0.42,"target_y":target,"transition":0.25,"priority":3.0})
			if str(house.get("role",""))=="venue" and not city.TerrainPolicy.enabled(city):
				var gathering: Vector2 = entry.wall_at+Frame.normal(entry)*2.2
				result.append({"id":"venue"+hid+str(entry.cell_id)+str(entry.side),"a":gathering,"b":gathering,"radius":3.0,"target_y":target})
		if str(house.get("role",""))=="garden_cafe" and not city.TerrainPolicy.enabled(city) and Deck.find(city,hid).is_empty():
			var plan: Dictionary = cafes.layout(city,hid)
			if not plan.is_empty():
				var cafe_target := float(plan.get("base_y",house.get("base_y",0.0)))-0.02
				result.append({"id":"cafe"+hid,"a":Vector2(plan.center),"b":Vector2(plan.center),"radius":3.0,"target_y":cafe_target})
				result.append({"id":"cafe_path"+hid,"a":Vector2(plan.entrance),"b":Vector2(plan.center),"radius":1.2,"target_y":cafe_target})
	_house_pads = result
	var courts: Array = []
	for court: Dictionary in city.courtyard_plans():
		for index in range(court.tiles.size()):
			courts.append({"id":str(court.id)+"/"+str(index),"rect":Frame.grow(court.tiles[index],.15),"target_y":float(court.get("base_y",0.0))-0.02})
	_court_pads = courts
	_layout_signature = signature
	layout_rebuilds += 1
