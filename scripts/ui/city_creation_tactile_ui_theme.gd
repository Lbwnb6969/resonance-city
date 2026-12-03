extends RefCounted
## Warm Illuminated Atelier: shared immutable style resources for whispers, cards and seals.
## Preserves day/night contrast polarity and 3-tier rarity border weights.

const COLOR_PARCHMENT_BG := Color(0.984, 0.965, 0.918, 0.94)
const COLOR_PARCHMENT_DARK := Color(0.106, 0.165, 0.141, 0.92)
const COLOR_INK_PRIMARY := Color(0.133, 0.192, 0.165, 1.0)
const COLOR_INK_LIGHT := Color(0.984, 0.965, 0.918, 1.0)

const RARITY_PALETTE := {
	"silver": {
		"title": "白银手札",
		"bg": Color(0.969, 0.957, 0.925, 0.96),
		"border": Color(0.580, 0.635, 0.616, 0.92),
		"glow": Color(0.730, 0.788, 0.765, 0.24),
		"accent": Color(0.285, 0.365, 0.340, 1.0),
		"border_width": 1
	},
	"gilded": {
		"title": "鎏金秘卷",
		"bg": Color(0.984, 0.957, 0.882, 0.97),
		"border": Color(0.788, 0.612, 0.282, 0.96),
		"glow": Color(0.945, 0.780, 0.390, 0.36),
		"accent": Color(0.580, 0.415, 0.120, 1.0),
		"border_width": 2
	},
	"prismatic": {
		"title": "虹彩传世 · 奇观",
		"bg": Color(0.992, 0.968, 0.910, 0.98),
		"border": Color(0.860, 0.486, 0.345, 1.0),
		"glow": Color(0.960, 0.760, 0.420, 0.54),
		"accent": Color(0.690, 0.265, 0.195, 1.0),
		"border_width": 3
	}
}

static var _style_cache: Dictionary = {}

static func whisper_pill_style(is_night: bool = false) -> StyleBoxFlat:
	var key := "whisper_night" if is_night else "whisper_day"
	if _style_cache.has(key):
		return _style_cache[key]
	var box := StyleBoxFlat.new()
	box.bg_color = COLOR_PARCHMENT_DARK if is_night else COLOR_PARCHMENT_BG
	box.border_color = Color(0.788, 0.620, 0.333, 0.86) if is_night else Color(0.780, 0.720, 0.600, 0.85)
	box.set_border_width_all(1)
	box.set_corner_radius_all(18)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	box.shadow_color = Color(0.06, 0.13, 0.10, 0.26)
	box.shadow_size = 10
	box.shadow_offset = Vector2(0.0, 3.0)
	_style_cache[key] = box
	return box

static func whisper_text_color(is_night: bool = false) -> Color:
	return COLOR_INK_LIGHT if is_night else COLOR_INK_PRIMARY

static func card_frame_style(rarity: String = "silver", hovered: bool = false) -> StyleBoxFlat:
	var key := "card_%s_%s" % [rarity, "hover" if hovered else "idle"]
	if _style_cache.has(key):
		return _style_cache[key]
	var cfg: Dictionary = RARITY_PALETTE.get(rarity, RARITY_PALETTE["silver"])
	var box := StyleBoxFlat.new()
	box.bg_color = cfg["bg"].lightened(0.025) if hovered else cfg["bg"]
	box.border_color = cfg["border"].lightened(0.10) if hovered else cfg["border"]
	var bw: int = int(cfg["border_width"]) + (1 if hovered else 0)
	box.set_border_width_all(bw)
	box.set_corner_radius_all(16)
	box.content_margin_left = 16.0
	box.content_margin_right = 16.0
	box.content_margin_top = 14.0
	box.content_margin_bottom = 14.0
	box.shadow_color = cfg["glow"]
	box.shadow_size = 12 if rarity == "prismatic" else (7 if rarity == "gilded" else 4)
	box.shadow_offset = Vector2(0.0, 4.0)
	_style_cache[key] = box
	return box

static func card_rarity_caption(rarity: String, pity_count: int = 0) -> String:
	var cfg: Dictionary = RARITY_PALETTE.get(rarity, RARITY_PALETTE["silver"])
	var base := str(cfg.get("title", "白银手札"))
	if rarity != "prismatic" and pity_count >= 2:
		return base + " · 下一卷必出传世"
	return base

static func format_compass_supply_capsule(role: String, supply_status: Dictionary, family_short: String = "") -> String:
	if role == "residential" or role.is_empty():
		return family_short if not family_short.is_empty() else "安居小屋"
	var tier := int(supply_status.get("tier", 0))
	var tempo := float(supply_status.get("tempo_mult", 1.0))
	var tier_label := "待山水回响"
	if tier == 1:
		tier_label = "✦ 首秀已亮"
	elif tier >= 2:
		tier_label = "✦✦ 街坊雅集共鸣"
	if tempo > 1.05:
		tier_label += " · ◷ 金钟合拍"
	if not family_short.is_empty():
		return "%s · %s" % [family_short, tier_label]
	return tier_label

static func post_10_house_wander_whisper(city: RefCounted) -> String:
	if city.houses.size() < 10:
		return ""
	var rotated: bool = city.houses.any(func(h): return absf(float(h.get("yaw", 0.))) > .01)
	if not rotated:
		return "轻转一座小屋，给街角留些花。"
	var supplied := false
	for house: Dictionary in city.houses:
		if house.role == "garden_cafe" and preload("res://scripts/world/city_creation_civic_supply.gd").status(city, str(house.id)).tier >= 2:
			supplied = true
	return "让面包坊沿小路，送到花下茶席。" if not supplied else ""

static func rarity_key(tier: int) -> String:
	return ["silver", "gilded", "prismatic"][clampi(tier - 1, 0, 2)]

static func seal_style(state: String, radius: int = 32) -> StyleBoxFlat:
	var key := "seal/%s/%d" % [state, radius]
	if _style_cache.has(key):
		return _style_cache[key]
	var box := StyleBoxFlat.new()
	if state == "pressed":
		box.bg_color = Color("2e5648")
		box.border_color = Color("c49b52", 0.85)
	elif state == "hover":
		box.bg_color = Color("e8f0e8", 0.98)
		box.border_color = Color("8aa899", 0.95)
	elif state == "disabled":
		box.bg_color = Color("efe8d8", 0.65)
		box.border_color = Color("d8ccb4", 0.50)
	else:
		box.bg_color = Color("fffdf8", 0.92)
		box.border_color = Color("d6c8ad", 0.82)
	box.set_corner_radius_all(radius)
	box.set_border_width_all(1)
	box.shadow_color = Color("13261f", 0.10 if state != "hover" else 0.16)
	box.shadow_size = 3 if state != "hover" else 5
	box.shadow_offset = Vector2(0, 1.5)
	_style_cache[key] = box
	return box
