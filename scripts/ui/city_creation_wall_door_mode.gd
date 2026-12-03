extends Node
## Post-build 3D direct-wall door authoring mode.
## Hovering any exposed ground-floor outer wall shows a glowing doorway ghost;
## left-click toggles the door (Shift+left-click sets primary), right-drag orbits freely.
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const Frontage = preload("res://scripts/world/city_creation_frontage.gd")
const DoorAuthoring = preload("res://scripts/world/city_creation_door_authoring.gd")

var demo: Node3D
var active := false
var _ghost_root: Node3D
var _hover: Dictionary = {}
var _last_sig := ""
var _pulse_mats: Array[StandardMaterial3D] = []
var _pulse_t := 0.0
var _rmb_down := false
var _rmb_dragged := false
var _rmb_down_pos := Vector2.ZERO

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/ui/city_creation_wall_door_mode.gd").new()
	node.name = "WallDoorMode"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("wall_door_mode", node)
	return node

func _ready() -> void:
	_ghost_root = Node3D.new()
	_ghost_root.name = "WallDoorGhostRoot"
	demo.add_child(_ghost_root)

func is_active() -> bool:
	return active

func toggle() -> bool:
	if active: stop()
	else: start()
	return active

func start() -> void:
	active = true; _last_sig = ""; _hover.clear(); _rmb_down = false; _rmb_dragged = false
	if demo != null:
		demo.town.clear_preview(); demo.preview_key = ""
		demo._message("点墙设门：左键外墙开关门 · 右键/Shift+左键设主门 · Esc 退出")

func stop() -> void:
	if not active and _hover.is_empty(): return
	active = false; _hover.clear(); _last_sig = ""; _rmb_down = false; _rmb_dragged = false; _clear_ghost()
	if demo != null: demo.preview_key = ""

func _process(delta: float) -> void:
	if not active: return
	if demo == null or not demo.ui_layer.visible or demo.camera_rig.strolling or demo.tool not in [0, 4] or (demo.gallery != null and demo.gallery.panel.visible):
		stop(); return
	if not _pulse_mats.is_empty():
		_pulse_t += delta * 4.2
		var e := 0.42 + 0.18 * sin(_pulse_t)
		for m: StandardMaterial3D in _pulse_mats:
			if is_instance_valid(m): m.emission_energy_multiplier = e

func handle_input(event: InputEvent) -> bool:
	if not active: return false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		stop()
		if demo != null: demo._message("已退出点墙设门模式")
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_rmb_down = true; _rmb_dragged = false; _rmb_down_pos = event.position
			return false
		if _rmb_down:
			_rmb_down = false
			if not _rmb_dragged and event.position.distance_to(_rmb_down_pos) < 6.0:
				demo.orbiting = false
				demo.pointer = event.position
				hover()
				if not _hover.is_empty():
					_apply_wall_action(true)
					return true
		return false
	if event is InputEventMouseMotion and _rmb_down:
		if event.position.distance_to(_rmb_down_pos) >= 6.0:
			_rmb_dragged = true
	return false

func _apply_wall_action(set_primary: bool) -> void:
	if _hover.is_empty(): return
	if demo.edit_pending():
		demo._message("等待上一步完成后再调整门户"); return
	var hid := str(_hover.house_id); var cid := str(_hover.cell_id); var side: Vector2i = _hover.side
	var res: Dictionary = demo.state.set_house_primary_door(hid, cid, side) if set_primary else demo.state.toggle_house_door(hid, cid, side)
	if bool(res.get("ok", false)):
		demo._after_edit(res, "door", true, hid)
		_last_sig = ""; _hover.clear()
	else:
		demo._message(str(res.get("message", _hover.get("reason", "无法调整此墙门户"))))

func handle_unhandled(event: InputEvent) -> bool:
	if not active: return false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		demo.pointer = event.position
		hover()
		if _hover.is_empty(): return true
		_apply_wall_action(event.shift_pressed)
		return true
	return false

