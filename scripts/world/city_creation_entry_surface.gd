extends RefCounted
## One actual approach owns its unchanging frame/steps and typed road points.
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const Street = preload("res://scripts/visual/city_creation_road_height_context.gd")
const Footprint = preload("res://scripts/world/city_creation_road_footprint_query.gd")
const EPS := .002
const EMPTY_ROWS := []

var city: RefCounted
var entry: Dictionary
var normal: Vector2
var width: float
var points: Array[Vector2] = []
var steps: Array = []
var street: Street
var footprint: Footprint
var has_street_overrides := false
var sample_kind: String
var flat_ground := NAN
var ground_bounds := Rect2()

static func create(owner: RefCounted, house: Dictionary, door: Dictionary, road: Dictionary, plan: Dictionary) -> RefCounted:
	var sampler = new()
	sampler.city = owner
	sampler.entry = door
	sampler.normal = Frame.normal(door)
	sampler.width = float(road.width)
	# Preserve the context's preparation and override precedence on unprepared cities.
	if owner._street_marker_revision != owner.revision or owner._ground_revision != owner.revision:
		sampler.street = Street.new(owner)
		sampler.has_street_overrides = true
	else:
		sampler.has_street_overrides = not owner._street_markers.is_empty() or not Street.Boats.all(owner).is_empty() or not Street.Decks.all(owner).is_empty()
	for p: Array in road.points:
		sampler.points.append(Vector2(p[0], p[1]))
	var base: float = house.get("base_y", 0.)
	if door.active:
		var count: int = plan.count
		var rise := .15 - float(plan.bottom)
		for i in range(count):
			sampler.steps.append([.18+i*.23, .145, .47+i*.045, base+.15-i*rise/count, "porch_step"])
	elif owner.house_era(house) != "modern_eco":
		for row: Array in [[.3,.27,.48,.105], [.55,.34,.52,.0445]]:
			sampler.steps.append([row[0], row[1], row[2], base+float(row[3]), "door_step"])
	return sampler

func limit_to(road: Dictionary, target: Vector2, start: Vector2) -> void:
	var bounds := Rect2(start, Vector2.ZERO).expand(entry.at).expand(target).grow(.35)
	footprint = Footprint.new(road.points, width*.5+EPS, bounds)
	ground_bounds = bounds.grow(.001)
	flat_ground = NAN
	if city._ground_revision == city.revision:
		flat_ground = _uniform_ground(city._ground_terrain, ground_bounds)

# Four equal vertices make either interpolation triangle exactly constant.
static func _uniform_ground(terrain: RefCounted, bounds: Rect2) -> float:
	var last := Vector2(terrain.COLUMNS-1, terrain.ROWS-1)
	var low := Vector2i(((bounds.position-terrain.LAND_RECT.position)/terrain.STEP).clamp(Vector2.ZERO,last).floor())
	var high := Vector2i(((bounds.end-terrain.LAND_RECT.position)/terrain.STEP).clamp(Vector2.ZERO,last).floor())
	low = low.min(Vector2i(last)-Vector2i.ONE)
	high = (high+Vector2i.ONE).min(Vector2i(last))
	var vertices: PackedFloat32Array = terrain.vertices
	var stride: int = terrain.COLUMNS
	var height := vertices[low.y*stride+low.x]
	for z in range(low.y, high.y+1):
		for i in range(z*stride+low.x, z*stride+high.x+1):
			if vertices[i] != height:
				return NAN
	return height

func distance(at: Vector2) -> float:
	var result := at.distance_to(points[0])
	for i in range(1,points.size()):
		result = minf(result,city._distance_to_segment(at,points[i-1],points[i]))
	return result

func sample(at: Vector2) -> Dictionary:
	var y := sample_height(at)
	return {"y":y, "kind":sample_kind}

# Returns a double and stores its matching kind on this approach-local sampler.
func sample_height(at: Vector2, dry: bool = false) -> float:
	var y: float = flat_ground if not is_nan(flat_ground) and ground_bounds.has_point(at) else city.ground_height(at)
	sample_kind = "ground"
	if (footprint.contains(at) if footprint != null else distance(at) <= width*.5+EPS):
		y = _road_height(at, y, dry)
	var relative := at-Vector2(entry.wall_at)
	var along := relative.dot(normal)
	var lateral := absf(relative.cross(normal))
	for step: Array in steps:
		if absf(along-float(step[0]))<=float(step[1])+EPS and lateral<=float(step[2])+EPS and float(step[3])>=y:
			y = step[3]
			sample_kind = step[4]
	return y

func _road_height(at: Vector2, ground: float, dry: bool) -> float:
	var heights: RefCounted = city._road_heights
	var tile := Vector2i((at / heights.QUERY_BIN_SIZE).floor())
	var road_y: float = heights._constant_bins.get(tile, NAN)
	var kind := "road"
	if is_nan(road_y):
		# A flat coarse bin certifies all hits, but its boundary still needs the
		# original inclusive segment test. Candidate order cannot affect a flat hit.
		var coarse := Vector2i((at / heights.BIN_SIZE).floor())
		var flat: Variant = heights._flat_bins.get(coarse)
		if flat != null:
			for row: Dictionary in heights._query_bins.get(tile, EMPTY_ROWS):
				var closest := Geometry2D.get_closest_point_to_segment(at,row.a,row.b)
				if at.distance_squared_to(closest) <= float(row.radius)*float(row.radius):
					road_y = flat.y
					break
			if is_nan(road_y):
				return ground
		else:
			# Mixed profiles retain the canonical tread, stone and gap solver.
			var surface: Dictionary = heights.surface_at(at)
			if surface.is_empty():
				return ground
			if not surface.get("supported",true):
				if dry or city.water_clearance(at) >= .05:
					return ground
				sample_kind = "road_gap"
				return surface.top_y if surface.has("top_y") else _street_y(at, surface.y)
			kind = surface.kind
			if surface.has("top_y"):
				if float(surface.top_y) >= ground:
					sample_kind = kind
					return surface.top_y
				return ground
			road_y = surface.y
	road_y = _street_y(at, road_y)
	if road_y >= ground:
		sample_kind = kind
		return road_y
	return ground

func _street_y(at: Vector2, known_y: float) -> float:
	if not has_street_overrides and not is_nan(known_y):
		return known_y
	if street == null:
		street = Street.new(city)
	return street.height_at(at, known_y)
