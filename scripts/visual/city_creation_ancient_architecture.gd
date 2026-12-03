extends RefCounted
## Greek domestic porticoes and Roman insula/rotunda vocabulary, authored cells intact.
const Mass=preload("res://scripts/visual/city_creation_ancient_mass.gd")
const Wall=preload("res://scripts/visual/city_creation_wall_material.gd")
const Arch=preload("res://scripts/visual/city_creation_architecture.gd")
const Pick=preload("res://scripts/visual/city_creation_roof_pick.gd")
const Hinge=preload("res://scripts/world/city_creation_house_hinge.gd")
static func active(house:Dictionary,era:String)->bool:
	return era=="pastoral" and not house.has("signature") and house.get("style","") not in ["timber","round_tower"]
static func material(color:Color,kind:int=Wall.Kind.STONE)->Material:
	return Wall.source(color,null,"component",kind)
static func openings(r,job,frame,wall:Node3D,door:bool,lit:bool,width:float)->void:
	if wall.has_meta("recessed_facade"):preload("res://scripts/visual/city_creation_recessed_openings.gd").build(r,job,frame,wall,lit);return
	if door:
		r._facade(wall,job.palette,true,int(job.house.get("seed",0)),lit,width);return
	var stone:=Wall.component(r,job.palette[0].lerp(Color("e7d9b9"),.5),Wall.Kind.STONE)
	var shade:=Wall.component(r,job.palette[2].darkened(.42),Wall.Kind.PLASTER)
	if width<1.4:return
	# Deep shuttered openings have an arched head, no modern cross mullions.
	var rhythm:=preload("res://scripts/visual/city_creation_street_rhythm.gd").opening(r,job.house,frame.cell,wall)
	var radius:float=rhythm.radius;wall.set_meta("street_openings",rhythm)
	var glow_panes:Array=[]
	for x:float in rhythm.positions:
		var masonry:bool=job.style=="stone"
		var templates:Dictionary=r.get_meta("assembly_ancient_windows",{}) if r.has_meta("assembly_ancient_windows") else {}
		var key:=[x,radius,masonry]
		var meshes:Array=templates.get(key,[])
		if meshes.is_empty():
			meshes=_window_templates(x,radius,masonry)
			if templates.size()<24:templates[key]=meshes
		_install_part(wall,meshes[0],shade,"RomanArchedShutterHead")
		r._box(wall,Vector3(radius*2.,.39,.045),Vector3(x,.795,.105),shade).name="AncientShutter"
		glow_panes.append({"at":Vector3(x,.795,.1335),"size":Vector2(radius*2.-.02,.37)})
		for side:float in [-1.,1.]:r._box(wall,Vector3(.065,.44,.12),Vector3(x+side*(radius+.035),.80,.13),stone)
		for i in range(12):
			var crown:=masonry and i in [5,6]
			var block_color:Color=stone.albedo_color.lightened(.1) if crown else stone.albedo_color
			_install_part(wall,meshes[i+1],_voussoir_material(r,block_color),"RomanWindowKeystone" if crown else "RomanWindowVoussoir")
		r._box(wall,Vector3(radius*2.+.17,.07,.22),Vector3(x,.56,.15),stone)
		if job.style=="classic" and int(frame.level)==0 and x==rhythm.positions[0] and is_equal_approx(absf(wall.rotation.y),PI):
			_window_pot(r,wall,x)
	wall.set_meta("ancient_openings",true)
	var recorded:Array=job.root.get_meta("ancient_window_panes",[])
	recorded.append({"cell_id":str(frame.cell.id),"side":Vector2i(roundi(wall.basis.z.x),roundi(wall.basis.z.z)),"frame":job.root.global_transform.affine_inverse()*wall.global_transform,"windows":glow_panes})
	job.root.set_meta("ancient_window_panes",recorded)

static func _window_templates(x:float,radius:float,masonry:bool)->Array:
	var head:Array[Vector3]=[]
	var meshes:Array=[null]
	for i in range(12):
		var a:=PI*i/12.;var b:=PI*(i+1)/12.
		var p:=Vector2(cos(a)*radius,.99+sin(a)*radius)
		var q:=Vector2(cos(b)*radius,.99+sin(b)*radius)
		head.append_array([Vector3(x,.99,.105),Vector3(x+p.x,p.y,.105),Vector3(x+q.x,q.y,.105)])
		# Keep x inside each source vertex, matching the original rounding and
		# the component bounds used by the wall shader during batching.
		var polygon:=PackedVector2Array([Vector2(x+cos(a)*radius,.99+sin(a)*radius),Vector2(x+cos(b)*radius,.99+sin(b)*radius),Vector2(x+cos(b)*(radius+.07),.99+sin(b)*(radius+.07)),Vector2(x+cos(a)*(radius+.07),.99+sin(a)*(radius+.07))])
		meshes.append(_immutable_triangles(Arch._extrude(polygon,.225 if masonry and i in [5,6] else .19)))
	meshes[0]=_immutable_triangles(head)
	return meshes

