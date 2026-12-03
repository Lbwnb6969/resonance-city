extends RefCounted
## One immutable height profile for road geometry, tread collisions and walkers.
## Reads only the unprotected grid. It never asks State for ground/street height.
const SAMPLE_STEP := 0.35
const MAX_GRADE := 0.22
const STEP_HEIGHT := 0.12
const BIN_SIZE := 2.0
const QUERY_BIN_SIZE := .5
const Bridges := preload("res://scripts/world/city_creation_bridge_plan.gd")
const Landings := preload("res://scripts/world/city_creation_road_landings.gd")
const SteppingPlan := preload("res://scripts/world/city_creation_stepping_plan.gd")
const Roundabouts := preload("res://scripts/world/city_creation_roundabouts.gd")
const Inputs=preload("res://scripts/world/city_creation_road_height_inputs.gd")
var profiles: Dictionary = {}
var _bins: Dictionary = {}
var _flat_bins: Dictionary = {}
var _query_bins: Dictionary = {}
var _constant_bins: Dictionary = {}
var _query_inputs: Dictionary = {}
var _road_bin_records: Dictionary = {}
var _road_bin_keys: Dictionary = {}
var _signature: Variant = null
var _input_signatures:Dictionary={}
var stats:Dictionary={}

func copy_cache_from(source: RefCounted) -> void:
	# Published profiles are immutable; a new prepare replaces dictionaries.
	# Every published container is read-only. prepare() replaces the maps and
	# only _build() creates new sample records, so workers may share old values.
	profiles = source.profiles
	_bins = source._bins
	_flat_bins = source._flat_bins
	_query_bins = source._query_bins
	_constant_bins = source._constant_bins
	_query_inputs = source._query_inputs
	_road_bin_records = source._road_bin_records
	_road_bin_keys = source._road_bin_keys
	_input_signatures=source._input_signatures
	_signature = source._signature

