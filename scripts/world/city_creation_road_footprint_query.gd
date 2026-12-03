extends RefCounted
## Exact capsule membership for repeated samples along one approach.
var radius: float
var first: Vector2
var segments: Array[Vector2] = []

func _init(points: Array, reach: float, samples: Rect2) -> void:
	radius = reach
	first = Vector2(points[0][0], points[0][1])
	# The extra margin covers coordinate rounding at a capsule boundary.
	var bounds := samples.grow(reach + .001)
	for index in range(maxi(1, points.size() - 1)):
		var a := Vector2(points[index][0], points[index][1])
		var next := mini(index + 1, points.size() - 1)
		var b := Vector2(points[next][0], points[next][1])
		if not bounds.intersects(Rect2(a, Vector2.ZERO).expand(b), true):
			continue
		segments.append(a)
		segments.append(b)

func contains(at: Vector2) -> bool:
	if at.distance_to(first) <= radius:
		return true
	for index in range(0, segments.size(), 2):
		var a := segments[index]
		var b := segments[index + 1]
		var length_squared := a.distance_squared_to(b)
		var closest := a
		if length_squared > .000001:
			var t := clampf((at - a).dot(b - a) / length_squared, 0.0, 1.0)
			closest = a.lerp(b, t)
		if at.distance_to(closest) <= radius:
			return true
	return false

static func surface(city: RefCounted, at: Vector2) -> Dictionary:
	var heights: RefCounted = city._road_heights
	var tile := Vector2i((at / heights.QUERY_BIN_SIZE).floor())
	# Constant tiles certify full coverage and exclude treads and stepping
	# runs. Approach samplers only read height and surface kind.
	if heights._constant_bins.has(tile):
		return {"y":heights._constant_bins[tile], "kind":"road"}
	return heights.surface_at(at)
