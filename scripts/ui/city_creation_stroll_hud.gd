extends PanelContainer
## Warm Atelier floating control pill shown during Street Stroll (V) or Bench Sitting (B).
## Displays live mode & active soundtrack suite, plus one-click Seat Switch / Music / Postcard / Exit.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var _label: Label
var _seat_btn: Button
var _hidden_whisper := false
var _last_sig: Array = []

static func install(owner: Node3D, ui_root: Control) -> Node:
	var bar = load("res://scripts/ui/city_creation_stroll_hud.gd").new()
	bar.name = "StrollListeningPill"
	bar.demo = owner
	ui_root.add_child(bar)
	owner.set_meta("stroll_hud", bar)
	return bar

func _ready() -> void:
	z_index = 140
	add_theme_stylebox_override("panel", preload("res://scripts/ui/city_creation_tactile_ui_theme.gd").whisper_pill_style(true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	_label = Label.new()
	_label.name = "StrollModeLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", UI.PAPER)
	row.add_child(_label)
	_seat_btn = _pill_btn("换一处", "换到附近另一处长椅或亲水石阶静坐", func() -> void:
		if demo != null and demo.camera_rig != null:
			demo.camera_rig.bench_view.next_seat(demo))
	_seat_btn.name = "StrollNextSeatBtn"
	row.add_child(_seat_btn)
	var music_btn := _pill_btn("♪ 伴奏", "打开城市总谱与 12 套伴奏（L）", func() -> void:
		if demo != null and demo.ledger != null:
			demo.ledger.open_panel())
	music_btn.name = "StrollMusicBtn"
	row.add_child(music_btn)
	var photo_btn := _pill_btn("留影", "拍摄河湾明信片（F12）", func() -> void:
		if demo != null and demo.camera_rig != null:
			demo.camera_rig.capture(demo))
	photo_btn.name = "StrollPhotoBtn"
	row.add_child(photo_btn)
	var exit_btn := _pill_btn("×", "回到俯瞰视角（V / Esc）", _exit_mode)
	exit_btn.name = "StrollExitBtn"
	exit_btn.custom_minimum_size = Vector2(28, 26)
	row.add_child(exit_btn)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -280
	offset_right = 280
	offset_top = -54
	offset_bottom = -14
	hide()

func _pill_btn(glyph: String, tip: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(46, 26)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", Color(0.99, 0.97, 0.92, 0.96))
	btn.add_theme_color_override("font_hover_color", Color(0.99, 0.90, 0.62, 1.0))
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0.98, 0.95, 0.88, 0.18)
	flat.set_corner_radius_all(12)
	flat.content_margin_left = 8
	flat.content_margin_right = 8
	flat.content_margin_top = 2
	flat.content_margin_bottom = 2
	var hover := flat.duplicate()
	hover.bg_color = Color(0.98, 0.95, 0.88, 0.30)
	btn.add_theme_stylebox_override("normal", flat)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.pressed.connect(action)
	return btn

func _exit_mode() -> void:
	if demo == null or demo.camera_rig == null:
		return
	if not demo.camera_rig.bench_view.seat_id.is_empty():
		demo.camera_rig.bench_view.leave(demo)
	elif demo.camera_rig.strolling:
		demo.camera_rig.toggle(demo)

func _active_suite_title() -> String:
	if demo == null or demo.music == null:
		return ""
	var gm: Node = demo.music.get_node_or_null("GameMusicPlayer")
	if gm != null and bool(gm.active):
		return str(gm.prepared.manifest.get("name", "")).get_slice(" · ", 0).strip_edges()
	return ""

func _process(_delta: float) -> void:
	if demo == null or demo.camera_rig == null:
		return
	var seated: bool = not demo.camera_rig.bench_view.seat_id.is_empty()
	var strolling: bool = bool(demo.camera_rig.strolling)
	var scenic: Node = demo.get_meta("scenic_mode") if demo.has_meta("scenic_mode") else null
	var scenic_on: bool = scenic != null and bool(scenic.get("active"))
	var modal_open: bool = (demo.gallery != null and demo.gallery.panel.visible) or (demo.guide != null and demo.guide.visible())
	var should_show := (seated or strolling) and not scenic_on and not modal_open
	var ui_root: Control = demo.ui_layer.get_child(0)
	var whisper: Control = ui_root.get_node_or_null("WhisperKeycapBar")
	if should_show != visible:
		visible = should_show
		if should_show:
			_hidden_whisper = whisper != null and whisper.visible
			if _hidden_whisper:
				whisper.hide()
		else:
			if _hidden_whisper and whisper != null:
				whisper.show()
			_hidden_whisper = false
	if not visible:
		return
	if whisper != null and whisper.visible:
		whisper.hide()
	var suite := _active_suite_title()
	var sig := [seated, strolling, suite]
	if sig != _last_sig:
		_last_sig = sig
		var base := "✦ 静坐听城 · 右键环顾" if seated else "✦ 街头漫步 · WASD 缓行"
		_label.text = base + (" · ♪ " + suite if not suite.is_empty() else "")
		_seat_btn.visible = seated
