extends Node
## Quick Eyedropper (I key): sample hovered or selected house's era/prototype/style/palette onto the active brush.
const Brush = preload("res://scripts/world/city_creation_build_brush.gd")

var demo: Node3D

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/ui/city_creation_eyedropper.gd").new()
	node.name = "HouseEyedropper"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("house_eyedropper", node)
	return node

func _target_house_id() -> String:
	var hovered: Dictionary = demo.hovered
	var hid := str(hovered.get("house_id", ""))
	if hid.is_empty():
		var col: Object = hovered.get("collider")
		if col != null and col.has_meta("house_id"):
			hid = str(col.get_meta("house_id"))
	if hid.is_empty() and demo.spatial_popover != null and demo.spatial_popover.card.visible:
		hid = str(demo.spatial_popover.target_house_id)
	if hid.is_empty():
		hid = str(demo.selected_house)
	return hid

func sample_current() -> bool:
	if demo.edit_pending() or (demo.gallery != null and demo.gallery.busy):
		return false
	var hid := _target_house_id()
	if hid.is_empty():
		demo._message("将指针停在任意房屋上按 I，即可取样其风貌与配色")
		return false
	var idx: int = demo.state._house_index(hid)
	if idx < 0:
		return false
	var house_name := str(demo.state.houses[idx].get("name", "此屋"))
	var result: Dictionary = Brush.sample(demo.state, hid)
	if not result.get("ok", false):
		demo._message(str(result.get("message", "未能取样此屋外观")))
		return false
	if demo.spatial_popover != null and demo.spatial_popover.card.visible:
		demo.spatial_popover.close()
	demo.select_tool(0)
	demo.house_module_mode = false
	demo.preview_key = ""
	if demo.tactile_dock != null:
		demo.tactile_dock.active_tool = -1
		demo.tactile_dock.refresh()
	if demo.score_ribbon != null and demo.score_ribbon.has_method("receive_juice"):
		demo.score_ribbon.receive_juice("sample")
	if demo.music != null and demo.music.has_method("play_edit"):
		demo.music.play_edit("paint")
	var choice := Brush.current(demo.state)
	var era_id := str(choice.get("era", "pastoral"))
	var era_short := str({"pastoral": "古典", "renaissance": "文艺", "clockwork": "蒸汽", "modern_eco": "生态"}.get(era_id, era_id))
	var proto_id := str(choice.get("prototype", ""))
	var style_id := str(choice.get("appearance", {}).get("style", "classic"))
	var style_names := {"classic": "灰泥", "timber": "木构", "stone": "石砌", "round_tower": "圆塔"}
	var form_label := Brush.Architecture.label(proto_id) if not proto_id.is_empty() else str(style_names.get(style_id, style_id))
	demo._message("已取样「%s」· %s · %s · 可直接落笔筑屋" % [house_name, era_short, form_label])
	return true

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_I or event.ctrl_pressed or event.alt_pressed or event.shift_pressed:
		return
	if demo.get_viewport().gui_get_focus_owner() is LineEdit or demo.get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if demo.camera_rig.strolling or demo.gallery.panel.visible or demo.guide.visible():
		return
	if demo.has_meta("scenic_mode") and bool(demo.get_meta("scenic_mode").active):
		return
	sample_current()
	get_viewport().set_input_as_handled()
