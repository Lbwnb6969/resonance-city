extends RefCounted
## The displayed source belongs to one city and resolves against current geometry.
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const Safe = preload("res://scripts/ui/city_creation_life_capsules.gd")
const PREFIX := "music_source"

static func link(city: RefCounted, id: String, label: String) -> String:
	return "[url=%s/%d/%d/%s]%s[/url]" % [PREFIX, city.get_instance_id(), city._wish_epoch, id, Safe.safe(label)]

static func follow(meta: Variant, widget: RefCounted) -> void:
	var demo: Node3D = widget.demo
	var city: RefCounted = demo.state
	var parts := str(meta).split("/")
	if not widget.visible() or demo.edit_pending() or demo.gallery.busy: return
	if parts.size() != 4 or parts[0] != PREFIX or parts[1] != str(city.get_instance_id()) or parts[2] != str(city._wish_epoch): return
	var anchor: Variant = resolve(city, parts[3], Vector2(demo.focus.x, demo.focus.z))
	if anchor == null: return
	if demo.camera_rig.strolling: demo.camera_rig.toggle(demo)
	demo.focus = anchor
	demo.zoom = minf(demo.zoom, 16.)
	demo._update_camera()

static func resolve(city: RefCounted, id: String, near: Vector2) -> Variant:
	if id == "river": return _ground_point(city, Vector2(city.river_x(near.y), near.y))
	if id.begins_with("court_"):
		for court: Dictionary in city.courtyard_plans():
			if court.id == id: return _ground_point(city, court.center)
	if id.begins_with("open_court_"):
		for space: Dictionary in city.functional_zones().spaces:
			if space.evidence.get("pocket_id") != id: continue
			var points: PackedVector2Array = space.evidence.polygon
			var bounds := Rect2(points[0], Vector2.ZERO)
			for point: Vector2 in points: bounds = bounds.expand(point)
			return _ground_point(city, bounds.get_center())
	if id.begins_with("h"):
		var index: int = city._house_index(id)
		if index < 0: return null
		var house: Dictionary = city.houses[index]
		var center := Frame.origin(house)
		return Vector3(center.x, float(house.get("base_y", 0.)) + 1., center.y)
	if id.begins_with("lm") and id.substr(2).is_valid_int():
		var landmark: Dictionary = city.PlacedLandmarks.row(city, id)
		if landmark.is_empty(): return null
		var at: Vector2 = city.PlacedLandmarks.position(landmark)
		return Vector3(at.x, maxf(city.ground_height(at), float(landmark.get("base_y", 0.))) + 1., at.y)
	var strokes: Array = city.waters if id.begins_with("w") else city.roads
	for stroke: Dictionary in strokes:
		if stroke.id == id: return _ground_point(city, _near_stroke(stroke.points, near))
	return null

static func _ground_point(city: RefCounted, at: Vector2) -> Vector3:
	return Vector3(at.x, city.ground_height(at) + .7, at.y)

static func _near_stroke(points: Array, near: Vector2) -> Vector2:
	var result := Vector2(points[0][0], points[0][1])
	for i in range(1, points.size()):
		var a := Vector2(points[i-1][0], points[i-1][1])
		var b := Vector2(points[i][0], points[i][1])
		var at := Geometry2D.get_closest_point_to_segment(near, a, b)
		if near.distance_squared_to(at) < near.distance_squared_to(result): result = at
	return result
