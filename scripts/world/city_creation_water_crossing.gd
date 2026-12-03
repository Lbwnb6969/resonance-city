extends RefCounted
## Explicit compound edit. Ordinary add_water retains its conflict contract.
const RULES_VERSION:=1
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")

static func dependencies(data:Dictionary)->Dictionary:
	var result:=data.duplicate(true);result.erase("journey_checkpoint");result.erase("schema");return result

static func signature(city:RefCounted)->int:return hash(dependencies(city.snapshot()))

static func _water_bounds(encoded:Array, width:float)->Rect2:
	var bounds := Rect2(Vector2(float(encoded[0][0]), float(encoded[0][1])), Vector2.ZERO)
	for pt: Array in encoded: bounds = bounds.expand(Vector2(float(pt[0]), float(pt[1])))
	return bounds.grow(width * 0.5)

static func _road_bounds(road:Dictionary)->Rect2:
	var pts: Array = road.points
	var bounds := Rect2(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2.ZERO)
	for pt: Array in pts: bounds = bounds.expand(Vector2(float(pt[0]), float(pt[1])))
	return bounds.grow(float(road.width) * 0.5)

static func plan(city:RefCounted,points:Array[Vector2],width:float)->Dictionary:
	var original:Dictionary=city.preview_water(points,width,"channel")
	if original.ok:return original
	if original.get("conflicts",[]).is_empty() or original.conflicts.any(func(c):return c.kind!="road"):return original
	var before:Dictionary=city.snapshot();var after:Dictionary=before.duplicate(true)
	var number:=maxi(int(after.next_water_id),int(after.high_watermark.get("water",0))+1)
	var encoded:Array=[]
	for point:Vector2 in points:encoded.append([point.x,point.y])
	var water:={"id":"w%d"%number,"kind":"channel","points":encoded,"width":width,"seed":261014+number*977,"source":"player"}
	after.waters.append(water);after.next_water_id=number+1;after.high_watermark.water=number
	var water_reach := _water_bounds(encoded, width).grow(1.5)
	# Roundabouts are real platforms, not bridge markers that can be flooded.
	for road:Dictionary in city.roads:
		for marker:Dictionary in road.get("roundabouts",[]):
			if city._water_stroke_distance(Vector2(marker.center[0],marker.center[1]),encoded)<float(marker.radius)+width*.5:return city._fail("水渠需要避开路口广场")
		if _road_bounds(road).intersects(water_reach, true) and city.PlacedLandmarks.stroke_conflicts(city,road.points,float(road.width)*.5+.3):return city._fail("过水道路与传世地标净空冲突")
	for road:Dictionary in after.roads:
		if not _road_bounds(road).intersects(water_reach, true): continue
		var valid:Dictionary=city._validate_road_site(road.points,float(road.width),after.houses,after.waters,after.roads)
		if not valid.ok:return city._fail("过水通路无法接岸："+str(valid.message))
		road.bridge=valid.bridge
	city.prepare_ground_height()
	var candidate:RefCounted=city.get_script().new();var restored:Dictionary=candidate.restore(after)
	if not restored.ok:return restored
	# Seed candidate from city's immutable caches so only the new water channel's
	# bank vertices and touched road profiles recompute instead of the whole valley.
	candidate._ground_terrain.copy_cache_from(city._ground_terrain)
	candidate._road_heights.copy_cache_from(city._road_heights)
	candidate._terrain_protection.copy_cache_from(city._terrain_protection)
	candidate._junctions.copy_cache_from(city._junctions)
	candidate._courtyards.copy_cache_from(city._courtyards)
	var frontage_dirty := water_reach.grow(6.0)
	for hid: String in city._frontage_cache:
		var idx: int = city._house_index(hid)
		if idx >= 0 and not Frame.house_bounds(city.houses[idx]).intersects(frontage_dirty, true):
			candidate._frontage_cache[hid] = city._frontage_cache[hid]
	candidate.prepare_ground_height()
	var changed:Array[String]=[]
	for road:Dictionary in candidate.roads:
		if candidate.road_profile(road)!=city.road_profile(road):changed.append(str(road.id))
	var access:=preload("res://scripts/world/city_creation_water_crossing_access.gd").assess(city,candidate,changed)
	if not access.ok:return access
	var city_sig := signature(city)
	var after_hash := hash(dependencies(after))
	city.set_meta("_wc_verified_plan", {"revision": city.revision, "signature": city_sig, "points": points.duplicate(), "width": width, "after_hash": after_hash, "affected_roads": changed.duplicate()})
	return {"ok":true,"requires_confirmation":true,"rules_version":RULES_VERSION,"message":"确认引水及过水通路","owner":city.get_instance_id(),"revision":city.revision,"signature":city_sig,"points":points.duplicate(),"width":width,"after":after,"affected_roads":changed,"candidate":candidate,"access":access}

static func commit(city:RefCounted,reviewed:Dictionary)->Dictionary:
	if reviewed.get("rules_version",0)!=RULES_VERSION:return city._fail("过水规则已变化，请重新预览")
	var city_sig := signature(city)
	if reviewed.get("owner",0)!=city.get_instance_id() or reviewed.get("revision",-1)!=city.revision or reviewed.get("signature",0)!=city_sig:return city._fail("城市已变化，请重新查看过水方案")
	var reviewed_after_dep := dependencies(reviewed.after)
	if dependencies(reviewed.candidate.snapshot())!=reviewed_after_dep:return city._fail("候选画面已变化，请重新预览")
	var cached: Dictionary = city.get_meta("_wc_verified_plan", {})
	var fast_verified: bool = (not cached.is_empty()
		and int(cached.get("revision", -1)) == city.revision
		and int(cached.get("signature", 0)) == city_sig
		and cached.get("points", []) == reviewed.get("points", [])
		and is_equal_approx(float(cached.get("width", -1.0)), float(reviewed.get("width", -2.0)))
		and int(cached.get("after_hash", 0)) == hash(reviewed_after_dep)
		and cached.get("affected_roads", []) == reviewed.get("affected_roads", []))
	var fresh_after: Dictionary
	var affected: Array
	var ready_candidate: RefCounted = null
	if fast_verified:
		fresh_after = reviewed.after
		affected = reviewed.affected_roads
		ready_candidate = reviewed.candidate
	else:
		var fresh:=plan(city,reviewed.points,float(reviewed.width))
		if not fresh.ok:return fresh
		if not fresh.get("requires_confirmation",false) or dependencies(fresh.after)!=reviewed_after_dep or fresh.affected_roads!=reviewed.affected_roads:return city._fail("过水方案已变化，请重新预览")
		fresh_after = fresh.after
		affected = fresh.affected_roads
		ready_candidate = fresh.candidate
	var before:Dictionary=city.snapshot()
	city.waters.assign(fresh_after.waters.duplicate(true));city.roads.assign(fresh_after.roads.duplicate(true))
	city._next_water_id=fresh_after.next_water_id;city._high_watermark.water=fresh_after.high_watermark.water
	city._commit(before,"引水并接通过水道路")
	if ready_candidate != null:
		# Keep city._ground_terrain at its pre-commit state so the next render
		# rebuild observes exact changed_regions for TerrainSurface chunks.
		city._road_heights.copy_cache_from(ready_candidate._road_heights)
		city._terrain_protection.copy_cache_from(ready_candidate._terrain_protection)
		city._junctions.copy_cache_from(ready_candidate._junctions)
		city._courtyards.copy_cache_from(ready_candidate._courtyards)
	return {"ok":true,"message":"水渠与过水通路已一并建好","water_id":fresh_after.waters[-1].id,"affected_roads":affected,"before_upgrade":before}
