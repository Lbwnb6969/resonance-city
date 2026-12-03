extends HBoxContainer
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var uses: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
var _tool := -1
var _text := ""
var _quiet := 0.
const SHORT_HINTS = ["点地筑屋 · 点屋改造", "点墙添露台", "沿地拖出一条小路", "点选拆除 · Shift整栋", "点屋安排烟火", "点地种花 · 拖动成林", "轻划水岸", "沿街圈出街坊", "按住揉出地形"]
var _backdrop: StyleBoxFlat
var _draw_signature: Variant = null

func setup(owner: Node3D, parent: Control) -> void:
	demo = owner
	name = "WhisperKeycapBar"
	parent.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	offset_left = 20
	offset_right = -20
	offset_top = -34
	offset_bottom = -10
	add_theme_constant_override("separation", 8)
	mouse_filter = Control.MOUSE_FILTER_PASS
	var key := Label.new()
	key.text = "左键"
	key.add_theme_font_size_override("font_size", 11)
	key.add_theme_color_override("font_color", UI.INK)
	var style := UI.badge(Color(UI.PAPER, 0.92))
	style.border_color = Color(UI.GOLD, 0.65)
	style.set_corner_radius_all(6)
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	style.content_margin_left = 7
	style.content_margin_right = 7
	key.add_theme_stylebox_override("normal", style)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(key)
	demo.hint.reparent(self)
	demo.hint.custom_minimum_size = Vector2.ZERO
	demo.hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	demo.hint.max_lines_visible = 1
	demo.hint.clip_text = true
	demo.hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	demo.hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	demo.hint.add_theme_font_size_override("font_size", 12)
	demo.hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	demo.hint.add_theme_color_override("font_color", UI.PAPER)
	demo.hint.add_theme_color_override("font_shadow_color", Color("0e1e18", 0.55))
	demo.hint.add_theme_constant_override("shadow_outline_size", 2)
	var navigation := Label.new()
	navigation.text = "WASD 移动 · 滚轮 缩放 · Esc 空手 · J 手记"
	navigation.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	navigation.add_theme_font_size_override("font_size", 11)
	navigation.add_theme_color_override("font_color", Color(UI.PAPER, 0.94))
	navigation.add_theme_color_override("font_shadow_color", Color("0e1e18", 0.55))
	navigation.add_theme_constant_override("shadow_outline_size", 2)
	navigation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(navigation)
	mouse_entered.connect(func() -> void: _quiet = 0.)
	_backdrop = StyleBoxFlat.new()
	_backdrop.bg_color = Color(UI.NIGHT_BG.r, UI.NIGHT_BG.g, UI.NIGHT_BG.b, 0.72)
	_backdrop.border_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.35)
	_backdrop.set_border_width_all(1)
	_backdrop.set_corner_radius_all(10)

func _draw() -> void:
	# Soft translucent pine capsules keep bottom whispers crisp on grass, stone, water and night.
	var key_node := get_child(0) as Control
	var hint_font: Font = demo.hint.get_theme_font("font")
	if hint_font == null:
		hint_font = demo.hint.get_theme_default_font()
	var hint_extent: Vector2 = hint_font.get_string_size(demo.hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, demo.hint.get_theme_font_size("font_size"))
	var left_w := key_node.size.x + 8.0 + minf(hint_extent.x + 12.0, demo.hint.size.x) + 16.0
	draw_style_box(_backdrop, Rect2(Vector2(-6, -1), Vector2(left_w, size.y + 2)))
	var nav := get_child(2) as Label
	var nav_w := maxf(nav.size.x, nav.get_combined_minimum_size().x)
	draw_style_box(_backdrop, Rect2(Vector2(nav.position.x - 10, -1), Vector2(nav_w + 20, size.y + 2)))

func record_action(tool: int) -> void:
	uses[tool] += 1

func _process(delta: float) -> void:
	if demo.tool != _tool or demo.hint.text != _text:
		_tool = demo.tool
		_text = demo.hint.text
		_quiet = 0.
		tooltip_text = _text + "\nAlt 自由落点 · Esc 取消 · Ctrl+Z 撤销"
	var nav := get_child(2) as Label
	var vp_w := get_viewport_rect().size.x
	var compact := vp_w < 960.0
	var sitting: bool = not demo.camera_rig.bench_view.seat_id.is_empty()
	if compact:
		nav.add_theme_font_size_override("font_size", 10)
		nav.text = "F12 留影 · B/Esc 起身" if sitting else ("WASD 步 · B 座 · V 返" if demo.camera_rig.strolling else "WASD · U 赏景 · L 总谱 · J 手记")
	else:
		nav.add_theme_font_size_override("font_size", 11)
		nav.text = "F12 明信片 · U 纯净赏景 · B / Esc 起身" if sitting else ("WASD 缓步 · B 寻座 · F12 明信片 · V 返回" if demo.camera_rig.strolling else "WASD 移动 · B 静坐 · U 赏景 · L 总谱 · J 手记")
	demo.hint.text = "坐下听城 · 右键环顾 · 静听河湾风声与乐章" if sitting else ("点工坊/奇观听独奏 · Esc 结束" if demo.camera_rig.strolling else "独奏中 · Esc 结束 · 右键自由转动" if demo.get_meta("solo_spotlight").active() else preload("res://scripts/ui/city_creation_overview_navigation.gd").HINT if demo.tool < 0 else preload("res://scripts/ui/city_creation_unified_build.gd").hint(demo) if demo.tool == 0 else demo.get_meta("road_tool").hint() if demo.tool == 2 else SHORT_HINTS[demo.tool])
	_text = demo.hint.text
	var changed := [demo.light_phase, _text, size, compact]
	if changed != _draw_signature:
		_draw_signature = changed
		queue_redraw()
	_quiet += delta
	var target := (0.72 if demo.light_phase == 2 else 0.56) if _tool >= 0 and uses[_tool] >= 3 and _quiet > 2. and not get_global_rect().has_point(get_global_mouse_position()) else 0.96
	modulate.a = move_toward(modulate.a, target, delta * 1.8)
