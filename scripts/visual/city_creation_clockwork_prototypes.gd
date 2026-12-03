extends RefCounted
## Four explicit recipes replace the mansard; old automatic works keep their roof.
const Parts=preload("res://scripts/visual/city_creation_clockwork_parts.gd")
const Pick=preload("res://scripts/visual/city_creation_roof_pick.gd")
const Choice=preload("res://scripts/world/city_creation_architecture_choice.gd")
static func prepare(city,house:Dictionary,tops:Array)->Array:
	var result:Array=[];var kind:=str(house.architecture);var own:Array=[]
	for row:Dictionary in tops:
		if row.house==str(house.id):own.append(row)
	own.sort_custom(func(a,b):return str(a.cell.id)<str(b.cell.id) if is_equal_approx(a.base,b.base) else float(a.base)>float(b.base))
	for row:Dictionary in own:
		var sides:Array=[]
		for side:Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var joined:=false
			for other:Dictionary in tops:
				if not is_equal_approx(float(other.base),float(row.base)) or Vector2(other.center).distance_to(Vector2(row.center)+side*1.8)>.002:continue
				var neighbour:Dictionary=city.houses[city._house_index(str(other.house))]
				if neighbour.get("architecture","")==kind:joined=true;break
			if not joined:sides.append(side)
		result.append({"prototype":kind,"cell":row.cell,"center":row.center,"base":row.base,"feature":row==own[0],"sides":sides,"metadata":{"cell_id":str(row.cell.id),"prototype":kind,"bounds":Rect2(Vector2(row.center)-Vector2.ONE*.9,Vector2.ONE*1.8),"base":row.base}})
	return result
static func install(r,root:Node3D,house:Dictionary,data:Dictionary)->void:
	var node:=Node3D.new();root.add_child(node);node.name="ClockworkPrototype_"+str(data.cell.id)
	node.position=Vector3(data.center.x,data.base,data.center.y);node.set_meta("clockwork_prototype",data.prototype)
	var stone:Material=Parts.material(r,Color("d9c6a3"),Parts.Wall.Kind.STONE)
	var copper:Material=Parts.metal(r,Color("a88c58"))
	var iron:Material=Parts.metal(r,Color("40524f"))
	var slate:Material=Parts.material(r,Color("43585b"),Parts.Wall.Kind.SLATE)
	r._box(node,Vector3(1.8,.10,1.8),Vector3(0,.025,0),stone)
	match str(data.prototype):
		"sawtooth_atrium":_saw(r,node,data,slate,copper,iron)
		"clock_turret":_clock(r,node,bool(data.feature),slate,copper,stone,iron)
		"iron_conservatory":_vault(r,node,data,copper,iron)
		"guild_arcade":_guild(r,node,house,data,slate,stone,copper)
	var body:=StaticBody3D.new();node.add_child(body)
	body.set_meta("house_id",str(house.id));body.set_meta("cell_id",str(data.cell.id));body.set_meta("cell",data.cell.duplicate(true))
	if data.prototype=="sawtooth_atrium":
		Pick.attach(body,node.get_meta("atrium_roof_bounds"),"ClockworkPrototypePick")
		if node.has_meta("atrium_vent_bounds"):Pick.attach(body,node.get_meta("atrium_vent_bounds"),"AtriumVentPick")
	else:Pick.from_children(body,node,"ClockworkPrototypePick")
	var metadata:Array=root.get_meta("clockwork_prototypes",[]);metadata.append(data.metadata);root.set_meta("clockwork_prototypes",metadata)
	root.set_meta("prototype_caption",Choice.label(str(data.prototype)))
static func _saw(r,node:Node3D,data:Dictionary,slate:Material,copper:Material,iron:Material)->void:
	var parts:Array=[]
	preload("res://scripts/world/city_creation_clockwork_pitched_types.gd").saw(parts,.66/.6,data.sides,data.feature)
	var materials:={"slate":slate,"copper":copper,"iron":iron};materials.merge(Parts.atrium_materials(r))
	var surfaces:Dictionary={}
	var bounds:={"atrium_roof_bounds":AABB(Vector3(-.9,-.025,-.9),Vector3(1.8,.10,1.8))}
	for part:Dictionary in parts:
		if not surfaces.has(part.material):surfaces[part.material]=[]
		surfaces[part.material].append_array(part.vertices)
		var key:="atrium_vent_bounds" if str(part.name).begins_with("AtriumVent") else "atrium_roof_bounds"
		var box:AABB=bounds.get(key,AABB(part.vertices[0],Vector3.ZERO))
		for point:Vector3 in part.vertices:box=box.expand(point)
		bounds[key]=box
	for key:String in bounds:node.set_meta(key,bounds[key])
	for finish:String in surfaces:
		var mesh:MeshInstance3D=r._triangles(node,surfaces[finish],Color.WHITE)
		mesh.name="Atrium_"+finish;mesh.material_override=materials[finish]
