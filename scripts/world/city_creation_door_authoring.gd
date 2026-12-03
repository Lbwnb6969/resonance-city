extends RefCounted
## Authorable building entrances:
## - Pre-build orientation recommendation / player-chosen yaw before placement
## - Post-build adding, removing, and primary-door selection on any exposed ground wall
## - Multi-entrance support with full Undo/Redo and Schema 1~47 backward compatibility
##   (houses without manual door edits omit `custom_doors` completely)

const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const SIDES: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
const SIDE_NAMES := {
	Vector2i(0, 1): "南墙",
	Vector2i(1, 0): "东墙",
	Vector2i(-1, 0): "西墙",
	Vector2i(0, -1): "北墙",
}

static func custom_record(house: Dictionary, cell_id: String, side: Vector2i) -> Dictionary:
	var list: Variant = house.get("custom_doors", [])
	if not list is Array:
		return {}
	for row: Variant in list:
		if not row is Dictionary:
			continue
		var s: Variant = row.get("side", [])
		if str(row.get("cell_id", "")) == cell_id and s is Array and s.size() == 2 and int(s[0]) == side.x and int(s[1]) == side.y:
			return row
	return {}

static func validate_custom_doors(house: Dictionary) -> bool:
	if not house.has("custom_doors"):
		return true
	var list: Variant = house.custom_doors
	if not list is Array or list.size() > 32:
		return false
	var cell_ids := {}
	for c: Variant in house.get("cells", []):
		if c is Dictionary:
			cell_ids[str(c.get("id", ""))] = true
	var seen := {}
	for row: Variant in list:
		if not row is Dictionary:
			return false
		var cid := str(row.get("cell_id", ""))
		var s: Variant = row.get("side", null)
		if not cell_ids.has(cid) or not s is Array or s.size() != 2:
			return false
		var sv := Vector2i(int(s[0]), int(s[1]))
		if not sv in SIDES:
			return false
		if not row.get("open", true) is bool or not row.get("primary", false) is bool:
			return false
		var k := "%s:%d,%d" % [cid, sv.x, sv.y]
		if seen.has(k):
			return false
		seen[k] = true
	return true

static func _upsert_record(house: Dictionary, cell_id: String, side: Vector2i, open_val: bool, primary_val: bool) -> void:
	var list: Array = house.get("custom_doors", []).duplicate(true)
	var updated := false
	for i in range(list.size()):
		var row: Dictionary = list[i]
		var s: Array = row.get("side", [0, 0])
		if str(row.get("cell_id", "")) == cell_id and int(s[0]) == side.x and int(s[1]) == side.y:
			list[i] = {"cell_id": cell_id, "side": [side.x, side.y], "open": open_val, "primary": primary_val}
			updated = true
			break
	if not updated:
		list.append({"cell_id": cell_id, "side": [side.x, side.y], "open": open_val, "primary": primary_val})
	if primary_val:
		for i in range(list.size()):
			var row: Dictionary = list[i]
			var s: Array = row.get("side", [0, 0])
			if not (str(row.get("cell_id", "")) == cell_id and int(s[0]) == side.x and int(s[1]) == side.y):
				row["primary"] = false
	house["custom_doors"] = list

static func toggle_door(state: RefCounted, house_id: String, cell_id: String, side: Vector2i) -> Dictionary:
	var idx: int = state._house_index(house_id)
	if idx < 0:
		return state._fail("房屋不存在")
	if not side in SIDES:
		return state._fail("无效的墙面方向")
	var house: Dictionary = state.houses[idx]
	var target_cell: Dictionary = {}
	for c: Dictionary in house.cells:
		if str(c.id) == cell_id and int(c.level) == 0 and str(c.kind) == "room":
			target_cell = c
			break
	if target_cell.is_empty():
		return state._fail("仅一楼房间外墙可设门")
	if not state.Frontage.exposed(house, target_cell, side):
		return state._fail("内部共墙无法设门")
	var wall_at := Frame.center(house, target_cell) + Frame.direction(house, Vector2(side), target_cell) * 0.9
	var at := wall_at + Frame.direction(house, Vector2(side), target_cell) * 0.62
	var current_doors: Array = state.house_entrances(house_id)
	var is_open := false
	for d: Dictionary in current_doors:
		if str(d.cell_id) == cell_id and d.side == side:
			is_open = true
			break
	if is_open and current_doors.size() <= 1:
		return state._fail("建筑至少需保留一扇出入口")
	if not is_open and not state.Frontage.approach_clear(house, wall_at, at, state.houses):
		return state._fail("门外紧贴邻屋，无法开门")
	var before: Dictionary = state.snapshot()
	_upsert_record(state.houses[idx], cell_id, side, not is_open, false)
	state._commit(before, "撤除出入口" if is_open else "增设出入口")
	return {
		"ok": true,
		"house_id": house_id,
		"cell_id": cell_id,
		"side": [side.x, side.y],
		"opened": not is_open,
		"message": "已在此墙撤除门户" if is_open else "已增设新出入口",
	}