func hover() -> bool:
	if not active: return false
	demo.town.clear_preview(); demo.candidate.clear()
	var picked := pick_wall(demo.state, demo._ray_hit(demo.pointer))
	_hover = picked
	if picked.is_empty():
		if _last_sig != "empty": _last_sig = "empty"; _clear_ghost()
		if demo.hint != null: demo.hint.text = "点墙设门：悬停任意一楼裸露外墙 · 左键开门/封门 · 右键/Shift+左键设主门 · Esc 退出"
		return true
	var sig := "%s:%s:%d,%d:%s:%s:%d" % [picked.house_id, picked.cell_id, picked.side.x, picked.side.y, picked.action, picked.valid, int(demo.state.revision)]
	if sig != _last_sig:
		_last_sig = sig; _rebuild_ghost(picked)
	if demo.hint != null:
		if bool(picked.valid):
			var verb := "封堵此门" if str(picked.action) == "remove" else "在此增设出入口"
			demo.hint.text = "%s · 左键%s · 右键/Shift+左键设为主门 · Esc 退出" % [str(picked.label), verb]
		else:
			demo.hint.text = "%s · %s · Esc 退出" % [str(picked.label), str(picked.reason)]
	return true

static func pick_wall(state: RefCounted, hit: Dictionary) -> Dictionary:
	if state == null or hit.is_empty(): return {}
	var body: Object = hit.get("collider")
	var hid := str(hit.get("house_id", body.get_meta("house_id") if body != null and body.has_meta("house_id") else ""))
	var cid := str(hit.get("cell_id", body.get_meta("cell_id") if body != null and body.has_meta("cell_id") else ""))
	if hid.is_empty() or cid.is_empty(): return {}
	var idx: int = state._house_index(hid)
	if idx < 0: return {}
	var house: Dictionary = state.houses[idx]
	var target_cell: Dictionary = {}
	for c: Dictionary in house.cells:
		if str(c.id) == cid: target_cell = c; break
	if target_cell.is_empty() or int(target_cell.level) != 0 or str(target_cell.kind) != "room": return {}
	var base_y := float(house.get("base_y", 0.0))
	var normal: Vector3 = Frame.design_normal(house, Vector3(hit.get("normal", Vector3.ZERO)), target_cell)
	var side := Vector2i.ZERO
	if absf(normal.y) < 0.45 and (absf(normal.x) > 0.1 or absf(normal.z) > 0.1):
		side = Vector2i(1 if normal.x > 0.0 else -1, 0) if absf(normal.x) > absf(normal.z) else Vector2i(0, 1 if normal.z > 0.0 else -1)
	elif hit.has("position"):
		var pos: Vector3 = hit.position
		if pos.y < base_y + 0.55 or (body != null and body.has_meta("porch_detail")):
			var local_p: Vector2 = Frame.cell_inverse(house, target_cell, Vector2(pos.x, pos.z))
			var rel := local_p - (Frame.origin(house) + Vector2(float(target_cell.x), float(target_cell.z)) * 1.8)
			if rel.length() > 0.2:
				side = Vector2i(1 if rel.x > 0.0 else -1, 0) if absf(rel.x) > absf(rel.y) else Vector2i(0, 1 if rel.y > 0.0 else -1)
	return {} if side == Vector2i.ZERO else evaluate_wall(state, hid, cid, side)

