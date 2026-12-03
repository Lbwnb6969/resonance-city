extends PanelContainer
## Collapsible "河湾风物图鉴" — live checklist of 10 discoverable spatial & landscape wonders
## with click-to-fly camera focus on discovered spots, plus clickable 3-slot viewpoint bookmarks.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

const WONDERS := [
	{"id": "first_house", "title": "初屋烟火", "tip": "在草坡上任意落笔，建起河湾的第一座小屋。"},
	{"id": "bridge", "title": "跨河石桥", "tip": "选「修路」将小路牵过河面，自动拱起一座跨河桥。"},
	{"id": "courtyard", "title": "围合小院", "tip": "让三四座屋舍围出一方院落空地，温暖的弦乐声部随之苏醒。"},
	{"id": "narrow_lane", "title": "曲折窄巷", "tip": "把几栋街屋错落相靠留出窄道，织出幽静古巷。"},
	{"id": "waterfront", "title": "亲水岸线", "tip": "临河或池塘落屋并沿水铺路，自然生出亲水石埠。"},
	{"id": "pond_koi", "title": "池畔游锦", "tip": "选「水岸」在院落旁开凿一方浅塘，锦鲤与莲影自然游来。"},
	{"id": "lush_grove", "title": "树影清风", "tip": "选「林木」种下五株以上树木与花丛，微风吹起清幽林籁。"},
	{"id": "artisan", "title": "百工前庭", "tip": "落下一座蒸汽工坊或钟表屋，门前留平地并接通小路。"},
	{"id": "civic", "title": "礼乐前场", "tip": "安放礼乐建筑或传世地标，门前铺就开阔雅集前场。"},
	{"id": "multi_era", "title": "多时代共鸣", "tip": "在河湾里同时营造古典、文艺、蒸汽或生态中的三种以上风貌。"},
	{"id": "swiss_chalet", "title": "阿尔卑斯木屋", "tip": "营造一座现代木屋或观景山庄，细赏深挑檐雕花托架与窗台花箱。"},
	{"id": "multi_door", "title": "四通大宅", "tip": "点击大屋进入「设门」为其开启两扇以上大门，迎纳四方邻里。"},
	{"id": "highland_steps", "title": "登高石阶", "tip": "在台地坡面拉出一条起伏小路，自动长出石阶琴键。"},
	{"id": "social_ensemble", "title": "街角合鸣", "tip": "修通街巷与庭院，让三位以上高灵感市民自然聚拢演奏街角微合鸣。"},
]

var demo: Node3D
var toggle_btn: Button
var content: VBoxContainer
var grid: GridContainer
var tip_label: Label
var wonder_buttons: Dictionary = {}
var bookmark_buttons: Array[Button] = []
var _selected_tip := ""
var _stamp: Array = []
var _fly_tween: Tween

static func install(owner: Node3D, parent: Control) -> Node:
	var card = load("res://scripts/ui/city_creation_spatial_codex.gd").new()
	card.demo = owner
	parent.add_child(card)
	owner.set_meta("spatial_codex", card)
	return card

func _ready() -> void:
	name = "SpatialCodexCard"
	add_theme_stylebox_override("panel", UI.card(10.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	toggle_btn = demo._button("风物图鉴 · 探索清单 ▸", func() -> void: content.visible = not content.visible; refresh(true))
	toggle_btn.name = "SpatialCodexToggle"
	UI.subtle(toggle_btn)
	toggle_btn.add_theme_font_size_override("font_size", 12)
	col.add_child(toggle_btn)
	content = VBoxContainer.new()
	content.name = "SpatialCodexContent"
	content.add_theme_constant_override("separation", 6)
	content.hide()
	col.add_child(content)
	grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 4)
	content.add_child(grid)
	for row: Dictionary in WONDERS:
		var wid := str(row.id)
		var wtitle := str(row.title)
		var wtip := str(row.tip)
		var btn: Button = demo._button("○ " + wtitle, func() -> void: _on_wonder_clicked(wid, wtitle, wtip))
		btn.name = "Wonder_" + wid
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		UI.subtle(btn)
		grid.add_child(btn)
		wonder_buttons[wid] = btn
	tip_label = Label.new()
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.add_theme_font_size_override("font_size", 11)
	tip_label.add_theme_color_override("font_color", UI.MUTED)
	tip_label.text = "点击已发现的风物可直接飞抵细赏；点击未发现条目查看营造小贴士。"
	content.add_child(tip_label)
	var bm_title := Label.new()
	bm_title.text = "常用机位（Alt+1~3 记录 · Shift+1~3 回到）"
	bm_title.add_theme_font_size_override("font_size", 11)
	bm_title.add_theme_color_override("font_color", UI.MUTED)
	content.add_child(bm_title)
	var bm_row := HBoxContainer.new()
	bm_row.name = "CameraBookmarkRow"
	bm_row.add_theme_constant_override("separation", 4)
	content.add_child(bm_row)
	for i in range(3):
		var slot_idx := i
		var b: Button = demo._button("机位%d" % (i + 1), func() -> void:
			var bm: Node = demo.get_meta("view_bookmarks") if demo.has_meta("view_bookmarks") else null
			if bm == null: return
			if bm.has_slot(slot_idx): bm.recall_slot(slot_idx)
			else: bm.save_slot(slot_idx); refresh(true))
		b.name = "BookmarkSlot_" + str(i)
		b.tooltip_text = "左键回到已存机位（未存时直接记录当前视角）；Alt+%d 可覆盖记录" % (i + 1)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 11)
		UI.subtle(b)
		bm_row.add_child(b)
		bookmark_buttons.append(b)
	refresh(true)

