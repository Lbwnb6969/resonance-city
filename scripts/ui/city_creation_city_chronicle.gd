extends PanelContainer
## Poetic, read-only "河湾小志" (Living City Chronicle) inside the Journal (J).
## Automatically narrates memorable spatial, social, and musical chapters of the current town
## in warm player-facing language with zero engineering jargon and zero State mutations.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const CityStages = preload("res://scripts/world/city_creation_city_stages.gd")

var demo: Node3D
var toggle_btn: Button
var body_box: VBoxContainer
var entries_box: VBoxContainer
var _stamp: Array = []


static func install(owner: Node3D, parent: Control) -> Node:
	var card = load("res://scripts/ui/city_creation_city_chronicle.gd").new()
	card.demo = owner
	parent.add_child(card)
	owner.set_meta("city_chronicle", card)
	return card


func _ready() -> void:
	name = "CityChronicleCard"
	add_theme_stylebox_override("panel", UI.card(10.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	toggle_btn = demo._button("河湾小志 · 城镇纪事 ▸", func() -> void: body_box.visible = not body_box.visible; refresh(true))
	toggle_btn.name = "CityChronicleToggle"
	UI.subtle(toggle_btn)
	toggle_btn.add_theme_font_size_override("font_size", 12)
	col.add_child(toggle_btn)
	body_box = VBoxContainer.new()
	body_box.name = "CityChronicleBody"
	body_box.add_theme_constant_override("separation", 5)
	body_box.hide()
	col.add_child(body_box)
	entries_box = VBoxContainer.new()
	entries_box.add_theme_constant_override("separation", 4)
	body_box.add_child(entries_box)
	refresh(true)


static func compose_entries(city: RefCounted, network: RefCounted = null) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if city == null:
		return rows
	var hcount: int = city.houses.size()
	if hcount == 0:
		rows.append({"icon": "✧", "text": "晨雾初散，河湾草坡正待你落下第一座温暖小屋。"})
		return rows
	var social: Dictionary = city.get_meta("citizen_social_summary", {})
	var report := CityStages.evaluate_city(city, network, social)
	var stage := int(report.get("stage", 1))
	var title := str(report.get("title", "河湾初舍"))
	rows.append({"icon": "Ⅰ", "text": "河湾初起，已有 %d 座屋舍在此点亮暖窗（当前气象：%s）。" % [hcount, title]})
	var bridges := 0
	for r: Dictionary in city.roads:
		if bool(r.get("bridge", false)):
			bridges += 1
	if bridges > 0:
		rows.append({"icon": "⌒", "text": "已有 %d 座长桥飞架清流，两岸街巷往来成韵。" % bridges})
	var eras: Dictionary = {}
	var multi_doors := 0
	var chalets := 0
	for h: Dictionary in city.houses:
		eras[str(city.house_era(h))] = true
		if str(h.get("architecture", "")) in ["chalet", "panorama"]:
			chalets += 1
		if h.get("custom_doors", []).size() >= 2:
			multi_doors += 1
	if chalets > 0:
		rows.append({"icon": "⛰", "text": "山坡与岸边立起 %d 座木构山庄，雕花托架与花箱相映成趣。" % chalets})
	if multi_doors > 0:
		rows.append({"icon": "⊞", "text": "%d 座大屋辟出多扇通街门户，客流四通八达、充满生机。" % multi_doors})
	if not city.waters.is_empty():
		rows.append({"icon": "≈", "text": "引水成池，莲叶轻浮、锦鲤循波而来。" })
	if city.plants.size() >= 8:
		rows.append({"icon": "✿", "text": "遍植 %d 株林木与花丛，微风过处满城清香。" % city.plants.size()})
	var spaces: Array = city.functional_zones().get("spaces", [])
	var has_court := false
	var has_lane := false
	for sp: Dictionary in spaces:
		if str(sp.get("stage", "")) == "trait":
			continue
		if str(sp.get("kind", "")) == "courtyard":
			has_court = true
		if str(sp.get("evidence", {}).get("geometry", "")) == "narrow_lane":
			has_lane = true
	if has_court:
		rows.append({"icon": "♫", "text": "屋舍围合出温润内院，庭院弦乐声部随风苏醒。"})
	if has_lane:
		rows.append({"icon": "♪", "text": "曲折街巷交织成形，邻里漫步其间偶遇清谈。"})
	var ensembles := int(social.get("ensembles", 0))
	var conv := int(social.get("conversations", 0))
	if ensembles > 0:
		rows.append({"icon": "✦", "text": "高灵感市民已在街角奏响 %d 次即兴微合鸣，暖意惠及周边工坊。" % ensembles})
	elif conv >= 3:
		rows.append({"icon": "☺", "text": "街坊相谈甚欢，已有 %d 次街头偶遇传递着愉悦与灵感。" % conv})
	if eras.size() >= 3:
		rows.append({"icon": "❖", "text": "%d 种时代风貌在此和鸣共处，织就独一无二的河湾画卷。" % eras.size()})
	if stage >= 4:
		rows.append({"icon": "★", "text": "城郭气象渐成大观，已是游人流连的「%s」。" % title})
	return rows


func refresh(force: bool = false) -> void:
	if demo == null or demo.state == null:
		return
	var city: RefCounted = demo.state
	var social: Dictionary = city.get_meta("citizen_social_summary", {})
	var sig := [city.get_instance_id(), city.revision, body_box.visible, int(social.get("ensembles", 0)), int(social.get("conversations", 0))]
	if not force and sig == _stamp:
		return
	_stamp = sig
	var net: RefCounted = demo.life._network if demo.life != null else null
	var rows := compose_entries(city, net)
	toggle_btn.text = "河湾小志 · %d 篇纪事 %s" % [rows.size(), "▾" if body_box.visible else "▸"]
	if not body_box.visible:
		return
	for child in entries_box.get_children():
		child.queue_free()
	for row: Dictionary in rows:
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", UI.INK)
		lbl.text = "%s  %s" % [str(row.icon), str(row.text)]
		entries_box.add_child(lbl)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		refresh(false)
