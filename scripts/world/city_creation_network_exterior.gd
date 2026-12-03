extends RefCounted
## Conservative ownership broad phase for the existing exterior walking path.
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const SIZE := 4.0

static func house_bins(houses: Array, connected: Dictionary) -> Dictionary:
	var bins := {}
	for house: Dictionary in houses:
		if not connected.has(house.id): continue
		var occupied := {}
		for cell: Dictionary in house.cells:
			if int(cell.level)!=0: continue
			var bounds := Frame.bounds(Frame.grow(Frame.footprint(house,cell),.72)).grow(.00001)
			var first := tile(bounds.position)
			var last := tile(bounds.end)
			for z in range(first.y,last.y+1):
				for x in range(first.x,last.x+1): occupied[Vector2i(x,z)]=true
		for bin: Vector2i in occupied:
			var bucket: Array = bins.get_or_add(bin,[])
			bucket.append(house)
	return bins

static func tile(point: Vector2) -> Vector2i:
	return Vector2i((point/SIZE).floor())
