extends RefCounted
## Derive wall openings and approach corridors from geometry, never saved flags.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const UNIT := 1.8
const SIDES := [Vector2i(0,1),Vector2i(1,0),Vector2i(-1,0),Vector2i(0,-1)]
const CONTACT := 0.92
const HALF_DOOR := 0.58
const APRON_REACH := 1.85
const APRON_LATERAL := 0.65
const Passage := preload("res://scripts/world/city_creation_passage.gd")
const DoorAuthoring := preload("res://scripts/world/city_creation_door_authoring.gd")
const ActivitySurface := preload("res://scripts/world/city_creation_activity_surface.gd")

static func ground_geometry(houses:Array,include_overhangs:bool=false)->Array:
	# Ground planners read footprints, door identities, use and base elevation.
	# Upper rooms/roofs never change those inputs. Preserve authored order and
	# complete ground-cell records so identity or kind changes still invalidate.
	var geometry:Array=[]
	for house:Dictionary in houses:
		var cells:Array=[]
		var ground:Dictionary={}
		for cell:Dictionary in house.cells:
			if int(cell.level)==0:cells.append(cell);ground[Vector2i(cell.x,cell.z)]=true
		var row:Array=[house.id,house.origin,cells,house.get("role",""),float(house.get("base_y",0.)),Frame.yaw(house),Frame.Hinge.key(house)]
		if preload("res://scripts/world/city_creation_acoustic_shell.gd").selected(house):row.append(preload("res://scripts/world/city_creation_acoustic_shell.gd").frontage_key(house))
		if house.has("custom_doors") and not house.custom_doors.is_empty():row.append(house.custom_doors)
		if house.get("architecture","")=="guildhall":row.append(["guildhall",house.get("era_theme",""),house.get("style",""),house.cells.size()])
		if include_overhangs:
			# Courtyard paving/fountains also avoid elevated terrace footprints.
			# Repeated floors over an existing footprint add no new obstruction.
			var extra:Dictionary={}
			for cell:Dictionary in house.cells:
				if not ground.has(Vector2i(cell.x,cell.z)):extra[str(int(cell.x))+":"+str(int(cell.z))]=true
			var overhangs:Array=extra.keys();overhangs.sort();row.append(overhangs)
		geometry.append(row)
	return geometry

static func porch_probe(entry: Dictionary) -> Vector2:
	return entry.wall_at + Frame.normal(entry) * 0.78

static func porch_steps(base: float, ground: float) -> Dictionary:
	# Existing level-ground doors keep their original three shallow treads.
	var bottom := minf(0.10,ground-base-0.025)
	var rise := 0.15-bottom
	var count := 3 if rise<0.20 else clampi(ceili(rise/0.12),1,10)
	return {"count":count, "bottom":bottom}

static func porch_plan(city: RefCounted,house: Dictionary,entry: Dictionary) -> Dictionary:
	var normal: Vector2 = Frame.normal(entry)
	var at := porch_probe(entry)
	var base := float(house.get("base_y",0.0))
	var ground: float = city.street_height(at)
	var steps := porch_steps(base,ground)
	var count: int = steps.count
	var bottom: float = steps.bottom
	var tangent := Vector2(normal.y, -normal.x)
	var half_w := 0.56 + float(maxi(0, count - 1)) * 0.045
	var far_z := maxf(0.84, 0.18 + float(maxi(0, count - 1)) * 0.23 + 0.16)
	var ground_left := ground
	var ground_right := ground
	var ground_far := ground
	for z_off: float in [0.22, 0.56, far_z]:
		var p_l: Vector2 = entry.wall_at + normal * z_off - tangent * half_w
		var p_c: Vector2 = entry.wall_at + normal * z_off
		var p_r: Vector2 = entry.wall_at + normal * z_off + tangent * half_w
		var h_l := minf(float(city.street_height(p_l)), float(city.ground_height(p_l)))
		var h_c := minf(float(city.street_height(p_c)), float(city.ground_height(p_c)))
		var h_r := minf(float(city.street_height(p_r)), float(city.ground_height(p_r)))
		ground_left = minf(ground_left, h_l)
		ground_right = minf(ground_right, h_r)
		if is_equal_approx(z_off, far_z):
			ground_far = minf(h_c, minf(h_l, h_r))
	var min_ground := minf(ground, minf(ground_left, minf(ground_right, ground_far)))
	var slope_drop := maxf(0.0, ground - min_ground)
	var foundation_bottom := maxf(bottom - 1.6, minf(bottom, min_ground - base - 0.08))
	return {
		"count": count,
		"bottom": bottom,
		"foundation_bottom": foundation_bottom,
		"ground_y": ground,
		"ground_left": ground_left,
		"ground_right": ground_right,
		"ground_far": ground_far,
		"min_ground_y": min_ground,
		"slope_drop": slope_drop,
		"cross_slope": ground_right - ground_left,
		"base_y": base,
		"at": at,
	}

