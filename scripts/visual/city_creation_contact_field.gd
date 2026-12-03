extends RefCounted
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
## Visual contact distances only. State keeps its exact construction masks.
## prepare() is CPU-only; upload() and material binding belong to main thread.
const Bounds := preload("res://scripts/world/city_creation_bounds.gd")
const FIELD_RECT := Bounds.LAND_RECT
const WIDTH := Bounds.FIELD_SIZE
const HEIGHT := Bounds.FIELD_SIZE
const RANGE := 1.2
const BIN_SIZE := 1.0
const TILE_SIZE := 16
const TILE_COLUMNS := ceili(float(WIDTH)/TILE_SIZE)
const TILE_ROWS := ceili(float(HEIGHT)/TILE_SIZE)
const PIXEL_SIZE := Vector2(FIELD_RECT.size.x/WIDTH,FIELD_RECT.size.y/HEIGHT)
const INTERPOLATION_ERROR := 0.5*sqrt(PIXEL_SIZE.x*PIXEL_SIZE.x+PIXEL_SIZE.y*PIXEL_SIZE.y)+RANGE/255.0
var tiled=preload("res://scripts/visual/city_creation_tiled_field.gd").new()
var texture:Texture2DArray:
	get:return tiled.texture
	set(value):tiled.texture=value
var pixels := PackedByteArray()
var records: Dictionary = {}
var stats: Dictionary = {}
var changed := false
var _bins: Dictionary = {}
var _bin_grid: Array = []
var _bin_ox := 0
var _bin_oy := 0
var _bin_cols := 0
var _bin_rows := 0

func copy_cpu_from(source: RefCounted) -> void:
	# Records never mutate after creation. Packed arrays are reference values in
	# GDScript, so a worker requires its own bytes, even when upload is deferred.
	records = source.records.duplicate()
	pixels = source.pixels.duplicate()
	tiled.copy_cpu_from(source.tiled)

