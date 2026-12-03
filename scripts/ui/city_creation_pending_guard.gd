extends RefCounted
## Fine-grained interaction guard during background WorldCompiler preparation.
## Replaces the coarse global _edit_pending lockout so players can freely roam,
## switch tools, inspect/select houses, open Journal (J) or Score Ledger (L),
## and issue non-conflicting edits that preempt stale compilation generations.

const Copy := preload("res://scripts/ui/city_creation_copy.gd")
const UI := preload("res://scripts/ui/valley_ui_theme.gd")

const NON_BLOCKING_TOOLS := [0, 1, 2, 3, 4, 5, 6, 7, 8]


static func can_open_journal(demo: Node3D) -> bool:
	return demo != null and (demo.gallery == null or not demo.gallery.busy)


static func can_open_ledger(demo: Node3D) -> bool:
	return demo != null and (demo.gallery == null or not demo.gallery.busy)


static func can_switch_tool(demo: Node3D) -> bool:
	return demo != null and (demo.gallery == null or not demo.gallery.busy)


static func can_hover(demo: Node3D) -> bool:
	if demo == null or (demo.gallery != null and demo.gallery.busy):
		return false
	if not demo.edit_pending():
		return true
	return int(demo.tool) in NON_BLOCKING_TOOLS


static func can_ray_hit(demo: Node3D) -> bool:
	if demo == null:
		return false
	if not demo.edit_pending():
		return true
	return int(demo.tool) in [0, 1, 3, 4, 5, 6, 7, 8]


static func can_use_terrain_brush(demo: Node3D) -> bool:
	if demo == null or int(demo.tool) != 8 or not demo.ui_layer.visible:
		return false
	return demo.gallery == null or not demo.gallery.busy


static func can_select_house(demo: Node3D, house_id: String) -> bool:
	if demo == null or house_id.is_empty() or demo.state == null:
		return false
	return demo.state._house_index(house_id) >= 0


static func can_start_tool_action(demo: Node3D, tool_id: int) -> Dictionary:
	if demo == null:
		return {"ok": false, "reason": "missing_demo"}
	if demo.gallery != null and demo.gallery.busy:
		return {"ok": false, "reason": "gallery_busy"}
	if not demo.edit_pending():
		return {"ok": true}
	if tool_id in NON_BLOCKING_TOOLS:
		return {"ok": true, "preempt": true}
	return {"ok": false, "reason": "unsupported_pending_tool"}


static func has_unpublished_house_collision(demo: Node3D, house_id: String) -> bool:
	if demo == null or house_id.is_empty() or demo.town == null:
		return false
	return demo.edit_pending() and not demo.town.house_roots.has(house_id)


static func refresh_pending_ui(demo: Node3D) -> void:
	if demo == null:
		return
	if demo._painted_tool != demo.tool:
		var changed: Array = preload("res://scripts/ui/city_creation_overview_navigation.gd").painted_tools(demo)
		for i: int in changed:
			if demo.tool_buttons[i].get_meta("vector_seal", false):
				demo.tool_buttons[i].active = i == demo.tool
				demo.tool_buttons[i].queue_redraw()
			else:
				for visual_state in ["normal", "hover", "pressed"]:
					demo.tool_buttons[i].add_theme_stylebox_override(visual_state, UI.button(visual_state, i == demo.tool))
				demo.tool_buttons[i].add_theme_color_override("font_color", UI.PAPER if i == demo.tool else UI.INK)
		demo._painted_tool = demo.tool
	if demo.hint != null:
		demo.hint.text = Copy.EDIT_PENDING_HINT


static func functional_zones_view(demo: Node3D) -> Dictionary:
	if demo == null or demo.state == null:
		return {"enabled": false, "network_ready": false, "houses": {}, "zones": [], "spaces": []}
	if demo.edit_pending():
		var cached: Dictionary = demo.state.get_meta("functional_zones", {})
		if cached.has("value") and cached.value is Dictionary:
			var view: Dictionary = cached.value.duplicate(false)
			view["network_ready"] = false
			return view
		return {
			"enabled": demo.state.CreationPolicy.is_free(demo.state),
			"network_ready": false,
			"houses": {},
			"zones": [],
			"spaces": [],
		}
	return demo.state.functional_zones()