static func center(house: Dictionary, cell: Dictionary) -> Vector2:
	return Frame.center(house,cell)

static func exposed(house: Dictionary, cell: Dictionary, side: Vector2i) -> bool:
	for other: Dictionary in house.cells:
		if int(other.level)==0 and int(other.x)==int(cell.x)+side.x and int(other.z)==int(cell.z)+side.y: return false
	return true

static func terminal(house: Dictionary, cell: Dictionary, points: Array, at_start: bool) -> Dictionary:
	if int(cell.level)!=0 or str(cell.kind)!="room" or points.size()<2: return {}
	var endpoint := Vector2(points[0][0],points[0][1]) if at_start else Vector2(points[-1][0],points[-1][1])
	var adjacent := Vector2.ZERO
	# Sample the genuine approach direction, rather than a duplicated last point.
	for offset in range(1,points.size()):
		var index := offset if at_start else points.size()-1-offset
		adjacent=Vector2(points[index][0],points[index][1])
		if adjacent.distance_to(endpoint)>0.08: break
	var outgoing := (adjacent-endpoint).normalized()
	var origin := center(house,cell)
	for side: Vector2i in SIDES:
		if not exposed(house,cell,side): continue
		var normal := Frame.direction(house,Vector2(side),cell)
		var wall_at := origin+normal*0.9
		var offset := endpoint-wall_at
		var outward := offset.dot(normal)
		if outward < -0.001 or outward > CONTACT+0.00001: continue
		if absf(offset.cross(normal)) > HALF_DOOR: continue
		if outgoing.dot(normal) < 0.42: continue
		return {"side":side,"wall_at":wall_at,"endpoint":endpoint}
	return {}