func prepare(city: RefCounted) -> void:
	var started := Time.get_ticks_usec()
	var current := _records(city)
	var dirty := {}
	var cold_init := pixels.is_empty()
	if cold_init:
		pixels.resize(WIDTH*HEIGHT*4)
		pixels.fill(255)
		# Untouched tiles remain 255 (exact distance >= RANGE); only rasterize occupied tiles.
		for record: Array in current.values():
			_mark_tiles(record, dirty)
	else:
		for key: String in records:
			if records[key] != current.get(key): _mark_tiles(records[key],dirty)
		for key: String in current:
			if current[key] != records.get(key): _mark_tiles(current[key],dirty)
	records = current
	changed = cold_init or not dirty.is_empty()
	var recomputed := 0
	if not dirty.is_empty():
		_rebuild_bins()
		var ox := FIELD_RECT.position.x
		var oy := FIELD_RECT.position.y
		var psx := PIXEL_SIZE.x
		var psy := PIXEL_SIZE.y
		var box_ox := _bin_ox
		var box_oy := _bin_oy
		var bcols := _bin_cols
		var brows := _bin_rows
		var bgrid := _bin_grid
		var tile_list: Array = dirty.keys()
		if tile_list.size() >= 8:
			var tile_bufs: Array = []
			tile_bufs.resize(tile_list.size())
			var tile_fn := func(ti: int) -> void:
				var tile: Vector2i = tile_list[ti]
				var y0 := tile.y * TILE_SIZE
				var y1 := mini(HEIGHT, y0 + TILE_SIZE)
				var x0 := tile.x * TILE_SIZE
				var x1 := mini(WIDTH, x0 + TILE_SIZE)
				var tw := x1 - x0
				var th := y1 - y0
				var tbuf := PackedByteArray()
				tbuf.resize(tw * th * 4)
				var t_off := 0
				for y in range(y0, y1):
					var wy := oy + (float(y) + 0.5) * psy
					var by := floori(wy / BIN_SIZE) - box_oy
					var row_base := by * bcols if (by >= 0 and by < brows) else -1
					for x in range(x0, x1):
						var wx := ox + (float(x) + 0.5) * psx
						var bin_rows: Variant = null
						if row_base >= 0:
							var bx := floori(wx / BIN_SIZE) - box_ox
							if bx >= 0 and bx < bcols:
								bin_rows = bgrid[row_base + bx]
						if bin_rows == null:
							tbuf[t_off] = 255; tbuf[t_off + 1] = 255; tbuf[t_off + 2] = 255; tbuf[t_off + 3] = 255
						else:
							var vx := RANGE; var vy := RANGE; var vz := RANGE
							for record: Array in bin_rows:
								var kind := int(record[0])
								var distance: float
								if kind == 0:
									var dx := maxf(maxf(float(record[1]) - wx, wx - float(record[3])), 0.0)
									var dy := maxf(maxf(float(record[2]) - wy, wy - float(record[4])), 0.0)
									distance = sqrt(dx * dx + dy * dy)
									if distance < vx: vx = distance
								elif kind == 3:
									distance = Frame.distance(record[1], Vector2(wx, wy))
									if distance < vx: vx = distance
								elif kind == 4:
									distance = _polygon_distance(Vector2(wx, wy), record[1])
									if distance < vy: vy = distance
								else:
									var dx := wx - float(record[1]); var dy := wy - float(record[2])
									var len2: float = float(record[6])
									if len2 > 0.000001:
										var abx := float(record[4]); var aby := float(record[5])
										var t := clampf((dx * abx + dy * aby) / len2, 0.0, 1.0)
										dx -= abx * t; dy -= aby * t
									distance = maxf(0.0, sqrt(dx * dx + dy * dy) - float(record[3]))
									if kind == 1:
										if distance < vy: vy = distance
									elif distance < vz: vz = distance
							tbuf[t_off] = clampi(roundi(vx / RANGE * 255.0), 0, 255)
							tbuf[t_off + 1] = clampi(roundi(vy / RANGE * 255.0), 0, 255)
							tbuf[t_off + 2] = clampi(roundi(vz / RANGE * 255.0), 0, 255)
							tbuf[t_off + 3] = 255
						t_off += 4
				tile_bufs[ti] = tbuf
			var gid := WorkerThreadPool.add_group_task(tile_fn, tile_list.size(), 4, true, "ContactFieldTiles")
			WorkerThreadPool.wait_for_group_task_completion(gid)
			for ti in range(tile_list.size()):
				var tile: Vector2i = tile_list[ti]
				var y0 := tile.y * TILE_SIZE
				var y1 := mini(HEIGHT, y0 + TILE_SIZE)
				var x0 := tile.x * TILE_SIZE
				var x1 := mini(WIDTH, x0 + TILE_SIZE)
				var tw := x1 - x0
				var tbuf: PackedByteArray = tile_bufs[ti]
				var t_off := 0
				for y in range(y0, y1):
					var dst := (y * WIDTH + x0) * 4
					for bi in range(tw * 4):
						pixels[dst + bi] = tbuf[t_off + bi]
					t_off += tw * 4
				recomputed += tw * (y1 - y0)
		else:
			for tile: Vector2i in tile_list:
				var y0 := tile.y * TILE_SIZE
				var y1 := mini(HEIGHT, y0 + TILE_SIZE)
				var x0 := tile.x * TILE_SIZE
				var x1 := mini(WIDTH, x0 + TILE_SIZE)
				for y in range(y0, y1):
					var wy := oy + (float(y) + 0.5) * psy
					var by := floori(wy / BIN_SIZE) - box_oy
					var row_base := by * bcols if (by >= 0 and by < brows) else -1
					var row_off := y * WIDTH
					for x in range(x0, x1):
						var wx := ox + (float(x) + 0.5) * psx
						var offset := (row_off + x) * 4
						var bin_rows: Variant = null
						if row_base >= 0:
							var bx := floori(wx / BIN_SIZE) - box_ox
							if bx >= 0 and bx < bcols:
								bin_rows = bgrid[row_base + bx]
						if bin_rows == null:
							pixels[offset] = 255
							pixels[offset + 1] = 255
							pixels[offset + 2] = 255
						else:
							var vx := RANGE
							var vy := RANGE
							var vz := RANGE
							for record: Array in bin_rows:
								var kind := int(record[0])
								var distance: float
								if kind == 0:
									var dx := maxf(maxf(float(record[1]) - wx, wx - float(record[3])), 0.0)
									var dy := maxf(maxf(float(record[2]) - wy, wy - float(record[4])), 0.0)
									distance = sqrt(dx * dx + dy * dy)
									if distance < vx: vx = distance
								elif kind == 3:
									distance = Frame.distance(record[1], Vector2(wx, wy))
									if distance < vx: vx = distance
								elif kind == 4:
									distance = _polygon_distance(Vector2(wx, wy), record[1])
									if distance < vy: vy = distance
								else:
									var dx := wx - float(record[1])
									var dy := wy - float(record[2])
									var len2: float = float(record[6])
									if len2 > 0.000001:
										var abx := float(record[4]); var aby := float(record[5])
										var t := clampf((dx * abx + dy * aby) / len2, 0.0, 1.0)
										dx -= abx * t; dy -= aby * t
									distance = maxf(0.0, sqrt(dx * dx + dy * dy) - float(record[3]))
									if kind == 1:
										if distance < vy: vy = distance
									else:
										if distance < vz: vz = distance
							pixels[offset] = clampi(roundi(vx / RANGE * 255.0), 0, 255)
							pixels[offset + 1] = clampi(roundi(vy / RANGE * 255.0), 0, 255)
							pixels[offset + 2] = clampi(roundi(vz / RANGE * 255.0), 0, 255)
						recomputed += 1
		_bins.clear()
		_bin_grid.clear()
	var regions:Array[Rect2i]=[]
	for tile:Vector2i in dirty:regions.append(Rect2i(tile*16,Vector2i(16,16)))
	tiled.prepare(Image.create_from_data(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8,pixels),regions)
	stats = {"changed":changed,"tiles":dirty.size(),"texels":recomputed,"elapsed_ms":float(Time.get_ticks_usec()-started)/1000.0,
		"width":WIDTH,"height":HEIGHT,"field_rect":FIELD_RECT,"pixel_size":PIXEL_SIZE,"interpolation_error":INTERPOLATION_ERROR,
		"tile_columns":TILE_COLUMNS,"tile_rows":TILE_ROWS}

