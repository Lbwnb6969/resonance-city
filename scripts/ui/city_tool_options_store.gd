class_name CityToolOptionsStore
extends RefCounted
## Pure-data strongly-typed tool options store replacing the 6 hidden LegacyToolOptions
## panels (RoadOptions / RemovalOptions / VegetationOptions / WaterOptions /
## DistrictOptions / TerrainOptions). Drives tactile_dock and all authoring tools
## directly via explicit keys and `option_changed(key, value)`.

signal option_changed(key: String, value: Variant)

const RoadPaving = preload("res://scripts/world/city_creation_road_paving.gd")
const RoadDecor = preload("res://scripts/world/city_creation_road_decoration.gd")
const CompactRoads = preload("res://scripts/ui/city_creation_compact_roads.gd")

var _options: Dictionary = {}
var _statuses: Dictionary = {
	"road": "R 切换随手画、直路、曲路 · Tab切换定点模式 · 重描原位升级",
	"water": "拖出曲线，松开留下水岸。Shift点击移除自己画的水。",
	"removal": "",
	"district_description": "",
	"district_music_status": "",
}


func setup(demo: Node3D) -> void:
	# Handlers capture the scene node directly so storing them cannot retain this store.
	_statuses["removal"] = str(demo.REMOVAL_HINT)
	demo.set_meta("road_decoration", "legacy")
	# Vegetation (tool 5)
	_reg_option("Species", demo.State.GardenSpecies.NAMES, 0, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.vegetation_kind = demo.State.GardenSpecies.IDS[i])
	_reg_option("PlantingMode", ["单株 · 精确摆放", "成片 · 随笔种植"], 0, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.vegetation_single = i == 0)
	_reg_option("BrushSize", ["小笔刷 · 近庭", "中笔刷 · 树群", "大笔刷 · 林带"], 1, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.vegetation_radius = [0.8, 1.4, 2.4][i])
	# Road (tool 2)
	_reg_option("RoadMode", ["随手自由画", "两点直路 / 拖拉折线", "起点、圆心、终点曲路"], 0, "", func(i: int) -> void:
		var rt: Node = demo.get_meta("road_tool", null)
		if rt != null:
			rt.set_mode(i))
	_reg_option("RoadSize", ["原尺寸", "窄路", "标准", "宽路", "宽街"], 0, "", func(i: int) -> void:
		CompactRoads.change_width(demo, i))
	_reg_option("RoadStyle", RoadPaving.CAPTIONS, 0, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.road_style = RoadPaving.UI_STYLES[i])
	_reg_option("RoadDecoration", RoadDecor.NAMES, 0, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.set_meta("road_decoration", RoadDecor.IDS[i]))
	_reg_toggle("RoadRoundabout", false, "◎ 路口环岛广场", func(pressed: bool) -> void:
		demo._cancel_draft()
		demo.road_roundabout = pressed)
	# Water (tool 6)
	_reg_option("WaterMode", ["挖一片池塘", "从水边引出支流"], 0, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.water_kind = ["pond", "channel"][i])
	_reg_option("WaterWidth", ["窄岸 · 1.8米", "舒展 · 3.2米", "开阔 · 5米"], 1, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.water_width = [1.8, 3.2, 5.0][i])
	# Removal (tool 3)
	_reg_option("RemovalMode", ["移除单元", "整栋移除"], 0, "", func(i: int) -> void:
		demo.remove_whole = i == 1
		demo._cancel_draft())
	# District (tool 7)
	_reg_option("DistrictWidth", ["小庭 · 3.2米", "街坊 · 5.6米", "宽园 · 8.8米"], 1, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.district_width = [3.2, 5.6, 8.8][i])
	var style_names: Array = demo.DISTRICT_STYLES.map(func(id: String) -> String: return demo.DISTRICT_STYLE_NAMES[id])
	_reg_option("DistrictStyle", style_names, 0, "", func(i: int) -> void:
		demo._cancel_draft()
		demo.district_style = demo.DISTRICT_STYLES[i]
		if not demo.selected_district.is_empty():
			demo._after_edit(demo.state.set_district_style(demo.selected_district, demo.district_style), "terrace"))
	_reg_option("DistrictEra", demo.State.Eras.NAMES, 0, "为当前街坊指定建筑与器乐时代风貌", func(i: int) -> void:
		demo._after_edit(demo.state.set_district_era(demo.selected_district, demo.State.Eras.IDS[i]), "room"))
	_reg_toggle("DistrictAdaptive", false, "随用途变化配器", func(pressed: bool) -> void:
		demo._cancel_draft()
		demo.district_adaptive = pressed
		if not demo.selected_district.is_empty():
			demo._after_edit(demo.state.set_district_adaptive(demo.selected_district, pressed), "terrace", false))
	var reply_on := bool(demo.music.reply.enabled) if (demo.music != null and demo.music.reply != null) else false
	_reg_toggle("DistrictReply", reply_on, "邻里短句对答", func(pressed: bool) -> void:
		if demo.music != null and demo.music.reply != null:
			demo.music.reply.set_enabled(pressed))
	_reg_toggle("DistrictLinkMode", false, "♫ 连接共鸣街坊", func(pressed: bool) -> void:
		demo._cancel_draft()
		demo.district_link_mode = pressed
		demo._refresh_ui())
	# Terrain (tool 8)
	_reg_option("TerrainMode", ["抬高 · 草丘", "压低 · 洼地", "还原 · 原地貌", "定高 · 台地", "柔化 · 缓坡"], 0, "塑造草丘、洼地、定高台地或柔化坡肩；陡坡自然露岩", func(i: int) -> void:
		if demo.terrain_brush != null:
			demo.terrain_brush.apply_mode_index(i))
	_reg_option("TerrainRadius", ["小笔刷 · 2 米", "中笔刷 · 3.5 米", "大笔刷 · 5 米"], 1, "选择地形笔刷影响半径（2米 / 3.5米 / 5米）", func(i: int) -> void:
		if demo.terrain_brush != null:
			demo.terrain_brush.apply_radius_index(i))
	_reg_toggle("NaturalContour", true, "启用双层有机噪声收放坡肩，关闭则画出规整圆丘与几何台地", func(_enabled: bool) -> void:
		demo._cancel_draft())