func _on_wonder_clicked(wid: String, wtitle: String, wtip: String) -> void:
	if demo == null or demo.state == null:
		return
	var got := _discovered(demo.state)
	if got.has(wid):
		var spot: Variant = _locate_wonder(demo.state, wid)
		if spot is Vector3:
			_fly_to(spot, 18.0, 0.56)
			_selected_tip = "✦ 已飞抵「%s」· %s" % [wtitle, wtip]
		else:
			_selected_tip = "✦ 已发现「%s」· %s" % [wtitle, wtip]
	else:
		_selected_tip = "○ %s：%s" % [wtitle, wtip]
	tip_label.text = _selected_tip
	tip_label.show()

func _fly_to(target: Vector3, zoom: float, pitch: float) -> void:
	if demo == null:
		return
	if _fly_tween != null and _fly_tween.is_valid():
		_fly_tween.kill()
	_fly_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fly_tween.tween_property(demo, "focus", target, 0.72)
	_fly_tween.tween_property(demo, "zoom", zoom, 0.72)
	_fly_tween.tween_property(demo, "pitch", pitch, 0.72)
	_fly_tween.chain().tween_callback(func() -> void: demo._update_camera())
	var sync := create_tween()
	sync.tween_method(func(_t: float) -> void: demo._update_camera(), 0.0, 1.0, 0.74)
	if demo.music != null and demo.music.has_method("play_edit"):
		demo.music.play_edit("terrace")
	if demo.score_ribbon != null and demo.score_ribbon.has_method("receive_juice"):
		demo.score_ribbon.receive_juice("focus")

func _locate_wonder(city: RefCounted, wid: String) -> Variant:
	match wid:
		"first_house", "multi_era":
			if not city.houses.is_empty():
				var h: Dictionary = city.houses[0]
				return Vector3(float(h.origin[0]), float(h.get("base_y", 0.0)) + 1.0, float(h.origin[1]))
		"bridge":
			for r: Dictionary in city.roads:
				if bool(r.get("bridge", false)) and not r.points.is_empty():
					var mid: Array = r.points[r.points.size() / 2]
					return Vector3(float(mid[0]), 0.9, float(mid[1]))
		"pond_koi":
			if not city.waters.is_empty():
				var w: Dictionary = city.waters[0]
				var pts: Array = w.get("points", [])
				if not pts.is_empty():
					var acc := Vector2.ZERO
					for pt: Variant in pts:
						acc += pt if pt is Vector2 else Vector2(float(pt[0]), float(pt[1]))
					acc /= float(pts.size())
					return Vector3(acc.x, 0.4, acc.y)
		"lush_grove":
			if not city.plants.is_empty():
				var pl: Dictionary = city.plants[0]
				var pos: Array = pl.get("position", [0.0, 0.0])
				return Vector3(float(pos[0]), 0.7, float(pos[1]))
		"courtyard", "narrow_lane", "waterfront", "artisan", "civic":
			for sp: Dictionary in city.functional_zones().get("spaces", []):
				if sp.stage == "trait":
					continue
				var match_ok := false
				if wid == "narrow_lane" and str(sp.get("evidence", {}).get("geometry", "")) == "narrow_lane":
					match_ok = true
				elif str(sp.get("kind", "")) == wid:
					match_ok = true
				if match_ok and not sp.get("members", []).is_empty():
					var idx: int = city._house_index(str(sp.members[0]))
					if idx >= 0:
						var h2: Dictionary = city.houses[idx]
						return Vector3(float(h2.origin[0]), float(h2.get("base_y", 0.0)) + 1.0, float(h2.origin[1]))
			if wid == "civic" and not city.placed_landmarks.is_empty():
				var lm: Dictionary = city.placed_landmarks[0]
				var lp: Array = lm.get("position", [0.0, 0.0])
				return Vector3(float(lp[0]), float(lm.get("base_y", 0.0)) + 1.4, float(lp[1]))
		"swiss_chalet":
			for h: Dictionary in city.houses:
				if str(h.get("architecture", "")) in ["chalet", "panorama"]:
					return Vector3(float(h.origin[0]), float(h.get("base_y", 0.0)) + 1.2, float(h.origin[1]))
		"multi_door":
			for h: Dictionary in city.houses:
				if h.get("custom_doors", []).size() >= 2 or city.house_entrances(str(h.id)).size() >= 2:
					return Vector3(float(h.origin[0]), float(h.get("base_y", 0.0)) + 1.1, float(h.origin[1]))
		"highland_steps":
			for r: Dictionary in city.roads:
				if not city.road_profile(r).get("treads", []).is_empty() and not r.points.is_empty():
					var mid2: Array = r.points[r.points.size() / 2]
					return Vector3(float(mid2[0]), 1.4, float(mid2[1]))
		"social_ensemble":
			var social: Dictionary = city.get_meta("citizen_social_summary", {})
			var hotspots: Array = social.get("hotspots", [])
			if not hotspots.is_empty() and hotspots[0] is Dictionary:
				var c: Variant = hotspots[0].get("center", null)
				if c is Vector2:
					return Vector3(c.x, 0.8, c.y)
				if c is Array and c.size() >= 2:
					return Vector3(float(c[0]), 0.8, float(c[1]))
	return null

