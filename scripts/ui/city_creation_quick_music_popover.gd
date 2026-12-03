extends PanelContainer
## Right-click Quick Music Popover ("河湾乐房") on the top-left LiveStaff or top-right MusicFork:
## Effortless 1-click access to Play/Pause/Next/Silence, Auto-Mood, Gain, and 4 contextual suites
## without having to open the full L (City Score) drawer. Mirrors QuickAtmospherePopover.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var _status_label: Label
var _play_btn: Button
var _pause_btn: Button
var _next_btn: Button
var _stop_btn: Button
var _auto_btn: Button
var _gain_btn: Button
var _amb_btn: Button
var _open_all_btn: Button
var _voice_strip: HBoxContainer
var _voice_chips: Dictionary = {}
var _rec_grid: GridContainer
var _rec_buttons: Array[Button] = []
var _rec_indices: Array[int] = []
var _anchor_left := true
var _refresh_age := 0.0
var _active_styles: Dictionary = {}


static func install(owner: Node3D, ui_root: Control) -> Node:
	var pop = load("res://scripts/ui/city_creation_quick_music_popover.gd").new()
	pop.name = "QuickMusicPopover"
	pop.demo = owner
	ui_root.add_child(pop)
	owner.set_meta("quick_music_popover", pop)
	return pop


func _ready() -> void:
	z_index = 152
	add_theme_stylebox_override("panel", UI.panel(12.0))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	offset_left = 18
	offset_right = 342
	offset_top = 66
	offset_bottom = 316
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var title := Label.new()
	title.text = "♪ 河湾乐房"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.apply_title_font(title, 14)
	title.add_theme_color_override("font_color", UI.GREEN)
	head.add_child(title)
	_open_all_btn = _chip("全部28曲 · L", func() -> void:
		hide()
		if demo != null and demo.ledger != null:
			demo.ledger.open_panel())
	_open_all_btn.name = "QuickMusicOpenLedger"
	_open_all_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_open_all_btn.custom_minimum_size = Vector2(82, 24)
	head.add_child(_open_all_btn)
	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(24, 24)
	UI.subtle(close_btn)
	close_btn.pressed.connect(hide)
	head.add_child(close_btn)

	_status_label = Label.new()
	_status_label.name = "QuickMusicStatus"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", UI.MUTED)
	_status_label.text = "当前为自然风声与水声，点下方随时轻启伴奏。"
	col.add_child(_status_label)

	var transport := HBoxContainer.new()
	transport.add_theme_constant_override("separation", 4)
	col.add_child(transport)
	_play_btn = _chip("随城轻奏", func() -> void: var b := _bar(); if b != null: b.start_era_music(); refresh())
	_play_btn.name = "QuickMusicPlay"
	UI.primary(_play_btn)
	transport.add_child(_play_btn)
	_pause_btn = _chip("暂停", func() -> void: var b := _bar(); if b != null: b.toggle_pause(); refresh())
	_pause_btn.name = "QuickMusicPause"
	transport.add_child(_pause_btn)
	_next_btn = _chip("换一曲", func() -> void: var b := _bar(); if b != null: b.next_track(); refresh())
	_next_btn.name = "QuickMusicNext"
	transport.add_child(_next_btn)
	_stop_btn = _chip("留白", func() -> void: var b := _bar(); if b != null: b.stop_music(); refresh())
	_stop_btn.name = "QuickMusicStop"
	transport.add_child(_stop_btn)

	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 4)
	col.add_child(toggles)
	_auto_btn = _chip("随境换曲 · 关", func() -> void: var b := _bar(); if b != null: b.toggle_auto_mood(); refresh())
	_auto_btn.name = "QuickMusicAutoMood"
	toggles.add_child(_auto_btn)
	_gain_btn = _chip("音量·适中", func() -> void: var b := _bar(); if b != null: b.cycle_gain(); refresh())
	_gain_btn.name = "QuickMusicGain"
	toggles.add_child(_gain_btn)
	_amb_btn = _chip("自然声·适中", func() -> void: var b := _bar(); if b != null and b.has_method("cycle_ambience_gain"): b.cycle_ambience_gain(); refresh())
	_amb_btn.name = "QuickMusicAmbience"
	_amb_btn.tooltip_text = "独立调节溪流、林风、鸟鸣与夜虫响度"
	toggles.add_child(_amb_btn)

	_voice_strip = HBoxContainer.new()
	_voice_strip.name = "QuickMusicVoiceStrip"
	_voice_strip.add_theme_constant_override("separation", 6)
	_voice_strip.hide()
	col.add_child(_voice_strip)
	for row: Array in [["background", "底音"], ["body", "庭院"], ["motion", "水岸"], ["detail", "百工"]]:
		var vl := Label.new()
		vl.text = "○ " + str(row[1])
		vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vl.add_theme_font_size_override("font_size", 10)
		vl.add_theme_color_override("font_color", UI.MUTED)
		_voice_strip.add_child(vl)
		_voice_chips[str(row[0])] = {"lbl": vl, "name": str(row[1])}

	var rec_lbl := Label.new()
	rec_lbl.text = "此刻合景推荐"
	rec_lbl.add_theme_font_size_override("font_size", 11)
	rec_lbl.add_theme_color_override("font_color", UI.MUTED)
	col.add_child(rec_lbl)

	_rec_grid = GridContainer.new()
	_rec_grid.name = "QuickMusicRecs"
	_rec_grid.columns = 2
	_rec_grid.add_theme_constant_override("h_separation", 4)
	_rec_grid.add_theme_constant_override("v_separation", 4)
	col.add_child(_rec_grid)
	for i in range(4):
		var slot := i
		var rb := _chip("乐章", func() -> void: _play_rec_slot(slot))
		rb.name = "QuickMusicRec_%d" % i
		_rec_grid.add_child(rb)
		_rec_buttons.append(rb)

	hide()
	visibility_changed.connect(_sync_hud_dodge)
	_bind_triggers.call_deferred()


