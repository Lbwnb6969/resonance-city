extends Node
## Scenic City Tour (T key / J button): gently glides the camera through real city highlights
## (landmarks, stone bridges, lotus ponds, courtyards, waterfronts) with an interactive pill bar.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var active := false
var paused := false
var _saved: Dictionary = {}
var _stops: Array[Dictionary] = []
var _index := 0
var _stop_elapsed := 0.0
var _stop_duration := 4.8
var _banner: PanelContainer
var _title_label: Label
var _pause_btn: Button
var _hidden_whisper := false

static func install(owner: Node3D, ui_root: Control) -> Node:
	var node = load("res://scripts/ui/city_creation_city_tour.gd").new()
	node.name = "ScenicCityTour"
	node.demo = owner
	owner.add_child(node)
	node._setup_banner(ui_root)
	owner.set_meta("scenic_city_tour", node)
	return node

func _setup_banner(ui_root: Control) -> void:
	_banner = PanelContainer.new()
	_banner.name = "CityTourBanner"
	_banner.add_theme_stylebox_override("panel", preload("res://scripts/ui/city_creation_tactile_ui_theme.gd").whisper_pill_style(true))
	ui_root.add_child(_banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.add_child(row)
	var prev_btn := _pill_btn("‹", "上一站（←）", func() -> void: step_stop(-1))
	prev_btn.name = "TourPrevBtn"
	row.add_child(prev_btn)
	_pause_btn = _pill_btn("❚❚", "暂停/继续自动巡礼（P）", func() -> void: toggle_pause())
	_pause_btn.name = "TourPauseBtn"
	row.add_child(_pause_btn)
	_title_label = Label.new()
	_title_label.name = "TourStopLabel"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", 13)
	_title_label.add_theme_color_override("font_color", UI.PAPER)
	row.add_child(_title_label)
	var next_btn := _pill_btn("›", "下一站（空格 / →）", func() -> void: step_stop(1))
	next_btn.name = "TourNextBtn"
	row.add_child(next_btn)
	var snap_btn := _pill_btn("留影", "定格当前巡礼明信片（F12）", func() -> void:
		if demo != null and demo.camera_rig != null:
			demo.camera_rig.capture(demo))
	snap_btn.name = "TourPostcardBtn"
	snap_btn.custom_minimum_size = Vector2(44, 26)
	snap_btn.add_theme_font_size_override("font_size", 11)
	row.add_child(snap_btn)
	var close_btn := _pill_btn("×", "结束巡礼（T / Esc）", func() -> void: stop())
	close_btn.name = "TourCloseBtn"
	row.add_child(close_btn)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_banner.offset_left = -290
	_banner.offset_right = 290
	_banner.offset_top = -54
	_banner.offset_bottom = -14
	_banner.hide()

func _pill_btn(glyph: String, tip: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(30, 26)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.99, 0.97, 0.92, 0.96))
	btn.add_theme_color_override("font_hover_color", Color(0.99, 0.90, 0.62, 1.0))
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0.98, 0.95, 0.88, 0.20)
	flat.set_corner_radius_all(12)
	flat.content_margin_left = 6
	flat.content_margin_right = 6
	flat.content_margin_top = 2
	flat.content_margin_bottom = 2
	var hover := flat.duplicate()
	hover.bg_color = Color(0.98, 0.95, 0.88, 0.28)
	btn.add_theme_stylebox_override("normal", flat)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.pressed.connect(action)
	return btn

func step_stop(delta_idx: int) -> void:
	if not active or _stops.size() <= 1:
		return
	_index = (_index + delta_idx + _stops.size()) % _stops.size()
	_stop_elapsed = 0.0
	_update_banner_text()

func toggle_pause() -> void:
	if not active:
		return
	paused = not paused
	if _pause_btn != null:
		_pause_btn.text = "▶" if paused else "❚❚"
	_update_banner_text()

