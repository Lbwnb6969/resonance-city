extends RefCounted
## Reuse the gameplay controls; refined floating vellum islands around the selected house.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const CityStages = preload("res://scripts/world/city_creation_city_stages.gd")

var heading: PanelContainer
var left: PanelContainer
var right: PanelContainer
var bottom: PanelContainer
var rotation_hint: Button
var wall_door_btn: Button
var action_island: Control
var colors: PanelContainer
var roles: Array = []
var extra_controls: Array = []
var hole := Rect2()
var house_rect := Rect2()
var _placement_key: Variant = null
var _placed: Dictionary = {}
var placement_ok := true

func paper(parent: Control, child: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.floating_tray(9.0, 6.0, 16))
	parent.add_child(panel)
	child.reparent(panel)
	return panel

func setup(pop: RefCounted) -> void:
	var old: Control = pop.card
	var column: Control = old.get_child(0)
	var title: Control = column.get_child(0)
	var actions: Control = column.get_child(5)
	pop.card = Control.new()
	pop.card.name = "RoofCompassRing"
	pop.card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pop.overlay.add_child(pop.card)
	heading = paper(pop.card, title)
	heading.name = "HouseNameCapsule"
	pop.name_field.custom_minimum_size.x = 166
	pop.tier.add_theme_color_override("font_color", UI.GOLD)
	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 5)
	pop.card.add_child(left_column)
	for button: Button in [pop.architecture_button, pop.style_button, pop.era_button, pop.choir_button]:
		button.reparent(left_column)
		button.custom_minimum_size = Vector2(82, 48)
	left = paper(pop.card, left_column)
	left.name = "StyleWing"
	var right_column := VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 6)
	pop.card.add_child(right_column)
	var palette := GridContainer.new()
	palette.columns = 2
	right_column.add_child(palette)
	palette.add_theme_constant_override("h_separation", 6)
	palette.add_theme_constant_override("v_separation", 6)
	for button: Button in pop.swatches:
		button.reparent(palette)
	pop.expand_button.reparent(right_column)
	pop.expand_button.custom_minimum_size = Vector2(68, 48)
	pop.temperament_button.reparent(right_column)
	right = paper(pop.card, right_column)
	right.name = "PaletteWing"
	for button: Button in pop.role_buttons.values():
		button.reparent(pop.card)
		button.custom_minimum_size = Vector2(54, 52)
		button.size = Vector2(54, 52)
		roles.append(button)
	bottom = paper(pop.card, pop.status)
	bottom.name = "HouseStatusCapsule"
	pop.status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pop.status.clip_text = false
	pop.status.max_lines_visible = 2
	pop.status.custom_minimum_size.x = 296
	pop.status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotation_hint = Button.new()
	rotation_hint.name = "RotationHint"
	rotation_hint.text = "↻ 旋转 · Q/E"
	rotation_hint.tooltip_text = "点击顺时针旋转 90°（也可按 Q/E 旋转，按住 R 自由转向）"
	rotation_hint.focus_mode = Control.FOCUS_NONE
	rotation_hint.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	rotation_hint.add_theme_font_size_override("font_size", 11)
	rotation_hint.add_theme_color_override("font_color", UI.PAPER)
	rotation_hint.add_theme_color_override("font_hover_color", UI.PAPER)
	rotation_hint.add_theme_color_override("font_pressed_color", UI.PAPER)
	var hint_box := StyleBoxFlat.new()
	hint_box.bg_color = Color(UI.NIGHT_BG.r, UI.NIGHT_BG.g, UI.NIGHT_BG.b, 0.80)
	hint_box.border_color = Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.48)
	hint_box.set_border_width_all(1)
	hint_box.set_corner_radius_all(9)
	hint_box.content_margin_left = 9
	hint_box.content_margin_right = 9
	hint_box.content_margin_top = 2
	hint_box.content_margin_bottom = 2
	var hint_hover := hint_box.duplicate()
	hint_hover.bg_color = Color(UI.GREEN.r, UI.GREEN.g, UI.GREEN.b, 0.94)
	hint_hover.border_color = UI.GOLD
	rotation_hint.add_theme_stylebox_override("normal", hint_box)
	rotation_hint.add_theme_stylebox_override("hover", hint_hover)
	rotation_hint.add_theme_stylebox_override("pressed", hint_hover)
	rotation_hint.pressed.connect(func() -> void:
		if not pop.target_house_id.is_empty() and not pop.demo.edit_pending():
			var res: Dictionary = pop.demo.state.rotate_house(pop.target_house_id, PI * 0.5)
			if res.get("ok", false):
				pop.demo._after_edit(res, "room", true, pop.target_house_id))
	actions.reparent(pop.card)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 8)
	rotation_hint.custom_minimum_size = Vector2(92, 36)
	rotation_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(rotation_hint)
	wall_door_btn = Button.new()
	wall_door_btn.name = "RoofWallDoorBtn"
	wall_door_btn.text = "设门"
	wall_door_btn.tooltip_text = "点墙设门：直接在 3D 外墙左键开关门、右键设主门（Esc 退出）"
	wall_door_btn.focus_mode = Control.FOCUS_NONE
	wall_door_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	wall_door_btn.custom_minimum_size = Vector2(62, 36)
	wall_door_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wall_door_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(wall_door_btn)
	wall_door_btn.pressed.connect(func() -> void:
		if pop.demo.has_meta("wall_door_mode"):
			var active: bool = pop.demo.get_meta("wall_door_mode").toggle()
			_sync_wall_door_btn(active)
			if active:
				pop.close())
	actions.add_child(wall_door_btn)
	var copy_btn := Button.new()
	copy_btn.name = "CopyHouseStyleBtn"
	copy_btn.text = "同式筑屋 · I"
	copy_btn.tooltip_text = "取样此屋时代、屋式与配色到筑屋画笔，可直接建造同款房屋（快捷键 I）"
	copy_btn.focus_mode = Control.FOCUS_NONE
	copy_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	copy_btn.custom_minimum_size = Vector2(88, 36)
	copy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	copy_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(copy_btn)
	copy_btn.pressed.connect(func() -> void:
		if pop.demo.has_meta("house_eyedropper"):
			pop.demo.get_meta("house_eyedropper").sample_current())
	actions.add_child(copy_btn)
	action_island = actions
	colors = paper(pop.card, pop.color_panel)
	colors.name = "ColorWingDetails"
	old.hide()
	old.queue_free()
	pop.card.hide()