func upload() -> void:
	stats["upload_ms"] = 0.0
	if not changed and texture != null: return
	var started := Time.get_ticks_usec()
	tiled.upload()
	stats.merge(tiled.stats,true)
	stats["upload_ms"] = float(Time.get_ticks_usec()-started)/1000.0
	changed = false

func pixel_world(pixel: Vector2i) -> Vector2:
	return FIELD_RECT.position+(Vector2(pixel)+Vector2.ONE*0.5)*PIXEL_SIZE

func sample_world(at: Vector2) -> Vector3:
	var local := ((at-FIELD_RECT.position)/PIXEL_SIZE-Vector2.ONE*0.5).clamp(Vector2.ZERO,Vector2(WIDTH-1,HEIGHT-1))
	var lo := Vector2i(floori(local.x),floori(local.y))
	var hi := Vector2i(mini(lo.x+1,WIDTH-1),mini(lo.y+1,HEIGHT-1))
	var fraction := local-Vector2(lo)
	return _pixel(lo).lerp(_pixel(Vector2i(hi.x,lo.y)),fraction.x).lerp(_pixel(Vector2i(lo.x,hi.y)).lerp(_pixel(hi),fraction.x),fraction.y)

func _pixel(at: Vector2i) -> Vector3:
	var offset := (at.y*WIDTH+at.x)*4
	return Vector3(pixels[offset],pixels[offset+1],pixels[offset+2])/255.0