static func set_primary_door(state: RefCounted, house_id: String, cell_id: String, side: Vector2i) -> Dictionary:
	var idx: int = state._house_index(house_id)
	if idx < 0:
		return state._fail("房屋不存在")
	if not side in SIDES:
		return state._fail("无效的墙面方向")
	var house: Dictionary = state.houses[idx]
	var target_cell: Dictionary = {}
	for c: Dictionary in house.cells:
		if str(c.id) == cell_id and int(c.level) == 0 and str(c.kind) == "room":
			target_cell = c
			break
	if target_cell.is_empty() or not state.Frontage.exposed(house, target_cell, side):
		return state._fail("该墙面无法设为主门")
	var wall_at := Frame.center(house, target_cell) + Frame.direction(house, Vector2(side), target_cell) * 0.9
	var at := wall_at + Frame.direction(house, Vector2(side), target_cell) * 0.62
	if not state.Frontage.approach_clear(house, wall_at, at, state.houses):
		return state._fail("门外受阻，无法设为主门")
	var before: Dictionary = state.snapshot()
	_upsert_record(state.houses[idx], cell_id, side, true, true)
	state._commit(before, "指定主门")
	return {"ok": true, "house_id": house_id, "cell_id": cell_id, "side": [side.x, side.y], "primary": true, "message": "已指定为主门"}

static func available_slots(state: RefCounted, house_id: String, network: RefCounted = null) -> Array[Dictionary]:
	var idx: int = state._house_index(house_id)
	if idx < 0:
		return []
	var house: Dictionary = state.houses[idx]
	var current: Array = state.house_entrances(house_id)
	var open_map := {}
	for d: Dictionary in current:
		open_map["%s:%d,%d" % [str(d.cell_id), int(d.side.x), int(d.side.y)]] = d
	var connected_set := {}
	if network != null and network.get("house_entrances_connected") is Dictionary:
		for e: Dictionary in network.house_entrances_connected.get(house_id, []):
			connected_set["%s:%d,%d" % [str(e.cell_id), int(e.side.x), int(e.side.y)]] = true
	var out: Array[Dictionary] = []
	for c: Dictionary in house.cells:
		if int(c.level) != 0 or str(c.kind) != "room":
			continue
		for side: Vector2i in SIDES:
			if not state.Frontage.exposed(house, c, side):
				continue
			var wall_at := Frame.center(house, c) + Frame.direction(house, Vector2(side), c) * 0.9
			var at := wall_at + Frame.direction(house, Vector2(side), c) * 0.62
			var clear: bool = state.Frontage.approach_clear(house, wall_at, at, state.houses)
			var key := "%s:%d,%d" % [str(c.id), side.x, side.y]
			var entry: Dictionary = open_map.get(key, {})
			var rec := custom_record(house, str(c.id), side)
			out.append({
				"cell_id": str(c.id),
				"side": side,
				"label": str(SIDE_NAMES.get(side, "外墙")),
				"open": not entry.is_empty(),
				"primary": bool(entry.get("primary", false)),
				"active": bool(entry.get("active", false)),
				"connected": connected_set.has(key),
				"authored": not rec.is_empty(),
				"clear": clear,
				"wall_at": wall_at,
			})
	return out

static func recommended_prebuild_yaw(state: RefCounted, position: Vector2) -> float:
	if state == null or state.roads.is_empty():
		return 0.0
	var best_d := 2.7
	var best_dir := Vector2.ZERO
	for road: Dictionary in state.roads:
		var pts: Array = road.get("points", [])
		for i in range(1, pts.size()):
			var a := Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))
			var b := Vector2(float(pts[i][0]), float(pts[i][1]))
			var p := Geometry2D.get_closest_point_to_segment(position, a, b)
			var d := position.distance_to(p)
			if d < best_d and d > 0.25:
				best_d = d
				best_dir = (p - position).normalized()
	if best_dir == Vector2.ZERO:
		return 0.0
	# Local south is (0, +1). Frame.direction((0,1)) = (sin(yaw), cos(yaw)), so atan2(x, y) aligns with best_dir.
	var angle := atan2(best_dir.x, best_dir.y)
	var snapped := snappedf(angle, PI * 0.5)
	if snapped >= PI - 0.001:
		snapped -= TAU
	return snapped