func prepare(city: RefCounted,frontages:Dictionary={}) -> void:
	var houses:Array=preload("res://scripts/world/city_creation_frontage.gd").ground_geometry(city.houses)
	var signature := hash([city._ground_terrain.raw_generation,city.roads,houses,Inputs.upper_signature(city.houses),Bridges.era_signature(city)])
	if signature==_signature:stats={"rebuilt":0,"reused":profiles.size()};return
	_signature = signature
	var previous:=profiles;var previous_inputs:=_input_signatures
	var old_bins:=_bins;var old_flat:=_flat_bins
	var old_queries:=_query_bins;var old_constants:=_constant_bins;var old_query_inputs:=_query_inputs
	var old_road_records:=_road_bin_records;var old_road_keys:=_road_bin_keys
	profiles={};_bins={};_flat_bins={};_query_bins={};_constant_bins={};_query_inputs={};_input_signatures={};_road_bin_records={};_road_bin_keys={};stats={"rebuilt":0,"reused":0}
	if frontages.is_empty() and city.has_meta("prepared_frontages"):
		frontages = city.get_meta("prepared_frontages")
	var doors: Array = []
	var door_bins: Dictionary = {}
	var door_order := 0
	for house: Dictionary in city.houses:
		var hid := str(house.id)
		var base_y := float(house.get("base_y",0.0))+0.055
		var upper := Inputs.upper_anchor(house)
		for entry: Dictionary in (frontages[hid] if frontages.has(hid) else city.house_entrances(hid)):
			var at: Vector2 = entry.at
			var drow := {"house_id":hid,"at":at,"y":base_y,"road_id":str(entry.get("road_id","")),"active":bool(entry.active),"upper_anchor":upper}
			var ordered := [door_order, drow]
			door_order += 1
			doors.append(drow)
			var bkey := Vector2i(floori(at.x / 4.0), floori(at.y / 4.0))
			if not door_bins.has(bkey): door_bins[bkey] = []
			door_bins[bkey].append(ordered)
	var junctions := _junctions(city)
	var all_markers: Array = Roundabouts.all(city.roads)
	var marker_rows: Array = []
	for marker:Dictionary in all_markers:
		var m_center: Vector2 = marker.center
		var m_rad: float = float(marker.radius) + 1.25
		marker_rows.append([Rect2(m_center - Vector2.ONE * m_rad, Vector2.ONE * m_rad * 2.0), [marker, city._ground_terrain.raw_height_at(m_center)]])
	var water_rows: Array = []
	for water: Dictionary in city.waters:
		var wpts: Array = water.points
		var wb := Rect2(Vector2(float(wpts[0][0]), float(wpts[0][1])), Vector2.ZERO)
		for wp: Array in wpts: wb = wb.expand(Vector2(float(wp[0]), float(wp[1])))
		water_rows.append([wb.grow(float(water.width) * 0.5 + 3.8), water])
	var era_sig := Bridges.era_signature(city)
	var wd: RefCounted = null
	if not city.waters.is_empty():
		wd = preload("res://scripts/world/city_creation_water_distance.gd").new()
		wd.prepare(city.waters)
	var all_reused: bool = previous.size() == city.roads.size() and not old_bins.is_empty()
	var build_jobs: Array = []
	var rebuilt_ids: Dictionary = {}
	for road: Dictionary in city.roads:
		var id:=str(road.id);var profile_bounds:=Rect2(Vector2(road.points[0][0],road.points[0][1]),Vector2.ZERO)
		for point:Array in road.points:profile_bounds=profile_bounds.expand(Vector2(point[0],point[1]))
		var road_reach := profile_bounds.grow(float(road.width) * 0.5 + 2.0)
		var local_waters: Array = []
		for wrow: Array in water_rows:
			if road_reach.intersects(wrow[0], true): local_waters.append(wrow[1])
		var local_markers: Array = []
		for mrow: Array in marker_rows:
			if road_reach.intersects(mrow[0], true): local_markers.append(mrow[1])
		var local_doors := _doors_for_road(road, profile_bounds.grow(0.85), door_bins)
		var input:=hash([road,era_sig,local_waters,local_markers,local_doors,junctions.get(id,[]),city._ground_terrain.raw_region_signature(profile_bounds.grow(float(road.width)+2.))])
		var reuse:bool=previous.has(id) and previous_inputs.get(id)!=null and previous_inputs[id]==input
		_input_signatures[id]=input
		if reuse:
			profiles[id] = previous[id]
			stats["reused"] += 1
		else:
			all_reused = false
			rebuilt_ids[id] = true
			build_jobs.append({"id": id, "road": road, "doors": local_doors, "junctions": junctions.get(id, [])})
			stats["rebuilt"] += 1
	if not build_jobs.is_empty():
		if build_jobs.size() >= 2:
			var built: Array = []
			built.resize(build_jobs.size())
			var bfn := func(bi: int) -> void:
				var job: Dictionary = build_jobs[bi]
				built[bi] = _build(city, job.road, job.doors, job.junctions, wd, all_markers)
			var bgid := WorkerThreadPool.add_group_task(bfn, build_jobs.size(), 1, true, "RoadHeightsBuild")
			WorkerThreadPool.wait_for_group_task_completion(bgid)
			for bi in range(build_jobs.size()):
				profiles[str(build_jobs[bi].id)] = built[bi]
		else:
			var job: Dictionary = build_jobs[0]
			profiles[str(job.id)] = _build(city, job.road, job.doors, job.junctions, wd, all_markers)
	if all_reused and previous.keys() == profiles.keys():
		_bins = old_bins
		_flat_bins = old_flat
		_query_bins = old_queries
		_constant_bins = old_constants
		_query_inputs = old_query_inputs
		_road_bin_records = old_road_records
		_road_bin_keys = old_road_keys
		stats.query_index_ms = 0.0
		stats.query_reused = old_bins.size()
		stats.query_rebuilt = 0
		stats.query_tiles = _query_bins.size()
		stats.constant_tiles = _constant_bins.size()
		return
	var dirty_bins: Dictionary = {}
	var can_incremental: bool = not old_bins.is_empty() and not old_road_keys.is_empty()
	if can_incremental:
		for old_id: String in old_road_keys:
			if not profiles.has(old_id) or rebuilt_ids.has(old_id):
				for bk: Vector2i in old_road_keys[old_id]:
					dirty_bins[bk] = true
	for road: Dictionary in city.roads:
		var id:=str(road.id)
		var r_records: Array = []
		var r_keys: Dictionary = {}
		if not rebuilt_ids.has(id) and old_road_records.has(id):
			r_records = old_road_records[id]
			r_keys = old_road_keys[id]
		else:
			var profile: Dictionary = profiles[id]
			var samples: Array = profile.samples
			var radius := float(road.width)*0.5+0.05
			for i in range(samples.size()-1):
				var a: Vector2 = samples[i].xz
				var b: Vector2 = samples[i+1].xz
				var bounds := Rect2(a,Vector2.ZERO).expand(b).grow(radius)
				var record := {"road":id,"index":i,"a":a,"b":b,"radius":radius,"stepping_runs":[],"treads":[]}
				var s0:float=samples[i].distance;var s1:float=samples[i+1].distance
				for stepping:Dictionary in profile.stepping_runs:
					if float(stepping.end)>=s0-.00001 and float(stepping.start)<=s1+.00001:record.stepping_runs.append(stepping)
				for tread:Dictionary in profile.treads:
					if float(tread.s1)>=s0-.000001 and float(tread.s0)<=s1+.000001:record.treads.append(tread)
				for z in range(floori(bounds.position.y/BIN_SIZE),floori(bounds.end.y/BIN_SIZE)+1):
					for x in range(floori(bounds.position.x/BIN_SIZE),floori(bounds.end.x/BIN_SIZE)+1):
						var key := Vector2i(x,z)
						r_records.append([key, record])
						r_keys[key] = true
						if can_incremental: dirty_bins[key] = true
		_road_bin_records[id] = r_records
		_road_bin_keys[id] = r_keys
		for pair: Array in r_records:
			var key: Vector2i = pair[0]
			if not _bins.has(key): _bins[key] = []
			_bins[key].append(pair[1])

	_build_flat_bins(old_flat if can_incremental else {}, dirty_bins if can_incremental else {})
	var query_started:=Time.get_ticks_usec()
	_build_query_bins(old_queries,old_constants,old_query_inputs,dirty_bins if can_incremental else {})
	stats.query_index_ms=float(Time.get_ticks_usec()-query_started)/1000.
	stats.query_tiles=_query_bins.size();stats.constant_tiles=_constant_bins.size()

