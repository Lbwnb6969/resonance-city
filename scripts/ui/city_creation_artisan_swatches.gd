extends VBoxContainer
## Curated one-click "风物涂装" storybook house material swatches inside HouseDetailSheet.
## Writes strictly through existing `state.set_house_colors(id, wall, roof)` so Schema 1-47,
## Undo/Redo, Eyedropper (I), and vertex color caches stay 100% compatible.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

const SWISS_PALETTES := [
	{"wall": "#dfd0b3", "roof": "#5c4536", "name": "瑞士暖木石基"},
	{"wall": "#dcd7c8", "roof": "#495b63", "name": "阿尔卑斯石基"},
	{"wall": "#e4d1ad", "roof": "#694a37", "name": "高山暖松木"},
]

const SWATCHES := [
	{"id": "swiss_timber", "name": "瑞士暖木", "wall": "#dfd0b3", "roof": "#5c4536", "tip": "瑞士暖木石基 · 全时代一键套用阿尔卑斯暖木墙与深胡桃板岩顶"},
	{"id": "alpine_stone", "name": "雪岭石基", "wall": "#dcd7c8", "roof": "#495b63", "tip": "雪岭石基 · 高山暖灰石墙与阿尔卑斯青黛板岩屋顶"},
	{"id": "morning_mist", "name": "晨雾米灰", "wall": "#efe8da", "roof": "#b86548", "tip": "晨雾米灰 · 暖象牙灰泥与手工窑变陶瓦"},
	{"id": "tuscan_ochre", "name": "托斯卡纳", "wall": "#e4c9ac", "roof": "#a94d36", "tip": "托斯卡纳 · 暖阳赭墙与赤陶斜瓦"},
	{"id": "jiangnan_ink", "name": "黛瓦白墙", "wall": "#f2efe7", "roof": "#3d4b54", "tip": "黛瓦白墙 · 素净粉墙与烟雨青黛瓦"},
	{"id": "provence_lilac", "name": "薰衣暖石", "wall": "#ddd7e4", "roof": "#7e6a7d", "tip": "薰衣暖石 · 浅紫灰泥与淡梅瓦顶"},
	{"id": "celadon_shore", "name": "青瓷湖岸", "wall": "#dfe8e2", "roof": "#3e7679", "tip": "青瓷湖岸 · 淡青灰墙与碧水琉璃瓦"},
	{"id": "honey_ginger", "name": "暖蜜姜黄", "wall": "#ebd6a8", "roof": "#9d623c", "tip": "暖蜜姜黄 · 蜂蜡暖墙与栗木红瓦"},
	{"id": "steam_verdigris", "name": "蒸汽砖铜", "wall": "#cfa28a", "roof": "#4b7a6e", "tip": "蒸汽砖铜 · 窑红砖色与古铜绿顶"},
	{"id": "pine_nocturne", "name": "松墨星夜", "wall": "#ced5d2", "roof": "#2d4a43", "tip": "松墨星夜 · 冷玉石墙与深松黛瓦"},
	{"id": "rose_cream", "name": "玫瑰奶油", "wall": "#f1dfd8", "roof": "#9c5652", "tip": "玫瑰奶油 · 暖粉灰泥与绛红陶瓦"},
	{"id": "amber_jade", "name": "琥珀青瓦", "wall": "#ead6b0", "roof": "#496f62", "tip": "琥珀青瓦 · 蜜石暖墙与松青琉璃瓦"},
]


static func apply_swiss_to_house(city, house_id: String, variant: int = 0) -> Dictionary:
	var spec: Dictionary = SWISS_PALETTES[posmod(variant, SWISS_PALETTES.size())]
	return city.set_house_colors(house_id, Color.from_string(str(spec.wall), Color("dfd0b3")), Color.from_string(str(spec.roof), Color("5c4536")))

var pop: RefCounted


static func install(owner_pop: RefCounted, parent_box: Control) -> Node:
	var existing := parent_box.get_node_or_null("ArtisanMaterialSwatches")
	if existing != null:
		return existing
	var box = load("res://scripts/ui/city_creation_artisan_swatches.gd").new()
	box.name = "ArtisanMaterialSwatches"
	box.pop = owner_pop
	parent_box.add_child(box)
	return box


