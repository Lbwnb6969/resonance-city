extends RefCounted
## Unified 8m spatial chunk grid for dirty-region culling and local queries.
## Shared by house_fingerprints, waterfront_contract, lane_stages, and live previews.
const CHUNK_SIZE := 8.0
const Frame := preload("res://scripts/world/city_creation_house_frame.gd")

static func chunk_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK_SIZE), floori(p.y / CHUNK_SIZE))

static func chunks_for_rect(rect: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := Vector2i(floori(rect.position.x / CHUNK_SIZE), floori(rect.position.y / CHUNK_SIZE))
	var hi := Vector2i(floori(rect.end.x / CHUNK_SIZE), floori(rect.end.y / CHUNK_SIZE))
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			out.append(Vector2i(x, z))
	return out

static func road_bounds(road: Dictionary) -> Rect2:
	var pts: Array = road.get("points", [])
	if pts.is_empty(): return Rect2()
	var b := Rect2(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2.ZERO)
	for i in range(1, pts.size()):
		b = b.expand(Vector2(float(pts[i][0]), float(pts[i][1])))
	return b.grow(float(road.get("width", 1.25)) * 0.5)

static func house_index(city: RefCounted) -> Dictionary:
	var key := [city.get_instance_id(), city.revision, city.houses.size()]
	var cached: Dictionary = city.get_meta("_spatial_chunk_houses", {})
	if cached.get("key") == key:
		return cached
	var chunks: Dictionary = {}
	var bounds: Dictionary = {}
	for i in range(city.houses.size()):
		var h: Dictionary = city.houses[i]
		var b: Rect2 = Frame.house_bounds(h)
		bounds[str(h.id)] = b
		var lo := Vector2i(floori(b.position.x / CHUNK_SIZE), floori(b.position.y / CHUNK_SIZE))
		var hi := Vector2i(floori(b.end.x / CHUNK_SIZE), floori(b.end.y / CHUNK_SIZE))
		for z in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var ck := Vector2i(x, z)
				var arr: Array = chunks.get_or_add(ck, [])
				arr.append(i)
	cached = {"key": key, "chunks": chunks, "bounds": bounds}
	city.set_meta("_spatial_chunk_houses", cached)
	return cached

static func road_index(city: RefCounted) -> Dictionary:
	var key := [city.get_instance_id(), city.revision, city.roads.size()]
	var cached: Dictionary = city.get_meta("_spatial_chunk_roads", {})
	if cached.get("key") == key:
		return cached
	var chunks: Dictionary = {}
	var bounds: Array[Rect2] = []
	bounds.resize(city.roads.size())
	for i in range(city.roads.size()):
		var b := road_bounds(city.roads[i])
		bounds[i] = b
		var lo := Vector2i(floori(b.position.x / CHUNK_SIZE), floori(b.position.y / CHUNK_SIZE))
		var hi := Vector2i(floori(b.end.x / CHUNK_SIZE), floori(b.end.y / CHUNK_SIZE))
		for z in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var ck := Vector2i(x, z)
				var arr: Array = chunks.get_or_add(ck, [])
				arr.append(i)
	cached = {"key": key, "chunks": chunks, "bounds": bounds}
	city.set_meta("_spatial_chunk_roads", cached)
	return cached

static func query_houses(city: RefCounted, rect: Rect2) -> Array[Dictionary]:
	var idx := house_index(city)
	var chunks: Dictionary = idx.chunks
	var bounds: Dictionary = idx.bounds
	var seen: Dictionary = {}
	var lo := Vector2i(floori(rect.position.x / CHUNK_SIZE), floori(rect.position.y / CHUNK_SIZE))
	var hi := Vector2i(floori(rect.end.x / CHUNK_SIZE), floori(rect.end.y / CHUNK_SIZE))
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			for hi_idx: int in chunks.get(Vector2i(x, z), []):
				seen[hi_idx] = true
	var indices := seen.keys()
	indices.sort()
	var out: Array[Dictionary] = []
	for hi_idx: int in indices:
		var h: Dictionary = city.houses[hi_idx]
		if rect.intersects(bounds[str(h.id)], true):
			out.append(h)
	return out

static func query_roads(city: RefCounted, rect: Rect2) -> Array[Dictionary]:
	var idx := road_index(city)
	var chunks: Dictionary = idx.chunks
	var bounds: Array[Rect2] = idx.bounds
	var seen: Dictionary = {}
	var lo := Vector2i(floori(rect.position.x / CHUNK_SIZE), floori(rect.position.y / CHUNK_SIZE))
	var hi := Vector2i(floori(rect.end.x / CHUNK_SIZE), floori(rect.end.y / CHUNK_SIZE))
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			for ri: int in chunks.get(Vector2i(x, z), []):
				seen[ri] = true
	var indices := seen.keys()
	indices.sort()
	var out: Array[Dictionary] = []
	for ri: int in indices:
		if rect.intersects(bounds[ri], true):
			out.append(city.roads[ri])
	return out

static func build_dirty_region(changes: Dictionary, margin: float = 0.0) -> Dictionary:
	var rects: Array[Rect2] = []
	var chunks: Dictionary = {}
	for row: Dictionary in changes.get("bounds", []):
		for key: String in ["old", "new"]:
			var r: Rect2 = row.get(key, Rect2())
			if r.has_area() or r.size.length_squared() > 0.0:
				var grown := r.grow(margin)
				rects.append(grown)
				var lo := Vector2i(floori(grown.position.x / CHUNK_SIZE), floori(grown.position.y / CHUNK_SIZE))
				var hi := Vector2i(floori(grown.end.x / CHUNK_SIZE), floori(grown.end.y / CHUNK_SIZE))
				for z in range(lo.y, hi.y + 1):
					for x in range(lo.x, hi.x + 1):
						chunks[Vector2i(x, z)] = true
	return {"rects": rects, "chunks": chunks, "empty": rects.is_empty()}

static func intersects_dirty(rect: Rect2, dirty: Dictionary) -> bool:
	if bool(dirty.get("empty", true)): return false
	var chunks: Dictionary = dirty.chunks
	var lo := Vector2i(floori(rect.position.x / CHUNK_SIZE), floori(rect.position.y / CHUNK_SIZE))
	var hi := Vector2i(floori(rect.end.x / CHUNK_SIZE), floori(rect.end.y / CHUNK_SIZE))
	var chunk_hit := false
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if chunks.has(Vector2i(x, z)):
				chunk_hit = true
				break
		if chunk_hit: break
	if not chunk_hit: return false
	for dr: Rect2 in dirty.rects:
		if rect.intersects(dr, true): return true
	return false

static func can_cull_local_only(changes: Dictionary) -> bool:
	if changes.is_empty(): return false
	var labels: Array = changes.get("labels", [])
	if labels.is_empty(): return false
	for label: Variant in labels:
		if str(label) not in ["houses", "roads", "waters", "terrain", "plants"]:
			return false
	return not Array(changes.get("bounds", [])).is_empty()
