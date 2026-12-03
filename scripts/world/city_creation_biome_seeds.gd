extends RefCounted
## A seed creates ordinary editable world records. It never synthesizes earned
## visits, production, eras or quality history. The small descriptor survives saves.
const Blueprints = preload("res://scripts/world/city_creation_map_blueprints.gd")
const IDS := [
	"sunny_banks",
	"terraced_peaks",
	"misty_archipelago",
	"autumn_gorge",
	"sylvan_sanctuary",
	"coastal_bay",
	"starlight_nocturne",
	"twin_citadel",
	"daily_resonance",
]
const NAMES := [
	"晴翠双岸",
	"叠翠千阶",
	"烟水群岛",
	"红叶溪谷",
	"林间秘境",
	"碧湾海岬",
	"星夜流光",
	"双桥山谷",
	"每日随机共鸣",
]
const GLYPHS := [
	"water",
	"terrain",
	"water",
	"vegetation",
	"vegetation",
	"water",
	"sundial_night",
	"terrain",
	"district",
]
const DESCRIPTIONS := [
	"晴光雪岭与开阔双岸，从第一座河畔小屋自由起笔。",
	"三级天然高山台地，高地生产提速40%，远眺雪峰连绵。",
	"四片沙洲环水与开阔海天远景，水岸与过桥余韵加成翻倍。",
	"金秋双岭夹溪与红枫松林，高地生产+40%且沉浸暖枫氛围。",
	"保留百株古木唤醒10米森林和声，可提前营建植物宫。",
	"碧蓝港湾与北岸观海台地，水岸与过桥加成翻倍、海天一色。",
	"萤火月湾与峡湾夜峰，灯街、花房与暖窗声域扩大50%。",
	"东西对称阶梯山谷，双岸高地提速40%，适合跨河大城与宏阔联拱。",
	"今日独有的地形组合，并赠送一座真实地标。",
]
const Palette = preload("res://scripts/audio/city_creation_harmonic_palette.gd")


static func music_name(seed: Dictionary) -> String:
	var voice: int = profile(seed).voice
	return "D大调 · 双岸晨曲" if voice == 0 else Palette.NAMES[Palette.BIOME_MODES[voice]]


static func default_atmosphere(seed: Dictionary) -> String:
	return Blueprints.default_atmosphere(str(seed.get("id", "")), profile(seed))


static func badge(id: String) -> String:
	return Blueprints.badge(id)


static func descriptor(id: String, day: String = "") -> Dictionary:
	if id not in IDS:
		return {}
	return {"id": id, "day": Time.get_date_string_from_system() if day.is_empty() else day} if id == "daily_resonance" else {"id": id}