func project(pop: RefCounted, house: Dictionary) -> Rect2:
	var low := Vector2(INF, INF)
	var high := -low
	for cell: Dictionary in house.cells:
		for dx: float in [-.96, .96]:
			for dz: float in [-.96, .96]:
				for dy: float in [0., 2.8]:
					var world: Vector3 = preload("res://scripts/world/city_creation_house_frame.gd").world3(house, Vector3(float(house.origin[0]) + int(cell.x) * 1.8 + dx, float(house.get("base_y", 0.)) + int(cell.level) * 1.7 + dy, float(house.origin[1]) + int(cell.z) * 1.8 + dz))
					if pop.demo.camera.is_position_behind(world):
						return Rect2()
					var p: Vector2 = pop.demo.camera.unproject_position(world)
					low = low.min(p)
					high = high.max(p)
	return Rect2(low, high - low)

func _sync_wall_door_btn(active: bool) -> void:
	if wall_door_btn == null:
		return
	wall_door_btn.text = "点墙中" if active else "设门"
	if active:
		UI.primary(wall_door_btn)
	else:
		UI.subtle(wall_door_btn)

func follow(pop: RefCounted, house: Dictionary) -> void:
	house_rect = project(pop, house)
	if house_rect.size == Vector2.ZERO:
		pop.card.hide()
		return
	var wall_active: bool = pop.demo.has_meta("wall_door_mode") and bool(pop.demo.get_meta("wall_door_mode").is_active())
	_sync_wall_door_btn(wall_active)
	var viewport: Vector2 = pop.overlay.get_viewport_rect().size
	var compact_view := viewport.y < 640.0 or viewport.x < 900.0
	var pad := Vector2(14.0, 12.0) if compact_view else Vector2(24.0, 20.0)
	var min_clear := Vector2(128.0, 108.0) if compact_view else Vector2(180.0, 180.0)
	var max_clear := Vector2(maxf(min_clear.x, viewport.x - 240.0), maxf(min_clear.y, viewport.y - 290.0)) if compact_view else Vector2(maxf(min_clear.x, viewport.x - 220.0), maxf(min_clear.y, viewport.y - 260.0))
	var clear_size := (house_rect.size + pad).max(min_clear).min(max_clear)
	var top_pad := 112.0 if compact_view else 150.0
	var width := maxf(380.0 if compact_view else 436.0, clear_size.x + (186.0 if compact_view else 210.0))
	var dimensions := Vector2(width, clear_size.y + (206.0 if compact_view else 252.0))
	var origin := house_rect.get_center() - Vector2(width * .5, top_pad + clear_size.y * .5)
	origin.x = clampf(origin.x, 10., maxf(10., viewport.x - width - 10.))
	origin.y = clampf(origin.y, 68., maxf(68., viewport.y - dimensions.y - 118.))
	pop.card.position = origin
	pop.card.size = dimensions
	hole = Rect2(Vector2((width - clear_size.x) * .5, top_pad), clear_size)
	heading.position = Vector2((width - 260.) * .5, 0.)
	heading.size = Vector2(260, 40)
	var radius := maxf(176.0 if compact_view else 200.0, clear_size.x * .5 + 32.)
	for i in range(roles.size()):
		var angle := lerpf(PI * 1.12, PI * 1.88, float(i) / maxi(1, roles.size() - 1))
		roles[i].position = Vector2(width * .5 + cos(angle) * radius - 27., top_pad + sin(angle) * (50.0 if compact_view else 65.0) - 26.)
	left.position = Vector2(0., hole.position.y + maxf(0., (clear_size.y - 110.) * .5))
	left.size = Vector2(100, 110)
	right.position = Vector2(width - 92., hole.position.y + maxf(0., (clear_size.y - 118.) * .5))
	right.size = Vector2(92, 118)
	var bottom_w := minf(324.0, maxf(240.0, viewport.x - 32.0))
	pop.status.custom_minimum_size.x = bottom_w - 28.0
	bottom.reset_size()
	var bottom_h := maxf(34., bottom.get_combined_minimum_size().y)
	bottom.position = Vector2((width - bottom_w) * .5, hole.end.y + (8.0 if compact_view else 12.0))
	bottom.size = Vector2(bottom_w, bottom_h)
	action_island.size = action_island.get_combined_minimum_size()
	action_island.position = Vector2((width - action_island.size.x) * .5, hole.end.y + (14.0 if compact_view else 20.0) + bottom_h)
	colors.visible = pop.color_panel.visible and pop.inspector == null
	if colors.visible:
		colors.size = Vector2(300, 96)
		colors.position = Vector2(clampf(origin.x + width + 6., 10., viewport.x - 310.) - origin.x, clampf(origin.y + hole.end.y + 10., 70., viewport.y - colors.size.y - 122.) - origin.y)
	var neighbors: Array = []
	var reserved: Array = []
	var at := Vector2(house.origin[0], house.origin[1])
	for other: Dictionary in pop.demo.state.houses:
		if other.get("id", "") == house.get("id", "") or at.distance_to(Vector2(other.origin[0], other.origin[1])) > 6.:
			continue
		var rect := project(pop, other)
		if rect.size != Vector2.ZERO:
			neighbors.append(rect)
	if pop.demo.has_meta("inspiration_draft"):
		var badge: Control = pop.demo.get_meta("inspiration_draft").badge
		if badge.visible:
			reserved.append(badge.get_global_rect())
		if pop.demo.journal.scrollbook.visible:
			reserved.append(pop.demo.journal.scrollbook.get_global_rect())
		var dock: RefCounted = pop.demo.tactile_dock
		if dock.tray != null and dock.tray.is_visible_in_tree():
			reserved.append(dock.tray.get_global_rect())
		elif dock.bubble_rows.is_visible_in_tree():
			reserved.append(dock.bubble_rows.get_global_rect())
		if dock.nature_tray != null and dock.nature_tray.is_visible_in_tree():
			reserved.append(dock.nature_tray.get_global_rect())
		elif dock.nature_row.is_visible_in_tree():
			reserved.append(dock.nature_row.get_global_rect())
	var islands := controls()
	var key := [house_rect, viewport, neighbors, reserved, colors.visible, pop.card.scale, islands.map(func(item: Control) -> Array: return [item.get_instance_id(), item.size])]
	if key != _placement_key:
		var details_open := extra_controls.any(func(item: Control) -> bool: return item.is_visible_in_tree())
		placement_ok = preload("res://scripts/ui/city_creation_ring_placement.gd").fit(islands, house_rect, Rect2(Vector2(10, 70), viewport - Vector2(20, 192)), neighbors, reserved, heading if details_open else null)
		_placement_key = key
		_placed.clear()
		for item: Control in islands:
			_placed[item.get_instance_id()] = item.global_position
	else:
		for item: Control in islands:
			item.global_position = _placed[item.get_instance_id()]
	var bounds := house_rect
	for item: Control in islands:
		bounds = bounds.merge(item.get_global_rect())
	var positions: Array = islands.map(func(item: Control) -> Vector2: return item.global_position)
	pop.card.global_position = bounds.position
	pop.card.size = bounds.size
	for i in range(islands.size()):
		islands[i].global_position = positions[i]
	hole = Rect2(house_rect.get_center() - clear_size * .5 - pop.card.global_position, clear_size)
	pop._last_position = pop.card.position