func _chip(label_text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label_text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 27
	b.add_theme_font_size_override("font_size", 11)
	UI.subtle(b)
	b.pressed.connect(action)
	return b


func _bar() -> Node:
	if demo == null:
		return null
	if demo.has_meta("player_soundtrack_bar"):
		return demo.get_meta("player_soundtrack_bar")
	if demo.ledger != null and demo.ledger.scroll != null and demo.ledger.scroll.get_child_count() > 0:
		return preload("res://scripts/ui/city_creation_soundtrack_bar.gd").ensure(demo, demo.ledger.scroll.get_child(0))
	return null


func _bind_triggers() -> void:
	if demo == null:
		return
	if demo.score_ribbon != null and demo.score_ribbon.staff != null:
		demo.score_ribbon.staff.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				toggle_popover(true)
				get_viewport().set_input_as_handled())
	if demo.sundial_hud != null and demo.sundial_hud.fork != null:
		demo.sundial_hud.fork.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				toggle_popover(false)
				get_viewport().set_input_as_handled())


func toggle_popover(on_left: bool = true) -> void:
	if visible and _anchor_left == on_left:
		hide()
		_sync_hud_dodge()
		return
	_anchor_left = on_left
	var vw := get_viewport_rect().size.x
	var panel_w := 300.0 if vw < 900.0 else 324.0
	if on_left:
		set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		offset_left = 18
		offset_right = 18 + panel_w
		offset_top = 66
		offset_bottom = 316
	else:
		set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		offset_left = -18 - panel_w
		offset_right = -18
		offset_top = 66
		offset_bottom = 316
	var mood_pop: Node = demo.get_meta("mood_popover", null)
	if mood_pop is Control and mood_pop.visible:
		mood_pop.hide()
	show()
	refresh()
	_sync_hud_dodge()

func _sync_hud_dodge() -> void:
	if demo != null and demo.ui_layer != null and demo.ui_layer.get_child_count() > 0:
		preload("res://scripts/ui/city_creation_manuscript_toast.gd").fit(demo, demo.ui_layer.get_child(0))
	if demo != null and demo.intuitive_guidance != null:
		demo.intuitive_guidance.update_guidance(0.0)