func _build_query_bins(previous:Dictionary,constants:Dictionary,inputs:Dictionary,dirty_bins:Dictionary={})->void:
	# Retain candidate order and the exact nearest-segment/tread solver. Smaller
	# read-only tiles remove unrelated strip samples before a walker queries.
	stats.query_reused=0;stats.query_rebuilt=0
	var use_dirty: bool = not dirty_bins.is_empty() and not inputs.is_empty()
	if use_dirty:
		_query_bins = previous.duplicate(false)
		_constant_bins = constants.duplicate(false)
		_query_inputs = inputs.duplicate(false)
		for key: Vector2i in dirty_bins:
			if not _bins.has(key):
				_query_inputs.erase(key)
				for z in range(4):
					for x in range(4):
						var small := key * 4 + Vector2i(x, z)
						_query_bins.erase(small)
						_constant_bins.erase(small)
				continue
			var signature := hash([_bins[key], _flat_bins.get(key, {})])
			_query_inputs[key] = signature
			if inputs.has(key) and inputs[key] == signature:
				stats.query_reused += 1
				continue
			stats.query_rebuilt += 1
			for z in range(4):
				for x in range(4):
					var small := key * 4 + Vector2i(x, z)
					_query_bins.erase(small)
					_constant_bins.erase(small)
			_fill_query_bin(key, _query_bins, _constant_bins)
		stats.query_reused += _bins.size() - stats.query_rebuilt
		return
	var keys_to_build: Array[Vector2i] = []
	for key: Vector2i in _bins:
		var signature := hash([_bins[key], _flat_bins.get(key, {})])
		_query_inputs[key] = signature
		if inputs.has(key) and inputs[key] == signature:
			for z in range(4):
				for x in range(4):
					var small := key * 4 + Vector2i(x, z)
					if previous.has(small): _query_bins[small] = previous[small]
					if constants.has(small): _constant_bins[small] = constants[small]
			stats.query_reused += 1
		else:
			keys_to_build.append(key)
	stats.query_rebuilt = keys_to_build.size()
	if keys_to_build.size() >= 128:
		var n := keys_to_build.size()
		var out_q: Array = []; out_q.resize(n)
		var out_c: Array = []; out_c.resize(n)
		var qfn := func(ki: int) -> void:
			var lq := {}; var lc := {}
			_fill_query_bin(keys_to_build[ki], lq, lc)
			out_q[ki] = lq; out_c[ki] = lc
		var qgid := WorkerThreadPool.add_group_task(qfn, n, 4, true, "RoadQueryBins")
		WorkerThreadPool.wait_for_group_task_completion(qgid)
		for ki in range(n):
			_query_bins.merge(out_q[ki], true)
			_constant_bins.merge(out_c[ki], true)
	else:
		for key: Vector2i in keys_to_build:
			_fill_query_bin(key, _query_bins, _constant_bins)