static func _immutable_triangles(faces:Array[Vector3])->ArrayMesh:
	var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,faces.size(),3):
		surface.add_vertex(faces[i]);surface.add_vertex(faces[i+2]);surface.add_vertex(faces[i+1])
	surface.generate_normals();surface.index()
	var mesh:=surface.commit();mesh.set_meta("creation_immutable_prefab",true)
	return mesh

static func _install_part(parent:Node3D,mesh:Mesh,finish:Material,label:String)->void:
	var instance:=MeshInstance3D.new();instance.mesh=mesh;instance.material_override=finish;instance.name=label
	parent.add_child(instance)

static func _voussoir_material(r,color:Color)->StandardMaterial3D:
	var key:="ancient_opening/"+str(color)
	if not r.materials.has(key):
		var finish:=Wall.source(color,null,"component",Wall.Kind.STONE)
		finish.cull_mode=BaseMaterial3D.CULL_DISABLED
		r.materials[key]=finish
	return r.materials[key]

static func _window_pot(r,wall:Node3D,x:float)->void:
	var clay:=Wall.component(r,Color("ad7457"),Wall.Kind.TERRACOTTA)
	r._box(wall,Vector3(.19,.031,.15),Vector3(x,.448,.182),clay).name="ClaySillSupport"
	r._cylinder(wall,.075,.105,.072,Vector3(x,.494,.171),clay,8).name="ClaySillPot"
	var leaf:=Wall.component(r,Color("738460"),Wall.Kind.PLASTER)
	for side:float in [-1.,1.]:
		var stem:MeshInstance3D=r._box(wall,Vector3(.078,.055,.065),Vector3(x+side*.044,.546,.195),leaf)
		stem.rotation.z=-side*.40
static func facade(r,job,frame,wall:Node3D,door:bool,width:float)->void:
	var color:Color=job.palette[0].lerp(Color("e6d8b8"),.48);var stone:=Wall.component(r,color,Wall.Kind.STONE)
	var detail:=Node3D.new();detail.name="AncientElevation";wall.add_child(detail)
	detail.set_meta("ancient_order","doric" if int(frame.level)==0 else "roman_insula")
	r._box(detail,Vector3(width+.04,.11,.24),Vector3(0,1.54,.07),stone).name="AncientArchitrave"
	r._box(detail,Vector3(width+.12,.08,.31),Vector3(0,1.65,.07),stone).name="AncientCornice"
	var portico:bool=door and int(frame.level)==0 and width>=1.4 and Mass.temple(job.house).is_empty() and Mass.Villa.plan(job.house).is_empty()
	portico=portico and not job.primary.is_empty() and str(job.primary.cell_id)==str(frame.cell.id) and job.primary.side==Vector2i(roundi(wall.basis.z.x),roundi(wall.basis.z.z))
	_triglyphs(r,detail,stone,width,portico or not is_zero_approx(Hinge.angle(job.house)))
	if not portico:return
	# Two columns leave the original doorway and its approach clear.
	for x:float in [-.64,.64]:column(r,detail,Vector3(x,.10,.34),1.22,.10,stone)
	r._box(detail,Vector3(1.70,.11,.61),Vector3(0,1.39,.29),stone)
	if job.house.get("architecture","")=="townhouse":r._box(detail,Vector3(1.70,.08,.62),Vector3(0,1.47,.29),stone).name="RomanEntryLintel"
	elif not preload("res://scripts/world/city_creation_portico_roof_pitch.gd").active(r.state,job.house):
		var tri:=PackedVector2Array([Vector2(-.85,1.45),Vector2(.85,1.45),Vector2(0,1.74)])
		Wall.apply(r._triangles(detail,Arch._extrude(tri,.62),color),Wall.Kind.STONE).name="GreekClosedPediment"
	var body:=StaticBody3D.new();detail.add_child(body)
	if job.hidden:r._hold_house_body(body)
	for key:String in ["house_id","cell_id","cell"]:body.set_meta(key,job.house.id if key=="house_id" else (frame.cell.id if key=="cell_id" else frame.cell))
	# Per-piece mesh collisions preserve the open central aisle.
	for mesh:MeshInstance3D in detail.find_children("*","MeshInstance3D",true,false):
		var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(mesh.mesh.get_faces())
		var collider:=CollisionShape3D.new();collider.shape=shape;collider.transform=mesh.transform;body.add_child(collider)
	detail.set_meta("clear_door_width",1.08)

