extends RefCounted
## Procedural painterly watercolor vista thumbnails (280x112) for the 9 playable maps.
## Cached in memory (<0.5 MB total), zero disk IO, instant warm storybook readability.

const WIDTH := 280
const HEIGHT := 112

static var _cache: Dictionary = {}

const PALETTES := {
	"sunny_banks": {
		"sky_top": Color("4a8ad0"), "sky_hor": Color("d5eaf4"),
		"far_mtn": Color("88aec6"), "snow": Color("f6fbff"),
		"mid_mtn": Color("538c6e"), "hill": Color("68aa5c"), "hill2": Color("4f8e4a"),
		"water": Color("6cc2db"), "tree": Color("2a5634"), "sun": Color("fff7dc"), "night": false, "sea": false,
	},
	"terraced_peaks": {
		"sky_top": Color("3b7ac4"), "sky_hor": Color("cce4f2"),
		"far_mtn": Color("6f98b8"), "snow": Color("ffffff"),
		"mid_mtn": Color("477e66"), "hill": Color("5f9b58"), "hill2": Color("8f9b7d"),
		"water": Color("5fb4d2"), "tree": Color("224b33"), "sun": Color("fff9e4"), "night": false, "sea": false, "terraces": true,
	},
	"misty_archipelago": {
		"sky_top": Color("5294cf"), "sky_hor": Color("d8eef5"),
		"far_mtn": Color("88b3c8"), "snow": Color("e2f1f6"),
		"mid_mtn": Color("58927c"), "hill": Color("68ad64"), "hill2": Color("4e935a"),
		"water": Color("5bbcd4"), "tree": Color("2d5e3c"), "sun": Color("fff6da"), "night": false, "sea": true,
	},
	"autumn_gorge": {
		"sky_top": Color("5882b0"), "sky_hor": Color("f6cfa2"),
		"far_mtn": Color("ba9374"), "snow": Color("fce8cf"),
		"mid_mtn": Color("b87342"), "hill": Color("c49640"), "hill2": Color("a4542d"),
		"water": Color("77aeb8"), "tree": Color("b94726"), "sun": Color("ffd790"), "night": false, "sea": false,
	},
	"sylvan_sanctuary": {
		"sky_top": Color("4d8e98"), "sky_hor": Color("cde6d8"),
		"far_mtn": Color("649284"), "snow": Color("d9ece4"),
		"mid_mtn": Color("3a6e54"), "hill": Color("4e8c4c"), "hill2": Color("2f603a"),
		"water": Color("64b4b2"), "tree": Color("1f4d2e"), "sun": Color("f6f4d4"), "night": false, "sea": false, "dense_trees": true,
	},
	"coastal_bay": {
		"sky_top": Color("3f86cc"), "sky_hor": Color("d9eef8"),
		"far_mtn": Color("7da7c4"), "snow": Color("e8f4fa"),
		"mid_mtn": Color("5c9082"), "hill": Color("77af63"), "hill2": Color("d6c39c"),
		"water": Color("46b0cf"), "tree": Color("30603c"), "sun": Color("fff4cf"), "night": false, "sea": true, "bay": true,
	},
	"starlight_nocturne": {
		"sky_top": Color("0d132b"), "sky_hor": Color("322a4f"),
		"far_mtn": Color("252748"), "snow": Color("6977a4"),
		"mid_mtn": Color("1c2640"), "hill": Color("223a2c"), "hill2": Color("162820"),
		"water": Color("1c345c"), "tree": Color("11201a"), "sun": Color("fff1cc"), "night": true, "sea": false,
	},
	"twin_citadel": {
		"sky_top": Color("4c84be"), "sky_hor": Color("e6e4d4"),
		"far_mtn": Color("7f9cb6"), "snow": Color("f4f6fa"),
		"mid_mtn": Color("6a8874"), "hill": Color("74a260"), "hill2": Color("b4ad96"),
		"water": Color("64b8d0"), "tree": Color("2b5438"), "sun": Color("fff4d8"), "night": false, "sea": false, "terraces": true,
	},
	"daily_resonance": {
		"sky_top": Color("557db4"), "sky_hor": Color("f0d4b8"),
		"far_mtn": Color("8d8aa8"), "snow": Color("fdf0e0"),
		"mid_mtn": Color("6f866a"), "hill": Color("7ba662"), "hill2": Color("5b844e"),
		"water": Color("6bb4c8"), "tree": Color("355d3b"), "sun": Color("ffe2a8"), "night": false, "sea": false,
	},
}


