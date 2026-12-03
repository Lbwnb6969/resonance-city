extends Button
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Tactile = preload("res://scripts/ui/city_creation_tactile_ui_theme.gd")
const Icons = preload("res://scripts/ui/city_creation_vector_icons.gd")

var kind := "journal":
	set(value):
		if kind != value:
			kind = value
			queue_redraw()
var turn := 0.:
	set(value):
		if turn != value:
			turn = value
			queue_redraw()
var pulse := 0.:
	set(value):
		if pulse != value:
			pulse = value
			queue_redraw()
var active := false:
	set(value):
		if active != value:
			active = value
			queue_redraw()
var muted := false:
	set(value):
		if muted != value:
			muted = value
			queue_redraw()
var saved_glow := 0.:
	set(value):
		if saved_glow != value:
			saved_glow = value
			queue_redraw()
var zones: Array[int] = []:
	set(value):
		if zones != value:
			zones = value
			queue_redraw()
var caption := "":
	set(value):
		if caption != value:
			caption = value
			_refresh_tile_shape()
			queue_redraw()
var key_label := "":
	set(value):
		if key_label != value:
			key_label = value
			queue_redraw()
var draw_count := 0
var _hover: Tween
var _primary := false
var _tile_mode := false
var _selection_style: StyleBoxFlat
var _tile_active_style: StyleBoxFlat

func configure(glyph: String, diameter: float = 36.) -> void:
	kind = glyph
	text = ""
	set_meta("vector_seal", true)
	custom_minimum_size = Vector2.ONE * diameter
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_NONE
	_apply_styles(32)
	if not mouse_entered.is_connected(_on_enter):
		mouse_entered.connect(_on_enter)
		mouse_exited.connect(_on_exit)
		resized.connect(_on_resized)
	pivot_offset = size * 0.5
	queue_redraw()

func _apply_styles(radius: int) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, Tactile.seal_style(state, radius))

func _refresh_tile_shape() -> void:
	if _primary:
		return
	var want_tile := not caption.is_empty()
	if want_tile == _tile_mode:
		return
	_tile_mode = want_tile
	if _tile_mode:
		if custom_minimum_size.x < 52.0:
			custom_minimum_size.x = 54.0
		if custom_minimum_size.y < 50.0:
			custom_minimum_size.y = 52.0
		_apply_styles(14)
		_tile_active_style = StyleBoxFlat.new()
		_tile_active_style.bg_color = UI.GREEN
		_tile_active_style.border_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.85)
		_tile_active_style.set_border_width_all(1)
		_tile_active_style.set_corner_radius_all(14)
		_tile_active_style.shadow_color = Color("11241d", 0.16)
		_tile_active_style.shadow_size = 4
		_tile_active_style.shadow_offset = Vector2(0, 2)
	else:
		_apply_styles(32)

func configure_primary() -> void:
	_primary = true
	_tile_mode = false
	custom_minimum_size = Vector2(64, 50)
	for state: String in ["normal", "disabled", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(15)
		if state == "hover":
			style.bg_color = UI.SAGE_TINT
			style.border_color = Color(UI.SAGE_BORDER.r, UI.SAGE_BORDER.g, UI.SAGE_BORDER.b, 0.55)
			style.set_border_width_all(1)
		else:
			style.bg_color = Color.TRANSPARENT
		add_theme_stylebox_override(state, style)
	_selection_style = StyleBoxFlat.new()
	_selection_style.bg_color = UI.GREEN
	_selection_style.border_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.65)
	_selection_style.set_border_width_all(1)
	_selection_style.set_corner_radius_all(15)
	_selection_style.shadow_color = Color("10261e", 0.22)
	_selection_style.shadow_size = 6
	_selection_style.shadow_offset = Vector2(0, 2)

func _on_enter() -> void:
	_float_to(1.04 if (_primary or _tile_mode) else 1.08)

func _on_exit() -> void:
	_float_to(1.0)

func _on_resized() -> void:
	pivot_offset = size * 0.5

func _draw_primary() -> void:
	var selected := active or is_pressed()
	var ink := UI.PAPER if selected else UI.INK
	var accent := Color("e5c176") if selected else UI.GOLD
	if selected:
		draw_style_box(_selection_style, Rect2(Vector2.ZERO, size))
	Icons.draw_icon(self, kind, Vector2(size.x * 0.5, 17.5), 11.5, ink, accent)
	var font := get_theme_default_font()
	if not key_label.is_empty():
		draw_string(font, Vector2(6, 13), key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
	draw_string(font, Vector2(0, 42), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, ink)

func _float_to(value: float) -> void:
	if _hover != null:
		_hover.kill()
	_hover = create_tween()
	_hover.tween_property(self, "scale", Vector2.ONE * value, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _draw() -> void:
	draw_count += 1
	if _primary:
		_draw_primary()
		return
	var selected := is_pressed() or active
	var color := UI.PAPER if selected else UI.INK
	var accent := Color("e5c176") if selected else UI.GOLD
	if muted:
		color = UI.MUTED
	if _tile_mode:
		if selected and _tile_active_style != null:
			draw_style_box(_tile_active_style, Rect2(Vector2.ZERO, size))
		var icon_y := minf(size.y * 0.37, 20.0)
		Icons.draw_icon(self, kind, Vector2(size.x * 0.5, icon_y), 10.5 * (1.0 + pulse * 0.04), color, accent)
		var font := get_theme_default_font()
		var font_size := 11 if size.x >= 52.0 else 10
		var label := caption
		var max_w := size.x - 6.0
		if font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_w:
			while label.length() > 1 and font.get_string_size(label + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_w:
				label = label.left(-1)
			label += "…"
		var text_y := size.y - 8.5
		draw_string(font, Vector2(3.0, text_y), label, HORIZONTAL_ALIGNMENT_CENTER, max_w, font_size, color)
		if not key_label.is_empty():
			draw_string(font, Vector2(5, 10), key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(color, 0.55))
		return
	# Pure circular medallion seal
	if active:
		draw_circle(size * 0.5, minf(size.x, size.y) * 0.48, UI.GREEN)
		draw_arc(size * 0.5, minf(size.x, size.y) * 0.48, 0.0, TAU, 48, Color(UI.GOLD, 0.85), 1.3, true)
	var radius := minf(size.x, size.y) * 0.30
	if kind.begins_with("sundial"):
		for i in range(12):
			var direction := Vector2.from_angle(turn + i * TAU / 12.0)
			draw_line(size * 0.5 + direction * size.x * 0.395, size * 0.5 + direction * size.x * 0.445, Color(UI.GOLD, 0.60), 1.0, true)
	Icons.draw_icon(self, kind, size * 0.5, radius * (1.0 + pulse * 0.045), color, accent)
	if muted:
		draw_line(size * Vector2(0.28, 0.27), size * Vector2(0.72, 0.73), UI.WARM_WARN, 1.8, true)
	if saved_glow > 0.:
		draw_arc(size * 0.5, minf(size.x, size.y) * 0.47, 0.0, TAU, 48, Color(UI.GOLD, saved_glow), 2.0, true)
	for i in range(zones.size()):
		var p := size * 0.5 + Vector2.from_angle(PI * 0.20 + i * 0.20) * size.x * 0.39
		draw_circle(p, 1.45, Color(UI.GOLD, 1.0 if zones[i] > 0 and not muted else 0.22))
