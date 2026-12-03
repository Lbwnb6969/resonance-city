extends RefCounted
## A measured approach to a real street surface; never moves an authored door.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const Obstacles=preload("res://scripts/world/city_creation_public_space_obstacles.gd")
const Roads=preload("res://scripts/world/city_creation_road_heights.gd")
const EntryObstacles=preload("res://scripts/world/city_creation_entry_obstacles.gd")
const Surface = preload("res://scripts/world/city_creation_entry_surface.gd")
const Frontage = preload("res://scripts/world/city_creation_frontage.gd")
const Deck = preload("res://scripts/world/city_creation_alpine_deck_plan.gd")
const HALF_WIDTH:=.35
const SPACING:=.04
static func path_for(entry:Dictionary,target:Vector2,start_offset:float)->Array[Vector2]:
	var path:Array[Vector2]=[entry.wall_at+Frame.normal(entry)*start_offset,entry.at]
	if target.distance_to(entry.at)>.00001:path.append(target)
	return path

static func assess(city:RefCounted,house:Dictionary,entry:Dictionary,target:Vector2,road:Dictionary,surface:Callable=Callable(),prepared_obstacles:Variant=null,start_offset:float=.18)->Dictionary:
	var normal:=Frame.normal(entry)
	var start:Vector2=entry.wall_at+normal*start_offset
	var result:={"ok":false,"reason":"street_target_missing","half_width":HALF_WIDTH,"from":start,"entry_at":entry.at,"street_at":target,"source_ids":[house.id,entry.cell_id,road.id],"samples":0,"max_rise":0.,"max_grade":0.}
	if city._water_stroke_distance(target,road.points)>float(road.width)*.5+.002:return diagnostic(result)
	if (target-Vector2(entry.wall_at)).dot(normal)<.18:result.reason="street_behind_wall";return diagnostic(result)
	var path:=path_for(entry,target,start_offset)
	result.path=PackedVector2Array(path);result.polygons=[]
	var sampler: Surface
	if surface.is_null():
		var base: float = house.get("base_y",0.)
		var plan := Frontage.porch_steps(base,city.street_height(Frontage.porch_probe(entry))) if entry.active else {}
		sampler = Surface.create(city,house,entry,road,plan)
		if not entry.active and city.house_era(house) == "modern_eco" and city.CreationPolicy.is_free(city):
			sampler.steps.append_array(Deck.surfaces(Deck.for_entry(city,house,entry),base))
		sampler.limit_to(road,target,start)
		surface = sampler.sample
	var obstacles:Array=prepared_obstacles.along(path,HALF_WIDTH) if prepared_obstacles is EntryObstacles else prepared_obstacles if prepared_obstacles is Array else Obstacles.collect(city)
	for segment in range(1,path.size()):
		var from:Vector2=path[segment-1];var to:Vector2=path[segment]
		var direction:Vector2=(to-from).normalized();var tangent:=Vector2(-direction.y,direction.x)
		var box:={"polygon":PackedVector2Array([from-tangent*HALF_WIDTH,from+tangent*HALF_WIDTH,to+tangent*HALF_WIDTH,to-tangent*HALF_WIDTH])}
		result.polygons.append(box.polygon)
		for row:Dictionary in obstacles:
			if Frame.boxes_overlap(box,row.shape) or Frame.distance(row.shape,entry.at)<HALF_WIDTH:
				result.reason="column_obstruction" if row.attachment else "solid_obstruction";result.blocker_id=row.owner;return diagnostic(result)
		if not leg(city,from,to,tangent,road,surface,result):return diagnostic(result)
	if path.size()==3 and absf((path[1]-path[0]).normalized().cross((path[2]-path[1]).normalized()))>.00001:
		if not corner(city,entry.at,surface,result):return diagnostic(result)
	result.ok=true;result.reason="supported"
	return diagnostic(result)

