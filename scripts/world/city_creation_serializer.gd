extends RefCounted
## Save format, JSON decoding and atomic file publication. No retained City,
## SceneTree or derived render/height cache. State owns transactions and history.
const LegacySchemaMigrator = preload("res://scripts/world/legacy_schema_migrator.gd")

static func snapshot(city: RefCounted,complete_paused_baseline:bool=true) -> Dictionary:
	var result := {"schema": city.TERRAIN_SCHEMA if not city.terrain_strokes.is_empty() else city.SCHEMA, "revision": city.revision, "houses": city.houses.duplicate(true), "roads": city.roads.duplicate(true), "plants": city.plants.duplicate(true), "waters": city.waters.duplicate(true), "terrain_strokes": city.terrain_strokes.duplicate(true), "districts": city.districts.duplicate(true), "next_district_id": city._next_district_id, "next_water_id": city._next_water_id, "next_house_id": city._next_house_id, "next_cell_id": city._next_cell_id, "next_road_id": city._next_road_id, "next_plant_id": city._next_plant_id, "high_watermark": city._high_watermark.duplicate(), "life_progress":city.life_progress.duplicate(),"cafe_credits":city.cafe_credits.duplicate(true),"cafe_progress":city.cafe_progress.duplicate(true),"matinee_credits":city.matinee_credits.duplicate(true),"matinee_progress":city.matinee_progress.duplicate(true),"matinee_pending":city.matinee_pending.duplicate(true),"matinee_cooldown":city.matinee_cooldown,"matinee_last_venue":city.matinee_last_venue,"bakery_supply":city.bakery_supply.duplicate(true),"workshop_supply":city.workshop_supply.duplicate(true),"house_improvements":city.house_improvements.duplicate(),"venue_commissions":city.venue_commissions.duplicate(true),"resonance_afterglow":city.resonance_afterglow.duplicate(),"journey_checkpoint":city.journey_checkpoint.duplicate(true)}
	if not city.growth_memories.is_empty():
		result.growth_memories = city.growth_memories.duplicate()
		result.schema = city.JOURNAL_SCHEMA
	for house: Dictionary in city.houses:
		if house.has("finish"): result.schema = city.JOURNAL_SCHEMA
	for stroke: Dictionary in city.terrain_strokes:
		if stroke.mode=="plateau": result.schema = city.PLATEAU_SCHEMA;break
	for house: Dictionary in city.houses:
		if house.has("style"): result.schema = city.BUILDING_SCHEMA;break
	for house: Dictionary in city.houses:
		if house.has("base_y"): result.schema = city.ELEVATION_SCHEMA;break
	for road: Dictionary in city.roads:
		if road.has("style"): result.schema = city.ROAD_STYLE_SCHEMA;break
	for house: Dictionary in city.houses:
		if house.get("style","")=="round_tower": result.schema = city.ROUND_TOWER_SCHEMA;break
	if not city.musical_links.is_empty():
		result.musical_links = city.musical_links.duplicate(true)
		result.schema = city.MUSICAL_LINK_SCHEMA
	for stroke: Dictionary in city.terrain_strokes:
		if stroke.mode=="smooth": result.schema=city.TERRAIN_SMOOTH_SCHEMA;break
	for stroke: Dictionary in city.terrain_strokes:
		if stroke.has("natural"): result.schema=city.TERRAIN_CONTOUR_SCHEMA;break
	for road: Dictionary in city.roads:
		if road.get("style","") in ["cobble","avenue","tram"] or road.has("roundabouts"): result.schema=city.ROAD_NETWORK_SCHEMA;break
	var era_data: bool = city.era_unlocks.size() > 1 or not city.house_culture.is_empty()
	for house: Dictionary in city.houses:
		if house.has("era_theme") or house.get("role","residential") == "atelier": era_data = true
	for district: Dictionary in city.districts:
		if district.has("era_theme"): era_data = true
	if era_data:
		result.schema = city.ERA_SCHEMA
		result.era_unlocks = city.era_unlocks.duplicate()
		result.house_culture = city.house_culture.duplicate()
	if not city.signature_unlocks.is_empty() or not city.district_answers.is_empty():
		result.signature_unlocks=city.signature_unlocks.duplicate()
		result.district_answers=city.district_answers.duplicate(true)
		result.schema=city.QUALITY_SCHEMA
	if not city.building_quality.is_empty() or not city.house_concerts.is_empty():
		result.schema=city.QUALITY_SCHEMA
		result.building_quality=city.building_quality.duplicate(true)
		result.house_concerts=city.house_concerts.duplicate(true)
	var mechanical: bool=not city.house_clockwork.is_empty()
	if "botanical_palace" in city.signature_unlocks or "clockwork_depot" in city.signature_unlocks:mechanical=true
	for duration: float in city.resonance_afterglow.values():
		if duration>120.0:mechanical=true
	for house: Dictionary in city.houses:
		if house.get("role","")=="clockmaker":mechanical=true
	if mechanical:
		result.schema=city.CLOCKWORK_SCHEMA
		result.house_clockwork=city.house_clockwork.duplicate()
	if not city.era_answers.is_empty() or city.era_unlocks.has("modern_eco"):
		result.schema=city.MODERN_SCHEMA;result.era_answers=city.era_answers.duplicate(true)
	for row: Dictionary in city.building_quality.values():
		if row.has("prestige"):result.schema=city.QUALITY_CONTEXT_SCHEMA;break
	for duration: float in city.resonance_afterglow.values():
		if duration>180.0:result.schema=city.QUALITY_CONTEXT_SCHEMA;break
	for house: Dictionary in city.houses:
		if house.get("signature","")=="watermill" and house.cells.size()==8:result.schema=city.QUALITY_CONTEXT_SCHEMA;break
	if not city.landmark_bread.is_empty():
		result.schema=city.PLANNING_SCHEMA
		result.landmark_bread=city.landmark_bread.duplicate(true)
	if not city.regional_trips.is_empty():
		result.schema=city.PLANNING_SCHEMA;result.regional_trips=city.regional_trips.duplicate(true)
	if not city.regional_replies.is_empty():
		result.schema=city.PLANNING_SCHEMA;result.regional_replies=city.regional_replies.duplicate(true)
	var former_limit:=180. if not city.signature_bonuses().palace_id.is_empty() else 120.
	for id:String in city.resonance_afterglow:
		if float(city.resonance_afterglow[id])>former_limit*(2. if city.level_tier(id)>=5 else 1.):result.schema=city.PLANNING_SCHEMA;break
	for house:Dictionary in city.houses:
		if house.has("yaw") or house.has("custom_colors") or house.has("acoustic_style") or house.has("temperament") or house.has("architecture") or house.has("corner_bevel") or house.has("bend_angle_deg") or house.has("bend_axis") or house.has("organic_manual") or house.has("overhang") or house.has("balcony_arc"):result.schema=city.PERSONALIZATION_SCHEMA;break
	for road:Dictionary in city.roads:
		if road.has("sized") or road.has("decoration") or str(road.get("style","")) in preload("res://scripts/world/city_creation_road_paving.gd").NEW_STYLES:result.schema=city.PERSONALIZATION_SCHEMA;break
	for plant:Dictionary in city.plants:
		if plant.kind not in ["olive","cypress","shrub"]:result.schema=city.PERSONALIZATION_SCHEMA;break
	if city.automatic_neighborhoods:result.automatic_neighborhoods=true;result.schema=city.PERSONALIZATION_SCHEMA
	if not city.microclimate.is_empty():result.microclimate=city.microclimate;result.schema=city.PERSONALIZATION_SCHEMA
	if not city.archive_unlocks.is_empty():result.archive_unlocks=city.archive_unlocks.duplicate();result.schema=city.PERSONALIZATION_SCHEMA
	if not city.music_mode.is_empty():result.music_mode=city.music_mode;result.schema=city.PERSONALIZATION_SCHEMA
	if not city.era_modifiers.is_empty():result.era_modifiers=city.era_modifiers.duplicate();result.schema=city.PERSONALIZATION_SCHEMA
	if not city.biome_seed.is_empty():result.biome_seed=city.biome_seed.duplicate();result.schema=city.PERSONALIZATION_SCHEMA
	if not city.workshop_yield_remainder.is_empty():result.workshop_yield_remainder=city.workshop_yield_remainder.duplicate();result.schema=city.PERSONALIZATION_SCHEMA
	if city.journey_checkpoint.get("concert",{}).get("landmark_movement",false):result.schema=city.PERSONALIZATION_SCHEMA
	if not city.wish_rewards.is_empty():result.wish_rewards=city.wish_rewards.duplicate(true);result.schema=city.PERSONALIZATION_SCHEMA
	if not city.harmony_journey.is_empty():result.harmony_journey=city.harmony_journey.duplicate(true);result.schema=city.PERSONALIZATION_SCHEMA
	city.WishFulfilment.write_snapshot(city,result)
	city.CreationPolicy.Save.write(city,result)
	if city.TerrainTarget.Rules.has_target(city.terrain_strokes):result.schema=city.TerrainTarget.Rules.SCHEMA
	if city.TerrainTarget.Rules.has_version(city.terrain_strokes,city.TerrainTarget.Rules.Smooth.VERSION):result.schema=city.TerrainTarget.Rules.Smooth.SCHEMA
	if city.TerrainPolicy.enabled(city) or city.journey_checkpoint.has("cafe_terrain"):result.schema=city.TerrainPolicy.SCHEMA;result.terrain_policy=city.terrain_policy
	city.CreationPolicy.Save.Progression.write(city,result,complete_paused_baseline)
	preload("res://scripts/world/city_creation_architecture_variants.gd").write(city,result)
	city.Grillhouse.write(city,result)
	preload("res://scripts/world/city_creation_skybridge_span.gd").write(city,result)
	preload("res://scripts/world/city_creation_shallow_stair_keys.gd").write(city,result)
	preload("res://scripts/world/city_creation_water_ghat.gd").write(city,result)
	preload("res://scripts/world/city_creation_roundabout_width.gd").write(city,result)
	preload("res://scripts/world/city_creation_plaza_loops.gd").write(city,result)
	preload("res://scripts/world/city_creation_roof_pitch.gd").write(city,result)
	preload("res://scripts/world/city_creation_compound_parts.gd").write(city,result)
	if city.terrain_policy==city.TerrainPolicy.VERSION:result.schema=maxi(result.schema,city.TerrainPolicy.NATURAL_SCHEMA)
	if city.guided_village_pace:
		result.guided_village_pace = true
	return result