static func _triglyphs(r,detail:Node3D,stone:Material,width:float,individual:bool)->void:
	var size:=Vector3(.018,.10,.035)
	var count:=maxi(2,int(width/.28))
	if individual:
		for i in range(count):
			var x:float=-width*.5+.12+i*.28
			for k in range(3):r._box(detail,size,Vector3(x+k*.035,1.57,.215),stone).name="DoricTriglyph"
		return
	# Every bar on this straight frieze has the same component height.
	var cache:Dictionary=r.get_meta("assembly_ancient_friezes",{}) if r.has_meta("assembly_ancient_friezes") else {}
	var mesh:ArrayMesh=cache.get(width)
	if mesh==null:
		var box:=BoxMesh.new()
		box.size=size
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(count):
			var x:float=-width*.5+.12+i*.28
			for k in range(3):
				surface.append_from(box,0,Transform3D(Basis.IDENTITY,Vector3(x+k*.035,1.57,.215)))
		mesh=surface.commit()
		mesh.set_meta("creation_immutable_prefab",true)
		if cache.size()<24:cache[width]=mesh
	_install_part(detail,mesh,stone,"DoricTriglyphFrieze")
static func column(r,parent:Node3D,at:Vector3,height:float,radius:float,stone:Material)->void:
	var cache:Variant=r.get_meta("assembly_doric_shafts") if r.has_meta("assembly_doric_shafts") else null
	var key:=[at,height,radius]
	var shaft:MeshInstance3D
	if cache!=null and cache.has(key):
		shaft=MeshInstance3D.new()
		shaft.mesh=cache[key]
		parent.add_child(shaft)
	else:
		shaft=_doric_shaft(r,parent,at,height,radius,stone)
		if cache!=null and cache.size()<128:
			cache[key]=shaft.mesh
	shaft.material_override=stone;shaft.name="DoricFlutedShaft"
	r._box(parent,Vector3(radius*2.7,.09,radius*2.7),at+Vector3.UP*.045,stone).name="DoricStylobate"
	r._cylinder(parent,radius*.8,radius*1.3,.10,at+Vector3.UP*(height-.12),stone,20).name="DoricEchinus"
	r._box(parent,Vector3(radius*2.9,.08,radius*2.9),at+Vector3.UP*(height-.03),stone).name="DoricAbacus"

static func _doric_shaft(r,parent:Node3D,at:Vector3,height:float,radius:float,stone:Material)->MeshInstance3D:
	var faces:Array[Vector3]=[];var rings:=6;var sectors:=40
	for j in range(rings):
		for i in range(sectors):
			var q:Array[Vector3]=[]
			for ij:Vector2i in [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,j+1),Vector2i(i,j+1)]:
				var t:=float(ij.y)/rings;var a:=TAU*ij.x/sectors;var rad:=radius*(1.-.21*t+.065*sin(PI*t))*(1.-.075*cos(a*20.))
				q.append(at+Vector3(cos(a)*rad,.12+t*(height-.27),sin(a)*rad))
			faces.append_array([q[0],q[2],q[1],q[0],q[3],q[2]])
	return r._triangles(parent,faces,stone.albedo_color)
