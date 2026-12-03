extends PanelContainer
## Right-click Quick Atmosphere Popover on the top-right Sundial / Four-Seasons seals:
## Direct 1-click access to all 3 lighting phases, 4 seasons, and Festival Lanterns (G),
## plus automatic toast width refitting so no HUD notification ever clips prematurely.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const ToastFit = preload("res://scripts/ui/city_creation_manuscript_toast.gd")
const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")

const LIGHT_LABELS := ["☀ 晴昼", "◐ 夕照", "☾ 星夜"]
const SEASON_IDS := ["spring_breeze", "sun_shower", "autumn_gold", "starlight_fireflies"]
const SEASON_LABELS := ["✿ 春花", "☂ 太阳雨", "❖ 金秋", "✦ 星萤"]

var demo: Node3D
var _preset_btns: Dictionary = {}
var _light_btns: Array[Button] = []
var _season_btns: Array[Button] = []
var _lantern_btn: Button
var _density_btn: Button
var _proj_btn: Button
var _bookmark_btns: Array[Button] = []
var _body_scroll: ScrollContainer
var _body_col: VBoxContainer
var _last_toast_text := ""

static func install(owner: Node3D, ui_root: Control) -> Node:
	var pop = load("res://scripts/ui/city_creation_mood_popover.gd").new()
	pop.name = "QuickAtmospherePopover"
	pop.demo = owner
	ui_root.add_child(pop)
	owner.set_meta("mood_popover", pop)
	return pop

func _ready() -> void:
	z_index = 150
	add_theme_stylebox_override("panel", UI.panel(12.0))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -296
	offset_right = -18
	offset_top = 66
	offset_bottom = 224
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var title := Label.new()
	title.text = "天色与四时"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.apply_title_font(title, 14)
	title.add_theme_color_override("font_color", UI.GREEN)
	head.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(24, 24)
	UI.subtle(close_btn)
	close_btn.pressed.connect(hide)
	head.add_child(close_btn)

	_body_scroll = ScrollContainer.new()
	_body_scroll.name = "MoodPopoverBodyScroll"
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_body_scroll)
	_body_col = VBoxContainer.new()
	_body_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_col.add_theme_constant_override("separation", 6)
	_body_scroll.add_child(_body_col)

	var pgrid := GridContainer.new()
	pgrid.name = "MoodPresetGrid"
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 4)
	pgrid.add_theme_constant_override("v_separation", 4)
	_body_col.add_child(pgrid)
	for pid: String in AtmospherePresets.IDS:
		var spec: Dictionary = AtmospherePresets.spec(pid)
		var preset_key := pid
		var pb := _chip(str(spec.get("label", pid)), func() -> void: _pick_preset(preset_key))
		pb.name = "MoodPreset_" + pid
		pb.tooltip_text = str(spec.get("subtitle", ""))
		pgrid.add_child(pb)
		_preset_btns[pid] = pb

	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 4)
	_body_col.add_child(lrow)
	for i in range(LIGHT_LABELS.size()):
		var phase_idx := i
		var b := _chip(LIGHT_LABELS[i], func() -> void: _pick_light(phase_idx))
		b.name = "MoodLight_%d" % i
		lrow.add_child(b)
		_light_btns.append(b)

	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 4)
	sgrid.add_theme_constant_override("v_separation", 4)
	_body_col.add_child(sgrid)
	for j in range(SEASON_IDS.size()):
		var sid: String = SEASON_IDS[j]
		var sb := _chip(SEASON_LABELS[j], func() -> void: _pick_season(sid))
		sb.name = "MoodSeason_" + sid
		sgrid.add_child(sb)
		_season_btns.append(sb)

	_lantern_btn = _chip("✦ 放灯雅集 · G", _toggle_lanterns)
	_lantern_btn.name = "MoodLanternsBtn"
	_body_col.add_child(_lantern_btn)
	var extra_row := GridContainer.new()
	extra_row.columns = 2
	extra_row.add_theme_constant_override("h_separation", 4)
	extra_row.add_theme_constant_override("v_separation", 4)
	_body_col.add_child(extra_row)
	var tour_btn := _chip("✦ 巡礼 · T", _start_tour)
	tour_btn.name = "MoodTourBtn"
	tour_btn.tooltip_text = "开启河湾自动镜头巡礼（快捷键 T）"
	extra_row.add_child(tour_btn)
	var scenic_btn := _chip("✦ 赏景 · U", _enter_scenic)
	scenic_btn.name = "MoodScenicBtn"
	scenic_btn.tooltip_text = "隐藏界面纯净赏景（快捷键 U / Esc 恢复）"
	extra_row.add_child(scenic_btn)
	_density_btn = _chip("生态·丰富", _cycle_density)
	_density_btn.name = "MoodDensityBtn"
	_density_btn.tooltip_text = "切换活态生态景观密度（丰富 / 轻盈 / 极简），大城可按需减负"
	extra_row.add_child(_density_btn)
	_proj_btn = _chip("视角·立体", _toggle_projection)
	_proj_btn.name = "MoodProjectionBtn"
	_proj_btn.tooltip_text = "切换 3D 立体透视视角 / 正交蓝图视角"
	extra_row.add_child(_proj_btn)
	var bm_row := HBoxContainer.new()
	bm_row.name = "MoodBookmarkRow"
	bm_row.add_theme_constant_override("separation", 4)
	_body_col.add_child(bm_row)
	for k in range(3):
		var slot := k
		var bmb := _chip("+ 机位%d" % (k + 1), func() -> void: _click_bookmark(slot))
		bmb.name = "MoodBookmark_%d" % k
		bmb.tooltip_text = "左键前往或记录机位 %d · 右键覆盖为当前视角（Alt+%d 存 / Shift+%d 回）" % [k + 1, k + 1, k + 1]
		bmb.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				_save_bookmark(slot)
				get_viewport().set_input_as_handled())
		bm_row.add_child(bmb)
		_bookmark_btns.append(bmb)
	hide()
	visibility_changed.connect(_sync_hud_dodge)
	get_viewport().size_changed.connect(_fit_bounds)
	_bind_triggers.call_deferred()