static func _clock(r,node:Node3D,feature:bool,slate:Material,copper:Material,stone:Material,iron:Material)->void:
	for side:float in [-1.,1.]:
		Parts.quad(r,node,Vector3(side*.9,.10,-.9),Vector3(side*.9,.10,.9),Vector3(0,.52,.9),Vector3(0,.52,-.9),slate,"CopperHipShoulder")
	for z:float in [-.9,.9]:Parts.face(r,node,[Vector3(-.9,.1,z),Vector3(.9,.1,z),Vector3(0,.52,z)],stone,"ClockShoulderEnd")
	if not feature:return
	r._cylinder(node,.59,.59,1.14,Vector3(0,.63,0),stone,8).name="OctagonalClockDrum"
	r._cylinder(node,.66,.66,.10,Vector3(0,1.22,0),copper,8)
	r._cylinder(node,.65,.06,.53,Vector3(0,1.52,0),copper,8).name="CopperClockSpire"
	r._cylinder(node,.084,.063,.056,Vector3(0,1.793,0),copper,8).name="ClockSpireFinialSocket"
	var seam:Material=Parts.metal(r,Color("bb9b66"))
	r._cylinder(node,.661,.661,.025,Vector3(0,1.202,0),seam,8).name="CopperCorniceBand"
	for i in range(8):
		var angle:=TAU*float(i)/8.
		var radial:=Vector3(sin(angle),0,cos(angle))
		Parts.beam(r,node,radial*.643+Vector3.UP*1.273,radial*.074+Vector3.UP*1.773,.024,seam)
	r._cylinder(node,.035,.035,.20,Vector3(0,1.86,0),iron,8)
	var arrow:MeshInstance3D=r._box(node,Vector3(.37,.022,.028),Vector3(0,1.925,0),copper)
	arrow.name="ClockSpireVane"
	var tip:=PackedVector2Array([Vector2(.22,1.925),Vector2(.12,1.977),Vector2(.12,1.873)])
	var faces:=preload("res://scripts/visual/city_creation_architecture.gd")._extrude(tip,.028)
	var head:MeshInstance3D=r._triangles(node,faces,Color.WHITE)
	head.name="ClockVaneArrowhead";head.material_override=copper
	r._box(node,Vector3(.058,.075,.030),Vector3(-.147,1.925,0),copper).name="ClockVaneTail"
	for angle:float in [0.,PI*.5,PI,PI*1.5]:Parts.dial(r,node,angle,stone,iron,copper)
static func _vault(r,node:Node3D,data:Dictionary,copper:Material,iron:Material)->void:
	var glass:Material=r.conservatory.ensure_roof_material(true)
	for i in range(14):
		var a:float=PI*float(i)/14.;var b:float=PI*float(i+1)/14.
		var p:=Vector2(cos(a)*.86,.22+sin(a)*.82);var q:=Vector2(cos(b)*.86,.22+sin(b)*.82)
		Parts.quad(r,node,Vector3(p.x,p.y,-.9),Vector3(p.x,p.y,.9),Vector3(q.x,q.y,.9),Vector3(q.x,q.y,-.9),glass,"BarrelGlazing")
	for z:float in [-.88,0.,.88]:Parts.arch(r,node,z,.22,.88,.84,iron)
	for index:int in [3,7,11]:
		var angle:=PI*float(index)/14.
		var at:=Vector3(cos(angle)*.867,.22+sin(angle)*.827,0)
		var purlin:MeshInstance3D=r._box(node,Vector3(.033,.026,1.8),at,iron)
		purlin.rotation.z=atan2(sin(angle),cos(angle))-PI*.5
		purlin.name="ConservatoryPurlin"
	for x:float in [-.86,.86]:
		for z:float in [-.88,0.,.88]:
			r._box(node,Vector3(.064,.060,.071),Vector3(x,.235,z),copper).name="ConservatoryRibShoe"
	for x:float in [-.88,.88]:
		Parts.beam(r,node,Vector3(x,.10,-.9),Vector3(x,.10,.9),.075,copper)
		Parts.beam(r,node,Vector3(x,.10,-.9),Vector3(x,.24,-.9),.065,iron)
	for z:float in [-.9,.9]:
		if Vector2(0,signf(z)) in data.sides:
			for i in range(14):
				var a:float=PI*float(i)/14.;var b:float=PI*float(i+1)/14.
				Parts.face(r,node,[Vector3(0,.22,z),Vector3(cos(a)*.86,.22+sin(a)*.82,z),Vector3(cos(b)*.86,.22+sin(b)*.82,z)],glass,"ConservatoryEndGlass")
	_plant_trays(r,node)

