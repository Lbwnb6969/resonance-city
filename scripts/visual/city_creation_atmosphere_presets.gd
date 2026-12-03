extends RefCounted
## Unified artistic atmosphere presets:
## - alpine_swiss: crisp Alpine clear daylight, emerald-cool meadow, glacial teal water
## - autumn_harvest: warm amber autumn sunlight, multi-tone gold/maple/evergreen foliage, synced valley
## - deep_midnight: moody deep-indigo night with crisp window/streetlamp contrast and cool silver moonlight
## - warm_starlight: velvety warm starry night with golden moon-shimmer, rich stars and glowing fireflies

const IDS := ["alpine_swiss", "autumn_harvest", "deep_midnight", "warm_starlight"]

const META := {
	"alpine_swiss": {
		"label": "⛰ 瑞士晴岚",
		"short": "瑞士",
		"subtitle": "晴空清岚 · 阿尔卑斯山谷的明净木屋与冷翠水岸",
		"light_phase": 0,
		"microclimate": "spring_breeze",
		"sky_top": "4a8ad0",
		"sky_horizon": "cfe5f0",
		"bg": "c2dce8",
		"sun_color": "fff7ea",
		"sun_energy": 1.10,
		"sun_rot": Vector3(-46.0, -24.0, 0.0),
		"ambient_color": "96c4e2",
		"ambient_energy": 0.36,
		"ambient_sky": 0.54,
		"exposure": 0.63,
		"tonemap_white": 2.55,
		"glow_intensity": 0.10,
		"glow_bloom": 0.0,
		"saturation": 1.14,
		"contrast": 1.08,
		"valley_haze": Color(0.56, 0.72, 0.82),
		"alpine_tint": 1.0,
		"warm_night": 0.0,
		"star_strength": 0.0,
		"mote_strength": 0.22,
		"mote_tint": Color(0.96, 0.98, 1.0),
	},
	"autumn_harvest": {
		"label": "❖ 秋季暖枫",
		"short": "秋景",
		"subtitle": "金秋暖阳 · 枫红银杏与松柏交织的收获河湾",
		"light_phase": 0,
		"microclimate": "autumn_gold",
		"sky_top": "5b84b2",
		"sky_horizon": "f4cfa0",
		"bg": "d9c9b4",
		"sun_color": "ffd396",
		"sun_energy": 1.13,
		"sun_rot": Vector3(-32.0, -34.0, 0.0),
		"ambient_color": "cfa98c",
		"ambient_energy": 0.42,
		"ambient_sky": 0.56,
		"exposure": 0.73,
		"tonemap_white": 2.38,
		"glow_intensity": 0.24,
		"glow_bloom": 0.03,
		"saturation": 1.12,
		"contrast": 1.05,
		"valley_haze": Color(0.75, 0.65, 0.54),
		"alpine_tint": 0.0,
		"warm_night": 0.0,
		"star_strength": 0.05,
		"mote_strength": 0.68,
		"mote_tint": Color(1.0, 0.86, 0.52),
	},
	"deep_midnight": {
		"label": "☾ 暗沉黑夜",
		"short": "深夜",
		"subtitle": "静谧深夜 · 幽蓝夜幕下点亮归途窗火与桥灯",
		"light_phase": 2,
		"microclimate": "spring_breeze",
		"sky_top": "060e1c",
		"sky_horizon": "122238",
		"bg": "0a1424",
		"sun_color": "5076b0",
		"sun_energy": 0.24,
		"sun_rot": Vector3(-40.0, 28.0, 0.0),
		"ambient_color": "4d6b96",
		"ambient_energy": 0.27,
		"ambient_sky": 0.30,
		"exposure": 0.88,
		"tonemap_white": 2.22,
		"glow_intensity": 0.44,
		"glow_bloom": 0.07,
		"saturation": 1.03,
		"contrast": 1.10,
		"valley_haze": Color(0.07, 0.12, 0.21),
		"alpine_tint": 0.25,
		"warm_night": 0.0,
		"star_strength": 0.56,
		"mote_strength": 0.12,
		"mote_tint": Color(0.70, 0.82, 1.0),
	},
	"warm_starlight": {
		"label": "✦ 温暖星夜",
		"short": "星夜",
		"subtitle": "温暖星夜 · 繁星暖晕与河面金波映照万家灯火",
		"light_phase": 2,
		"microclimate": "starlight_fireflies",
		"sky_top": "0f142c",
		"sky_horizon": "31294b",
		"bg": "161932",
		"sun_color": "d4a373",
		"sun_energy": 0.22,
		"sun_rot": Vector3(-34.0, 22.0, 0.0),
		"ambient_color": "6c5f8e",
		"ambient_energy": 0.26,
		"ambient_sky": 0.34,
		"exposure": 0.84,
		"tonemap_white": 2.06,
		"glow_intensity": 0.78,
		"glow_bloom": 0.22,
		"saturation": 1.12,
		"contrast": 1.07,
		"valley_haze": Color(0.14, 0.14, 0.25),
		"alpine_tint": 0.0,
		"warm_night": 1.0,
		"star_strength": 1.0,
		"mote_strength": 0.94,
		"mote_tint": Color(1.0, 0.88, 0.50),
	},
}

static func is_valid(preset_id: String) -> bool:
	return META.has(preset_id)

static func spec(preset_id: String) -> Dictionary:
	return META.get(preset_id, {})

static func active_id(demo: Node) -> String:
	if demo == null:
		return ""
	return str(demo.get_meta("atmosphere_preset", ""))

static func apply_to_demo(demo: Node3D, preset_id: String, record_season: bool = true) -> bool:
	if demo == null or not META.has(preset_id):
		return false
	var cfg: Dictionary = META[preset_id]
	demo.set_meta("atmosphere_preset", preset_id)
	var season_id := str(cfg.get("microclimate", ""))
	if record_season and demo.state != null and not season_id.is_empty() and str(demo.state.microclimate) != season_id:
		if demo.has_method("edit_pending") and not demo.edit_pending():
			demo.state.set_microclimate(season_id)
	var target_phase := int(cfg.get("light_phase", 0))
	if demo.weather_visual != null:
		demo.weather_visual.sync_mode_without_phase_override(str(demo.state.microclimate) if demo.state != null else season_id)
	demo._set_light_phase(target_phase)
	if demo.environment_rig != null and demo.environment_rig.has_method("apply_preset"):
		demo.environment_rig.apply_preset(preset_id)
	if demo.weather_visual != null and demo.weather_visual.has_method("force_refresh_materials"):
		demo.weather_visual.force_refresh_materials()
	if demo.subtitle_label != null:
		demo.subtitle_label.text = str(cfg.get("subtitle", ""))
	if demo.has_method("_refresh_ui"):
		demo._refresh_ui()
	return true

static func valley_haze_for(preset_id: String, light_phase: int, season_gold: float) -> Color:
	if META.has(preset_id):
		return META[preset_id].valley_haze
	if light_phase == 2:
		return Color(0.10, 0.16, 0.25)
	if light_phase == 1:
		return Color(0.68, 0.56, 0.52)
	return Color(0.60, 0.70, 0.65).lerp(Color(0.75, 0.65, 0.54), season_gold * 0.85)