func _fill_query_bin(key: Vector2i, target_q: Dictionary, target_c: Dictionary) -> void:
	var bin_rows: Array = _bins[key]
	var flat: Variant = _flat_bins.get(key)
	for z in range(4):
		for x in range(4):
			var small := key * 4 + Vector2i(x, z)
			var low := Vector2(small) * QUERY_BIN_SIZE
			var high := low + Vector2.ONE * QUERY_BIN_SIZE
			var rows: Array = []
			for row: Dictionary in bin_rows:
				var a: Vector2 = row.a; var b: Vector2 = row.b; var radius: float = row.radius
				if maxf(a.x, b.x) + radius < low.x or minf(a.x, b.x) - radius > high.x or maxf(a.y, b.y) + radius < low.y or minf(a.y, b.y) - radius > high.y: continue
				rows.append(row)
			if rows.is_empty(): continue
			var upper := INF
			var corners: Array[Vector2] = [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]
			for row: Dictionary in rows:
				var farthest := 0.0
				for corner: Vector2 in corners: farthest = maxf(farthest, corner.distance_squared_to(Geometry2D.get_closest_point_to_segment(corner, row.a, row.b)))
				if farthest <= float(row.radius) * float(row.radius): upper = minf(upper, farthest)
			var nearest_rows: Array = []
			for row: Dictionary in rows:
				var a: Vector2 = row.a; var b: Vector2 = row.b
				var dx := maxf(0.0, maxf(minf(a.x, b.x) - high.x, low.x - maxf(a.x, b.x)))
				var dz := maxf(0.0, maxf(minf(a.y, b.y) - high.y, low.y - maxf(a.y, b.y)))
				if dx * dx + dz * dz <= upper + 0.000001: nearest_rows.append(row)
			target_q[small] = nearest_rows
			if flat == null: continue
			for cover: Dictionary in flat.covers:
				var contains := true
				for corner: Vector2 in corners:
					if corner.distance_squared_to(Geometry2D.get_closest_point_to_segment(corner, cover.a, cover.b)) >= float(cover.radius2) - 0.000001: contains = false; break
				if contains: target_c[small] = float(flat.y); break

func _build_flat_bins(old_flat:Dictionary={},dirty_bins:Dictionary={}) -> void:
	# A bin whose every possible road hit has the same height needs only a
	# coverage check. Slopes, bridges with changing Y, stairs and stepping
	# stones keep the original nearest-segment solver below.
	var use_dirty: bool = not dirty_bins.is_empty() and not old_flat.is_empty()
	for key: Vector2i in _bins:
		if use_dirty and not dirty_bins.has(key):
			if old_flat.has(key): _flat_bins[key] = old_flat[key]
			continue
		var y:=NAN;var uniform:=true;var covers: Array[Dictionary]=[]
		for row: Dictionary in _bins[key]:
			var profile: Dictionary=profiles[row.road]
			var first: float=profile.samples[int(row.index)].y
			var last: float=profile.samples[int(row.index)+1].y
			if first!=last or (not is_nan(y) and first!=y) or not profile.treads.is_empty() or not profile.stepping_runs.is_empty():uniform=false;break
			y=first
			var a: Vector2=row.a;var b: Vector2=row.b
			var axis:=0 if a.y==b.y else 1 if a.x==b.x else -1
			if not covers.is_empty():
				var previous: Dictionary=covers[-1]
				if axis>=0 and previous.axis==axis and previous.road==row.road and int(previous.index)+1==int(row.index) and Vector2(previous.b)==a and (Vector2(previous.b)-Vector2(previous.a)).dot(b-a)>0.:
					previous.b=b;previous.index=row.index;continue
			covers.append({"a":a,"b":b,"radius2":float(row.radius)*float(row.radius),"axis":axis,"road":row.road,"index":row.index})
		if uniform and not covers.is_empty():_flat_bins[key]={"y":y,"covers":covers}

func _junctions(city: RefCounted) -> Dictionary:
	return Landings.prepare(city)