func _chip(label_text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label_text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 28
	b.add_theme_font_size_override("font_size", 11)
	UI.subtle(b)
	b.pressed.connect(action)
	return b

func _bind_triggers() -> void:
	if demo == null or demo.sundial_hud == null:
		return
	for btn: Button in [demo.sundial_hud.sundial, demo.sundial_hud.weather]:
		if btn == null:
			continue
		btn.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				toggle_popover()
				get_viewport().set_input_as_handled())

func toggle_popover() -> void:
	visible = not visible
	if visible:
		var music: Control = demo.get_meta("quick_music_popover", null)
		if music != null: music.hide()
		refresh()
	_sync_hud_dodge()

func _sync_hud_dodge() -> void:
	if demo != null and demo.ui_layer != null and demo.ui_layer.get_child_count() > 0:
		ToastFit.fit(demo, demo.ui_layer.get_child(0))
	if demo != null and demo.intuitive_guidance != null:
		demo.intuitive_guidance.update_guidance(0.0)

func _pick_preset(preset_id: String) -> void:
	if demo == null:
		return
	AtmospherePresets.apply_to_demo(demo, preset_id, true)
	if demo.music != null:
		preload("res://scripts/audio/city_creation_musical_feedback.gd").play(demo.music, "atmosphere_shift", Vector2(demo.focus.x, demo.focus.z))
	refresh()

func _pick_light(phase: int) -> void:
	if demo == null:
		return
	demo.set_meta("atmosphere_preset", "")
	demo._set_light_phase(phase)
	refresh()

func _pick_season(sid: String) -> void:
	if demo == null or demo.state == null:
		return
	if demo.has_method("edit_pending") and demo.edit_pending():
		return
	if str(demo.state.microclimate) != sid:
		demo._after_edit(demo.state.set_microclimate(sid), "weather", false)
	if demo.weather_visual != null and demo.weather_visual.has_method("force_refresh_materials"):
		demo.weather_visual.force_refresh_materials()
	refresh()

func _toggle_lanterns() -> void:
	if demo == null:
		return
	var fl: Node = demo.get_meta("festival_lanterns") if demo.has_meta("festival_lanterns") else null
	if fl != null and fl.has_method("trigger"):
		fl.trigger()
		hide()
	refresh()

func _start_tour() -> void:
	if demo == null:
		return
	hide()
	var t: Node = demo.get_meta("scenic_city_tour", null)
	if t != null and t.has_method("start"):
		t.start()

func _enter_scenic() -> void:
	if demo == null:
		return
	hide()
	var sc: Node = demo.get_meta("scenic_mode", null)
	if sc != null and sc.has_method("set_active"):
		sc.set_active(true)