func controls() -> Array:
	return ([heading, left, right, bottom, action_island] + roles + extra_controls + ([colors] if colors.visible else [])).filter(func(item: Control) -> bool: return item.is_visible_in_tree())

func _boost_tags(pop: RefCounted, house: Dictionary) -> PackedStringArray:
	var tags: PackedStringArray = []
	var hid := str(house.id)
	var net: RefCounted = pop.demo.life._network if pop.demo.life != null else null
	var sc := CityStages.evaluate_building_scale(pop.demo.state, hid, net)
	if not sc.is_empty() and str(sc.get("tier", "cottage")) != "cottage":
		var lbl := str(sc.get("tier_label", "大宅"))
		tags.append("%s满载" % lbl if bool(sc.get("access_satisfied", true)) else "%s门户略窄" % lbl)
	if pop.demo.life != null and pop.demo.life.social != null:
		var orig: Array = house.origin
		var vmult: float = pop.demo.life.social.building_vitality_multiplier(Vector2(float(orig[0]), float(orig[1])), pop.demo.life.time)
		if vmult > 1.01:
			tags.append("✦ 街坊合鸣提效 +%d%%" % roundi((vmult - 1.0) * 100.0))
	return tags

func status_caption(pop: RefCounted, house: Dictionary) -> String:
	var role := str(house.get("role", "residential"))
	var level: int = pop.demo.state.level_tier(str(house.id))
	var family = preload("res://scripts/world/city_creation_prototype_resonance.gd")
	var key: String = family.prototype(pop.demo.state, house)
	var caption: String = family.family_caption(key) if not key.is_empty() else str(pop.ROLE_LABELS.get(role, "街坊"))
	var boosts := _boost_tags(pop, house)
	var boost_tail := (" · " + " · ".join(boosts)) if not boosts.is_empty() else ""
	if pop.demo.state.CreationPolicy.is_free(pop.demo.state) or role != "residential":
		var step := preload("res://scripts/ui/city_creation_business_step.gd").describe(pop.demo, str(house.id))
		if not step.text.is_empty():
			pop.status.tooltip_text = step.text + ("\n" + " · ".join(boosts) if not boosts.is_empty() else "")
			return step.text.replace("\n", " · ") + boost_tail
	if role == "residential":
		return "%s · %s%s" % [caption, "✦".repeat(level), boost_tail]
	var civic := preload("res://scripts/world/city_creation_civic_supply.gd").status(pop.demo.state, str(house.id))
	pop.status.tooltip_text = "品质 %d · %s%s\n供需详见L工坊手记；Q/E每次90°，R拖动自由转向。" % [level, "门路相连" if pop.demo.life.house_connected(str(house.id)) else "等待接路", ("\n" + " · ".join(boosts)) if not boosts.is_empty() else ""]
	return preload("res://scripts/ui/city_creation_tactile_ui_theme.gd").format_compass_supply_capsule(role, civic, caption) + boost_tail
