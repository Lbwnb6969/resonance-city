extends RefCounted
## Complete narrow-lane proofs. Plant decoration cannot change a street approach.
const Lane=preload("res://scripts/world/city_creation_lane_contract.gd")
const EntryCache=preload("res://scripts/world/city_creation_lane_entry_cache.gd")
static func capture(city:RefCounted)->Dictionary:
	var cached:Dictionary=city.get_meta("prepared_lane_proofs",{})
	if cached.is_empty():return {}
	return {"signature":cached.get("signature"),"rows":cached.get("rows",[]),"approaches":cached.get("approaches"),"segment_rows":cached.get("segment_rows",{})}
static func history_seed(city:RefCounted)->Dictionary:
	var life=preload("res://scripts/world/city_creation_economy_pause.gd").owner(city)
	return capture(life._network.state) if life!=null and life._network!=null and life._network.state!=null else {}
static func derive(city:RefCounted,report:Dictionary,water_distance:Callable)->Array:
	if city.roads.is_empty():return []
	city.prepare_ground_height()
	# Protected terrain and road profiles carry all support geometry; full house,
	# street and membership records retain identity, ordering and entry changes.
	var changes: Dictionary = city.get_meta("_spatial_changes", {})
	var cached: Dictionary = city.get_meta("prepared_lane_proofs", {})
	var signature: int
	if not changes.is_empty() and not Array(changes.get("labels", [])).is_empty():
		signature = hash([city.revision, city._ground_terrain._water_signature, city._road_heights._signature, report.network_ready])
	else:
		signature = hash([city.houses,city.roads,city.waters,city.placed_landmarks,city.districts,city.era_modifiers,city.era_unlocks,city.biome_seed,city.creative_settings,city.harmony_journey.get("traditions",[]),city.terrain_policy,city._ground_terrain._water_signature,city._road_heights._signature,report])
		if cached.get("signature",null)==signature:
			city.set_meta("lane_contract_prepare_stats",{"reused":true});return cached.rows.duplicate(true)
	var approaches:=EntryCache.new(city,cached.get("approaches")) if report.network_ready else null
	var next_segments:Dictionary={}
	var rows:=Lane.derive(city,report,water_distance,approaches,cached.get("segment_rows",{}),next_segments)
	if approaches!=null:approaches.seed.proofs.make_read_only()
	city.set_meta("prepared_lane_proofs",{"signature":signature,"rows":rows.duplicate(true),"approaches":approaches.seed if approaches!=null else cached.get("approaches"),"segment_rows":next_segments})
	return rows
