extends RefCounted
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const Frontage=preload("res://scripts/world/city_creation_frontage.gd")
const Passage=preload("res://scripts/world/city_creation_passage.gd")
## Used only by detached, read-only worker snapshots. Live State still derives
## frontages on demand, including edits made by existing external APIs.
static func capture(city:RefCounted)->Dictionary:
	return {"signature":city.get_meta("prepared_frontage_signature",-1),
		"rows":city.get_meta("prepared_frontages",{}).duplicate(), "records":city._frontage_cache.duplicate()}
static func history_seed(city:RefCounted)->Dictionary:
	var life=preload("res://scripts/world/city_creation_economy_pause.gd").owner(city)
	return capture(life._network.state) if life!=null and life._network!=null and life._network.state!=null else {}

static func render_seed(city:RefCounted) -> Dictionary:
	# Only called with a detached State after its successful publication.
	return {"houses":city.houses,"neighborhoods":city.get_meta("frontage_neighborhoods",{}),
		"records":city._frontage_cache.duplicate(),"rows":city.get_meta("prepared_frontages",{})}

static func prepare(city:RefCounted,seed:Dictionary={})->void:
	var signature:=hash([city.houses,city.roads,city.districts,city.CreationPolicy.is_free(city)])
	if seed.has("records") and seed.get("signature",null)==signature:
		city._frontage_cache = seed.records.duplicate()
		city.set_meta("prepared_frontages",seed.rows);city.set_meta("prepared_frontage_signature",signature);return
	var rows:Dictionary={}
	var previous: Dictionary = seed.get("neighborhoods",{}) if seed.get("houses") == city.houses else {}
	var neighborhoods := preload("res://scripts/world/city_creation_frontage_neighborhoods.gd")
	neighborhoods.build(city,previous)
	var reused := 0
	if previous.is_empty() and city.houses.size() >= 32:
		var count: int = city.houses.size()
		var out_cache: Array = []; out_cache.resize(count)
		var out_rows: Array = []; out_rows.resize(count)
		var fn := func(i: int) -> void:
			var house: Dictionary = city.houses[i]
			var record := _record(city, house, {})
			out_cache[i] = record
			out_rows[i] = record.records.duplicate(true)
		var gid := WorkerThreadPool.add_group_task(fn, count, 8, true, "PreparedFrontages")
		WorkerThreadPool.wait_for_group_task_completion(gid)
		for i in range(count):
			var id := str(city.houses[i].id)
			city._frontage_cache[id] = out_cache[i]
			rows[id] = out_rows[i]
	else:
		for house:Dictionary in city.houses:
			var id:=str(house.id)
			# The civic portal has extra district/era rules; its normal certificate
			# remains authoritative even when the nearby road rows are identical.
			if not previous.is_empty() and house.get("architecture","")!="guildhall" and previous[id].roads==neighborhoods.for_house(city,id).roads:
				city._frontage_cache[id]=seed.records[id]
				rows[id]=seed.rows[id]
				reused+=1
			else:
				rows[id]=derive(city,house)
	city.set_meta("prepared_frontages",rows)
	city.set_meta("prepared_frontage_signature",signature)
	city.set_meta("frontage_reused",reused)

static func _record(city: RefCounted, house: Dictionary, cached: Dictionary) -> Dictionary:
	var house_id := str(house.id)
	var near: Dictionary = preload("res://scripts/world/city_creation_frontage_neighborhoods.gd").for_house(city, house_id)
	var signature: Array = [house.origin.duplicate(), [], Frame.yaw(house), Frame.Hinge.key(house)]
	var public_portal := preload("res://scripts/world/city_creation_neoclassical_civic_plan.gd").public_portal(city, house)
	if not public_portal.is_empty(): signature.append(public_portal)
	if house.has("custom_doors"): signature.append(house.custom_doors.duplicate(true))
	if preload("res://scripts/world/city_creation_acoustic_shell.gd").selected(house): signature.append(preload("res://scripts/world/city_creation_acoustic_shell.gd").frontage_key(house).duplicate(true))
	for cell: Dictionary in house.cells:
		if int(cell.level) == 0:
			signature[1].append([str(cell.id), int(cell.x), int(cell.z), str(cell.kind)])
	var near_roads: Array = near.get("roads", city.roads)
	for road: Dictionary in near_roads:
		signature.append([str(road.id), float(road.width), road.points.duplicate(true)])
	var near_houses: Array = near.get("houses", city.houses)
	signature.append(Frontage.blocker_signature(house, near_houses))
	if cached.get("signature") == signature:
		return cached
	return {"signature": signature, "records": Frontage.entrances(house, near_roads, near_houses, public_portal),
		"passages": Passage.for_house(house, near_roads)}

static func read(city:RefCounted,id:String)->Array[Dictionary]:
	var rows:Array[Dictionary]=[]
	rows.assign(city.get_meta("prepared_frontages").get(id,[]).duplicate(true))
	return rows

## State already knows the authored row in preparation. Use the same
## certificate and records as the live lookup without scanning every house.
static func derive(city:RefCounted,house:Dictionary)->Array[Dictionary]:
	var house_id:=str(house.id)
	var previous: Dictionary = city._frontage_cache.get(house_id,{})
	var cached := _record(city, house, previous)
	if not is_same(previous, cached):
		city._frontage_cache[house_id]=cached
	var result: Array[Dictionary]=[]
	result.assign(cached.records.duplicate(true))
	return result