func _recommended_indices(bar: Node) -> Array[int]:
	var picks: Array[int] = []
	var ideal := int(bar._ideal_suite_index()) if bar.has_method("_ideal_suite_index") else 0
	if ideal >= 0:
		picks.append(ideal)
	var pool_candidates: Array[int] = [25, 24, 26, 27, 16, 17, 0, 1]
	if demo.light_phase == 0:
		pool_candidates = [25, 24, 0, 16, 20, 22, 18, 15]
	elif demo.light_phase == 1:
		pool_candidates = [26, 23, 13, 21, 8, 9]
	elif demo.light_phase == 2:
		pool_candidates = [27, 17, 1, 19, 14, 11, 6]
	for idx: int in pool_candidates:
		if idx not in picks and idx < bar._crafted_packs.size():
			picks.append(idx)
		if picks.size() >= 4:
			break
	return picks


func _play_rec_slot(slot: int) -> void:
	var bar := _bar()
	if bar == null or slot < 0 or slot >= _rec_indices.size():
		return
	bar.play_crafted(_rec_indices[slot])
	refresh()


func refresh() -> void:
	var bar := _bar()
	if bar == null:
		return
	bar._ensure_catalog()
	var alive := is_instance_valid(bar._conductor)
	var playing := alive and bool(bar._conductor.active)
	_play_btn.visible = not alive and not bool(bar._pending)
	_pause_btn.visible = alive
	_next_btn.visible = alive
	_stop_btn.visible = alive or bool(bar._pending)
	_pause_btn.text = "继续" if alive and bool(bar._conductor.paused) else "暂停"
	if bool(bar._pending):
		_status_label.text = "正在轻唤河湾乐声…"
	elif playing:
		var track_name: String = bar._display_name(str(bar._conductor.prepared.manifest.get("name", "河湾轻奏")))
		if bar._conductor.sequence != null and bool(bar._conductor.sequence.breathing):
			_status_label.text = "曲尾留白 · 溪风轻拂（上一曲：%s）" % track_name
		else:
			var state_tag := "已暂停" if bool(bar._conductor.paused) else ("已静音" if demo.music.muted else "正在轻奏")
			_status_label.text = "%s · 《%s》" % [state_tag, track_name]
	else:
		_status_label.text = "当前为自然风声与水声，点下方随时轻启伴奏。"
	_auto_btn.text = "随境换曲 · 开" if bool(bar.auto_mood) else "随境换曲 · 关"
	_style_active(_auto_btn, bool(bar.auto_mood))
	if _open_all_btn != null and bar._crafted_packs.size() > 0:
		_open_all_btn.text = "全部%d曲 · L" % bar._crafted_packs.size()
	if bar.gain_btn != null:
		_gain_btn.text = str(bar.gain_btn.text)
	if _amb_btn != null and bar.has_method("ambience_label"):
		_amb_btn.text = str(bar.ambience_label())
	if _voice_strip != null:
		_voice_strip.visible = playing and not bool(bar._conductor.paused) and not demo.music.muted
		if _voice_strip.visible:
			for vid: String in _voice_chips:
				var entry: Dictionary = _voice_chips[vid]
				var val := float(bar._conductor.values.get(vid, 0.0))
				var on := val >= 0.06
				var vl: Label = entry.lbl
				vl.text = ("● " if on else "○ ") + str(entry.name)
				vl.add_theme_color_override("font_color", (UI.GREEN if vid == "background" else UI.GOLD) if on else UI.MUTED)
	_rec_indices = _recommended_indices(bar)
	var cur_src := str(bar._conductor.prepared.manifest.get("source_id", "")) if playing else ""
	for i in range(_rec_buttons.size()):
		var btn: Button = _rec_buttons[i]
		if i < _rec_indices.size():
			var idx: int = _rec_indices[i]
			btn.visible = true
			btn.text = bar.short_suite_label(idx) if bar.has_method("short_suite_label") else str(bar._crafted_packs[idx].get("name", "乐章"))
			btn.tooltip_text = bar.suite_tooltip(idx) if bar.has_method("suite_tooltip") else ""
			var active_suite := str(bar._crafted_packs[idx].get("source_id", "")) == cur_src
			_style_active(btn, active_suite)
		else:
			btn.visible = false
	reset_size()


func _style_active(button: Button, active: bool) -> void:
	if _active_styles.get(button) == active:
		return
	_active_styles[button] = active
	if active:
		UI.primary(button)
	else:
		UI.subtle(button)

func _process(delta: float) -> void:
	if visible:
		_refresh_age += delta
		if _refresh_age >= 0.2:
			_refresh_age = 0.0
			refresh()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not get_global_rect().has_point(event.position):
			hide()
