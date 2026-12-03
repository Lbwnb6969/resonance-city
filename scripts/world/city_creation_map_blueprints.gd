extends RefCounted
## Rich map terrain, water and grove blueprints for the 9 playable Resonance City worlds.
## Uses ordinary editable terrain_strokes (radius 1..6m), waters and plants so every map
## saves/loads natively in Schema 1-47 with full Undo/Redo compatibility and zero fabricated history.

const ATMOSPHERE_BY_BIOME := {
	"sunny_banks": "alpine_swiss",
	"terraced_peaks": "alpine_swiss",
	"misty_archipelago": "alpine_swiss",
	"autumn_gorge": "autumn_harvest",
	"sylvan_sanctuary": "alpine_swiss",
	"coastal_bay": "alpine_swiss",
	"starlight_nocturne": "warm_starlight",
	"twin_citadel": "alpine_swiss",
	"daily_resonance": "alpine_swiss",
}

const BADGES_BY_BIOME := {
	"sunny_banks": "⛰ 瑞士晴岚 · 经典双岸",
	"terraced_peaks": "⛰ 瑞士晴岚 · 高地+40%",
	"misty_archipelago": "⛵ 晴空群岛 · 水岸×2",
	"autumn_gorge": "❖ 秋季暖枫 · 枫谷高地",
	"sylvan_sanctuary": "🌲 翡翠森谷 · 森林和声",
	"coastal_bay": "🌊 碧湾海岬 · 港湾水岸×2",
	"starlight_nocturne": "✦ 温暖星夜 · 声域+50%",
	"twin_citadel": "🏛 双岸山城 · 双峰台地",
	"daily_resonance": "✧ 每日新境 · 赠真实地标",
}


static func default_atmosphere(id: String, features: Dictionary = {}) -> String:
	if id == "daily_resonance":
		if bool(features.get("night", false)):
			return "warm_starlight"
		return "autumn_harvest" if int(features.get("voice", 0)) == 3 else "alpine_swiss"
	return str(ATMOSPHERE_BY_BIOME.get(id, "alpine_swiss"))


static func badge(id: String) -> String:
	return str(BADGES_BY_BIOME.get(id, "⛰ 河湾世界"))


static func apply_extra_terrain(city: RefCounted, id: String) -> void:
	match id:
		"autumn_gorge":
			_stamp_autumn_gorge(city)
		"coastal_bay":
			_stamp_coastal_bay(city)
		"twin_citadel":
			_stamp_twin_citadel(city)
		"starlight_nocturne":
			_stamp_starlight_bluffs(city)
		"terraced_peaks":
			_stamp_east_alpine_spur(city)


static func _stamp_plateau(city: RefCounted, pts: Array, radius: float, total_height: float) -> void:
	var safe_r := clampf(radius, 1.0, 6.0)
	var rem := total_height
	while rem > 0.001:
		city.terrain_strokes.append({
			"points": pts,
			"mode": "plateau",
			"radius": safe_r,
			"strength": snappedf(minf(1.0, rem), 0.001),
			"natural": true,
		})
		rem -= 1.0


static func _add_seed_tree(city: RefCounted, at: Vector2, kind: String, scale_val: float) -> void:
	if absf(at.x) > 36.0 or absf(at.y) > 36.0:
		return
	if city.water_clearance(at) < 2.2:
		return
	var serial: int = city._next_plant_id
	city.plants.append({
		"id": "p%d" % serial,
		"position": [at.x, at.y],
		"kind": kind,
		"scale": scale_val,
		"seed": 76000 + serial * 83,
		"source": "seed",
	})
	city._next_plant_id += 1
	city._high_watermark.plant = serial


static func _stamp_autumn_gorge(city: RefCounted) -> void:
	# Sculpted golden-autumn ridges on both west and east flanks of the river valley
	_stamp_plateau(city, [[-28.0, -20.0], [-20.0, -8.0]], 6.0, 1.5)
	_stamp_plateau(city, [[-27.0, 10.0], [-19.0, 22.0]], 6.0, 2.2)
	_stamp_plateau(city, [[20.0, -18.0], [28.0, -4.0]], 6.0, 1.8)
	_stamp_plateau(city, [[19.0, 12.0], [27.0, 24.0]], 6.0, 1.4)
	city.microclimate = "autumn_gold"
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612031
	var kinds := ["golden_tree", "golden_tree", "olive", "cypress"]
	for i in range(56):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(13.0, 34.0)
		var z := rng.randf_range(-33.0, 33.0)
		if absf(x) < 15.0 and absf(z) < 9.0:
			continue
		_add_seed_tree(city, Vector2(x, z), kinds[i % kinds.size()], rng.randf_range(0.85, 1.25))


