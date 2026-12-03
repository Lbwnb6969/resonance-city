extends RefCounted
## Detached preparation computes broad bounds once, retaining source order.
## Live/external queries without this immutable context keep the full inputs.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const BIN := 8.0

static func build(city:RefCounted, previous:Dictionary={}) -> void:
	var houses: Array = []
	var roads: Array = []
	var result: Dictionary = {}
	var buckets: Dictionary = {}
	for i in range(city.houses.size()):
		var bounds := Frame.house_bounds(city.houses[i])
		houses.append(bounds)
		if not previous.is_empty(): continue
		for key: Vector2i in _tiles(bounds):
			var bucket: Array = buckets.get_or_add(key,[])
			bucket.append(i)
	for road: Dictionary in city.roads:
		var bounds := Rect2(Vector2(road.points[0][0],road.points[0][1]),Vector2.ZERO)
		for point: Array in road.points: bounds=bounds.expand(Vector2(point[0],point[1]))
		roads.append([bounds.grow(float(road.width)*.5),road])
	for i in range(houses.size()):
		# Includes door corridors, the 2m blocker key, wide passages and
		# the 2.25m projecting boathouse/acoustic entrances.
		var bounds: Rect2 = houses[i].grow(4.)
		var id := str(city.houses[i].id)
		var near_houses: Array = previous[id].houses if not previous.is_empty() else _houses(city,houses,buckets,bounds)
		var near_roads: Array = []
		for row: Array in roads:
			if bounds.intersects(row[0],true): near_roads.append(row[1])
		result[id]={"houses":near_houses,"roads":near_roads}
	city.set_meta("frontage_neighborhoods",result)

static func _tiles(bounds: Rect2) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var low := Vector2i((bounds.position/BIN).floor())
	var high := Vector2i((bounds.end/BIN).floor())
	for z in range(low.y,high.y+1):
		for x in range(low.x,high.x+1): result.append(Vector2i(x,z))
	return result

static func _houses(city:RefCounted, houses:Array, buckets:Dictionary, bounds:Rect2) -> Array:
	var candidates: Dictionary = {}
	for key: Vector2i in _tiles(bounds):
		for i: int in buckets.get(key,[]): candidates[i]=true
	var ordered := candidates.keys()
	ordered.sort()
	var result: Array = []
	for i: int in ordered:
		if bounds.intersects(houses[i],true): result.append(city.houses[i])
	return result

static func for_house(city:RefCounted,id:String)->Dictionary:
	return city.get_meta("frontage_neighborhoods",{}).get(id,{})
