extends RefCounted
## Seams join edge jambs only. Roads and the actual entry approach win.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const Sites=preload("res://scripts/world/city_creation_porch_sites.gd")
const Wall=preload("res://scripts/visual/city_creation_wall_material.gd")

static func _poly_bounds(polygon: PackedVector2Array) -> Rect2:
	var b := Rect2(polygon[0], Vector2.ZERO)
	for p: Vector2 in polygon: b = b.expand(p)
	return b

static func clear(city,plan:Dictionary,renderer=null)->bool:
	var poly: PackedVector2Array = plan.polygon
	var pbounds := _poly_bounds(poly)
	var road_reach := pbounds.grow(2.5)
	for road:Dictionary in city.roads:
		var pts: Array = road.points
		var rmin_x := INF; var rmax_x := -INF; var rmin_y := INF; var rmax_y := -INF
		for pt: Array in pts:
			var px := float(pt[0]); var py := float(pt[1])
			if px < rmin_x: rmin_x = px
			if px > rmax_x: rmax_x = px
			if py < rmin_y: rmin_y = py
			if py > rmax_y: rmax_y = py
		var rw := float(road.width) * 0.5 + 0.05
		if rmax_x + rw < pbounds.position.x or rmin_x - rw > pbounds.end.x or rmax_y + rw < pbounds.position.y or rmin_y - rw > pbounds.end.y:
			continue
		for i in range(1,pts.size()):
			if Sites.capsule(poly,Vector2(pts[i-1][0],pts[i-1][1]),Vector2(pts[i][0],pts[i][1]),float(road.width)*.5+.03):return false
	var frontages: Dictionary = city.get_meta("prepared_frontages", {})
	var owner_id := str(plan.owner)
	var other_id := str(plan.other)
	var house_reach := pbounds.grow(4.5)
	for house:Dictionary in city.houses:
		var ox := float(house.origin[0]); var oy := float(house.origin[1])
		# Quick coarse origin filter before exact house bounds check.
		if house.cells.size() <= 4 and (ox < house_reach.position.x - 3.6 or ox > house_reach.end.x + 3.6 or oy < house_reach.position.y - 3.6 or oy > house_reach.end.y + 3.6):
			continue
		var hb := Frame.house_bounds(house)
		if not hb.grow(2.6).intersects(pbounds, true):
			continue
		var hid := str(house.id)
		var entries: Array = frontages[hid] if frontages.has(hid) else (renderer.house_entrances(hid) if renderer != null else city.house_entrances(hid))
		for entry:Dictionary in entries:
			if Sites.capsule(poly,entry.wall_at,entry.clearance_at,.40):return false
		if hid == owner_id or hid == other_id:continue
		if not hb.intersects(pbounds, true):continue
		for cell:Dictionary in house.cells:
			var bottom:=float(house.get("base_y",0.))+int(cell.level)*1.7
			if bottom<plan.high and bottom+1.7>plan.low and Frame.boxes_overlap({"polygon":poly},Frame.footprint(house,cell)):return false
	return true

static func prism(r,parent:Node3D,house:Dictionary,polygon:PackedVector2Array,low:float,high:float,color:Color,label:String)->MeshInstance3D:
	var vertices:Array=[];var indices:=Geometry2D.triangulate_polygon(polygon)
	for i in range(0,indices.size(),3):
		for index:int in [indices[i+2],indices[i+1],indices[i]]:var p:=polygon[index];vertices.append(Vector3(p.x,high,p.y))
		for index:int in [indices[i],indices[i+1],indices[i+2]]:var p:=polygon[index];vertices.append(Vector3(p.x,low,p.y))
	for i in range(polygon.size()):
		var a:=Vector3(polygon[i].x,low,polygon[i].y);var b:=Vector3(polygon[(i+1)%polygon.size()].x,low,polygon[(i+1)%polygon.size()].y);var up:=Vector3.UP*(high-low)
		vertices.append_array([a,b,a+up,b,b+up,a+up])
	# Finish runs after hinge deformation and before root yaw; undo yaw only.
	var yaw := Frame.yaw(house)
	if not is_zero_approx(yaw):
		var origin:=Frame.origin(house)
		for i in range(vertices.size()):
			var at:=origin+(Vector2(vertices[i].x,vertices[i].z)-origin).rotated(yaw);vertices[i]=Vector3(at.x,vertices[i].y,at.y)
	var mesh:MeshInstance3D=Wall.apply(r._triangles(parent,vertices,color),Wall.Kind.STONE);mesh.name=label;return mesh

static func build(r,parent:Node3D,house:Dictionary)->void:
	var active:Array=[];var rejected:=0;var palette:Array=parent.get_meta("palette_colors",[])
	if palette.is_empty():return
	for plan:Dictionary in r.building_context.party_joints.get(str(house.id),[]):
		var cap:PackedVector2Array=Geometry2D.offset_polygon(plan.polygon,.025,Geometry2D.JOIN_MITER)[0]
		var clearance:Dictionary=plan.duplicate();clearance.polygon=cap
		if not clear(r.state,clearance,r):rejected+=1;continue
		var node:=Node3D.new();node.name=plan.kind+"_"+str(active.size());parent.add_child(node);node.set_meta("party_joint",plan)
		prism(r,node,house,plan.polygon,plan.low,plan.high-.08,palette[0].lerp(Color("b7ac96"),.6),"JointStoneShaft")
		prism(r,node,house,cap,plan.high-.08,plan.high,palette[0].lerp(Color("e8ddbd"),.65),"JointStoneCap")
		var body:=StaticBody3D.new();body.name="JointPick";body.set_meta("house_id",str(house.id));body.set_meta("cell_id",plan.cell_id);body.set_meta("party_joint",plan.kind);node.add_child(body)
		var faces:=PackedVector3Array()
		for mesh:MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):faces.append_array(mesh.mesh.get_faces())
		var collision:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new();shape.set_faces(faces);shape.backface_collision=true;collision.shape=shape;body.add_child(collision);active.append(plan)
	parent.set_meta("party_joints",{"active":active,"rejected":rejected})