func _records(city: RefCounted) -> Dictionary:
	var result := {}
	# Junction additions are authoritative extra ground coverage, not shader-only
	# noise. One prepared context serves every road; worker records stay CPU data.
	var junctions: RefCounted = city.road_junctions()
	for house: Dictionary in city.houses:
		for cell: Dictionary in house.cells:
			if int(cell.level) != 0: continue
			var at := Vector2(house.origin[0],house.origin[1])+Vector2(cell.x,cell.z)*1.8
			result["h/"+str(house.id)+"/"+str(cell.x)+"/"+str(cell.z)] = [0,Frame.footprint(house,cell)]
	for road: Dictionary in city.roads:
		for index in range(maxi(1,road.points.size()-1)):
			var a := Vector2(road.points[index][0],road.points[index][1])
			var next := mini(index+1,road.points.size()-1)
			var b := Vector2(road.points[next][0],road.points[next][1])
			result["r/"+str(road.id)+"/"+str(index)] = [1,a,b,float(road.get("width",1.25))*0.5]
		var extra: Array = junctions.additions(str(road.id))
		for index in range(extra.size()): result["j/"+str(road.id)+"/"+str(index)] = [1,extra[index]]
	for plant: Dictionary in city.plants:
		var at := Vector2(plant.position[0],plant.position[1])
		# Low shrubs share a broad root bed; tree roots stay narrow.
		var radius := (0.20 if plant.kind == "shrub" else 0.12)*float(plant.get("scale",1.0))
		result["p/"+str(plant.id)] = [2,at,at,radius]
	return result

func _bounds(record: Array) -> Rect2:
	if int(record[0]) == 0:return Frame.bounds(record[1]).grow(RANGE+maxf(PIXEL_SIZE.x,PIXEL_SIZE.y))
	if record.size()==2:
		var polygon: PackedVector2Array=record[1]
		var bounds:=Rect2(polygon[0],Vector2.ZERO)
		for point: Vector2 in polygon: bounds=bounds.expand(point)
		return bounds.grow(RANGE+maxf(PIXEL_SIZE.x,PIXEL_SIZE.y))
	return Rect2(record[1],Vector2.ZERO).expand(record[2]).grow(float(record[3])+RANGE+maxf(PIXEL_SIZE.x,PIXEL_SIZE.y))

func _mark_tiles(record: Array, dirty: Dictionary) -> void:
	var bounds := _bounds(record).intersection(FIELD_RECT)
	if not bounds.has_area(): return
	var lo := Vector2i(((bounds.position-FIELD_RECT.position)/PIXEL_SIZE/float(TILE_SIZE)).floor()).clamp(Vector2i.ZERO,Vector2i(TILE_COLUMNS-1,TILE_ROWS-1))
	var hi := Vector2i(((bounds.end-FIELD_RECT.position)/PIXEL_SIZE/float(TILE_SIZE)).floor()).clamp(Vector2i.ZERO,Vector2i(TILE_COLUMNS-1,TILE_ROWS-1))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			# The AABB of a diagonal stroke may cover the whole town. Only
			# tiles intersecting a conservative capsule are dirty, never its
			# entire rectangle. Texel filtering gets one additional pixel pad.
			if int(record[0]) != 0:
				var half_tile := PIXEL_SIZE*float(TILE_SIZE)*0.5
				var center := FIELD_RECT.position+(Vector2(x,y)+Vector2.ONE*0.5)*PIXEL_SIZE*float(TILE_SIZE)
				if record.size()==2:
					if _polygon_distance(center,record[1])>half_tile.length()+RANGE+maxf(PIXEL_SIZE.x,PIXEL_SIZE.y): continue
				else:
					var reach := half_tile.length()+float(record[3])+RANGE+maxf(PIXEL_SIZE.x,PIXEL_SIZE.y)
					if center.distance_squared_to(Geometry2D.get_closest_point_to_segment(center,record[1],record[2])) > reach*reach: continue
			dirty[Vector2i(x,y)] = true