static func validate(city: RefCounted, data: Dictionary) -> Dictionary:
	if not data.get("guided_village_pace", false) is bool:
		return city._fail("城市步调设置无效")
	return LegacySchemaMigrator.Validation.validate(city, data)

static func read(city: RefCounted, path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return city._fail("还没有保存的城市")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return city._fail("无法读取城市存档")
	var json := JSON.new()
	var error := json.parse(file.get_as_text())
	file.close()
	if error != OK or not json.data is Dictionary:
		return city._fail("城市存档损坏，当前城市已保留")
	var result := validate(city,json.data)
	if result.ok:
		result.data = json.data
	return result

static func write(city: RefCounted, path: String) -> Dictionary:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return city._fail("无法写入城市存档")
	file.store_string(JSON.stringify(snapshot(city), "\t", true, true))
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return city._fail("城市存档写入失败")
	var check := read(city,temp_path)
	if not check.ok:
		return city._fail("城市存档回读失败")
	var absolute := ProjectSettings.globalize_path(path)
	var backup_dir := absolute.get_base_dir().path_join("废弃/城市存档")
	if DirAccess.make_dir_recursive_absolute(backup_dir) != OK:
		return city._fail("无法创建城市备份目录")
	var backup := backup_dir.path_join(absolute.get_file() + ".previous")
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup):
			var archive := backup + ".%d" % Time.get_ticks_usec()
			if DirAccess.rename_absolute(backup, archive) != OK:
				return city._fail("无法保留上一份城市备份")
		if DirAccess.rename_absolute(absolute, backup) != OK:
			return city._fail("无法备份当前城市")
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), absolute) != OK:
		if FileAccess.file_exists(backup):
			DirAccess.rename_absolute(backup, absolute)
		return city._fail("无法发布城市存档")
	return {"ok": true, "message": "城市已保存", "path": path}