# One row is sufficient: the old slot is the previous row, and the slot
# immediately to its left has already been replaced. Zero denotes an empty slot.
class SampleRow:
	var heights := PackedFloat64Array()
	var kinds := PackedInt32Array()
	var positions := PackedVector2Array()
	var codes := {"ground":1, "road_gap":2, "road":3, "door_step":-4, "porch_step":-5, "road_steps":-6}
	var fast: Surface
	var callback: Callable
	var dry := false

	func _init(size: int, city: RefCounted, surface: Callable, bounds: Rect2) -> void:
		heights.resize(size)
		kinds.resize(size)
		positions.resize(size)
		callback = surface
		if surface.get_method() == &"sample" and surface.get_bound_arguments_count() == 0 and surface.get_unbound_arguments_count() == 0:
			var owner := surface.get_object()
			if owner is Surface and owner.get_script() == Surface:
				fast = owner
		if fast != null and fast.city == city and city.get_script().resource_path == "res://scripts/world/city_creation_state.gd":
			# Capsule distance is 1-Lipschitz. The sine river uses horizontal
			# clearance, with gradient norm <= sqrt(1+(.52*.17)^2) < 1.004.
			# Their minimum obeys the larger bound. Pad for Vector2 rounding.
			dry = city.water_clearance(bounds.get_center()) > .05 + 1.004 * bounds.size.length() * .5 + .001

	func visit(city: RefCounted, at: Vector2, slot: int, first: int, second: int, result: Dictionary) -> bool:
		var y: float
		var kind: Variant
		if fast != null:
			y = fast.sample_height(at, dry)
			kind = fast.sample_kind
		else:
			var sample: Dictionary = callback.call(at)
			y = sample.y
			kind = sample.kind
		var code: int = codes.get(kind, 0)
		if code == 0:
			code = codes.size()+1
			if "step" in str(kind):
				code = -code
			codes[kind] = code
		if code == 2 or (code == 1 and not dry and city.water_clearance(at) < .05):
			result.reason = "road_surface_gap" if code == 2 else "water_obstruction"
			result.blocked_at = at
			return false
		# Keep the first failing peer and the maxima up to that peer. Original
		# heights are doubles, including porch divisions and interpolated terrain.
		for order in range(2):
			var peer := first if order == 0 else second
			if peer < 0 or kinds[peer] == 0 or heights[peer] == y:
				continue
			var rise := absf(y-heights[peer])
			var distance := at.distance_to(positions[peer])
			var allowed := Roads.MAX_GRADE*distance+.002
			var stepped := code < 0 or code != kinds[peer]
			if stepped:
				allowed += Roads.STEP_HEIGHT
			else:
				result.max_grade = maxf(result.max_grade, rise/maxf(distance,.000001))
			result.max_rise = maxf(result.max_rise, rise)
			if rise > allowed:
				result.reason = "unsupported_corridor_height"
				result.blocked_at = at
				return false
		heights[slot] = y
		kinds[slot] = code
		positions[slot] = at
		result.samples += 1
		return true

static func leg(city: RefCounted, start: Vector2, target: Vector2, tangent: Vector2, road: Dictionary, surface: Callable, result: Dictionary) -> bool:
	var count := maxi(1,ceili(start.distance_to(target)/SPACING))
	var lateral_count := ceili(2.*HALF_WIDTH/SPACING)
	var offsets := PackedVector2Array()
	for column in range(lateral_count+1):
		offsets.append(tangent*lerpf(-HALF_WIDTH,HALF_WIDTH,float(column)/lateral_count))
	var bounds := Rect2(start,Vector2.ZERO).expand(target).grow(HALF_WIDTH*tangent.length())
	var row := SampleRow.new(offsets.size(), city, surface, bounds)
	for i in range(count+1):
		var center := start.lerp(target,float(i)/count)
		if not result.has("road_edge_at") and city._water_stroke_distance(center,road.points)<=float(road.width)*.5+.002:
			result.road_edge_at = center
		for column in range(offsets.size()):
			if not row.visit(city, center+offsets[column], column, column, column-1, result):
				return false
	return true

static func corner(city: RefCounted, at: Vector2, surface: Callable, result: Dictionary) -> bool:
	var radius := ceili(HALF_WIDTH/SPACING)
	var samples_before: int = result.samples
	var row := SampleRow.new(2*radius+1, city, surface, Rect2(at,Vector2.ZERO).grow(HALF_WIDTH))
	for z in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var column := x+radius
			if x*x+z*z > radius*radius:
				row.kinds[column] = 0
				continue
			var point := at+Vector2(Vector2i(x,z))*(HALF_WIDTH/radius)
			if not row.visit(city, point, column, column-1, column, result):
				return false
	result.corner_samples = int(result.samples)-samples_before
	return true

static func supported(city:RefCounted,sample:Dictionary,peers:Array,result:Dictionary)->bool:
	if sample.kind=="road_gap":result.reason="road_surface_gap";result.blocked_at=sample.at;return false
	# A road/step deck can support a wet footprint; bare water cannot.
	if sample.kind=="ground" and city.water_clearance(sample.at)<.05:result.reason="water_obstruction";result.blocked_at=sample.at;return false
	for peer:Dictionary in peers:
		if sample.y == peer.y: continue
		var rise:=absf(float(sample.y)-float(peer.y));var distance:float=Vector2(sample.at).distance_to(peer.at)
		var allowed:=Roads.MAX_GRADE*distance+.002
		var stepped:bool=sample.kind!=peer.kind or "step" in str(sample.kind)
		if stepped:allowed+=Roads.STEP_HEIGHT
		result.max_rise=maxf(float(result.max_rise),rise)
		if not stepped:result.max_grade=maxf(float(result.max_grade),rise/maxf(distance,.000001))
		if rise>allowed:result.reason="unsupported_corridor_height";result.blocked_at=sample.at;return false
	result.samples+=1
	return true
static func diagnostic(result:Dictionary)->Dictionary:
	result.max_rise=snappedf(result.max_rise,.000001);result.max_grade=snappedf(result.max_grade,.000001)
	return result
