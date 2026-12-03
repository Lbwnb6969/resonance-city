extends RefCounted
## Private per-revision index of foundations and door approaches. A cut/fill
## probe still applies the exact polygon and closest-segment predicates.
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const BIN_SIZE := 4.0
const DOOR_MARGIN := 0.65

var _blocks: Dictionary = {}
var _doors: Dictionary = {}

static func for_renderer(renderer) -> RefCounted:
	var key := [renderer.state.get_instance_id(),renderer.state.revision]
	var cached: Dictionary = renderer.get_meta("earthworks_clearance",{})
	if cached.get("key") == key: return cached.index
	var index: RefCounted = load("res://scripts/visual/city_creation_earthworks_clearance.gd").new()
	index._build(renderer)
	renderer.set_meta("earthworks_clearance",{"key":key,"index":index})
	return index

func _build(renderer) -> void:
	for house: Dictionary in renderer.state.houses:
		for cell: Dictionary in house.cells:
			if int(cell.level) != 0: continue
			var footprint: Variant = Frame.footprint(house,cell,.30)
			_insert(_blocks,Frame.bounds(footprint).grow(.0001),footprint)
		for entry: Dictionary in renderer.house_entrances(str(house.id)):
			var bounds := Rect2(entry.wall_at,Vector2.ZERO).expand(entry.at).grow(DOOR_MARGIN)
			_insert(_doors,bounds,[entry.wall_at,entry.at])

func _insert(bins: Dictionary, bounds: Rect2, value: Variant) -> void:
	var low := Vector2i((bounds.position/BIN_SIZE).floor())
	var high := Vector2i((bounds.end/BIN_SIZE).floor())
	for z in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var key := Vector2i(x,z)
			if not bins.has(key): bins[key] = []
			bins[key].append(value)

func blocks(at: Vector2) -> bool:
	var key := Vector2i((at/BIN_SIZE).floor())
	for footprint: Variant in _blocks.get(key,[]):
		if Frame.contains(footprint,at): return true
	for door: Array in _doors.get(key,[]):
		if Geometry2D.get_closest_point_to_segment(at,door[0],door[1]).distance_to(at) < DOOR_MARGIN: return true
	return false