func _doors_for_road(road: Dictionary, bounds: Rect2, door_bins: Dictionary) -> Array:
	var road_id := str(road.id)
	var pairs: Array = []
	var x0 := floori(bounds.position.x / 4.0)
	var y0 := floori(bounds.position.y / 4.0)
	var x1 := floori(bounds.end.x / 4.0)
	var y1 := floori(bounds.end.y / 4.0)
	for bz in range(y0, y1 + 1):
		for bx in range(x0, x1 + 1):
			for pair: Array in door_bins.get(Vector2i(bx, bz), []):
				var door: Dictionary = pair[1]
				if door.active and not str(door.road_id).is_empty() and str(door.road_id) != road_id:
					continue
				if bounds.has_point(door.at):
					pairs.append(pair)
	if pairs.size() > 1:
		pairs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var result: Array = []
	for pair: Array in pairs:
		result.append(pair[1])
	return result

func _build(city: RefCounted,road: Dictionary,doors: Array,junctions: Array,wd: RefCounted = null,all_markers: Array = []) -> Dictionary:
	var samples: Array = []
	var distance := 0.0
	var terrain: RefCounted = city._ground_terrain
	var has_waters: bool = not city.waters.is_empty()
	for i in range(1,road.points.size()):
		var a := Vector2(float(road.points[i-1][0]),float(road.points[i-1][1]))
		var b := Vector2(float(road.points[i][0]),float(road.points[i][1]))
		var count := maxi(1,ceili(a.distance_to(b)/SAMPLE_STEP))
		for j in range(count+1):
			if i>1 and j==0: continue
			var at := a.lerp(b,float(j)/float(count))
			if not samples.is_empty(): distance += at.distance_to(Vector2(samples[-1].xz))
			var river := absf(at.x - (3.0 + sin(at.y * 0.17) * 0.52)) - 2.3
			var clearance: float = river if not has_waters else (float(wd.distance(at, river)) if wd != null else float(city.water_clearance(at)))
			var raw: float = terrain.raw_height_at(at)
			var legacy := 0.055+0.185*(1.0-smoothstep(-0.05,0.65,clearance))
			samples.append({"xz":at,"distance":distance,"y":maxf(raw+0.075,legacy),"bridge":clearance < -0.02})
	var original: Array = []
	original.resize(samples.size())
	for idx in range(samples.size()): original[idx] = samples[idx].y
	for i in range(1,samples.size()-1):
		if not samples[i].bridge: samples[i].y = (float(original[i-1])+float(original[i])+float(original[i+1]))/3.0
	# Each actual door projects onto this physical centreline, including doors
	# beside a through road. Anchor at the same base as its house and porch.
	var anchors: Array = []
	var road_id := str(road.id)
	const UpperStoop = preload("res://scripts/world/city_creation_upper_stoop.gd")
	var sample_count := samples.size()
	for door: Dictionary in doors:
		if door.active and not str(door.road_id).is_empty() and str(door.road_id)!=road_id: continue
		var dat: Vector2 = door.at
		var nearest := 0.82
		var nearest_sq := nearest * nearest
		var arc := -1.0
		for i in range(sample_count-1):
			var a: Vector2 = samples[i].xz
			var b: Vector2 = samples[i+1].xz
			if dat.x < minf(a.x, b.x) - nearest or dat.x > maxf(a.x, b.x) + nearest or dat.y < minf(a.y, b.y) - nearest or dat.y > maxf(a.y, b.y) + nearest:
				continue
			var ab := b - a
			var len2 := ab.length_squared()
			var point := a if len2 <= 0.0 else a + ab * clampf((dat - a).dot(ab) / len2, 0.0, 1.0)
			var gap_sq: float = point.distance_squared_to(dat)
			if gap_sq >= nearest_sq: continue
			nearest_sq = gap_sq
			nearest = sqrt(gap_sq)
			arc = float(samples[i].distance) + point.distance_to(a)
		if arc>=0.0: anchors.append({"distance":arc,"y":UpperStoop.anchor_y(city,door,samples,arc),"house_id":str(door.house_id)})
	var flat_intervals := _flat_anchor_intervals(anchors)
	if not anchors.is_empty() or not flat_intervals.is_empty():
		for sample: Dictionary in samples:
			if sample.bridge: continue
			var s_dist: float = sample.distance
			var weight := 0.0
			var target: float = sample.y
			for anchor: Dictionary in anchors:
				var ad := absf(s_dist - float(anchor.distance))
				if ad >= 2.4: continue
				var influence := 1.0 - smoothstep(0.0, 2.4, ad)
				if influence > weight: weight = influence; target = float(anchor.y)
			for interval: Dictionary in flat_intervals:
				if s_dist >= float(interval.low) and s_dist <= float(interval.high): weight = 1.0; target = float(interval.y)
			if weight > 0.0:
				sample.y = lerpf(float(sample.y), target, weight)
	# A shared flat landing wins over an individual doorway's approach. Both
	# roads use the same raw-height anchor, so their actual crossing cannot
	# contain two incompatible decks or a stair hidden by the other strip.
	if not junctions.is_empty():
		for sample: Dictionary in samples:
			var weight := 0.0
			var target: float = sample.y
			var sxz: Vector2 = sample.xz
			for junction: Dictionary in junctions:
				var radius: float = junction.radius
				var max_r := radius + 1.2
				var jat: Vector2 = junction.at
				if absf(sxz.x - jat.x) >= max_r or absf(sxz.y - jat.y) >= max_r: continue
				var gap := sxz.distance_to(jat)
				if gap >= max_r: continue
				var influence := 1.0 - smoothstep(radius, max_r, gap)
				if influence > weight: weight = influence; target = float(junction.y)
			if weight > 0.0:
				sample.y = lerpf(float(sample.y), target, weight)
	# Preserve the .24m default bridge deck; raised banks can lift a complete
	# wet span, with a short dry approach, instead of dipping into the river.
	var cursor := 0
	while cursor<samples.size():
		if not samples[cursor].bridge: cursor+=1; continue
		var first := cursor
		while cursor+1<samples.size() and samples[cursor+1].bridge: cursor+=1
		var last := cursor
		var deck := maxf(0.24,maxf(float(samples[maxi(0,first-1)].y),float(samples[mini(samples.size()-1,last+1)].y)))
		for i in range(samples.size()):
			var gap := maxf(float(samples[first].distance)-float(samples[i].distance),float(samples[i].distance)-float(samples[last].distance))
			if gap<=0.0: samples[i].y=deck
			elif gap<1.6: samples[i].y=maxf(float(samples[i].y),lerpf(deck,float(samples[i].y),smoothstep(0.0,1.6,gap)))
		cursor+=1
	var stepping_runs := SteppingPlan.for_road(city,road)
	var bridge_runs := Bridges.apply(city,road,samples,stepping_runs,anchors,junctions)
	for sample: Dictionary in samples:
		for stepping: Dictionary in stepping_runs:
			var arc: float = sample.distance
			if arc<float(stepping.transition_start) or arc>float(stepping.transition_end): continue
			var at: Vector2 = sample.xz
			var dry_height := maxf(float(city._ground_terrain.raw_height_at(at))+0.075,0.055)
			var gap := maxf(float(stepping.start)-arc,arc-float(stepping.end))
			var weight := 1.0-smoothstep(0.0,SteppingPlan.APPROACH,maxf(0.0,gap))
			sample.y=lerpf(dry_height,SteppingPlan.crossing_height(stepping,arc),weight)
			sample.stepping=true
	var markers := all_markers if not all_markers.is_empty() else Roundabouts.all(city.roads)
	for marker: Dictionary in markers:
		var center: Vector2=marker.center
		var target: float=terrain.raw_height_at(center)+0.075
		var m_rad := float(marker.radius)
		var max_r := m_rad + 1.2
		for sample: Dictionary in samples:
			var sxz: Vector2 = sample.xz
			if absf(sxz.x - center.x) >= max_r or absf(sxz.y - center.y) >= max_r: continue
			var weight:=1.0-smoothstep(m_rad,max_r,sxz.distance_to(center))
			if weight > 0.0: sample.y=lerpf(float(sample.y),target,weight)
	var treads := _treads(city,samples,float(road.width))
	var elevated := not treads.is_empty()
	for sample: Dictionary in samples:
		if absf(float(sample.y)-0.055)>0.001: elevated=true;break
	return {"id":str(road.id),"width":float(road.width),"samples":samples,"treads":treads,"stepping_runs":stepping_runs,"stepping_cuts":preload("res://scripts/world/city_creation_stepping_surface.gd").cuts(stepping_runs,float(road.width)),"bridge_runs":bridge_runs,"elevated":elevated,"signature":hash([road.width,samples,treads,stepping_runs,bridge_runs])}

