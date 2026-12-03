extends RefCounted
## Install validated author records and restore numeric types, defaults and ID watermarks.
const Validation = preload("res://scripts/world/legacy_city_validation.gd")

static func apply_data(city: RefCounted, data: Dictionary, preserve_issued_ids: bool,paused_policy:Dictionary={}) -> void:
	city.guided_village_pace = data.get("guided_village_pace", false)
	if not preserve_issued_ids:
		for key:String in ["paused_counter_sources","paused_counter_baseline","paused_counter_serial"]:city.remove_meta(key)
	city.plaza_loops.assign(data.get("plaza_loops",[]))
	city.remove_meta("tea_deck_plans")
	city.remove_meta("boathouse_plans")
	city.remove_meta("functional_zones")
	city.CreationPolicy.Save.apply(city,data,preserve_issued_ids,paused_policy)
	city.terrain_policy=int(data.get("terrain_policy",1))
	city.biome_seed=data.get("biome_seed",{}).duplicate();city._biome_revision=-1;city._biome_bonuses={}
	if not preserve_issued_ids:city.archive_unlocks.assign(data.get("archive_unlocks",[]))
	city.music_mode=str(data.get("music_mode",""))
	city.era_modifiers.assign(data.get("era_modifiers",[]))
	city.HarmonyJourney.apply(city,data,preserve_issued_ids)
	city.microclimate=str(data.get("microclimate",""))
	city.automatic_neighborhoods=bool(data.get("automatic_neighborhoods",false))
	# Editing history restores geometry; completed daily visits remain history.
	if not preserve_issued_ids:
		city._transit_corridor_houses.clear();city._transit_corridor_revision=-1
		city._special_sites.clear();city._special_site_key.clear()
		city.signature_unlocks.assign(data.get("signature_unlocks",[]))
		city.district_answers.assign(data.get("district_answers",[]))
		city.era_answers.assign(data.get("era_answers",[]))
		city.regional_trips.assign(data.get("regional_trips",[]))
		city.regional_replies.assign(data.get("regional_replies",[]))
		city._region_network.clear();city._region_network_revision=-1;city._invalidate_regional_echo()
		city._region_plant_visibility={};city._region_visibility_revision=-1
		city.building_quality=data.get("building_quality",{}).duplicate(true)
		for row in city.building_quality.values(): row.level_tier=int(row.level_tier)
		city.house_concerts=data.get("house_concerts",{}).duplicate(true)
		for row in city.house_concerts.values(): row.concerts=int(row.concerts);row.relays=int(row.relays)
		city.era_unlocks.assign(data.get("era_unlocks", ["pastoral"]))
		city.house_clockwork=data.get("house_clockwork",{}).duplicate()
		for id in city.house_clockwork:city.house_clockwork[id]=int(city.house_clockwork[id])
		city.house_culture = data.get("house_culture", {}).duplicate()
		for id in city.house_culture: city.house_culture[id] = int(city.house_culture[id])
		city.growth_memories.assign(data.get("growth_memories", []))
		var progress: Dictionary = data.get("life_progress", {"purchases":0,"gatherings":0})
		city.life_progress = {"purchases":int(progress.get("purchases",0)),"gatherings":int(progress.get("gatherings",0)),"concerts":int(progress.get("concerts",0)),"tea_parties":int(progress.get("tea_parties",0)),"tea_visits":int(progress.get("tea_visits",0)),"auto_concerts":int(progress.get("auto_concerts",0))}
		city.cafe_credits = data.get("cafe_credits", {}).duplicate(true)
		city.cafe_progress = data.get("cafe_progress", {}).duplicate(true)
		city.matinee_credits = data.get("matinee_credits", {}).duplicate(true)
		city.matinee_progress = data.get("matinee_progress", {}).duplicate(true)
		city.matinee_pending = data.get("matinee_pending", {}).duplicate(true)
		city.matinee_cooldown = float(data.get("matinee_cooldown", 0.0))
		city.matinee_last_venue = str(data.get("matinee_last_venue", ""))
		for row in city.matinee_credits.values():
			row.earned = int(row.earned)
			row.spent = int(row.spent)
		for row in city.matinee_progress.values():
			row.completed = int(row.completed)
			row.sponsors = int(row.sponsors)
		for row in city.cafe_credits.values():
			row.earned = int(row.earned)
			row.spent = int(row.spent)
		for row in city.cafe_progress.values():
			row.groups = int(row.groups)
			row.visits = int(row.visits)
		city._wish_epoch+=1
		city.wish_rewards=data.get("wish_rewards",{}).duplicate(true)
		for row:Dictionary in city.wish_rewards.values():
			for kind:String in row:row[kind]=int(row[kind])
		city.bakery_supply = data.get("bakery_supply", {}).duplicate(true)
		city.landmark_bread=data.get("landmark_bread",{}).duplicate(true)
		for row:Dictionary in city.landmark_bread.values():
			row.batches=int(row.batches)
			for id:String in row.gifts:row.gifts[id]=int(row.gifts[id])
		city.workshop_supply = data.get("workshop_supply", {}).duplicate(true)
		city.workshop_yield_remainder=data.get("workshop_yield_remainder",{}).duplicate()
		city.house_improvements = data.get("house_improvements", {}).duplicate()
		city.venue_commissions = data.get("venue_commissions", {}).duplicate(true)
		for row in city.venue_commissions.values():
			for key in ["requested", "delivered", "used"]: row[key] = int(row[key])
		for id in city.house_improvements: city.house_improvements[id] = int(city.house_improvements[id])
		for row in city.workshop_supply.values():
			for key in ["stock", "produced", "delivered"]: row[key] = int(row[key])
		city.resonance_afterglow = data.get("resonance_afterglow", {}).duplicate()
		for row in city.bakery_supply.values():
			for key in ["stock", "produced", "served"]:
				row[key] = int(row[key])
		city.WishFulfilment.restore_locks(city)
		city.journey_checkpoint = data.get("journey_checkpoint",{}).duplicate(true)
		if not city.journey_checkpoint.is_empty():
			city.journey_checkpoint.schema = int(city.journey_checkpoint.schema)
			if city.journey_checkpoint.has("cafe_terrain"):city.journey_checkpoint.cafe_terrain.version=int(city.journey_checkpoint.cafe_terrain.version)
			if city.journey_checkpoint.has("relay"):
				city.journey_checkpoint.relay.index = int(city.journey_checkpoint.relay.index)
				city.journey_checkpoint.relay.concerts_before = int(city.journey_checkpoint.relay.concerts_before)
			for person in city.journey_checkpoint.residents:
				if person.has("cafe_visit"): person.cafe_visit.seat = int(person.cafe_visit.seat)
			for worker in city.journey_checkpoint.get("bakery_workers", []):
				worker.batches = int(worker.batches)
			for worker in city.journey_checkpoint.get("workshop_workers", []):
				worker.deliveries = int(worker.deliveries)
	city.houses.assign(data.houses.duplicate(true))
	city.Grillhouse.apply(city,data,preserve_issued_ids)
	city.roads.assign(data.roads.duplicate(true))
	city.terrain_strokes.assign(data.get("terrain_strokes",[]).duplicate(true))
	for stroke: Dictionary in city.terrain_strokes:
		stroke.radius=float(stroke.radius)
		stroke.strength=float(stroke.strength)
		if city.TerrainTarget.Rules.targeted(stroke):stroke.terrain_version=int(stroke.terrain_version);stroke.target_y=float(stroke.target_y)
		if city.TerrainTarget.Rules.Smooth.targeted(stroke):stroke.terrain_version=int(stroke.terrain_version);stroke.kernel_radius=float(stroke.kernel_radius)
		for i in range(stroke.points.size()):
			var point:=Vector2(float(stroke.points[i][0]),float(stroke.points[i][1]))
			stroke.points[i]=[point.x,point.y]
	city.waters.assign(data.get("waters", []).duplicate(true))
	for water in city.waters:
		water.seed = int(water.seed)
		water.width = float(water.width)
		for index in range(water.points.size()):
			var point := Vector2(float(water.points[index][0]), float(water.points[index][1]))
			water.points[index] = [point.x, point.y]
	city._next_water_id = int(data.get("next_water_id", 1))
	city.districts.assign(data.get("districts", []).duplicate(true))
	city.musical_links.assign(data.get("musical_links", []).duplicate(true))
	for district in city.districts:
		district.width = Vector2(float(district.width), 0).x
		for index in range(district.points.size()):
			var point := Vector2(float(district.points[index][0]), float(district.points[index][1]))
			district.points[index] = [point.x, point.y]
	city._next_district_id = int(data.get("next_district_id", 1))
	# JSON numbers enter as floats; restore the authoritative integer fields.
	for house in city.houses:
		if house.has("skybridge_span"):house.skybridge_span={"version":1,"meters":9}
		if house.has("assembly_part"):house.assembly_part={"version":int(house.assembly_part.version)}
		if house.has("roof_pitch"):
			var version:int=int(house.roof_pitch.version);house.roof_pitch={"version":version,"degrees":float(house.roof_pitch.degrees)}
			if version==2:house.roof_pitch.profile="round"
			elif version==3:house.roof_pitch.profile="modern"
			elif version==4:house.roof_pitch.profile="clockwork"
			elif version==5:house.roof_pitch.profile="renaissance"
			elif version==6:house.roof_pitch.profile="boathouse"
			elif version==7:house.roof_pitch.profile="acoustic_shell"
			elif version==8:house.roof_pitch.profile="ionic_stoa"
			elif version==9:house.roof_pitch.profile="roman_basilica"
			elif version==10:house.roof_pitch.profile="portico"
			elif version==11:house.roof_pitch.profile="guildhall"
		if house.has("architecture_variant"):
			preload("res://scripts/world/city_creation_architecture_variants.gd").normalize(house.architecture_variant)
		if house.has("bend_angle_deg"):house.bend_angle_deg=float(house.bend_angle_deg)
		if house.has("bend_axis"):house.bend_axis=int(house.bend_axis)
		if house.has("corner_bevel"):house.corner_bevel=int(house.corner_bevel)
		for field:String in ["overhang","balcony_arc","organic_facade"]:
			if house.has(field):house[field]=int(house[field])
		if house.has("yaw"):house.yaw=float(house.yaw)
		if house.has("base_y"): house.base_y=float(house.base_y)
		house.name = house.get("name", "石榴巷%s号" % house.id.substr(1))
		house.role = house.get("role", "residential")
		house.bakery_open = house.get("bakery_open", true)
		house.workshop_open = house.get("workshop_open", true)
		house.auto_matinee = house.get("auto_matinee", false)
		house.palette = int(house.palette)
		house.seed = int(house.seed)
		var origin := Vector2(float(house.origin[0]), float(house.origin[1]))
		house.origin = [origin.x, origin.y]
		for cell in house.cells:
			cell.source = cell.get("source", "seed")
			cell.x = int(cell.x)
			cell.z = int(cell.z)
			cell.level = int(cell.level)
	for road in city.roads:
		road.source = road.get("source", "seed")
		road.width = float(road.width)
		road.bridge = road.get("bridge", false)
		for i in range(road.points.size()):
			var point := Vector2(float(road.points[i][0]), float(road.points[i][1]))
			road.points[i] = [point.x, point.y]
	var had_plants := data.get("plants") is Array
	city.plants.clear()
	if had_plants:
		city.plants.assign(data.plants.duplicate(true))
		for plant in city.plants:
			var position := Vector2(float(plant.position[0]), float(plant.position[1]))
			plant.position = [position.x,position.y]
			plant.kind = str(plant.kind)
			plant.scale = Vector2(float(plant.scale),0).x
			plant.seed = int(plant.seed)
			plant.source = plant.get("source", "seed")
	city._next_house_id = int(data.next_house_id)
	city._next_cell_id = int(data.next_cell_id)
	city._next_road_id = int(data.next_road_id)
	var max_plant := 0
	for plant in city.plants:
		max_plant = maxi(max_plant, int(str(plant.id).substr(1)))
	var issued: Dictionary = data.get("high_watermark", {"house": city._next_house_id - 1, "cell": city._next_cell_id - 1, "road": city._next_road_id - 1, "plant": max_plant})
	for kind in ["house", "cell", "road", "plant", "water", "district"]:
		var default_issued := max_plant if kind == "plant" else (int(data.get("next_%s_id" % kind, 1)) - 1)
		var issued_value := int(issued.get(kind, default_issued))
		city._high_watermark[kind] = maxi(int(city._high_watermark.get(kind, 0)), issued_value) if preserve_issued_ids else issued_value
	if data.has("next_plant_id"):
		city._next_plant_id = int(data.next_plant_id)
	else:
		city._next_plant_id = max_plant + 1
	if not had_plants:
		var preserved_plant_watermark := int(city._high_watermark.get("plant", 0))
		city._generate_initial_plants()
		city._high_watermark["plant"] = maxi(int(city._high_watermark.get("plant", 0)), preserved_plant_watermark)
		city._next_plant_id = maxi(city._next_plant_id, int(city._high_watermark["plant"]) + 1)
