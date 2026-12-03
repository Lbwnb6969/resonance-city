extends RefCounted
## Core city-building progression & structural design evaluator:
## 1) Building Scale Meaning (Reward vs Burden):
##    - Larger houses (multi-cell / multi-floor) grant higher resident vitality weight,
##      wider service/acoustic radius, and landmark synergies.
##    - Burden: large structures (>=3 cells or >=2 floors) require >=2 connected doors
##      or a wide street (width >= 1.7m) to operate at 100%+ full efficiency; otherwise
##      they run gently throttled (0.84x) with an intuitive player cue to add a side door or widen the road.
## 2) City Scale Evolution (5 Structural Stages, preventing pure quantity grind):
##    I 河湾初舍 -> II 邻里小村 -> III 市集小镇 -> IV 水岸名城 -> V 共鸣之都

const STAGE_SPECS := [
	{"stage": 1, "roman": "I", "title": "河湾初舍", "min_houses": 0, "min_connected": 0, "max_houses_guided": 8, "max_floors_guided": 2},
	{"stage": 2, "roman": "II", "title": "邻里小村", "min_houses": 4, "min_connected": 3, "max_houses_guided": 20, "max_floors_guided": 3},
	{"stage": 3, "roman": "III", "title": "市集小镇", "min_houses": 12, "min_connected": 8, "max_houses_guided": 45, "max_floors_guided": 4},
	{"stage": 4, "roman": "IV", "title": "水岸名城", "min_houses": 26, "min_connected": 18, "max_houses_guided": 999, "max_floors_guided": 8},
	{"stage": 5, "roman": "V", "title": "共鸣之都", "min_houses": 48, "min_connected": 36, "max_houses_guided": 999, "max_floors_guided": 8},
]

static func evaluate_building_scale(state: RefCounted, house_id: String, network: RefCounted = null) -> Dictionary:
	var idx: int = state._house_index(house_id)
	if idx < 0:
		return {}
	var house: Dictionary = state.houses[idx]
	var ground_rooms := 0
	var max_level := 0
	var total_rooms := 0
	for c: Dictionary in house.cells:
		if str(c.kind) == "room":
			total_rooms += 1
			if int(c.level) == 0:
				ground_rooms += 1
			max_level = maxi(max_level, int(c.level))
	var floors := max_level + 1
	var tier := "cottage"
	var tier_label := "小屋"
	if total_rooms >= 6 or floors >= 3:
		tier = "grand"
		tier_label = "大府" if str(house.get("role", "residential")) == "residential" else "大工坊"
	elif total_rooms >= 3 or floors >= 2:
		tier = "manor"
		tier_label = "大宅" if str(house.get("role", "residential")) == "residential" else "宽坊"

	# Rewards of building bigger
	var resident_weight := 2 if tier == "cottage" else (3 if tier == "manor" else 4)
	var service_radius_mult := 1.0 if tier == "cottage" else (1.18 if tier == "manor" else 1.36)
	var acoustic_weight := 1.0 if tier == "cottage" else (1.25 if tier == "manor" else 1.55)

	# Structural burden: larger buildings need multi-direction doors (or wide street) for smooth flow
	var required_doors := 1 if tier == "cottage" else 2
	var connected_doors := 0
	var distinct_sides := {}
	var has_wide_road := false
	if network != null and network.get("house_ports") is Dictionary:
		var entries: Array = network.house_entrances_connected.get(house_id, [])
		for e: Dictionary in entries:
			distinct_sides[e.get("side", Vector2i.DOWN)] = true
			var rid := str(e.get("road_id", ""))
			if rid.is_empty():
				continue
			for r: Dictionary in state.roads:
				if str(r.get("id", "")) == rid and float(r.get("width", 1.25)) >= 1.65:
					has_wide_road = true
					break
		connected_doors = distinct_sides.size()
	else:
		for e: Dictionary in state.house_entrances(house_id):
			if bool(e.get("active", false)):
				distinct_sides[e.get("side", Vector2i.DOWN)] = true
		connected_doors = distinct_sides.size()

	var access_satisfied := (connected_doors >= required_doors) or (connected_doors >= 1 and has_wide_road)
	var efficiency := 1.0
	var hint := ""
	if connected_doors == 0:
		efficiency = 0.70
		hint = "尚未通街 · 修路至门前即可迎来街坊"
	elif tier == "cottage":
		efficiency = 1.08 if connected_doors >= 2 else 1.0
		hint = "通街顺畅" if connected_doors == 1 else "双门穿行 · 街坊往来更灵便"
	elif access_satisfied:
		efficiency = 1.12 if connected_doors >= 2 else 1.04
		hint = "%s满载（活力 +%d%%）· 多门/宽街疏导顺畅" % [tier_label, roundi((efficiency - 1.0) * 100.0)]
	else:
		efficiency = 0.84
		hint = "%s门户略窄 · 增设第 2 扇门或升级宽街可满载" % tier_label

	return {
		"house_id": house_id,
		"tier": tier,
		"tier_label": tier_label,
		"rooms": total_rooms,
		"ground_rooms": ground_rooms,
		"floors": floors,
		"resident_weight": resident_weight,
		"service_radius_mult": service_radius_mult,
		"acoustic_weight": acoustic_weight,
		"required_doors": required_doors,
		"connected_doors": connected_doors,
		"has_wide_road": has_wide_road,
		"access_satisfied": access_satisfied,
		"efficiency": efficiency,
		"hint": hint,
	}

