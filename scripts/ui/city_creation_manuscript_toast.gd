extends RefCounted
## Notification sits cleanly in the open top-center slot between ScoreRibbon and Sundial.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

static func fit(demo, root: Control) -> void:
	var toast: Label = demo.toast
	if not toast.has_meta("manuscript"):
		toast.set_meta("manuscript", true)
		toast.autowrap_mode = TextServer.AUTOWRAP_OFF
		toast.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		toast.add_theme_font_size_override("font_size", 13)
		var box := preload("res://scripts/ui/city_creation_tactile_ui_theme.gd").whisper_pill_style(true)
		toast.add_theme_stylebox_override("normal", box)
		toast.add_theme_color_override("font_color", UI.PAPER)
	var roomy := root.size.x >= 960.0
	var scroll_open: bool = demo.journal != null and demo.journal.scrollbook != null and demo.journal.scrollbook.visible
	var top_pop: Control = null
	for key: String in ["mood_popover", "quick_music_popover"]:
		var pop: Variant = demo.get_meta(key, null)
		if pop is Control and pop.visible:
			top_pop = pop
			break
	var left_clear := 322.0 if (not roomy and scroll_open) else 0.0
	var right_clear := 0.0
	if not roomy and top_pop != null:
		var pop_rect := top_pop.get_global_rect()
		if pop_rect.position.x > root.size.x * 0.4:
			right_clear = maxf(0.0, root.size.x - pop_rect.position.x + 12.0)
		else:
			left_clear = maxf(left_clear, pop_rect.end.x + 12.0)
	var avail_w := root.size.x - left_clear - right_clear - 28.0
	var max_w := minf(root.size.x - 500.0, 560.0) if roomy else minf(maxf(160.0, avail_w), 440.0)
	var font: Font = toast.get_theme_font("font")
	if font == null:
		font = toast.get_theme_default_font()
	var text_w := font.get_string_size(toast.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 88.0 if font != null else max_w
	var width := clampf(text_w, minf(220.0, maxf(160.0, max_w)), maxf(160.0, max_w))
	var center_x := (left_clear + (root.size.x - right_clear)) * 0.5
	var center_shift := (center_x - root.size.x * 0.5) if (left_clear > 0.0 or right_clear > 0.0) else 0.0
	toast.offset_left = center_shift - width * 0.5
	toast.offset_right = center_shift + width * 0.5
	var top_y := 19.0 if roomy else 68.0
	toast.offset_top = -root.size.y + top_y
	toast.offset_bottom = toast.offset_top + 36.0