func _discovered(city: RefCounted) -> Dictionary:
	var found: Dictionary = {}
	if not city.houses.is_empty():
		found["first_house"] = true
	if not city.waters.is_empty():
		found["pond_koi"] = true
	if city.plants.size() >= 5:
		found["lush_grove"] = true
	for r: Dictionary in city.roads:
		if bool(r.get("bridge", false)):
			found["bridge"] = true
		if not found.has("highland_steps") and not city.road_profile(r).get("treads", []).is_empty():
			found["highland_steps"] = true
	var eras: Dictionary = {}
	for h: Dictionary in city.houses:
		eras[str(h.get("era", "pastoral"))] = true
		if str(h.get("architecture", "")) in ["chalet", "panorama"]:
			found["swiss_chalet"] = true
		if not found.has("multi_door") and (h.get("custom_doors", []).size() >= 2 or city.house_entrances(str(h.id)).size() >= 2):
			found["multi_door"] = true
	if eras.size() >= 3:
		found["multi_era"] = true
	var social: Dictionary = city.get_meta("citizen_social_summary", {})
	if int(social.get("ensembles", 0)) > 0:
		found["social_ensemble"] = true
	if not city.houses.is_empty() or not city.placed_landmarks.is_empty():
		for sp: Dictionary in city.functional_zones().get("spaces", []):
			if sp.stage == "trait":
				continue
			var geom := str(sp.get("evidence", {}).get("geometry", ""))
			if geom == "narrow_lane":
				found["narrow_lane"] = true
			var kind := str(sp.get("kind", ""))
			if kind in ["courtyard", "waterfront", "artisan", "civic"]:
				found[kind] = true
	return found

func refresh(force: bool = false) -> void:
	if demo == null or demo.state == null:
		return
	var city: RefCounted = demo.state
	visible = city.CreationPolicy.is_free(city)
	if not visible:
		return
	var bm: Node = demo.get_meta("view_bookmarks") if demo.has_meta("view_bookmarks") else null
	var bm_sig := [bm != null and bm.has_slot(0), bm != null and bm.has_slot(1), bm != null and bm.has_slot(2)]
	var key := [city.get_instance_id(), city.revision, content.visible, bm_sig]
	if not force and key == _stamp:
		return
	_stamp = key
	var got := _discovered(city)
	toggle_btn.text = "风物图鉴 · 已发现 %d / %d %s" % [got.size(), WONDERS.size(), "▾" if content.visible else "▸"]
	for row: Dictionary in WONDERS:
		var wid := str(row.id)
		var btn: Button = wonder_buttons[wid]
		var lit := got.has(wid)
		btn.text = ("✦ " if lit else "○ ") + str(row.title)
		btn.tooltip_text = ("已发现 · 点击直接飞抵细赏" if lit else str(row.tip))
		if lit:
			UI.primary(btn)
		else:
			UI.subtle(btn)
	for i in range(3):
		var saved: bool = bm_sig[i]
		bookmark_buttons[i].text = ("★ 机位%d" if saved else "+ 机位%d") % (i + 1)
		if saved:
			UI.primary(bookmark_buttons[i])
		else:
			UI.subtle(bookmark_buttons[i])

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		refresh(false)