func _ready() -> void:
	add_theme_constant_override("separation", 5)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	add_child(header)
	var lbl := Label.new()
	lbl.text = "风物涂装"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", UI.MUTED)
	header.add_child(lbl)
	var vary_btn := Button.new()
	vary_btn.name = "ArtisanSwatchVary"
	vary_btn.text = "✦ 随韵微调"
	vary_btn.tooltip_text = "在当前配色附近轻柔微调墙瓦明暗，让相邻街屋更自然错落"
	vary_btn.focus_mode = Control.FOCUS_NONE
	vary_btn.custom_minimum_size = Vector2(0, 22)
	vary_btn.add_theme_font_size_override("font_size", 10)
	UI.subtle(vary_btn)
	vary_btn.pressed.connect(_vary_current)
	header.add_child(vary_btn)
	var grid := GridContainer.new()
	grid.name = "ArtisanSwatchGrid"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	add_child(grid)
	for spec: Dictionary in SWATCHES:
		var wall_col := Color.from_string(str(spec.wall), Color.WHITE)
		var roof_col := Color.from_string(str(spec.roof), Color("b85c3e"))
		var btn := Button.new()
		btn.name = "ArtisanSwatch_" + str(spec.id)
		btn.text = str(spec.name)
		btn.tooltip_text = str(spec.tip)
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 26)
		btn.add_theme_font_size_override("font_size", 10)
		var pill := StyleBoxFlat.new()
		pill.bg_color = wall_col
		pill.border_color = roof_col
		pill.border_width_top = 4
		pill.border_width_bottom = 1
		pill.border_width_left = 1
		pill.border_width_right = 1
		pill.set_corner_radius_all(7)
		pill.content_margin_left = 4
		pill.content_margin_right = 4
		pill.content_margin_top = 2
		pill.content_margin_bottom = 2
		var hover := pill.duplicate()
		hover.border_color = UI.GOLD
		hover.border_width_top = 4
		hover.border_width_bottom = 2
		hover.border_width_left = 2
		hover.border_width_right = 2
		btn.add_theme_stylebox_override("normal", pill)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", hover)
		btn.add_theme_color_override("font_color", UI.INK)
		btn.add_theme_color_override("font_hover_color", UI.INK)
		btn.add_theme_color_override("font_pressed_color", UI.INK)
		btn.pressed.connect(_apply_preset.bind(wall_col, roof_col, str(spec.name)))
		grid.add_child(btn)


func _apply_preset(wall_col: Color, roof_col: Color, preset_name: String) -> void:
	if pop == null or pop.demo == null or str(pop.target_house_id).is_empty():
		return
	var result: Dictionary = pop.demo.state.set_house_colors(pop.target_house_id, wall_col, roof_col)
	pop.wall_picker.color = wall_col
	pop.roof_picker.color = roof_col
	pop.demo._after_edit(result, "terrace", false)
	pop.refresh()
	if pop.demo.has_method("_message"):
		pop.demo._message("已换上「%s」手作涂装" % preset_name)


func _vary_current() -> void:
	if pop == null or pop.demo == null or str(pop.target_house_id).is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var base_w: Color = pop.wall_picker.color
	var base_r: Color = pop.roof_picker.color
	var nw := Color.from_hsv(fposmod(base_w.h + rng.randf_range(-0.025, 0.025), 1.0), clampf(base_w.s + rng.randf_range(-0.06, 0.06), 0.04, 0.34), clampf(base_w.v + rng.randf_range(-0.06, 0.05), 0.72, 0.96))
	var nr := Color.from_hsv(fposmod(base_r.h + rng.randf_range(-0.03, 0.03), 1.0), clampf(base_r.s + rng.randf_range(-0.08, 0.08), 0.14, 0.68), clampf(base_r.v + rng.randf_range(-0.07, 0.07), 0.24, 0.78))
	_apply_preset(nw, nr, "随韵微调")
