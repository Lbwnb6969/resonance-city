extends RefCounted
## Read-only V7 spatial preview on detached forks; never writes State or promises formal rights.
const Zones = preload("res://scripts/world/city_creation_functional_zones.gd")
const Shape = preload("res://scripts/world/city_creation_chemistry_shapes.gd")
const MAX_HOUSES := 48

static func building(source: RefCounted, city: RefCounted, changed_id: String) -> Array:
	if not _eligible(source): return []
	return _diff(source, city, changed_id, "")

static func road(source: RefCounted, city: RefCounted) -> Array:
	if not _eligible(source): return []
	return _diff(source, city, "", "preview_road")

static func _eligible(source: RefCounted) -> bool:
	return source != null and source.CreationPolicy.is_free(source) and source.houses.size() <= MAX_HOUSES

static func _diff(source: RefCounted, city: RefCounted, changed_id: String, preview_road_id: String) -> Array:
	var before: Dictionary = Zones.for_city(source)
	var after: Dictionary = Zones.for_city(city)
	var old_keys: Dictionary = {}
	for space: Dictionary in before.get("spaces", []):
		old_keys[_signature(space)] = true
	var rows: Array = []
	var seen_kinds: Dictionary = {}
	for space: Dictionary in after.get("spaces", []):
		var kind := str(space.get("kind", ""))
		if kind not in ["waterfront", "artisan", "civic", "courtyard"]: continue
		var stage := str(space.get("stage", "trait"))
		if stage == "trait": continue
		if not changed_id.is_empty() and changed_id not in space.get("members", []): continue
		var ev: Dictionary = space.get("evidence", {})
		var geom := str(ev.get("geometry", ""))
		if kind == "courtyard" and geom != "half_enclosure": continue
		var sig := _signature(space)
		var touches_road := not preview_road_id.is_empty() and _touches_road(ev, preview_road_id)
		if old_keys.has(sig) and not touches_road: continue
		var row_kind := "space_" + kind
		if seen_kinds.has(row_kind): continue
		var outline := _outline(city, ev)
		if outline.lines.is_empty(): continue
		seen_kinds[row_kind] = true
		rows.append(Shape.row(row_kind, _label(kind, geom, touches_road), outline.lines, outline.at))
	return rows

static func _signature(space: Dictionary) -> String:
	var ev: Dictionary = space.get("evidence", {})
	var members: Array = space.get("members", []).duplicate()
	members.sort()
	return "%s|%s|%s|%d" % [str(space.get("kind", "")), str(ev.get("geometry", "")), ",".join(members), ev.get("public_entries", []).size()]

static func _touches_road(ev: Dictionary, road_id: String) -> bool:
	for entry: Dictionary in ev.get("public_entries", []):
		if str(entry.get("road_id", "")) == road_id: return true
	return false

static func _label(kind: String, geom: String, road_linked: bool) -> String:
	match kind:
		"waterfront": return "接通亲水岸线 · 铺路即成水岸一景" if road_linked else "临水岸线 · 落笔将生水岸风物"
		"artisan": return "接通工坊前庭 · 铺路即成百工街区" if road_linked else "工坊前庭 · 落笔将生匠作气韵"
		"civic": return "接通礼乐前场 · 铺路即迎乐章相聚" if road_linked else "礼乐前场 · 落笔将成雅集广场"
		"courtyard": return "半围小院 · 落笔将成舒朗庭院" if geom == "half_enclosure" else "围合院落 · 落笔将成静谧小院"
		_: return "空间初成 · 落笔将生街巷韵味"

static func _outline(city: RefCounted, ev: Dictionary) -> Dictionary:
	var polygons: Array = []
	if ev.has("polygon") and ev.polygon is PackedVector2Array and ev.polygon.size() >= 3:
		polygons.append(ev.polygon)
	for key: String in ["shore_faces", "forecourts"]:
		for item: Dictionary in ev.get(key, []):
			if item.has("polygon") and item.polygon is PackedVector2Array and item.polygon.size() >= 3:
				polygons.append(item.polygon)
				break
	if polygons.is_empty(): return {"lines": [], "at": Vector3.ZERO}
	var lines: Array = []
	var center := Vector2.ZERO
	var count := 0
	for poly: PackedVector2Array in polygons:
		var loop: Array[Vector3] = []
		for i in range(poly.size()):
			var pt: Vector2 = poly[i]
			if not is_finite(pt.x) or not is_finite(pt.y): continue
			center += pt; count += 1
			loop.append(Vector3(pt.x, city.ground_height(pt) + .08, pt.y))
		if loop.size() >= 3:
			loop.append(loop[0])
			lines.append(loop)
	if lines.is_empty() or count == 0: return {"lines": [], "at": Vector3.ZERO}
	var mid := center / float(count)
	return {"lines": lines, "at": Vector3(mid.x, city.ground_height(mid) + 1.05, mid.y)}