func _cycle_density() -> void:
	if demo == null:
		return
	var lw: Node = demo.get_meta("living_world", null)
	if lw != null and lw.has_method("cycle_tier"):
		lw.cycle_tier()
	refresh()

func _toggle_projection() -> void:
	if demo == null or demo.camera_rig == null:
		return
	demo.camera_rig.toggle_projection(demo)
	refresh()

func _click_bookmark(slot: int) -> void:
	if demo == null:
		return
	var bm: Node = demo.get_meta("view_bookmarks", null)
	if bm == null:
		return
	if bm.has_method("has_slot") and bool(bm.has_slot(slot)):
		bm.recall_slot(slot)
		hide()
	elif bm.has_method("save_slot"):
		bm.save_slot(slot)
		refresh()

func _save_bookmark(slot: int) -> void:
	if demo == null:
		return
	var bm: Node = demo.get_meta("view_bookmarks", null)
	if bm != null and bm.has_method("save_slot"):
		bm.save_slot(slot)
		refresh()

func refresh() -> void:
	if demo == null or demo.state == null:
		return
	var cur_preset := AtmospherePresets.active_id(demo)
	for pid: String in _preset_btns:
		var pb: Button = _preset_btns[pid]
		if pid == cur_preset:
			UI.primary(pb)
		else:
			UI.subtle(pb)
	for i in range(_light_btns.size()):
		if int(demo.light_phase) == i:
			UI.primary(_light_btns[i])
		else:
			UI.subtle(_light_btns[i])
	var cur_s := str(demo.state.microclimate)
	for j in range(_season_btns.size()):
		if SEASON_IDS[j] == cur_s:
			UI.primary(_season_btns[j])
		else:
			UI.subtle(_season_btns[j])
	var fl: Node = demo.get_meta("festival_lanterns") if demo.has_meta("festival_lanterns") else null
	var lit: bool = fl != null and bool(fl.get("active"))
	_lantern_btn.text = "✦ 放灯雅集已开启 · G" if lit else "✦ 放灯雅集 · G"
	if lit:
		UI.primary(_lantern_btn)
	else:
		UI.subtle(_lantern_btn)
	if _density_btn != null:
		var lw: Node = demo.get_meta("living_world", null)
		var lbl := str(lw.report().get("label", "丰富")) if (lw != null and lw.has_method("report")) else "丰富"
		_density_btn.text = "生态·" + lbl
	if _proj_btn != null and demo.camera_rig != null:
		_proj_btn.text = "视角·正交" if bool(demo.camera_rig.ortho_camera) else "视角·立体"
	var bm: Node = demo.get_meta("view_bookmarks", null)
	for k in range(_bookmark_btns.size()):
		var saved: bool = bm != null and bm.has_method("has_slot") and bool(bm.has_slot(k))
		_bookmark_btns[k].text = ("★ 机位%d" if saved else "+ 机位%d") % (k + 1)
		if saved:
			UI.primary(_bookmark_btns[k])
		else:
			UI.subtle(_bookmark_btns[k])
	_fit_bounds()

func _fit_bounds() -> void:
	if _body_scroll == null or _body_col == null:
		return
	var vp := get_viewport_rect().size
	if vp.y <= 0.0:
		return
	var max_h := maxf(180.0, vp.y - 180.0)
	var body_min_h := _body_col.get_combined_minimum_size().y
	var head_chrome := 64.0
	_body_scroll.custom_minimum_size.y = minf(body_min_h, maxf(110.0, max_h - head_chrome))
	reset_size()
	var panel_w := maxf(286.0, get_combined_minimum_size().x)
	var panel_h := minf(max_h, get_combined_minimum_size().y)
	offset_right = -18.0
	offset_left = -18.0 - panel_w
	offset_top = 66.0
	offset_bottom = 66.0 + panel_h

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not get_global_rect().has_point(event.position):
			hide()

func _process(_delta: float) -> void:
	if demo == null:
		return
	# Auto-refit top toast width whenever notification text changes
	if demo.toast != null and demo.toast.visible and str(demo.toast.text) != _last_toast_text:
		_last_toast_text = str(demo.toast.text)
		var ui_root: Control = demo.ui_layer.get_child(0)
		if ui_root != null:
			ToastFit.fit(demo, ui_root)
	if visible and ((demo.gallery != null and demo.gallery.panel.visible) or (demo.guide != null and demo.guide.visible())):
		hide()
