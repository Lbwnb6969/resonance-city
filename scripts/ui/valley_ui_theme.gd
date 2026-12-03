extends RefCounted
## Unified visual design system: Warm Ivory Vellum x Deep Botanical Emerald x Antique Brass Gold.
## Editorial serif headings paired with crisp humanist sans body typography.
const INK := Color("22312a")
const MUTED := Color("626f64")
const PAPER := Color("fbf6ea")
const CARD := Color("f2ead7")
const INSET := Color("fffdf8")
const BORDER := Color("d5c7ab")
const BORDER_SOFT := Color("e6dac2")
const GREEN := Color("2e5648")
const GREEN_SOFT := Color("43705f")
const GOLD := Color("c49b52")
const WARM_WARN := Color("b05542")
const NIGHT_BG := Color("1b2a24")
const SAGE_TINT := Color("e5efe7")
const SAGE_BORDER := Color("9bb3a5")

static var _body_font_cache: Font
static var _title_font_cache: Font

static func body_font() -> Font:
	if _body_font_cache != null:
		return _body_font_cache
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Noto Sans SC",
		"Source Han Sans SC",
		"MiSans",
		"PingFang SC",
		"Microsoft YaHei UI",
		"Microsoft YaHei",
		"Segoe UI",
	])
	font.antialiasing = TextServer.FONT_ANTIALIASING_LCD
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	font.multichannel_signed_distance_field = false
	_body_font_cache = font
	return font

static func title_font() -> Font:
	if _title_font_cache != null:
		return _title_font_cache
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Noto Serif SC",
		"Source Han Serif SC",
		"STSong",
		"Songti SC",
		"Georgia",
		"SimSun",
	])
	font.font_weight = 600
	font.antialiasing = TextServer.FONT_ANTIALIASING_LCD
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_title_font_cache = font
	return font

static func apply_title_font(target: Control, font_size: int = 0) -> void:
	if target == null:
		return
	target.add_theme_font_override("font", title_font())
	if font_size > 0:
		target.add_theme_font_size_override("font_size", font_size)

static func panel(padding: float = 20.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.96)
	style.border_color = BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.shadow_color = Color("11241d", 0.20)
	style.shadow_size = 18
	style.shadow_offset = Vector2(0, 7)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style

static func floating_tray(padding_h: float = 12.0, padding_v: float = 8.0, radius: int = 20) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.94)
	style.border_color = Color(BORDER.r, BORDER.g, BORDER.b, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color("11241d", 0.22)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 5)
	style.content_margin_left = padding_h
	style.content_margin_right = padding_h
	style.content_margin_top = padding_v
	style.content_margin_bottom = padding_v
	return style

static func folio_drawer(padding: float = 14.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.96)
	style.border_color = BORDER
	style.border_width_left = 4
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 0
	style.corner_radius_bottom_left = 0
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_right = 18
	style.shadow_color = Color("11241d", 0.22)
	style.shadow_size = 16
	style.shadow_offset = Vector2(4, 4)
	style.content_margin_left = padding + 2.0
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style