static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.get("id") not in IDS:
		return false
	if value.id != "daily_resonance":
		return value.size() == 1
	if value.size() != 2 or not value.get("day") is String:
		return false
	var day: String = value.day
	if day.length() != 10 or day.substr(4, 1) != "-" or day.substr(7, 1) != "-":
		return false
	for digit: int in [0, 1, 2, 3, 5, 6, 8, 9]:
		if day.unicode_at(digit) < 48 or day.unicode_at(digit) > 57:
			return false
	var year := int(day.substr(0, 4))
	var month := int(day.substr(5, 2))
	var date := int(day.substr(8, 2))
	if year < 1970 or month < 1 or month > 12:
		return false
	var lengths: Array = [31, 29 if year % 4 == 0 and (year % 100 != 0 or year % 400 == 0) else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	return date >= 1 and date <= int(lengths[month - 1])


static func profile(seed: Dictionary) -> Dictionary:
	var result := {"terraces": false, "islands": false, "forest": false, "night": false, "gift": "", "voice": 0}
	match str(seed.get("id", "")):
		"terraced_peaks":
			result.terraces = true; result.voice = 1
		"misty_archipelago":
			result.islands = true; result.voice = 2
		"autumn_gorge":
			result.terraces = true; result.voice = 3
		"sylvan_sanctuary":
			result.forest = true; result.voice = 3
		"coastal_bay":
			result.islands = true; result.voice = 2
		"starlight_nocturne":
			result.night = true; result.voice = 4
		"twin_citadel":
			result.terraces = true; result.voice = 1
		"daily_resonance":
			var random := RandomNumberGenerator.new()
			random.seed = str(seed.day).hash()
			var draw := int(random.randi() % 2147483647)
			var features: Array = ["terraces", "islands", "forest"]
			result[features[draw % 3]] = true
			result[features[(draw % 3 + 1 + (draw / 3) % 2) % 3]] = true
			result.night = draw % 2 == 0
			result.voice = (draw / 7) % 5
			result.gift = ["bell_keep", "watermill", "music_academy", "botanical_palace", "clockwork_depot", "floating_amphitheater"][(draw / 11) % 6]
	return result


static func grants(seed: Dictionary, kind: String) -> bool:
	if seed.is_empty() or kind.is_empty():
		return false
	var features := profile(seed)
	return kind == features.gift or (kind == "botanical_palace" and features.forest)


static func create(city: RefCounted, id: String, day: String = "") -> Dictionary:
	var seed := descriptor(id, day)
	if not valid(seed):
		return {"ok": false, "message": "声学地貌或日期无效"}
	city.initialize_empty()
	city.biome_seed = seed
	var features := profile(seed)
	if id in ["autumn_gorge", "coastal_bay", "twin_citadel"]:
		Blueprints.apply_extra_terrain(city, id)
	else:
		if features.terraces:
			_terraces(city)
		if features.islands:
			_islands(city)
		if features.forest:
			_forest(city)
		if features.night:
			city.microclimate = "starlight_fireflies"
		Blueprints.apply_extra_terrain(city, id)
	city.revision += 1
	city.Signatures.refresh(city)
	if not str(features.gift).is_empty():
		var placed := _gift(city, str(features.gift))
		if not placed.ok:
			return placed
	city._undo.clear()
	city._redo.clear()
	city.dirty = true
	return {"ok": true, "message": "已开启 · " + NAMES[IDS.find(id)]}


static func _terraces(city: RefCounted) -> void:
	for tier in range(3):
		var z: float = -15.0 + float(tier) * 14.0
		var height: float = 1.2 + float(tier)
		while height > 0.001:
			city.terrain_strokes.append({"points": [[-25.0, z], [-14.0, z]], "mode": "plateau", "radius": 6.0, "strength": snappedf(minf(1.0, height), 0.001), "natural": true})
			height -= 1.0


static func _islands(city: RefCounted) -> void:
	for center: Vector2 in [Vector2(-12, -14), Vector2(12, -14), Vector2(-12, 14), Vector2(12, 14)]:
		var points: Array = []
		var island: int = city._next_water_id
		var phase: float = float(island) * 1.31
		for i in range(49):
			var angle: float = TAU * float(i) / 48.0
			var radial: float = 1.0 + 0.10 * sin(3.0 * angle + phase) + 0.06 * sin(5.0 * angle - phase)
			var at := center + Vector2((8.6 + float(island % 3) * 0.3) * cos(angle), (6.4 + float(island % 2) * 0.6) * sin(angle)).rotated(0.08 * sin(phase)) * radial
			points.append([at.x, at.y])
		var serial: int = city._next_water_id
		city.waters.append({"id": "w%d" % serial, "points": points, "width": 3.0, "kind": "channel", "source": "player", "seed": 7400 + serial})
		city._next_water_id += 1
		city._high_watermark.water = serial


static func _forest(city: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 740031
	for z in range(-32, 34, 4):
		for x in range(-32, 34, 4):
			var at := Vector2(x + rng.randf_range(-0.8, 0.8), z + rng.randf_range(-0.8, 0.8))
			if absf(at.x) < 11.0 and absf(at.y) < 10.0:
				continue
			if city.water_clearance(at) < 2.0:
				continue
			var serial: int = city._next_plant_id
			city.plants.append({"id": "p%d" % serial, "position": [at.x, at.y], "kind": ["olive", "cypress", "golden_tree"][serial % 3], "scale": rng.randf_range(0.8, 1.2), "seed": 74000 + serial * 97, "source": "seed"})
			city._next_plant_id += 1
			city._high_watermark.plant = serial


static func _gift(city: RefCounted, kind: String) -> Dictionary:
	for z: float in [0.0, 6.0, -6.0, 24.0, -24.0, 32.0, -32.0]:
		for x: float in [-7.0, 7.0, -6.0, 6.0, -8.0, 8.0, -5.0, 5.0, -10.0, 10.0, -18.0, 18.0, -30.0, 30.0]:
			var at := Vector2(x, z)
			if city.preview_signature(kind, at).ok:
				return city.place_signature(kind, at)
	return {"ok": false, "message": "今日地标未找到完整岸线落点"}


static func evaluate(city: RefCounted) -> Dictionary:
	var result: Dictionary = {}
	if city.biome_seed.is_empty():
		return result
	var features := profile(city.biome_seed)
	var trees: Array[Vector2] = []
	if features.forest:
		for plant: Dictionary in city.plants:
			if plant.get("source", "seed") == "seed" and plant.kind in ["olive", "cypress", "golden_tree"] and city.vegetation_visible(plant):
				trees.append(Vector2(plant.position[0], plant.position[1]))
	var conservatory = preload("res://scripts/world/city_creation_conservatory_plan.gd")
	for house: Dictionary in city.houses:
		var id := str(house.id)
		var at := Vector2(house.origin[0], house.origin[1])
		var row := {"production": 1.0, "water_bonus": 1.0, "forest": false, "radius": 1.0, "crossing_bonus": 1.0}
		if features.terraces and float(house.get("base_y", 0.0)) >= 1.0:
			row.production = 1.4
		if features.islands:
			row.water_bonus = 2.0
			row.crossing_bonus = 2.0
		if features.forest:
			for tree: Vector2 in trees:
				if at.distance_squared_to(tree) <= 100.0:
					row.forest = true
					break
		if features.night:
			var warm: bool = house.role == "residential" or not conservatory.for_house(city, house).is_empty()
			for road: Dictionary in city.roads:
				if road.get("style", "") in ["promenade", "avenue", "tram"] and city._water_stroke_distance(at, road.points) <= float(road.width) * 0.5 + 3.0:
					warm = true
					break
			if warm:
				row.radius = 1.5
		var labels: PackedStringArray = []
		if row.production > 1.0:
			labels.append("高地地貌 · 生产+40%")
		if row.water_bonus > 1.0:
			labels.append("沙洲水岸 · 活水与过桥增益×2")
		if row.forest:
			labels.append("保留林木 · 10米森林和声")
		if row.radius > 1.0:
			labels.append("星夜声域 · 共鸣半径+50%")
		row.label = " · ".join(labels)
		result[id] = row
	return result