func _update_banner_text() -> void:
	if _title_label == null or _stops.is_empty():
		return
	var target: Dictionary = _stops[_index]
	var state_tag := " · 已驻足" if paused else ""
	var next_label := "%s  (%d/%d)%s" % [str(target.label), _index + 1, _stops.size(), state_tag]
	if _title_label.text != next_label:
		_title_label.text = next_label

func _collect_stops() -> Array[Dictionary]:
	var stops: Array[Dictionary] = []
	var city: RefCounted = demo.state
	if city == null:
		return stops
	var seen_pts: Array[Vector2] = []
	var try_add := func(pt: Vector3, label: String, zoom: float, pitch: float) -> void:
		var flat := Vector2(pt.x, pt.z)
		for old: Vector2 in seen_pts:
			if old.distance_to(flat) < 5.0:
				return
		seen_pts.append(flat)
		stops.append({"focus": pt, "label": label, "zoom": zoom, "pitch": pitch})
	for lm: Dictionary in city.placed_landmarks:
		var p: Array = lm.get("position", [0.0, 0.0])
		var title := str(city.PlacedLandmarks.Legacy.TITLES.get(lm.get("blueprint", ""), "传世地标"))
		try_add.call(Vector3(float(p[0]), float(lm.get("base_y", 0.0)) + 1.5, float(p[1])), "✦ 巡礼 · " + title, 18.0, 0.24)
	for road: Dictionary in city.roads:
		if bool(road.get("bridge", false)) and not road.points.is_empty():
			var mid: Array = road.points[road.points.size() / 2]
			try_add.call(Vector3(float(mid[0]), 1.1, float(mid[1])), "✦ 巡礼 · 跨河长桥与远山倒影", 21.0, 0.21)
			break
	for w: Dictionary in city.waters:
		var pts: Array = w.get("points", [])
		if pts.is_empty():
			continue
		var acc := Vector2.ZERO
		for pt: Variant in pts:
			acc += pt if pt is Vector2 else Vector2(float(pt[0]), float(pt[1]))
		acc /= float(pts.size())
		try_add.call(Vector3(acc.x, 0.6, acc.y), "✦ 巡礼 · 莲池游锦", 17.5, 0.26)
		break
	for h_ch: Dictionary in city.houses:
		if str(h_ch.get("architecture", "")) in ["chalet", "panorama"]:
			try_add.call(Vector3(float(h_ch.origin[0]), float(h_ch.get("base_y", 0.0)) + 1.4, float(h_ch.origin[1])), "✦ 巡礼 · 阿尔卑斯木屋与花窗", 16.5, 0.22)
			break
	if not city.houses.is_empty():
		var report: Dictionary = city.functional_zones()
		for sp: Dictionary in report.get("spaces", []):
			if sp.stage == "trait" or sp.members.is_empty():
				continue
			var idx: int = city._house_index(str(sp.members[0]))
			if idx >= 0:
				var h: Dictionary = city.houses[idx]
				var kind_title: String = {"courtyard": "静谧小院", "waterfront": "亲水岸线", "artisan": "百工前庭", "civic": "礼乐前场"}.get(str(sp.kind), "河湾街角")
				try_add.call(Vector3(float(h.origin[0]), float(h.get("base_y", 0.0)) + 1.1, float(h.origin[1])), "✦ 巡礼 · " + kind_title, 19.0, 0.26)
				if stops.size() >= 6:
					break
		var first_h: Dictionary = city.houses[0]
		try_add.call(Vector3(float(first_h.origin[0]), float(first_h.get("base_y", 0.0)) + 1.1, float(first_h.origin[1])), "✦ 巡礼 · " + str(first_h.get("name", "河湾暖舍")), 21.0, 0.24)
	if stops.is_empty():
		var rx: float = city.river_x(0.0)
		stops.append({"focus": Vector3(rx, 0.9, 0.0), "label": "✦ 巡礼 · 远山云影与河湾草坡", "zoom": 22.0, "pitch": 0.20})
	return stops