static func card(padding: float = 12.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = CARD
	style.border_color = BORDER_SOFT
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.shadow_color = Color("162a22", 0.07)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style

static func inset(padding_h: float = 12.0, padding_v: float = 8.0, focused: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = INSET
	style.border_color = GOLD if focused else BORDER
	style.set_border_width_all(2 if focused else 1)
	style.set_corner_radius_all(10)
	style.content_margin_left = padding_h
	style.content_margin_right = padding_h
	style.content_margin_top = padding_v
	style.content_margin_bottom = padding_v
	return style

static func badge(bg: Color = SAGE_TINT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = Color(SAGE_BORDER.r, SAGE_BORDER.g, SAGE_BORDER.b, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style

static func toast_style(padding: float = 12.0) -> StyleBoxFlat:
	var style := panel(padding)
	style.bg_color = Color(NIGHT_BG.r, NIGHT_BG.g, NIGHT_BG.b, 0.94)
	style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.85)
	style.set_corner_radius_all(18)
	style.shadow_size = 12
	return style

static func button(state: String, primary_mode: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if primary_mode:
		style.bg_color = GREEN_SOFT if state == "hover" else GREEN.darkened(0.14) if state == "pressed" else GREEN
		if state == "disabled":
			style.bg_color = Color("cfd8d0")
		style.border_color = GOLD if state in ["focus", "hover"] else GREEN.darkened(0.08)
		if state == "disabled":
			style.border_color = Color("c2ccc4")
	else:
		style.bg_color = SAGE_TINT if state == "hover" else Color("d6e5da") if state == "pressed" else INSET
		if state == "disabled":
			style.bg_color = Color("ede7d8")
		style.border_color = GOLD if state == "focus" else SAGE_BORDER if state in ["hover", "pressed"] else BORDER
		if state == "disabled":
			style.border_color = BORDER_SOFT
	style.set_border_width_all(2 if state == "focus" else 1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

static func subtle_button(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SAGE_TINT if state == "hover" else Color("d6e5da") if state == "pressed" else Color(CARD.r, CARD.g, CARD.b, 0.72)
	if state == "disabled":
		style.bg_color = Color(CARD.r, CARD.g, CARD.b, 0.40)
	style.border_color = GOLD if state == "focus" else SAGE_BORDER if state == "hover" else Color(BORDER.r, BORDER.g, BORDER.b, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

static func segmented_tab(selected: bool, hovered: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if selected:
		style.bg_color = GREEN_SOFT if hovered else GREEN
		style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.55)
	else:
		style.bg_color = SAGE_TINT if hovered else Color(INSET.r, INSET.g, INSET.b, 0.65)
		style.border_color = SAGE_BORDER if hovered else BORDER_SOFT
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

static func progress_bg() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e3dbc8")
	style.border_color = BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	return style

static func progress_fill() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = GREEN_SOFT
	style.border_color = GOLD
	style.border_width_right = 1
	style.set_corner_radius_all(5)
	return style

static func scroll_track() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e7dfc9", 0.45)
	style.set_corner_radius_all(4)
	style.content_margin_left = 3
	style.content_margin_right = 3
	return style

static func scroll_grabber(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = GREEN if state == "pressed" else GREEN_SOFT if state == "hover" else Color("9db0a4")
	style.set_corner_radius_all(4)
	style.content_margin_left = 3
	style.content_margin_right = 3
	return style

static func slider_rail() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("dfd6c1")
	style.set_corner_radius_all(4)
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style

static func slider_fill() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = GREEN_SOFT
	style.set_corner_radius_all(4)
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style

static func separator_line() -> StyleBoxLine:
	var line := StyleBoxLine.new()
	line.color = BORDER_SOFT
	line.thickness = 1
	line.content_margin_top = 3
	line.content_margin_bottom = 3
	return line

static func make_theme() -> Theme:
	var result := Theme.new()
	result.default_font = body_font()
	result.default_font_size = 14
	for control_type: String in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			result.set_stylebox(state, control_type, button(state))
		result.set_stylebox("hover_pressed", control_type, button("pressed"))
		for color_key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			result.set_color(color_key, control_type, INK)
		result.set_color("font_disabled_color", control_type, Color("939c94"))
		result.set_constant("outline_size", control_type, 0)
	result.set_color("font_color", "Label", INK)
	result.set_color("default_color", "RichTextLabel", INK)
	# LineEdit
	result.set_stylebox("normal", "LineEdit", inset(12, 8, false))
	result.set_stylebox("focus", "LineEdit", inset(12, 8, true))
	result.set_stylebox("read_only", "LineEdit", button("disabled"))
	result.set_color("font_color", "LineEdit", INK)
	result.set_color("font_uneditable_color", "LineEdit", MUTED)
	result.set_color("font_placeholder_color", "LineEdit", Color("8a9389"))
	result.set_color("caret_color", "LineEdit", GREEN)
	result.set_color("selection_color", "LineEdit", Color(GOLD.r, GOLD.g, GOLD.b, 0.35))
	# ProgressBar & HSlider
	result.set_stylebox("background", "ProgressBar", progress_bg())
	result.set_stylebox("fill", "ProgressBar", progress_fill())
	result.set_color("font_color", "ProgressBar", INK)
	result.set_stylebox("slider", "HSlider", slider_rail())
	result.set_stylebox("grabber_area", "HSlider", slider_fill())
	result.set_stylebox("grabber_area_highlight", "HSlider", slider_fill())
	# PopupMenu (for OptionButton dropdowns)
	var popup_bg := panel(8)
	popup_bg.set_corner_radius_all(12)
	result.set_stylebox("panel", "PopupMenu", popup_bg)
	var popup_hover := button("hover")
	popup_hover.set_corner_radius_all(8)
	result.set_stylebox("hover", "PopupMenu", popup_hover)
	result.set_stylebox("separator", "PopupMenu", separator_line())
	result.set_color("font_color", "PopupMenu", INK)
	result.set_color("font_hover_color", "PopupMenu", INK)
	result.set_color("font_disabled_color", "PopupMenu", Color("939c94"))
	result.set_constant("v_separation", "PopupMenu", 6)
	# ScrollBars
	for bar_type: String in ["VScrollBar", "HScrollBar"]:
		result.set_stylebox("scroll", bar_type, scroll_track())
		result.set_stylebox("scroll_focus", bar_type, scroll_track())
		result.set_stylebox("grabber", bar_type, scroll_grabber("normal"))
		result.set_stylebox("grabber_highlight", bar_type, scroll_grabber("hover"))
		result.set_stylebox("grabber_pressed", bar_type, scroll_grabber("pressed"))
	# Separators
	result.set_stylebox("separator", "HSeparator", separator_line())
	result.set_stylebox("separator", "VSeparator", separator_line())
	# TabBar
	result.set_stylebox("tab_selected", "TabBar", segmented_tab(true))
	result.set_stylebox("tab_unselected", "TabBar", segmented_tab(false))
	result.set_stylebox("tab_hovered", "TabBar", segmented_tab(false, true))
	result.set_stylebox("tab_disabled", "TabBar", button("disabled"))
	result.set_color("font_selected_color", "TabBar", PAPER)
	result.set_color("font_unselected_color", "TabBar", INK)
	result.set_color("font_hovered_color", "TabBar", INK)
	result.set_color("font_disabled_color", "TabBar", Color("939c94"))
	# Tooltips
	var tip_box := panel(10)
	tip_box.set_corner_radius_all(10)
	tip_box.bg_color = Color(NIGHT_BG.r, NIGHT_BG.g, NIGHT_BG.b, 0.95)
	tip_box.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.78)
	tip_box.shadow_size = 10
	result.set_stylebox("panel", "TooltipPanel", tip_box)
	result.set_color("font_color", "TooltipLabel", PAPER)
	return result

static func primary(target: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		target.add_theme_stylebox_override(state, button(state, true))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(state, PAPER)
	target.add_theme_color_override("font_disabled_color", Color("809184"))

static func subtle(target: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		target.add_theme_stylebox_override(state, subtle_button(state))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(state, INK)
	target.add_theme_color_override("font_disabled_color", Color("939c94"))