func _rebuild_bins() -> void:
	_bins.clear()
	_bin_ox = floori(FIELD_RECT.position.x / BIN_SIZE)
	_bin_oy = floori(FIELD_RECT.position.y / BIN_SIZE)
	var hi_x := floori(FIELD_RECT.end.x / BIN_SIZE)
	var hi_y := floori(FIELD_RECT.end.y / BIN_SIZE)
	_bin_cols = hi_x - _bin_ox + 1
	_bin_rows = hi_y - _bin_oy + 1
	_bin_grid.clear()
	_bin_grid.resize(_bin_cols * _bin_rows)
	for record: Array in records.values():
		var bounds := _bounds(record).intersection(FIELD_RECT)
		if not bounds.has_area(): continue
		var packed: Array
		var channel := int(record[0])
		if channel == 0:
			var box: Variant = record[1]
			if box is Rect2:
				var r: Rect2 = box
				packed = [0, r.position.x, r.position.y, r.end.x, r.end.y]
			else:
				packed = [3, box]
		elif record.size() == 2:
			packed = [4, record[1]]
		else:
			var a: Vector2 = record[1]
			var b: Vector2 = record[2]
			var ab := b - a
			packed = [channel, a.x, a.y, float(record[3]), ab.x, ab.y, ab.length_squared()]
		var lo_x := maxi(0, floori(bounds.position.x / BIN_SIZE) - _bin_ox)
		var lo_y := maxi(0, floori(bounds.position.y / BIN_SIZE) - _bin_oy)
		var b_hi_x := mini(_bin_cols - 1, floori(bounds.end.x / BIN_SIZE) - _bin_ox)
		var b_hi_y := mini(_bin_rows - 1, floori(bounds.end.y / BIN_SIZE) - _bin_oy)
		for y in range(lo_y, b_hi_y + 1):
			var row_base := y * _bin_cols
			for x in range(lo_x, b_hi_x + 1):
				var idx := row_base + x
				var bucket: Variant = _bin_grid[idx]
				if bucket == null:
					bucket = []
					_bin_grid[idx] = bucket
				bucket.append(packed)

func exact_at(at: Vector2) -> Vector3:
	if _bin_grid.is_empty() and not records.is_empty():
		_rebuild_bins()
	var value := Vector3.ONE*RANGE
	var bx := floori(at.x / BIN_SIZE) - _bin_ox
	var by := floori(at.y / BIN_SIZE) - _bin_oy
	if bx < 0 or bx >= _bin_cols or by < 0 or by >= _bin_rows:
		return value / RANGE
	var rows: Variant = _bin_grid[by * _bin_cols + bx]
	if rows == null:
		return value / RANGE
	var wx := at.x
	var wy := at.y
	for record: Array in rows:
		var kind := int(record[0])
		var distance: float
		if kind == 0:
			var dx := maxf(maxf(float(record[1]) - wx, wx - float(record[3])), 0.0)
			var dy := maxf(maxf(float(record[2]) - wy, wy - float(record[4])), 0.0)
			distance = sqrt(dx * dx + dy * dy)
			if distance < value.x: value.x = distance
		elif kind == 3:
			distance = Frame.distance(record[1], at)
			if distance < value.x: value.x = distance
		elif kind == 4:
			distance = _polygon_distance(at, record[1])
			if distance < value.y: value.y = distance
		else:
			var dx := wx - float(record[1])
			var dy := wy - float(record[2])
			var len2: float = float(record[6])
			if len2 > 0.000001:
				var abx := float(record[4]); var aby := float(record[5])
				var t := clampf((dx * abx + dy * aby) / len2, 0.0, 1.0)
				dx -= abx * t; dy -= aby * t
			distance = maxf(0.0, sqrt(dx * dx + dy * dy) - float(record[3]))
			if kind == 1:
				if distance < value.y: value.y = distance
			else:
				if distance < value.z: value.z = distance
	return value/RANGE

func _polygon_distance(at: Vector2, polygon: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(at,polygon): return 0.0
	var distance:=INF
	for index in range(polygon.size()):
		var nearest:=Geometry2D.get_closest_point_to_segment(at,polygon[index],polygon[(index+1)%polygon.size()])
		distance=minf(distance,at.distance_to(nearest))
	return distance