func start() -> bool:
	if demo.edit_pending() or (demo.gallery != null and demo.gallery.busy):
		return false
	if active:
		stop()
		return true
	_stops = _collect_stops()
	if _stops.is_empty():
		return false
	demo._cancel_draft()
	demo.town.clear_preview()
	demo.spatial_popover.close()
	if demo.toast != null:
		demo.toast.hide()
	if demo.journal != null and demo.journal.scrollbook.visible:
		demo.journal.scrollbook.close_all()
	_saved = {"focus": demo.focus, "yaw": demo.yaw, "pitch": demo.pitch, "zoom": demo.zoom}
	active = true
	paused = false
	_index = 0
	_stop_elapsed = 0.0
	if _pause_btn != null:
		_pause_btn.text = "❚❚"
	var ui_root: Control = demo.ui_layer.get_child(0)
	var toolbar: Control = ui_root.get_node_or_null("Toolbar")
	if toolbar != null:
		toolbar.hide()
	var whisper: Control = ui_root.get_node_or_null("WhisperKeycapBar")
	_hidden_whisper = whisper != null and whisper.visible
	if _hidden_whisper:
		whisper.hide()
	_update_banner_text()
	_banner.show()
	return true

func stop() -> void:
	if not active:
		return
	active = false
	paused = false
	_banner.hide()
	if not _saved.is_empty():
		demo.focus = _saved.focus
		demo.yaw = _saved.yaw
		demo.pitch = _saved.pitch
		demo.zoom = _saved.zoom
		demo._update_camera()
		_saved.clear()
	var ui_root: Control = demo.ui_layer.get_child(0)
	var whisper: Control = ui_root.get_node_or_null("WhisperKeycapBar")
	if _hidden_whisper and whisper != null:
		whisper.show()
	_hidden_whisper = false
	if demo.tactile_dock != null:
		demo.tactile_dock.refresh()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if demo.get_viewport().gui_get_focus_owner() is LineEdit or demo.get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if active and event.keycode in [KEY_T, KEY_ESCAPE]:
		stop()
		get_viewport().set_input_as_handled()
		return
	if active and event.keycode == KEY_P:
		toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if active and event.keycode in [KEY_SPACE, KEY_RIGHT] and _stops.size() > 1:
		step_stop(1)
		get_viewport().set_input_as_handled()
		return
	if active and event.keycode == KEY_LEFT and _stops.size() > 1:
		step_stop(-1)
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_T and not event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
		if demo.gallery.panel.visible or demo.guide.visible() or demo.camera_rig.strolling:
			return
		start()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not active or _stops.is_empty():
		return
	if demo.edit_pending() or (demo.gallery != null and demo.gallery.busy) or demo.camera_rig.strolling:
		stop()
		return
	if not paused:
		_stop_elapsed += delta
		if _stop_elapsed >= _stop_duration:
			_stop_elapsed = 0.0
			_index = (_index + 1) % _stops.size()
	var target: Dictionary = _stops[_index]
	var rate := 1.0 - exp(-delta * 1.9)
	demo.focus = demo.focus.lerp(target.focus, rate)
	demo.zoom = lerpf(demo.zoom, float(target.zoom), rate)
	demo.pitch = lerpf(demo.pitch, float(target.pitch), rate)
	demo.yaw = fposmod(demo.yaw + delta * (0.06 if paused else 0.16), TAU)
	demo._update_camera()
	_update_banner_text()
	if demo.toast != null and demo.toast.visible:
		demo.toast.hide()
	var ui_root: Control = demo.ui_layer.get_child(0)
	var toolbar: Control = ui_root.get_node_or_null("Toolbar")
	if toolbar != null and toolbar.visible:
		toolbar.hide()
	var whisper: Control = ui_root.get_node_or_null("WhisperKeycapBar")
	if whisper != null and whisper.visible:
		whisper.hide()
	if demo.town != null:
		demo.town.clear_preview()
		demo.preview_key = ""