func _flat_anchor_intervals(anchors: Array) -> Array[Dictionary]:
	# Membership is independent of the road sample. Keep the original nested
	# pair order: the last matching interval wins when two homes overlap.
	var result: Array[Dictionary] = []
	for first: Dictionary in anchors:
		for second: Dictionary in anchors:
			if first.house_id!=second.house_id or first.y!=second.y: continue
			var low := minf(float(first.distance),float(second.distance))
			var high := maxf(float(first.distance),float(second.distance))
			if high-low>4.0: continue
			result.append({"low":low,"high":high,"y":float(first.y)})
	return result

func _treads(city: RefCounted,samples: Array,width: float) -> Array:
	var result: Array = []
	var i := 0
	var run := 0
	while i<samples.size()-1:
		if not _steep(samples,i): i+=1;continue
		var start := i
		var direction := signf(float(samples[i+1].y)-float(samples[i].y))
		while i+1<samples.size()-1 and _steep(samples,i+1) and signf(float(samples[i+2].y)-float(samples[i+1].y))==direction: i+=1
		var finish := i+1
		var s0: float = samples[start].distance
		var s1: float = samples[finish].distance
		var y0: float = samples[start].y
		var dy: float = float(samples[finish].y)-y0
		var count := maxi(1,ceili(absf(dy)/STEP_HEIGHT))
		for step in range(count):
			var low := lerpf(s0,s1,float(step)/float(count))
			var high := lerpf(s0,s1,float(step+1)/float(count))
			var y := y0+dy*float(step+(1 if direction>0.0 else 0))/float(count)
			# Split a flat tread at every source sample corner; matching miters
			# keep its collision/visual top on the curved road strip.
			var breaks: Array = [low]
			for index in range(start+1,finish):
				var arc: float = samples[index].distance
				if arc>low+0.00001 and arc<high-0.00001: breaks.append(arc)
			breaks.append(high)
			for part in range(breaks.size()-1):
				var a := _point(samples,float(breaks[part]),width)
				var b := _point(samples,float(breaks[part+1]),width)
				var middle: Vector2 = (Vector2(a.xz)+Vector2(b.xz))*0.5
				var bottom := minf(float(city._ground_terrain.raw_height_at(middle))-0.02,y-STEP_HEIGHT)
				result.append({"a":a.xz,"b":b.xz,"offset_a":a.offset,"offset_b":b.offset,"y":y,"bottom":bottom,"s0":float(breaks[part]),"s1":float(breaks[part+1]),"run":run,"step":step,"width":width,"rise":absf(dy)})
		run+=1
		i=finish
	return result