static func evaluate_city(state: RefCounted, network: RefCounted = null, social_summary: Dictionary = {}) -> Dictionary:
	var house_count: int = state.houses.size()
	var connected_count := 0
	var multi_door_houses := 0
	var large_houses := 0
	var strained_large := 0
	var effective_population := 0
	var service_count := 0
	var residential_count := 0
	var has_bridge := false
	for r: Dictionary in state.roads:
		if bool(r.get("bridge", false)):
			has_bridge = true
			break
	for h: Dictionary in state.houses:
		var hid := str(h.id)
		var role := str(h.get("role", "residential"))
		if role == "residential":
			residential_count += 1
		else:
			service_count += 1
		var sc := evaluate_building_scale(state, hid, network)
		if role == "residential":
			effective_population += int(sc.get("resident_weight", 2))
		if int(sc.get("connected_doors", 0)) >= 1:
			connected_count += 1
		if int(sc.get("connected_doors", 0)) >= 2:
			multi_door_houses += 1
		if str(sc.get("tier", "cottage")) != "cottage":
			large_houses += 1
			if not bool(sc.get("access_satisfied", true)):
				strained_large += 1

	var conversations := int(social_summary.get("conversations", 0))
	var ensembles := int(social_summary.get("ensembles", 0))
	var stage := 1
	if house_count >= 4 and connected_count >= 3:
		stage = 2
	if stage >= 2 and house_count >= 12 and connected_count >= 8 and (large_houses >= 1 or multi_door_houses >= 1 or service_count >= 2 or conversations >= 1):
		stage = 3
	if stage >= 3 and house_count >= 26 and connected_count >= 18 and (has_bridge or service_count >= 4):
		stage = 4
	if stage >= 4 and house_count >= 48 and connected_count >= 36 and (ensembles >= 1 or large_houses >= 4):
		stage = 5

	var spec: Dictionary = STAGE_SPECS[stage - 1]
	var next_goal := ""
	var burden_note := ""
	if stage == 1:
		var need_h := maxi(0, 4 - house_count)
		var need_c := maxi(0, 3 - connected_count)
		if need_h > 0:
			next_goal = "再落 %d 座小屋并修路通门，升入「邻里小村」" % need_h
		elif need_c > 0:
			next_goal = "再将 %d 座家门接入小路，升入「邻里小村」" % need_c
		else:
			next_goal = "村落雏形已成，即将步入邻里小村"
	elif stage == 2:
		next_goal = "营建至 12 屋（含 8 屋通街）并设工坊或大宅，升入「市集小镇」"
		if service_count == 0:
			burden_note = "小村尚未设面包坊或工坊，增设一处可让街坊更活跃"
	elif stage == 3:
		next_goal = "拓展至 26 屋并跨河架桥联通两岸，升入「水岸名城」"
		if strained_large > 0:
			burden_note = "有 %d 座大屋门户偏窄，增设侧门或宽街可分流提效" % strained_large
		elif not has_bridge:
			burden_note = "单岸空间趋紧，跨河修桥可开辟对岸新街区"
	elif stage == 4:
		next_goal = "发展至 48 屋并培育多座大府与街头共鸣，升入「共鸣之都」"
		if residential_count > 0 and float(service_count) / float(residential_count) < 0.14:
			burden_note = "大城服务节点略稀，可在新街区增设次级面包坊与茶座"
	else:
		next_goal = "共鸣之都已成 · 自由雕琢水岸、多门大宅与四声部乐章"

	return {
		"stage": stage,
		"roman": str(spec.roman),
		"title": str(spec.title),
		"label": "%s · %s" % [str(spec.roman), str(spec.title)],
		"houses": house_count,
		"connected_houses": connected_count,
		"connectivity_ratio": snappedf(float(connected_count) / maxf(1.0, float(house_count)), 0.01) if house_count > 0 else 0.0,
		"effective_population": effective_population,
		"large_houses": large_houses,
		"multi_door_houses": multi_door_houses,
		"strained_large_houses": strained_large,
		"has_bridge": has_bridge,
		"service_houses": service_count,
		"next_goal": next_goal,
		"burden_note": burden_note,
		"max_houses_guided": int(spec.max_houses_guided),
		"max_floors_guided": int(spec.max_floors_guided),
	}