static func entrances(house: Dictionary, roads: Array, houses: Array = [], public_portal: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var passages := Passage.for_house(house,roads)
	for cell: Dictionary in house.cells:
		if int(cell.level)!=0 or str(cell.kind)!="room": continue
		for side: Vector2i in SIDES:
			if not exposed(house,cell,side): continue
			var opening: Dictionary={}
			for passage: Dictionary in passages:
				if passage.cell_id==str(cell.get("id","")) and passage.sides.has(side): opening=passage
			if not opening.is_empty():
				var lateral:Vector2=Frame.direction(house,Vector2(0,float(opening.offset)) if opening.axis.x==1 else Vector2(float(opening.offset),0),cell)
				var wall_at := center(house,cell)+Frame.direction(house,Vector2(side),cell)*0.9+lateral
				result.append({"cell_id":str(cell.get("id","")),"cell_x":int(cell.x),"cell_z":int(cell.z),"side":side,"wall_at":wall_at,"at":wall_at+Frame.direction(house,Vector2(side),cell)*0.62,"clearance_at":wall_at+Frame.direction(house,Vector2(side),cell)*0.65,"active":true,"passage":true,"road_id":str(opening.road_id)})
				continue
			var active := false
			var road_id := ""
			var wall_probe := center(house,cell) + Frame.direction(house,Vector2(side),cell) * 1.32
			for road: Dictionary in roads:
				for at_start: bool in [true,false]:
					var match := terminal(house,cell,road.points,at_start)
					if not match.is_empty() and match.side==side:
						active=true
						road_id=str(road.get("id",""))
						break
				if not active:
					var rpts: Array = road.get("points", [])
					var reach := float(road.get("width", 1.25)) * 0.5 + 0.58
					for ri in range(1, rpts.size()):
						var ra := Vector2(float(rpts[ri - 1][0]), float(rpts[ri - 1][1]))
						var rb := Vector2(float(rpts[ri][0]), float(rpts[ri][1]))
						if wall_probe.distance_to(Geometry2D.get_closest_point_to_segment(wall_probe, ra, rb)) <= reach:
							active = true
							road_id = str(road.get("id", ""))
							break
				if active: break
			var is_public:bool=public_portal.get("side",Vector2i.ZERO)==side and public_portal.get("cell_id","")==cell.id
			var custom := DoorAuthoring.custom_record(house, str(cell.get("id", "")), side)
			if not custom.is_empty() and not bool(custom.get("open", true)):
				continue
			var authored_open := not custom.is_empty() and bool(custom.get("open", false))
			if not active and not authored_open and side!=Vector2i.DOWN and not is_public: continue
			var wall_at := center(house,cell)+Frame.direction(house,Vector2(side),cell)*0.9
			var door:={"cell_id":str(cell.get("id","")),"cell_x":int(cell.x),"cell_z":int(cell.z),"side":side,"wall_at":wall_at,"at":wall_at+Frame.direction(house,Vector2(side),cell)*0.62,"clearance_at":wall_at+Frame.direction(house,Vector2(side),cell)*0.65,"active":active,"road_id":road_id}
			if authored_open:
				door.authored = true
				if bool(custom.get("primary", false)):
					door.primary = true
			if is_public and not active and side!=Vector2i.DOWN:door.public_portico=true
			result.append(door)
	var outside: Array[Dictionary] = []
	for entrance: Dictionary in result:
		var owner:Dictionary=house.cells.filter(func(c):return str(c.id)==str(entrance.cell_id))[0]
		entrance.outward=Frame.direction(house,Vector2(entrance.side),owner)
		# A true road passage is a portal into a traversable arch, even when the
		# next room belongs to a different household. Ordinary doors need air.
		if entrance.get("passage",false) or approach_clear(house,entrance.wall_at,entrance.at,houses): outside.append(entrance)
	if outside.is_empty():
		# A new neighbor can cover the old south door. Keep a real exposed exit,
		# not a phantom doorway in the shared wall or a renamed household.
		for cell: Dictionary in house.cells:
			if int(cell.level)!=0 or str(cell.kind)!="room": continue
			for side: Vector2i in SIDES:
				if not exposed(house,cell,side): continue
				var wall_at := center(house,cell)+Frame.direction(house,Vector2(side),cell)*0.9
				var at := wall_at+Frame.direction(house,Vector2(side),cell)*0.62
				if not approach_clear(house,wall_at,at,houses): continue
				outside.append({"cell_id":str(cell.get("id","")),"cell_x":int(cell.x),"cell_z":int(cell.z),"side":side,"outward":Frame.direction(house,Vector2(side),cell),"wall_at":wall_at,"at":at,"clearance_at":wall_at+Frame.direction(house,Vector2(side),cell)*0.65,"active":false,"road_id":""})
				return outside
	var ground_rooms := 0
	for c: Dictionary in house.cells:
		if int(c.level) == 0 and str(c.kind) == "room":
			ground_rooms += 1
	if ground_rooms == 2 and outside.size() > 1:
		outside = _converge_two_cell_doors(outside)
	return preload("res://scripts/world/city_creation_acoustic_shell.gd").entrances(house,roads,outside)

static func _converge_two_cell_doors(doors: Array[Dictionary]) -> Array[Dictionary]:
	# On compact 2-cell terraced houses, avoid spawning duplicate side-by-side
	# automatic doors on the exact same exterior face while preserving all
	# explicit custom_doors, primary doors, road passages, and public portals.
	var kept: Array[Dictionary] = []
	var best_auto_by_side: Dictionary = {}
	var has_explicit_on_side: Dictionary = {}
	for d: Dictionary in doors:
		var is_explicit := bool(d.get("passage", false)) or bool(d.get("authored", false)) or bool(d.get("primary", false)) or bool(d.get("public_portico", false))
		var side: Vector2i = d.side
		if is_explicit:
			kept.append(d)
			has_explicit_on_side[side] = true
			continue
		if not best_auto_by_side.has(side):
			best_auto_by_side[side] = d
		else:
			var cur: Dictionary = best_auto_by_side[side]
			var d_score := (10 if bool(d.get("active", false)) else 0) + (2 if int(d.get("cell_x", 0)) == 0 and int(d.get("cell_z", 0)) == 0 else 0)
			var c_score := (10 if bool(cur.get("active", false)) else 0) + (2 if int(cur.get("cell_x", 0)) == 0 and int(cur.get("cell_z", 0)) == 0 else 0)
			if d_score > c_score or (d_score == c_score and str(d.get("cell_id", "")) < str(cur.get("cell_id", ""))):
				best_auto_by_side[side] = d
	for side: Vector2i in best_auto_by_side:
		if not has_explicit_on_side.has(side):
			kept.append(best_auto_by_side[side])
	return kept

static func approach_clear(house: Dictionary, wall_at: Vector2, at: Vector2, houses: Array) -> bool:
	for other: Dictionary in houses:
		if str(other.id)==str(house.id): continue
		for cell: Dictionary in other.cells:
			if int(cell.level)!=0 or str(cell.kind)!="room": continue
			var rect:Variant=Frame.footprint(other,cell,.18)
			if Frame.segment(rect,wall_at,at): return false
	return true

static func blocker_signature(house: Dictionary, houses: Array) -> Array:
	var bounds := Rect2(center(house,house.cells[0]),Vector2.ZERO)
	for cell: Dictionary in house.cells:
		if int(cell.level)==0: bounds=bounds.expand(center(house,cell))
	bounds=bounds.grow(2.0)
	var result: Array = []
	for other: Dictionary in houses:
		if str(other.id)==str(house.id): continue
		for cell: Dictionary in other.cells:
			if int(cell.level)==0 and str(cell.kind)=="room" and bounds.has_point(center(other,cell)):
				result.append([str(other.id),str(cell.id),center(other,cell),float(other.get("base_y",0.0)),Frame.yaw(other),Frame.Hinge.cell_angle(other,cell)])
	return result

static func road_cell_conflict(house: Dictionary, cell: Dictionary, points: Array, width: float) -> bool:
	if Frame.transformed(house):return road_cell_conflict(Frame.zero(house),cell,Frame.points_local(house,points,cell),width)
	if not Passage.for_cell(house,cell,points,width).is_empty(): return false
	var origin := center(house,cell)
	var wall := Rect2(origin-Vector2.ONE*0.9,Vector2.ONE*UNIT)
	var shoulder_margin := clampf(width*0.28 - 0.06, 0.14, 0.38)
	var expanded := wall.grow(shoulder_margin)
	var authorized: Array[Dictionary]=[]
	for first: bool in [true,false]:
		var contact := terminal(house,cell,points,first)
		if not contact.is_empty(): authorized.append(contact)
	for index in range(1,points.size()):
		var a := Vector2(points[index-1][0],points[index-1][1])
		var b := Vector2(points[index][0],points[index][1])
		if hits_rect(a,b,wall.grow(-0.003)): return true
		if not hits_rect(a,b,expanded): continue
		var allowed := false
		for contact: Dictionary in authorized:
			var normal := Vector2(contact.side)
			var local_a: Vector2=a-contact.wall_at
			var local_b: Vector2=b-contact.wall_at
			if minf(local_a.dot(normal),local_b.dot(normal)) < -0.001: continue
			var limit := shoulder_margin
			var distance_a := local_a.dot(normal)
			var distance_b := local_b.dot(normal)
			if distance_a>limit and distance_b<limit:
				local_a=local_a.lerp(local_b,(distance_a-limit)/(distance_a-distance_b))
			elif distance_b>limit and distance_a<limit:
				local_b=local_b.lerp(local_a,(distance_b-limit)/(distance_b-distance_a))
			if absf(local_a.cross(normal))>HALF_DOOR or absf(local_b.cross(normal))>HALF_DOOR: continue
			if absf((b-a).normalized().dot(normal))<0.42: continue
			allowed=true
			break
		if not allowed: return true
	return false

static func hits_rect(a: Vector2,b: Vector2,rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b): return true
	var corners := [rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
	for i in range(4):
		if Geometry2D.segment_intersects_segment(a,b,corners[i],corners[(i+1)%4])!=null: return true
	return false

static func exterior_route(house: Dictionary, from: Vector2, to: Vector2, city: RefCounted) -> Array[Vector2]:
	var empty: Array[Vector2]=[]
	# Prove the existing 72cm ownership condition before constructing the
	# global obstacle graph. Distant houses cannot own this exterior prefix.
	var owns:=false
	for room:Dictionary in house.cells:
		if int(room.level)!=0:continue
		var rect:Variant=Frame.footprint(house,room)
		if not Frame.contains(rect,from) and Frame.contains(Frame.grow(rect,.72),from):owns=true;break
	if not owns:return empty
	var nearby := false
	var candidates: Array[Vector2]=[from,to]
	var obstacles:Array=[]
	for landmark:Dictionary in city.placed_landmarks:
		var fp:Variant=load("res://scripts/world/city_creation_placed_landmarks.gd").footprint(landmark,.24);obstacles.append(fp);candidates.append_array(Frame.corners(Frame.grow(fp,.08)))
	for row: Dictionary in city.houses:
		for cell: Dictionary in row.cells:
			if int(cell.level)!=0: continue
			var footprint:Variant=Frame.footprint(row,cell)
			obstacles.append(Frame.grow(footprint,.20))
			if str(row.id)!=str(house.id): continue
			if not Frame.contains(footprint,from) and Frame.contains(Frame.grow(footprint,.72),from): nearby=true
			candidates.append_array(Frame.corners(Frame.grow(footprint,.26)))
	if not nearby: return empty
	var points: Array[Vector2]=[]
	for at: Vector2 in candidates:
		var valid: bool = city.WORLD_RECT.has_point(at) and city.water_clearance(at)>0.12
		if valid:
			for obstacle:Variant in obstacles:
				if Frame.contains(obstacle,at):
					valid=false
					break
		if points.size()<2 and (at==from or at==to) and not valid: return empty
		if valid and not points.has(at): points.append(at)
	if points.size()<2 or points[0]!=from or points[1]!=to: return empty
	if _dry_leg(from,to,obstacles,city): return [from,to] as Array[Vector2]
	var distances := {0:0.0}
	var previous: Dictionary={}
	var queue: Array[int]=[0]
	var visited: Dictionary={}
	var total_points: int = points.size()
	while not queue.is_empty():
		var best_pos := 0
		var best_dist: float = float(distances[queue[0]])
		for qi in range(1, queue.size()):
			var qd: float = float(distances[queue[qi]])
			if qd < best_dist:
				best_dist = qd
				best_pos = qi
		var index: int = queue[best_pos]
		queue.remove_at(best_pos)
		if visited.has(index): continue
		visited[index]=true
		if index==1: break
		var current_dist: float = float(distances[index])
		if current_dist >= float(distances.get(1, INF)): break
		var p_index: Vector2 = points[index]
		for other in range(total_points):
			if other==index or visited.has(other): continue
			var distance: float = current_dist + p_index.distance_to(points[other])
			if distance >= float(distances.get(other, INF)): continue
			if not _dry_leg(p_index,points[other],obstacles,city): continue
			distances[other]=distance
			previous[other]=index
			queue.append(other)
	if not visited.has(1): return empty
	var result: Array[Vector2]=[to]
	var index := 1
	while index!=0:
		index=int(previous[index])
		result.push_front(points[index])
	return result

static func _dry_leg(a: Vector2,b: Vector2,obstacles:Array,city: RefCounted) -> bool:
	for obstacle:Variant in obstacles:
		if Frame.segment(obstacle,a,b): return false
	for step in range(ceili(a.distance_to(b)/0.12)+1):
		var at := a.move_toward(b,float(step)*0.12)
		if city.water_clearance(at)<=0.12: return false
	if not ActivitySurface.walkable(city,a,b):return false
	return true