static func _stamp_coastal_bay(city: RefCounted) -> void:
	# Wide turquoise southern harbor bay & calm side lagoon + raised sunlit north promenade bluff
	var bay_pts: Array = []
	for i in range(25):
		var t := float(i) / 24.0
		var ang := lerpf(-0.18, PI + 0.18, t)
		var at := Vector2(2.0 + cos(ang) * 20.0, 23.0 + sin(ang) * 8.5)
		bay_pts.append([at.x, at.y])
	var serial: int = city._next_water_id
	city.waters.append({
		"id": "w%d" % serial,
		"points": bay_pts,
		"width": 4.0,
		"kind": "channel",
		"source": "player",
		"seed": 7800 + serial,
	})
	city._next_water_id += 1
	city._high_watermark.water = serial
	# Secondary western cove lagoon
	var cove_pts: Array = [[-18.0, 14.0], [-14.0, 19.0], [-8.0, 22.0], [-2.0, 23.5]]
	serial = city._next_water_id
	city.waters.append({
		"id": "w%d" % serial,
		"points": cove_pts,
		"width": 3.4,
		"kind": "channel",
		"source": "player",
		"seed": 7800 + serial,
	})
	city._next_water_id += 1
	city._high_watermark.water = serial
	# Sunlit north-shore terraced bluff overlooking the bay
	_stamp_plateau(city, [[-24.0, -22.0], [-10.0, -22.0]], 6.0, 1.5)
	_stamp_plateau(city, [[12.0, -21.0], [26.0, -19.0]], 6.0, 1.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612032
	for i in range(32):
		var at := Vector2(rng.randf_range(-32.0, 32.0), rng.randf_range(-33.0, -10.0))
		_add_seed_tree(city, at, "cypress" if i % 2 == 0 else "olive", rng.randf_range(0.85, 1.2))


static func _stamp_twin_citadel(city: RefCounted) -> void:
	# Grand symmetrical twin-bank limestone amphitheater overlooking the central valley river
	_stamp_plateau(city, [[-26.0, -16.0], [-26.0, 16.0]], 6.0, 1.6)
	_stamp_plateau(city, [[-33.0, -10.0], [-33.0, 10.0]], 5.5, 2.6)
	_stamp_plateau(city, [[24.0, -16.0], [24.0, 16.0]], 6.0, 1.6)
	_stamp_plateau(city, [[32.0, -10.0], [32.0, 10.0]], 5.5, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612033
	for i in range(28):
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector2(side * rng.randf_range(26.0, 35.0), rng.randf_range(-28.0, 28.0))
		_add_seed_tree(city, at, "cypress" if i % 3 != 0 else "olive", rng.randf_range(0.85, 1.18))


static func _stamp_starlight_bluffs(city: RefCounted) -> void:
	# Keep starter area around (-6..8, -10..10) flat for legacy tests & immediate town building;
	# add scenic moonlit north & east terraced overlooks.
	_stamp_plateau(city, [[-26.0, -25.0], [-14.0, -24.0]], 6.0, 1.4)
	_stamp_plateau(city, [[18.0, -24.0], [28.0, -16.0]], 6.0, 1.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612034
	for i in range(22):
		var at := Vector2(rng.randf_range(-32.0, 32.0), rng.randf_range(-33.0, -16.0))
		_add_seed_tree(city, at, "cypress" if i % 2 == 0 else "golden_tree", rng.randf_range(0.85, 1.15))


static func _stamp_east_alpine_spur(city: RefCounted) -> void:
	# Gentle distant eastern alpine spur safely clear of test coordinates at (14, 0)
	_stamp_plateau(city, [[26.0, -20.0], [30.0, -8.0]], 5.5, 1.5)
	_stamp_plateau(city, [[26.0, 14.0], [31.0, 24.0]], 5.5, 1.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612035
	for i in range(18):
		var at := Vector2(rng.randf_range(24.0, 34.0), rng.randf_range(-28.0, 28.0))
		if at.distance_to(Vector2(14.0, 0.0)) < 10.0:
			continue
		_add_seed_tree(city, at, "cypress", rng.randf_range(0.85, 1.2))