func _reg_option(key: String, items: Array, index: int, tip: String, handler: Callable) -> void:
	var labels: PackedStringArray = PackedStringArray()
	for text: Variant in items:
		labels.append(str(text))
	_options[key] = {
		"type": "option",
		"items": labels,
		"selected": clampi(index, 0, maxi(0, labels.size() - 1)),
		"disabled": false,
		"disabled_items": {},
		"tooltip": tip,
		"handler": handler,
	}


func _reg_toggle(key: String, pressed: bool, tip: String, handler: Callable) -> void:
	_options[key] = {
		"type": "toggle",
		"pressed": pressed,
		"disabled": false,
		"tooltip": tip,
		"handler": handler,
	}


func has_option(key: String) -> bool:
	return _options.has(key)


func option_type(key: String) -> String:
	return str(_options.get(key, {}).get("type", ""))


func item_count(key: String) -> int:
	var entry: Dictionary = _options.get(key, {})
	if str(entry.get("type", "")) != "option":
		return 0
	return (entry.items as PackedStringArray).size()


func item_text(key: String, index: int) -> String:
	var entry: Dictionary = _options.get(key, {})
	if str(entry.get("type", "")) != "option":
		return ""
	var items: PackedStringArray = entry.items
	return items[index] if index >= 0 and index < items.size() else ""


func selected_index(key: String) -> int:
	return int(_options.get(key, {}).get("selected", 0))


func is_pressed(key: String) -> bool:
	return bool(_options.get(key, {}).get("pressed", false))


func is_disabled(key: String, index: int = -1) -> bool:
	var entry: Dictionary = _options.get(key, {})
	if bool(entry.get("disabled", false)):
		return true
	if index >= 0 and str(entry.get("type", "")) == "option":
		return bool(entry.disabled_items.get(index, false))
	return false


func set_disabled(key: String, value: bool) -> void:
	if _options.has(key):
		_options[key].disabled = value


func set_item_disabled(key: String, index: int, value: bool) -> void:
	if _options.has(key) and str(_options[key].get("type", "")) == "option":
		_options[key].disabled_items[index] = value


func tooltip(key: String) -> String:
	return str(_options.get(key, {}).get("tooltip", ""))


func set_tooltip(key: String, text: String) -> void:
	if _options.has(key):
		_options[key].tooltip = text


func select(key: String, index: int, notify: bool = true) -> void:
	if not _options.has(key):
		return
	var entry: Dictionary = _options[key]
	if str(entry.type) != "option":
		return
	var count := (entry.items as PackedStringArray).size()
	if count <= 0:
		return
	var clamped := clampi(index, 0, count - 1)
	entry.selected = clamped
	if notify:
		var cb: Callable = entry.handler
		if cb.is_valid():
			cb.call(clamped)
		option_changed.emit(key, clamped)


func set_toggle(key: String, pressed: bool, notify: bool = true) -> void:
	if not _options.has(key):
		return
	var entry: Dictionary = _options[key]
	if str(entry.type) != "toggle":
		return
	entry.pressed = pressed
	if notify:
		var cb: Callable = entry.handler
		if cb.is_valid():
			cb.call(pressed)
		option_changed.emit(key, pressed)


func toggle(key: String) -> void:
	set_toggle(key, not is_pressed(key), true)


func set_status(key: String, text: String) -> void:
	_statuses[key] = text


func get_status(key: String) -> String:
	return str(_statuses.get(key, ""))