static func evaluate_wall(state: RefCounted, house_id: String, cell_id: String, side: Vector2i) -> Dictionary:
	if state == null or not side in DoorAuthoring.SIDES: return {}
	var idx: int = state._house_index(house_id)
	if idx < 0: return {}
	var house: Dictionary = state.houses[idx]
	var cell: Dictionary = {}
	for c: Dictionary in house.cells:
		if str(c.id) == cell_id and int(c.level) == 0 and str(c.kind) == "room": cell = c; break
	if cell.is_empty() or not Frontage.exposed(house, cell, side): return {}
	var outward: Vector2 = Frame.direction(house, Vector2(side), cell)
	var wall_at: Vector2 = Frame.center(house, cell) + outward * 0.9
	var current: Array = state.house_entrances(house_id)
	var matched: Dictionary = {}
	for d: Dictionary in current:
		if str(d.cell_id) == cell_id and d.side == side: matched = d; break
	var is_open := not matched.is_empty()
	var is_passage := bool(matched.get("passage", false))
	var clear := Frontage.approach_clear(house, wall_at, wall_at + outward * 0.62, state.houses)
	var valid := true
	var reason := ""
	if is_passage: valid = false; reason = "穿堂拱门不可封堵"
	elif is_open and current.size() <= 1: valid = false; reason = "建筑至少需保留一扇出入口"
	elif not is_open and not clear: valid = false; reason = "门外紧贴邻屋，无法开门"
	return {
		"house_id": house_id, "cell_id": cell_id, "side": side,
		"label": str(DoorAuthoring.SIDE_NAMES.get(side, "外墙")),
		"wall_at": wall_at, "outward": outward, "base_y": float(house.get("base_y", 0.0)),
		"is_open": is_open, "primary": bool(matched.get("primary", false)),
		"action": "remove" if is_open else "add", "valid": valid, "reason": reason,
	}

func _clear_ghost() -> void:
	_pulse_mats.clear()
	if _ghost_root == null: return
	for c: Node in _ghost_root.get_children():
		_ghost_root.remove_child(c); c.queue_free()

func _rebuild_ghost(info: Dictionary) -> void:
	_clear_ghost()
	if _ghost_root == null or demo == null or demo.town == null: return
	var wall_at: Vector2 = info.wall_at; var outward: Vector2 = info.outward
	var valid: bool = bool(info.valid); var removing: bool = str(info.action) == "remove"
	var anchor := Node3D.new()
	anchor.name = "WallDoorGhostAnchor"
	anchor.position = Vector3(wall_at.x, float(info.base_y), wall_at.y)
	anchor.rotation.y = atan2(outward.x, outward.y)
	_ghost_root.add_child(anchor)

	var col := Color("f5d276") if (valid and not removing) else (Color("f29a63") if valid else Color("e85c4c"))
	var frame_mat := _mat(Color(col.r, col.g, col.b, 0.96), col, 0.50)
	var fill_mat := _mat(Color(col.r, col.g, col.b, 0.30 if valid else 0.24), col, 0.22)
	_pulse_mats.append(frame_mat)

	var r = demo.town; var w := 0.72; var h := 1.22; var z := 0.16
	_no_shadow(r._box(anchor, Vector3(w - 0.06, h - 0.06, 0.04), Vector3(0.0, h * 0.5 + 0.04, z), fill_mat))
	for sx: float in [-0.5, 0.5]:
		_no_shadow(r._box(anchor, Vector3(0.055, h + 0.04, 0.065), Vector3(sx * w, h * 0.5 + 0.04, z + 0.01), frame_mat))
	_no_shadow(r._box(anchor, Vector3(w + 0.10, 0.065, 0.075), Vector3(0.0, h + 0.06, z + 0.01), frame_mat))
	_no_shadow(r._box(anchor, Vector3(w + 0.18, 0.05, 0.14), Vector3(0.0, 0.05, z + 0.04), frame_mat))
	if removing and valid:
		for az: float in [0.68, -0.68]:
			var bar: MeshInstance3D = _no_shadow(r._box(anchor, Vector3(0.05, 0.86, 0.05), Vector3(0.0, 0.65, z + 0.04), frame_mat))
			bar.rotation.z = az
	elif valid:
		_no_shadow(r._box(anchor, Vector3(0.84, 0.025, 0.42), Vector3(0.0, 0.04, z + 0.28), fill_mat))
		var chevron: MeshInstance3D = _no_shadow(r._triangles(anchor, [Vector3(-0.26, 0.07, z + 0.26), Vector3(0.0, 0.07, z + 0.62), Vector3(0.26, 0.07, z + 0.26)], col))
		chevron.material_override = frame_mat

static func _no_shadow(mesh: MeshInstance3D) -> MeshInstance3D:
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh

static func _mat(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true; m.emission = emission; m.emission_energy_multiplier = energy
	return m