func _steep(samples: Array,index: int) -> bool:
	if bool(samples[index].get("stepping",false)) or bool(samples[index+1].get("stepping",false)): return false
	if samples[index].bridge or samples[index+1].bridge: return false
	var distance := float(samples[index+1].distance)-float(samples[index].distance)
	return absf(float(samples[index+1].y)-float(samples[index].y))/maxf(0.000001,distance)>MAX_GRADE

func _point(samples: Array,arc: float,width: float) -> Dictionary:
	for i in range(samples.size()-1):
		if arc>float(samples[i+1].distance)+0.000001: continue
		var a: Vector2 = samples[i].xz
		var b: Vector2 = samples[i+1].xz
		var t := clampf((arc-float(samples[i].distance))/maxf(0.000001,float(samples[i+1].distance)-float(samples[i].distance)),0.0,1.0)
		var direction := (b-a).normalized()
		var offset := Vector2(direction.y,-direction.x)*width*0.5
		if t<0.00001: offset=_offset(samples,i,width)
		elif t>0.99999: offset=_offset(samples,i+1,width)
		return {"xz":a.lerp(b,t),"offset":offset}
	return {"xz":samples[-1].xz,"offset":_offset(samples,samples.size()-1,width)}

func _offset(samples: Array,index: int,width: float) -> Vector2:
	var before: Vector2 = Vector2(samples[index].xz)-Vector2(samples[maxi(0,index-1)].xz)
	var after: Vector2 = Vector2(samples[mini(samples.size()-1,index+1)].xz)-Vector2(samples[index].xz)
	if before.is_zero_approx(): before=after
	if after.is_zero_approx(): after=before
	var first := Vector2(before.normalized().y,-before.normalized().x)
	var second := Vector2(after.normalized().y,-after.normalized().x)
	var miter := (first+second).normalized()
	return miter*(width*0.5/maxf(0.5,miter.dot(second)))