static func _plant_trays(r,node:Node3D)->void:
	var clay:Material=Parts.material(r,Color("a46d51"),Parts.Wall.Kind.TERRACOTTA)
	var rim:Material=Parts.material(r,Color("bf8664"),Parts.Wall.Kind.TERRACOTTA)
	var leaves:=[Color("465c3c"),Color("65804d"),Color("8b995a")]
	var crowns:Array=[]
	for _tone in leaves.size():
		var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES);crowns.append(surface)
	var mesh:=SphereMesh.new()
	mesh.radius=1.;mesh.height=2.;mesh.radial_segments=7;mesh.rings=3
	for x:float in [-.60,.60]:
		for z:float in [-.55,.55]:
			var at:=Vector3(x,0,z)
			r._cylinder(node,.096,.133,.158,at+Vector3.UP*.155,clay,8)
			r._cylinder(node,.140,.141,.028,at+Vector3.UP*.227,rim,8).name="ConservatoryPlanterLip"
			var rotate:=.4 if x*z>0. else 1.4
			for i in range(7):
				var theta:=rotate+TAU*float(i)/7.
				var spread:=.074+.023*float(i%2)
				var center:=at+Vector3(cos(theta)*spread,.32+.035*float(i%3),sin(theta)*spread)
				var basis:=Basis(Vector3.UP,-theta)*Basis(Vector3.FORWARD,-.52)
				var crown:SurfaceTool=crowns[i%3]
				crown.append_from(mesh,0,Transform3D(basis.scaled_local(Vector3(.052,.13,.046)),center))
	for index in crowns.size():
		var plant:=MeshInstance3D.new();plant.name="ConservatoryLeafClusters"
		plant.mesh=crowns[index].commit()
		plant.material_override=Parts.material(r,leaves[index],Parts.Wall.Kind.PLASTER)
		node.add_child(plant)
static func _guild(r,node:Node3D,house:Dictionary,data:Dictionary,slate:Material,stone:Material,copper:Material)->void:
	Parts.quad(r,node,Vector3(-.9,.12,-.9),Vector3(-.9,.12,.9),Vector3(0,.68,.9),Vector3(0,.68,-.9),slate,"GuildGableLeft")
	Parts.quad(r,node,Vector3(0,.68,-.9),Vector3(0,.68,.9),Vector3(.9,.12,.9),Vector3(.9,.12,-.9),slate,"GuildGableRight")
	for side:Vector2 in data.sides:
		if absf(side.y)<.5:continue
		Parts.face(r,node,[Vector3(-.9,.10,side.y*.9),Vector3(.9,.10,side.y*.9),Vector3(0,.68,side.y*.9)],stone,"GuildStonePediment")
		Parts.beam(r,node,Vector3(-.92,.12,side.y*.92),Vector3(.92,.12,side.y*.92),.10,copper)
	if not data.feature:return
	arcade(r,node,house,data,stone)
static func arcade(r,node:Node3D,house:Dictionary,data:Dictionary,stone:Material)->void:
	var brick:Material=Parts.material(r,Color("a8664e"),Parts.Wall.Kind.TERRACOTTA)
	for cell:Dictionary in house.cells:
		if int(cell.level)!=0 or cell.kind!="room":continue
		for side:Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			if not r.building_context.neighbor(house,cell,Vector2i(side),0,true).is_empty():continue
			var porch:=Node3D.new();node.add_child(porch);porch.name="GroundBrickArcade"
			var at:=Vector2(house.origin[0]+cell.x*1.8,house.origin[1]+cell.z*1.8)
			porch.position=Vector3(at.x-data.center.x,float(house.get("base_y",0.))-float(data.base),at.y-data.center.y);porch.rotation.y=atan2(side.x,side.y)
			Parts.arch(r,porch,1.04,1.05,.76,.44,brick,.115)
			for x:float in [-.77,.77]:
				r._box(porch,Vector3(.16,1.03,.28),Vector3(x,.54,1.04),brick)
				r._box(porch,Vector3(.22,.10,.34),Vector3(x,1.04,1.04),stone)
			r._box(porch,Vector3(1.8,.12,.35),Vector3(0,1.55,1.02),stone)