static func roofs(r,parent:Node3D,house:Dictionary,palette:Array)->void:
	if preload("res://scripts/world/city_creation_portico_roof_pitch.gd").active(r.state,house):
		Mass.roof(r,parent,house,palette,load("res://scripts/visual/city_creation_ancient_architecture.gd"))
		preload("res://scripts/visual/city_creation_portico_roof_pitch.gd").build(r,parent,house,palette);return
	if preload("res://scripts/visual/city_creation_ancient_extensions.gd").roofs(r,parent,house,palette):return
	if Mass.roof(r,parent,house,palette,load("res://scripts/visual/city_creation_ancient_architecture.gd")):return
	var domes:Dictionary=parent.get_meta("dome_cells",{});var count:=0
	var pitch_scale:=1. if preload("res://scripts/world/city_creation_roof_pitch_geometry.gd").degrees(house)>=0. else .48
	for patch:Dictionary in r.building_context.roof_patches(str(house.id)):
		if domes.has(str(patch.cell_id)):continue
		patch=preload("res://scripts/visual/city_creation_organic_corners.gd").patch(r,house,patch,null)
		var cell:Dictionary=house.cells.filter(func(c):return str(c.id)==str(patch.cell_id))[0]
		var eave:float=float(house.get("base_y",0.))+(int(cell.level)+1)*1.7
		var faces:Array[Vector3]=[]
		for p:Vector3 in patch.vertices:faces.append(Vector3(p.x,eave+(p.y-eave)*pitch_scale,p.z))
		preload("res://scripts/visual/city_creation_gable_trim.gd").prepare_part(parent,patch.merged({"vertices":faces,"height":float(patch.get("height",0.))*pitch_scale,"base_y":eave+(float(patch.base_y)-eave)*pitch_scale},true),{},domes)
		var tile:bool=patch.surface=="roof"
		var color:Color=palette[1] if tile else palette[0].lerp(Color("e4d5b5"),.45)
		var mesh:MeshInstance3D=preload("res://scripts/visual/city_creation_ancient_roof_finish.gd").surface(r,parent,patch,faces,color,tile)
		mesh.name="AncientLowTileRoof" if tile else "AncientPedimentTympanum"
		count+=1
		var triangles:=PackedVector3Array()
		var mesh_faces:=mesh.mesh.get_faces()
		for i in range(0,mesh_faces.size(),3):
			var a:=mesh_faces[i];var b:=mesh_faces[i+1];var c:=mesh_faces[i+2]
			if (b-a).cross(c-a).length_squared()>=.00000000001:triangles.append_array([a,b,c])
		if triangles.is_empty():continue
		var body:=StaticBody3D.new();parent.add_child(body);body.set_meta("house_id",house.id);body.set_meta("cell_id",cell.id);body.set_meta("cell",cell)
		if tile and preload("res://scripts/world/city_creation_boathouse_roof_pitch.gd").authored(house):body.set_meta("roof_surface",true)
		var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(triangles);var collider:=CollisionShape3D.new();collider.shape=shape;body.add_child(collider)
	parent.set_meta("ancient_roof_patches",count)
static func finish(r,parent:Node3D,house:Dictionary,plans:Array)->void:
	parent.set_meta("ancient_architecture",{"order":"greek_doric_roman","saved_cells":house.cells.size()})
	if preload("res://scripts/visual/city_creation_ancient_extensions.gd").finish(r,parent,house,parent.get_meta("palette_colors")):return
	if Mass.rotunda(r,parent,house,parent.get_meta("palette_colors"),load("res://scripts/visual/city_creation_ancient_architecture.gd")):return
	Mass.Villa.build(r,parent,house,parent.get_meta("palette_colors"),load("res://scripts/visual/city_creation_ancient_architecture.gd"))
	if house.get("architecture","")=="portico" and not preload("res://scripts/world/city_creation_portico_roof_pitch.gd").active(r.state,house):parent.set_meta("portico_original_anchor",preload("res://scripts/visual/city_creation_portico_roof_pitch.gd").original_anchor(parent))
	for plan:Dictionary in plans:
		var node:=Node3D.new();node.name="RomanOculusRotunda";parent.add_child(node);node.position=Vector3(plan.center.x,plan.drum_y,plan.center.y)
		var stone:Material=material(parent.get_meta("palette_colors")[0]);var radius:=float(plan.radius)
		var faces:Array[Vector3]=[]
		for j in range(10):
			for i in range(32):
				var q:Array[Vector3]=[]
				for ij:Vector2i in [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,j+1),Vector2i(i,j+1)]:
					var a:=TAU*ij.x/32.;var t:=float(ij.y)/10.*1.35
					q.append(Vector3(cos(a)*radius*cos(t),.60+radius*sin(t),sin(a)*radius*cos(t)))
				faces.append_array([q[0],q[2],q[1],q[0],q[3],q[2]])
		var dome:MeshInstance3D=r._triangles(node,faces,stone.albedo_color);dome.material_override=stone;dome.name="RomanOpenOculusDome"
		for i in range(12):
			var a:=TAU*i/12.;column(r,node,Vector3(cos(a)*radius*.82,0,sin(a)*radius*.82),.59,.045,stone)
		r._cylinder(node,radius,radius,.10,Vector3(0,.57,0),stone,32)
		var body:=StaticBody3D.new();node.add_child(body);body.set_meta("house_id",house.id);body.set_meta("cell_id",plan.cell_ids[0]);body.set_meta("cell",house.cells.filter(func(c):return c.id==plan.cell_ids[0])[0])
		Pick.from_children(body,node,"RomanRotundaPick")
		parent.set_meta("domes",plans)