func height_at(at: Vector2,fallback: float) -> float:
	var small:=Vector2i(floori(at.x/QUERY_BIN_SIZE),floori(at.y/QUERY_BIN_SIZE))
	if _constant_bins.has(small):return float(_constant_bins[small])
	var key:=Vector2i(floori(at.x/BIN_SIZE),floori(at.y/BIN_SIZE))
	var flat: Variant=_flat_bins.get(key)
	if flat!=null:
		for cover: Dictionary in flat.covers:
			var point:=Geometry2D.get_closest_point_to_segment(at,cover.a,cover.b)
			# Keep boundary rounding and nearest-road ties on the original path.
			if at.distance_squared_to(point)<float(cover.radius2)-.000001:return float(flat.y)
	var nearest := INF
	var best:Dictionary={}
	var closest:=Vector2.ZERO
	for row: Dictionary in _query_bins.get(small,[]):
		var point := Geometry2D.get_closest_point_to_segment(at,row.a,row.b)
		var gap := at.distance_squared_to(point)
		if gap>float(row.radius)*float(row.radius) or gap>=nearest: continue
		nearest=gap;best=row;closest=point
	if best.is_empty():return fallback
	var selected:Dictionary=profiles[best.road]
	var a:Dictionary=selected.samples[int(best.index)]
	var b:Dictionary=selected.samples[int(best.index)+1]
	var delta:Vector2=best.b-best.a
	var ratio:=clampf((closest-Vector2(best.a)).dot(delta)/delta.length_squared(),0.,1.)
	var arc:=lerpf(float(a.distance),float(b.distance),ratio)
	for stepping: Dictionary in best.stepping_runs:
		if arc>=float(stepping.start)-0.00001 and arc<=float(stepping.end)+0.00001: return SteppingPlan.crossing_height(stepping,arc)
	for tread: Dictionary in best.treads:
		if arc>=float(tread.s0)-0.000001 and arc<=float(tread.s1)+0.000001: return float(tread.y)
	return lerpf(float(a.y),float(b.y),ratio)

func surface_at(at:Vector2)->Dictionary:
	# Match height_at's nearest-road order and boundary tolerances. Only the
	# tread under this sample grants stair clearance to an entry corridor.
	var small:=Vector2i(floori(at.x/QUERY_BIN_SIZE),floori(at.y/QUERY_BIN_SIZE))
	var nearest:=INF;var best:Dictionary={};var closest:=Vector2.ZERO
	for row:Dictionary in _query_bins.get(small,[]):
		var point:=Geometry2D.get_closest_point_to_segment(at,row.a,row.b)
		var gap:=at.distance_squared_to(point)
		if gap>float(row.radius)*float(row.radius) or gap>=nearest:continue
		nearest=gap;best=row;closest=point
	if best.is_empty():return {}
	var selected:Dictionary=profiles[best.road]
	var a:Dictionary=selected.samples[int(best.index)];var b:Dictionary=selected.samples[int(best.index)+1]
	var delta:Vector2=best.b-best.a
	var ratio:=clampf((closest-Vector2(best.a)).dot(delta)/delta.length_squared(),0.,1.)
	var arc:=lerpf(float(a.distance),float(b.distance),ratio)
	var result:={"y":lerpf(float(a.y),float(b.y),ratio),"kind":"road","road_id":best.road,"arc":arc}
	if preload("res://scripts/world/city_creation_stepping_surface.gd").in_cut(selected.stepping_cuts,at):
		result.merge(preload("res://scripts/world/city_creation_stepping_surface.gd").support(selected.stepping_runs,at))
	for stepping:Dictionary in best.stepping_runs:
		if arc>=float(stepping.start)-.00001 and arc<=float(stepping.end)+.00001:
			result.y=SteppingPlan.crossing_height(stepping,arc)
			return result
	for tread:Dictionary in best.treads:
		if arc>=float(tread.s0)-.000001 and arc<=float(tread.s1)+.000001:
			result.y=float(tread.y);result.kind="road_steps";return result
	return result
