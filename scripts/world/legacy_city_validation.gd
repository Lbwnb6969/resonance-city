extends RefCounted
## Input contracts for the historical city file formats.
const Growth = preload("res://scripts/world/city_creation_growth.gd")
const WORLD_RECT = preload("res://scripts/world/city_creation_bounds.gd").WORLD_RECT

static func validate(city: RefCounted, data: Dictionary) -> Dictionary:
	var creative_check:Dictionary=city.CreationPolicy.Save.validate(city,data)
	if not creative_check.ok:return creative_check
	var ghat_check:Dictionary=preload("res://scripts/world/city_creation_water_ghat.gd").validate(city,data)
	if not ghat_check.ok:return ghat_check
	var policy_check:Dictionary=city.TerrainPolicy.validate(city,data)
	if not policy_check.ok:return policy_check
	var progress: Variant = data.get("life_progress", {"purchases":0,"gatherings":0})
	if not progress is Dictionary: return city._fail("城市存档生活进展无效")
	for key in ["purchases", "gatherings", "concerts", "tea_parties", "tea_visits", "auto_concerts"]:
		if not city._is_integer(progress.get(key,0)) or progress.get(key,0) < 0:
			return city._fail("城市存档生活进展无效")
	var journeys: Dictionary = city._validate_journey_checkpoint(data.get("journey_checkpoint",{}), data.get("houses"), progress)
	if not journeys.ok: return journeys
	if not city._is_integer(data.get("schema")) or int(data.schema)<city.SCHEMA or int(data.schema)>city.CreationPolicy.Save.LATEST_SCHEMA:
		return city._fail("不支持的城市存档版本")
	var unlocks: Variant = data.get("era_unlocks", ["pastoral"])
	if not unlocks is Array or unlocks.is_empty() or unlocks.size() > city.Eras.AVAILABLE_COUNT: return city._fail("时代解锁结构无效")
	for i in range(unlocks.size()):
		if unlocks[i] != city.Eras.IDS[i]: return city._fail("时代必须依次开启")
	if (data.has("era_unlocks") or data.has("house_culture")) and data.schema < city.ERA_SCHEMA: return city._fail("时代作品需要新存档版本")
	if (data.has("building_quality") or data.has("house_concerts") or data.has("signature_unlocks") or data.has("district_answers")) and data.schema < city.QUALITY_SCHEMA: return city._fail("品质作品需要新存档版本")
	if data.has("house_clockwork") and data.schema<city.CLOCKWORK_SCHEMA:return city._fail("钟表工艺需要新存档版本")
	if data.has("biome_seed") and (data.schema<city.PERSONALIZATION_SCHEMA or not city.Biomes.valid(data.biome_seed)):return city._fail("声学地貌存档无效")
	if data.has("microclimate") and (data.schema<city.PERSONALIZATION_SCHEMA or data.microclimate not in city.Microclimate.IDS):return city._fail("四时风物存档无效")
	if data.has("harmony_journey") and (data.schema<19 or not city.HarmonyJourney.validate(data.harmony_journey,unlocks)):return city._fail("河湾共鸣手札存档无效")
	if Dictionary(data.get("harmony_journey",{})).has("growth_cutoff") and not city.CreationPolicy.data_is_free(data):return city._fail("成长截止记录需要自由创作版本20")
	if data.get("harmony_journey",{}).get("growth_cutoff",{}).get("source")=="converted_legacy" and data.creative_settings.migration_version!=1:return city._fail("经典转换截止来源与政策不一致")
	if data.has("era_modifiers") and (data.schema<city.PERSONALIZATION_SCHEMA or not city.ScoreModifiers.valid(data.era_modifiers,unlocks,data.get("harmony_journey",{}) if data.get("harmony_journey",{}) is Dictionary else {})):return city._fail("时代乐章铭牌存档无效")
	for id:String in data.get("harmony_journey",{}).get("traditions",[]):
		if city.ScoreModifiers.CHOICES.has(id) and id not in data.get("era_modifiers",[]):return city._fail("手札与时代章程不一致")
	var archive_check:Dictionary=city.ArchiveRewards.validate(data)
	if not archive_check.ok:return archive_check
	var memories: Variant = data.get("growth_memories", [])
	if not memories is Array or memories.size()>Growth.CHAPTERS.size(): return city._fail("城市成长手记结构无效")
	for index in range(memories.size()):
		if not memories[index] is String or memories[index]!=Growth.CHAPTERS[index]: return city._fail("城市成长手记章节顺序无效")
	if data.has("growth_memories") and data.schema<city.JOURNAL_SCHEMA: return city._fail("成长作品需要新存档版本")
	for key in ["revision", "next_house_id", "next_cell_id", "next_road_id"]:
		if not city._is_integer(data.get(key)) or data[key] < (0 if key == "revision" else 1):
			return city._fail("城市存档计数无效")
	if not city._is_integer(data.get("next_plant_id", 1)):
		return city._fail("城市存档植被身份计数无效")
	var next_plant_id := int(data.get("next_plant_id", 1))
	if not city._is_integer(data.get("next_water_id", 1)) or int(data.get("next_water_id", 1)) < 1:
		return city._fail("城市存档水域身份计数无效")
	var next_water_id := int(data.get("next_water_id", 1))
	if not city._is_integer(data.get("next_district_id", 1)) or int(data.get("next_district_id", 1)) < 1:
		return city._fail("城市存档街坊身份计数无效")
	var next_district_id := int(data.get("next_district_id", 1))
	var issued: Variant = data.get("high_watermark", {"house": data.next_house_id - 1, "cell": data.next_cell_id - 1, "road": data.next_road_id - 1, "plant": next_plant_id - 1})
	if not issued is Dictionary:
		return city._fail("城市存档身份高水位无效")
	for kind in ["house", "cell", "road"]:
		if not city._is_integer(issued.get(kind)) or issued[kind] < data["next_%s_id" % kind] - 1:
			return city._fail("城市存档身份高水位无效")
	if next_plant_id < 1 or not city._is_integer(issued.get("plant", 0)) or int(issued.get("plant", 0)) < next_plant_id - 1:
		return city._fail("城市存档植被身份高水位无效")
	if not city._is_integer(issued.get("water", next_water_id - 1)) or int(issued.get("water", next_water_id - 1)) < next_water_id - 1:
		return city._fail("城市存档水域身份高水位无效")
	if not city._is_integer(issued.get("district", next_district_id - 1)) or int(issued.get("district", next_district_id - 1)) < next_district_id - 1:
		return city._fail("城市存档街坊身份高水位无效")
	if not data.get("districts", []) is Array:
		return city._fail("城市存档街坊结构无效")
	if not data.get("waters", []) is Array:
		return city._fail("城市存档水域结构无效")
	if not data.get("houses") is Array or not data.get("roads") is Array:
		return city._fail("城市存档结构无效")
	var variants:Dictionary=preload("res://scripts/world/city_creation_architecture_variants.gd").validate(city,data)
	if not variants.ok:return variants
	var spans:Dictionary=preload("res://scripts/world/city_creation_skybridge_span.gd").validate(city,data)
	if not spans.ok:return spans
	var pitch:Dictionary=preload("res://scripts/world/city_creation_roof_pitch.gd").validate(city,data)
	if not pitch.ok:return pitch
	var compound:Dictionary=preload("res://scripts/world/city_creation_compound_parts.gd").validate(city,data)
	if not compound.ok:return compound
	var shallow:Dictionary=preload("res://scripts/world/city_creation_shallow_stair_keys.gd").validate(city,data)
	if not shallow.ok:return shallow
	var food:Dictionary=city.Grillhouse.validate(city,data)
	if not food.ok:return food
	if not data.get("terrain_strokes",[]) is Array: return city._fail("城市存档地形结构无效")
	if data.get("schema")==city.SCHEMA and not data.get("terrain_strokes",[]).is_empty(): return city._fail("地形作品需要新存档版本")
	for stroke in data.get("terrain_strokes",[]):
		if not stroke is Dictionary: return city._fail("城市存档地形笔画无效")
		if stroke.has("terrain_version") and data.schema<city.TerrainTarget.Rules.schema_for(stroke):return city._fail("地形规则需要对应的新存档版本")
		if stroke.get("mode")=="plateau" and data.schema<city.PLATEAU_SCHEMA: return city._fail("台地作品需要新存档版本")
		if stroke.get("mode")=="smooth" and data.schema<city.TERRAIN_SMOOTH_SCHEMA: return city._fail("地形柔化作品需要新存档版本")
		if stroke.has("natural") and data.schema<city.TERRAIN_CONTOUR_SCHEMA: return city._fail("自然轮廓作品需要新存档版本")
		var terrain_check: Dictionary = city._validate_terrain_fields(stroke)
		if not terrain_check.ok: return terrain_check
	var ids: Dictionary = {}
	var max_house := 0
	var max_cell := 0
	var max_road := 0
	var max_plant := 0
	var max_water := 0
	var max_district := 0
	for district in data.get("districts", []):
		if not district is Dictionary or not city._valid_id(district.get("id"), "d", ids):
			return city._fail("城市存档街坊身份无效")
		if district.has("era_theme") and (data.schema < city.ERA_SCHEMA or not city.CreationPolicy.data_can_build_era(data,district.era_theme)): return city._fail("街坊时代尚未开启")
		var district_valid: Dictionary = city._validate_district_fields(district)
		if not district_valid.ok:
			return district_valid
		max_district = maxi(max_district, int(district.id.substr(1)))
	if next_district_id <= max_district:
		return city._fail("城市存档街坊身份计数冲突")
	var links: Variant = data.get("musical_links", [])
	if not links is Array: return city._fail("城市存档共鸣连线结构无效")
	if not links.is_empty() and data.schema < city.MUSICAL_LINK_SCHEMA: return city._fail("共鸣连线需要新存档版本")
	var seen_links := {}
	for link in links:
		if not link is Dictionary or link.size() != 2 or not link.get("from") is String or not link.get("to") is String:
			return city._fail("城市存档共鸣连线字段无效")
		if not ids.has(link.from) or not ids.has(link.to) or link.from == link.to:
			return city._fail("城市存档共鸣连线街坊无效")
		if link != city._canonical_musical_link(link.from, link.to): return city._fail("城市存档共鸣连线顺序无效")
		var link_key: String = link.from + "_" + link.to
		if seen_links.has(link_key): return city._fail("城市存档共鸣连线重复")
		seen_links[link_key] = true
	var water_rows: Array = data.get("waters", [])
	for water in water_rows:
		if not water is Dictionary or not city._valid_id(water.get("id"), "w", ids):
			return city._fail("城市存档水域身份无效")
		if not city._is_integer(water.get("seed")) or water.get("source") != "player":
			return city._fail("城市存档水域来源或种子无效")
		var water_valid: Dictionary = city._validate_water_fields(water)
		if not water_valid.ok:
			return water_valid
		max_water = maxi(max_water, int(water.id.substr(1)))
	if next_water_id <= max_water:
		return city._fail("城市存档水域身份计数冲突")
	for house in data.houses:
		if not house is Dictionary or not city._valid_id(house.get("id"), "h", ids):
			return city._fail("城市存档房屋身份无效")
		for field:String in ["overhang","balcony_arc"]:
			if house.has(field) and (data.schema<city.PERSONALIZATION_SCHEMA or not preload("res://scripts/world/city_creation_balcony_plan.gd").valid(house[field])):return city._fail("外挑字段无效")
		if int(house.get("overhang",0))>0 and int(house.get("balcony_arc",0))>0:return city._fail("外挑与阳台不能占同一立面")
		if int(house.get("overhang",0))+int(house.get("balcony_arc",0))>0 and (not house.has("organic_facade") or not house.has("organic_cell_id")):return city._fail("外挑缺少宿主身份")
		if house.has("organic_facade") and (not city._is_integer(house.organic_facade) or house.organic_facade<0 or house.organic_facade>3):return city._fail("微雕立面无效")
		if house.has("organic_cell_id") and (not house.organic_cell_id is String or not house.get("cells",[]) is Array or not house.get("cells",[]).any(func(c):return c is Dictionary and str(c.get("id",""))==house.organic_cell_id)):return city._fail("微雕宿主无效")
		if house.has("bend_axis") and (data.schema<city.PERSONALIZATION_SCHEMA or not city._is_integer(house.bend_axis) or house.bend_axis<0 or house.bend_axis>3):return city._fail("侧翼铰链字段无效")
		if house.has("bend_angle_deg") and (data.schema<city.PERSONALIZATION_SCHEMA or not preload("res://scripts/world/city_creation_house_hinge.gd").valid(house.bend_angle_deg)):return city._fail("建筑折角字段无效")
		if house.has("organic_manual") and (data.schema<city.PERSONALIZATION_SCHEMA or not house.organic_manual is bool):return city._fail("微雕手选字段无效")
		if house.has("corner_bevel") and (data.schema<city.PERSONALIZATION_SCHEMA or not preload("res://scripts/world/city_creation_organic_form.gd").valid(house.corner_bevel)):return city._fail("墙角微雕字段无效")
		if house.has("yaw") and (data.schema<city.PERSONALIZATION_SCHEMA or not city._is_number(house.yaw) or float(house.yaw)<-PI or float(house.yaw)>=PI):return city._fail("房屋转向字段无效")
		if house.has("acoustic_style"):
			if data.schema<city.PERSONALIZATION_SCHEMA or house.acoustic_style not in city.DISTRICT_STYLES:return city._fail("聚落曲风字段无效")
		if house.has("temperament"):
			if data.schema<city.PERSONALIZATION_SCHEMA or house.temperament not in ["andante","allegro","largo"]:return city._fail("建筑律动字段无效")
		if house.has("architecture"):
			if data.schema<city.PERSONALIZATION_SCHEMA or not preload("res://scripts/world/city_creation_architecture_choice.gd").valid(house.architecture):return city._fail("建筑原型字段无效")
		if house.has("base_y"):
			if data.schema<city.ELEVATION_SCHEMA: return city._fail("高地房屋需要新存档版本")
			if not city._is_number(house.base_y) or float(house.base_y)<0.0 or float(house.base_y)>6.0 or absf(float(house.base_y)/0.05-roundf(float(house.base_y)/0.05))>0.00001: return city._fail("城市存档房屋海拔无效")
		max_house = maxi(max_house, int(house.id.substr(1)))
		if not city._valid_point(house.get("origin")) or not house.get("cells") is Array or not city._is_integer(house.get("palette")) or house.palette < 0 or not city._is_integer(house.get("seed")):
			return city._fail("城市存档房屋字段无效")
		if house.has("finish"):
			if data.schema<city.JOURNAL_SCHEMA: return city._fail("饰色作品需要新存档版本")
			if not house.finish is String or not Growth.FINISHES.has(house.finish): return city._fail("城市存档房屋饰色无效")
			if not city.ArchiveRewards.finish_available(house.finish,memories,data.get("archive_unlocks",[]),city.CreationPolicy.data_is_free(data)):return city._fail("城市存档房屋饰色尚未获得")
		if house.has("style"):
			if data.schema<city.BUILDING_SCHEMA: return city._fail("建筑样式作品需要新存档版本")
			if not house.style is String or house.style not in city.HOUSE_STYLES: return city._fail("城市存档建筑样式无效")
			if house.style=="round_tower" and data.schema<city.ROUND_TOWER_SCHEMA: return city._fail("圆塔作品需要新存档版本")
		if not house.get("name", "默认名字") is String or house.get("name", "默认名字").strip_edges().is_empty() or house.get("role", "residential") not in city.HOUSE_ROLES:
			return city._fail("城市存档名字或用途无效")
		if (house.get("role", "") == "atelier" or house.has("era_theme")) and data.schema < city.ERA_SCHEMA: return city._fail("时代房屋需要新存档版本")
		if house.get("role", "") == "atelier" and not city.CreationPolicy.data_can_build_era(data,"renaissance"): return city._fail("书院尚未开启")
		if house.get("role","")=="clockmaker" and (data.schema<city.CLOCKWORK_SCHEMA or not city.CreationPolicy.data_can_build_era(data,"clockwork")) and not (house.get("signature","")=="clockwork_depot" and city.Biomes.grants(data.get("biome_seed",{}),"clockwork_depot")):return city._fail("钟表工坊尚未开启")
		if house.get("role","")=="symphony_hall" and (data.schema<city.MODERN_SCHEMA or not city.CreationPolicy.data_can_build_era(data,"modern_eco")) and not (house.get("signature","")=="floating_amphitheater" and city.Biomes.grants(data.get("biome_seed",{}),"floating_amphitheater")):return city._fail("交响音乐厅尚未开启")
		if house.has("era_theme") and (house.era_theme not in city.Eras.IDS or (not city.CreationPolicy.data_can_build_era(data,house.era_theme) and not city.Biomes.grants(data.get("biome_seed",{}),str(house.get("signature",""))))): return city._fail("房屋时代尚未开启")
		if house.has("signature") and data.schema<city.QUALITY_SCHEMA:return city._fail("地标需要新存档版本")
		if house.has("custom_colors"):
			var colors:Variant=house.custom_colors
			if data.schema<city.PERSONALIZATION_SCHEMA or not colors is Dictionary or colors.size()!=2:return city._fail("自选配色格式无效")
			for part:String in ["wall","roof"]:
				if not colors.get(part) is String or colors[part].length()!=6 or not colors[part].is_valid_hex_number(false):return city._fail("自选配色颜色无效")
		if house.has("custom_doors") and not preload("res://scripts/world/city_creation_door_authoring.gd").validate_custom_doors(house):
			return city._fail("自选出入口字段无效")
		if not house.get("auto_matinee", false) is bool: return city._fail("自动巡演开关无效")
		if not house.get("workshop_open", true) is bool:
			return city._fail("城市存档工坊开关无效")
		if not house.get("bakery_open", true) is bool:
			return city._fail("城市存档烘焙开关无效")
		for cell in house.cells:
			if not cell is Dictionary or not city._valid_id(cell.get("id"), "c", ids):
				return city._fail("城市存档模块身份无效")
			max_cell = maxi(max_cell, int(cell.id.substr(1)))
			for key in ["x", "z", "level"]:
				if not city._is_integer(cell.get(key)):
					return city._fail("城市存档模块坐标无效")
			if cell.level < 0 or cell.get("kind") not in ["room", "terrace"]:
				return city._fail("城市存档模块类型无效")
			if cell.get("source", "seed") not in ["seed", "player", "new_house"]:
				return city._fail("城市存档模块来源无效")
		var valid: Dictionary = city._validate_house(house)
		if not valid.ok:
			return valid
	for i in range(data.houses.size()):
		for j in range(i):
			if city._pair_overlaps(data.houses[i], data.houses[j]):
				return city._fail("城市存档房屋重叠")
	var afterglow: Variant = data.get("resonance_afterglow", {})
	if not afterglow is Dictionary: return city._fail("城市存档共鸣余韵无效")
	var existing_houses := {}
	for house in data.houses: existing_houses[str(house.id)] = true
	for house_id in afterglow:
		var glow_ids := {}
		if not city._valid_id(house_id, "h", glow_ids) or int(house_id.substr(1)) > int(issued.house) or not existing_houses.has(house_id):
			return city._fail("城市存档共鸣余韵房屋无效")
		var maximum: float=180.0 if int(data.schema)>=city.CLOCKWORK_SCHEMA else 120.0
		if int(data.schema)>=city.PLANNING_SCHEMA:maximum*=2.
		if "lasting_resonance" in data.get("era_modifiers",[]):maximum*=1.5
		if "twilight_tea_pavilion" in data.get("harmony_journey",{}).get("traditions",[]):maximum*=1.25
		var quality: Variant=data.get("building_quality",{}).get(house_id,{}) if data.get("building_quality",{}) is Dictionary else {}
		if int(data.schema)>=city.QUALITY_CONTEXT_SCHEMA and quality is Dictionary and city._is_integer(quality.get("level_tier")) and quality.level_tier==5:maximum*=2.
		if not city._is_number(afterglow[house_id]) or float(afterglow[house_id]) <= 0.0 or float(afterglow[house_id]) > maximum:
			return city._fail("城市存档共鸣余韵时间无效")
	var landmark_check:Dictionary=city.SaveValidation._validate_landmark_bread(data,int(issued.house))
	if not landmark_check.ok:return landmark_check
	var trips_check:Dictionary=city.SaveValidation._validate_regional_trips(data,int(issued.get("district",0)))
	if not trips_check.ok:return trips_check
	var cafe_check: Dictionary = city._validate_cafe_progress(data, issued)
	if not cafe_check.ok: return cafe_check
	var matinee_check: Dictionary = city._validate_matinee(data, issued)
	if not matinee_check.ok: return matinee_check
	var supply: Variant = data.get("bakery_supply", {})
	if not supply is Dictionary:
		return city._fail("城市存档面包供给结构无效")
	for house_id in supply:
		var supply_ids := {}
		if not city._valid_id(house_id, "h", supply_ids) or int(house_id.substr(1)) > int(issued.house):
			return city._fail("城市存档面包供给房屋无效")
		var row: Variant = supply[house_id]
		if not city.WishFulfilment.valid_supply_row(row,3,int(data.schema)):
			return city._fail("城市存档面包供给字段无效")
		for key in ["stock", "produced", "served"]:
			if not city._is_integer(row.get(key)) or row[key] < 0:
				return city._fail("城市存档面包供给计数无效")
		if row.served > row.produced or row.stock != row.produced - row.served:
			return city._fail("城市存档面包供给收支不一致")
	var craft_check: Dictionary = city._validate_craft_supply(data, int(issued.house))
	if not craft_check.ok: return craft_check
	var wish_check:Dictionary=city.WishFulfilment.validate(city,data,int(issued.house))
	if not wish_check.ok:return wish_check
	if not preload("res://scripts/world/city_creation_vignette_validation.gd").issued_valid(data.get("harmony_journey",{}),int(issued.house),int(issued.get("plant",0))):return city._fail("林间奇遇引用尚未发出的身份")
	var yields:Variant=data.get("workshop_yield_remainder",{})
	if not yields is Dictionary or (data.has("workshop_yield_remainder") and data.schema<19):return city._fail("工艺产出余数版本或结构无效")
	for id:Variant in yields:
		var used:Dictionary={}
		if not city._valid_id(id,"h",used) or int(id.substr(1))>int(issued.house) or not city._is_number(yields[id]) or float(yields[id])!=.5:return city._fail("工艺产出余数无效")
		if int(data.get("workshop_supply",{}).get(id,{}).get("produced",0))<1:return city._fail("工艺余数缺少真实生产记录")
	var quality_check: Dictionary=city.Quality.validate(city,data,issued)
	if not quality_check.ok: return quality_check
	var era_check:Dictionary=city.Eras.validate_answers(city,data,issued)
	if not era_check.ok:return era_check
	var signature_check: Dictionary=city.Signatures.validate(city,data,issued)
	if not signature_check.ok:return signature_check
	# Old chapter-earned rights remain valid. New rights use the conserved tea
	# and answer ledgers; issued IDs retain history after construction undo.
	if unlocks.size()>1 and not memories.has("dawn"):
		if int(issued.house)<city.Eras.RENAISSANCE_HOUSES or int(progress.get("tea_parties",0))<1 or data.get("district_answers",[]).is_empty():
			return city._fail("文艺复兴尚未达成解锁里程碑")
	var grand_check:Dictionary=city.GrandFestival.validate(city,data)
	if not grand_check.ok:return grand_check
	for road in data.roads:
		if road is Dictionary and road.has("decoration") and (data.schema<city.PERSONALIZATION_SCHEMA or not road.decoration is String or road.decoration not in preload("res://scripts/world/city_creation_road_decoration.gd").IDS):return city._fail("道路街具字段无效")
		if not road is Dictionary or not city._valid_id(road.get("id"), "r", ids):
			return city._fail("城市存档道路身份无效")
		if road.has("roundabouts"):
			if data.schema<city.ROAD_NETWORK_SCHEMA or not road.roundabouts is Array: return city._fail("环岛存档版本或结构无效")
			for marker: Variant in road.roundabouts:
				if not marker is Dictionary or marker.size()!=2 or not city._valid_point(marker.get("center")) or not city._is_number(marker.get("radius")) or not preload("res://scripts/world/city_creation_roundabout_width.gd").valid(city,data,marker): return city._fail("环岛位置或半径无效")
				var site: Dictionary=city.Roundabouts.site(city,Vector2(marker.center[0],marker.center[1]),float(marker.radius),data.houses,water_rows)
				if not site.ok: return site
		if road.has("style"):
			if str(road.style) in preload("res://scripts/world/city_creation_road_paving.gd").NEW_STYLES and data.schema<city.PERSONALIZATION_SCHEMA:return city._fail("新铺装需要版本19存档")
			if data.schema<city.ROAD_STYLE_SCHEMA: return city._fail("石板宽街需要新存档版本")
			if not road.style is String or road.style not in city.ROAD_STYLES: return city._fail("城市存档道路样式无效")
			if road.style in ["cobble","avenue","tram"] and data.schema<city.ROAD_NETWORK_SCHEMA: return city._fail("新道路样式需要新存档版本")
			var style_width: float=city.RoadUpgrade.width_for(road.style)
			# Earlier authored avenues and tram streets retain their exact footprint.
			var legacy_width: bool=road.style in ["avenue","tram"] and city._is_number(road.get("width")) and is_equal_approx(float(road.width),2.0)
			if not city._is_number(road.get("width")) or (absf(float(road.width)-style_width)>0.00001 and not legacy_width and not (data.schema>=city.PERSONALIZATION_SCHEMA and road.get("sized",false)==true and road.width in city.RoadUpgrade.sizes_for(str(road.style)))): return city._fail("城市存档道路样式与宽度不符")
		if road.has("sized") and (data.schema<city.PERSONALIZATION_SCHEMA or not road.sized is bool or not road.sized or road.get("width") not in city.RoadUpgrade.sizes_for(str(road.get("style","path")))):return city._fail("道路尺寸无效")
		max_road = maxi(max_road, int(road.id.substr(1)))
		if not road.get("points") is Array or road.points.size() < 2 or not city._is_number(road.get("width")) or road.width <= 0:
			return city._fail("城市存档道路字段无效")
		if not road.get("bridge", false) is bool:
			return city._fail("城市存档桥梁字段无效")
		if road.get("source", "seed") not in ["seed", "player"]:
			return city._fail("城市存档道路来源无效")
		for point in road.points:
			if not city._valid_point(point):
				return city._fail("城市存档道路位置无效")
	var plaza_check:Dictionary=preload("res://scripts/world/city_creation_plaza_loops.gd").validate(city,data)
	if not plaza_check.ok:return plaza_check
	if data.has("plants"):
		if not data.plants is Array:
			return city._fail("城市存档植被结构无效")
		for plant in data.plants:
			if not plant is Dictionary or not city._valid_id(plant.get("id"), "p", ids):
				return city._fail("城市存档植被身份无效")
			max_plant = maxi(max_plant, int(str(plant.id).substr(1)))
			if not city._valid_point(plant.get("position")) or not WORLD_RECT.has_point(Vector2(float(plant.position[0]), float(plant.position[1]))):
				return city._fail("城市存档植被位置无效")
			if plant.get("kind") not in city.GardenSpecies.IDS or not city._is_number(plant.get("scale")) or float(plant.scale) <= 0.0 or float(plant.scale) > 8.0 or not city._is_integer(plant.get("seed")):
				return city._fail("城市存档植被字段无效")
			if plant.kind not in ["olive","cypress","shrub"] and data.schema<city.PERSONALIZATION_SCHEMA:return city._fail("新植物需要新版存档")
			if plant.get("source", "seed") not in ["seed", "player"]:
				return city._fail("城市存档植被来源无效")
			# Authored plants may be submerged by a later player stroke and
			# retained as hidden intent. The immutable original river has no
			# such edit history, so an initial plant inside it is invalid.
			if city._water_clearance_in(Vector2(float(plant.position[0]), float(plant.position[1])), []) <= 0.0:
				return city._fail("城市存档植被不能位于河水中")
	if data.next_house_id <= max_house or data.next_cell_id <= max_cell or data.next_road_id <= max_road or next_plant_id <= max_plant:
		return city._fail("城市存档身份计数冲突")
	# Validate the candidate world, never the currently open city. Restoring
	# may not bypass the same land, wall-clearance and bridge rules as edits.
	for house in data.houses:
		var site: Dictionary = city._validate_house_site(house, [], water_rows)
		if not site.ok:
			return site
	for road in data.roads:
		var site: Dictionary = city._validate_road_site(road.points, float(road.width), data.houses, water_rows, data.roads)
		if not site.ok:
			return site
		if road.get("bridge", false) != site.bridge:
			return city._fail("城市存档桥梁标记与占地不一致")
	var neighborhoods:Dictionary=city.AutoNeighborhoods.validate(city,data)
	if not neighborhoods.ok:return neighborhoods
	var movement:Dictionary=city.LandmarkMovement.validate(city,data)
	if not movement.ok:return movement
	var ground_landmarks:Dictionary=city.PlacedLandmarks.validate_geometry(city,data)
	if not ground_landmarks.ok:return ground_landmarks
	return {"ok": true, "message": ""}