static func texture_for(biome_id: String) -> ImageTexture:
	if _cache.has(biome_id):
		return _cache[biome_id]
	var pal: Dictionary = PALETTES.get(biome_id, PALETTES.sunny_banks)
	var img := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	var seed_off := float(abs(biome_id.hash()) % 97) * 0.37
	var is_night := bool(pal.get("night", false))
	var is_sea := bool(pal.get("sea", false))
	var is_bay := bool(pal.get("bay", false))
	var has_terraces := bool(pal.get("terraces", false))
	var sun_pos := Vector2(WIDTH * (0.74 if is_night else 0.78), HEIGHT * (0.22 if is_night else 0.24))

	for y in range(HEIGHT):
		var vy := float(y) / float(HEIGHT - 1)
		var sky_c: Color = pal.sky_top.lerp(pal.sky_hor, pow(clampf(vy * 1.45, 0.0, 1.0), 0.72))
		for x in range(WIDTH):
			var vx := float(x) / float(WIDTH - 1)
			var col := sky_c
			# Soft sun or moon glow in sky
			var d_sun := Vector2(float(x), float(y)).distance_to(sun_pos)
			if d_sun < 26.0:
				var disc := 1.0 - smoothstep(4.5, 6.2, d_sun)
				var halo := exp(-d_sun * d_sun / 180.0) * (0.48 if is_night else 0.34)
				col = col.lerp(pal.sun, clampf(disc + halo, 0.0, 1.0))

			# Far alpine mountain skyline
			var far_h := 0.44 - 0.19 * pow(0.5 + 0.5 * sin(vx * 9.5 + seed_off), 1.4) - 0.08 * sin(vx * 18.0 - 0.9)
			if is_sea and vx > 0.38:
				far_h = lerpf(far_h, 0.62, smoothstep(0.38, 0.66, vx))
			if vy >= far_h:
				var depth_t := clampf((vy - far_h) / 0.18, 0.0, 1.0)
				col = pal.far_mtn.lerp(pal.sky_hor, 0.22 * depth_t)
				if vy < far_h + 0.065 and far_h < 0.36:
					var snow_t := 1.0 - smoothstep(0.015, 0.062, vy - far_h + sin(vx * 32.0) * 0.012)
					col = col.lerp(pal.snow, snow_t * 0.92)

			# Mid mountain range
			var mid_h := 0.56 - 0.11 * (0.5 + 0.5 * sin(vx * 7.2 + 2.1 + seed_off)) - 0.04 * cos(vx * 14.5)
			if is_sea:
				mid_h = 0.60 - 0.06 * sin(vx * 8.0 + 1.0) * (1.0 - smoothstep(0.25, 0.72, vx))
			if vy >= mid_h:
				col = pal.mid_mtn.lerp(pal.sky_hor, 0.16)

			# Foreground valley & water
			var hill_h := 0.65 - 0.06 * sin(vx * 5.8 + 0.6 + seed_off)
			if is_sea and vy >= 0.60:
				var shimmer := 0.06 * sin(vx * 40.0 + vy * 30.0)
				col = pal.water.lightened(maxf(0.0, shimmer))
				# Draw verdant archipelago islands or coastal headland
				var isl_a := Vector2((vx - 0.22) * 2.2, (vy - 0.78) * 3.8).length()
				var isl_b := Vector2((vx - 0.66) * 2.5, (vy - 0.84) * 4.2).length()
				if is_bay:
					if vy > 0.74 - 0.09 * sin(vx * 4.2) and (vx < 0.35 or vx > 0.76):
						col = pal.hill2.lerp(pal.hill, smoothstep(0.70, 0.88, vy))
				elif isl_a < 0.44 or isl_b < 0.38:
					col = pal.hill
			elif vy >= hill_h:
				var g_t := clampf((vy - hill_h) / 0.35, 0.0, 1.0)
				col = pal.hill.lerp(pal.hill2, g_t * 0.65)
				if has_terraces and vx < 0.46 and vy > 0.68:
					var step_y := fposmod(vy * 14.0, 1.0)
					if step_y < 0.22:
						col = col.lerp(Color("d6cebe"), 0.42)
				# Winding central valley river
				var river_cx := 0.54 + 0.09 * sin(vy * 11.0 + seed_off) + (vy - 0.65) * 0.14
				var river_w := lerpf(0.016, 0.068, g_t)
				if absf(vx - river_cx) < river_w:
					var bank := smoothstep(river_w, river_w * 0.72, absf(vx - river_cx))
					var glint := 0.10 * sin(vy * 55.0 + vx * 20.0) if not is_night else 0.14 * exp(-pow((vx - river_cx) * 35.0, 2.0))
					col = col.lerp(pal.water.lightened(maxf(0.0, glint)), bank)

			# Subtle warm parchment vignette & paper grain
			var grain := fposmod(sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453, 1.0) - 0.5
			col = Color(clampf(col.r + grain * 0.018, 0.0, 1.0), clampf(col.g + grain * 0.018, 0.0, 1.0), clampf(col.b + grain * 0.018, 0.0, 1.0), 1.0)
			img.set_pixel(x, y, col)

	# Stamp miniature silhouette trees & night stars/fireflies
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["map_preview_v1", biome_id])
	if is_night:
		for _s in range(28):
			var sx := rng.randi_range(6, WIDTH - 7)
			var sy := rng.randi_range(5, int(HEIGHT * 0.36))
			img.set_pixel(sx, sy, Color("fff4d4"))
			if sx + 1 < WIDTH:
				img.set_pixel(sx + 1, sy, Color("d8d6f0"))
		for _f in range(18):
			var fx := rng.randi_range(10, WIDTH - 10)
			var fy := rng.randi_range(int(HEIGHT * 0.64), HEIGHT - 6)
			img.set_pixel(fx, fy, Color("d8ff8a"))
	var tree_count := 26 if bool(pal.get("dense_trees", false)) else (10 if is_sea else 15)
	for _t in range(tree_count):
		var tx := rng.randi_range(12, WIDTH - 12)
		var ty := rng.randi_range(int(HEIGHT * 0.62), int(HEIGHT * 0.88))
		var h := rng.randi_range(6, 11)
		var tc: Color = pal.tree
		if biome_id == "autumn_gorge" and rng.randf() < 0.5:
			tc = Color("d48828") if rng.randf() < 0.55 else Color("2b5234")
		for dy in range(h):
			var hw := maxi(1, int(float(dy) * 0.42))
			for dx in range(-hw, hw + 1):
				var px := tx + dx
				var py := ty - h + dy
				if px >= 0 and px < WIDTH and py >= 0 and py < HEIGHT:
					img.set_pixel(px, py, tc.lightened(0.06 if dx < 0 else 0.0))

	var tex := ImageTexture.create_from_image(img)
	_cache[biome_id] = tex
	return tex
