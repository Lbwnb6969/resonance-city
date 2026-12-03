extends RefCounted
## Original Godot facade geometry for the existing 1.8m x 1.7m room walls.
## The weave/deep material direction and #6b4c3b timber are documented in
## code_artifact.md's building families; no original game's facade solver or
## building mesh is imported here. Doors, windows, roofs and picking stay owned
## by the renderer. Every piece joins its existing static material batches.
const TIMBER := Color("6b4c3b")
const HALF_WIDTH := 0.9
const DOOR_HALF_CLEAR := 0.36
const Wall = preload("res://scripts/visual/city_creation_wall_material.gd")

static func box_mesh(renderer:Node3D,size:Vector3)->BoxMesh:
	var cache:Variant = renderer.get_meta("assembly_boxes") if renderer.has_meta("assembly_boxes") else null
	if cache != null and cache.has(size):
		return cache[size]
	var mesh := BoxMesh.new()
	mesh.size = size
	if cache != null and cache.size() < 512:
		mesh.set_meta("creation_immutable_prefab",true)
		cache[size] = mesh
	return mesh

static func wall_color(style: String,base: Color) -> Color:
	if style!="stone": return base
	# Preserve the player's finish hue through a quieter blue-grey stone mix.
	var muted := Color.from_hsv(base.h,base.s*0.40,base.v,base.a)
	return muted.lerp(Color("8b9a9b"),0.42)

static func build_details(renderer,wall: Node3D,palette: Array,door: bool,style: String,seed_value: int) -> void:
	var parts: Array[Dictionary] = []
	wall.set_meta("house_style",style)
	wall.set_meta("style_details",parts)
	if style=="timber":
		var timber := Wall.component(renderer,TIMBER,Wall.Kind.TIMBER)
		for side: float in [-1.0,1.0]:
			_box(renderer,wall,parts,"corner_post",Vector3(0.080,1.60,0.070),Vector3(side*0.82,0.85,0.087),timber)
		var facade: Dictionary = wall.get_meta("recessed_facade",{})
		if not door and not (facade.has("row_profile") and facade.holes.size()==1):
			_box(renderer,wall,parts,"middle_post",Vector3(0.075,1.40,0.070),Vector3(0,0.85,0.087),timber)
		_box(renderer,wall,parts,"head_beam",Vector3(1.76,0.095,0.075),Vector3(0,1.515,0.089),timber)
		var footing := Wall.component(renderer,palette[0].lerp(Color("ada58e"),.55),Wall.Kind.STONE)
		for side: float in [-1.,1.]:
			_box(renderer,wall,parts,"eave_corbel",Vector3(.095,.16,.065),Vector3(side*.81,1.45,.146),timber)
			parts[-1].rotation_x = -.65
			_box(renderer,wall,parts,"plinth",Vector3(.51,.09,.095),Vector3(side*.635,.185,.088),footing)
		if not door:
			_box(renderer,wall,parts,"plinth_center",Vector3(.74,.09,.095),Vector3(0,.185,.088),footing)
		for y: float in [0.245,0.515]:
			if door:
				for side: float in [-1.0,1.0]:
					_box(renderer,wall,parts,"sill_beam",Vector3(0.52,0.070,0.070),Vector3(side*0.62,y,0.087),timber)
			else:
				_box(renderer,wall,parts,"sill_beam",Vector3(1.76,0.070,0.070),Vector3(0,y,0.087),timber)
		# Low braces finish below the window sills. Their inner tips remain
		# outside the central doorway, even after the beam width is included.
		for side: float in [-1.0,1.0]:
			var a := Vector2(side*0.79,0.285)
			var b := Vector2(side*0.40,0.515)
			var delta := b-a
			_box(renderer,wall,parts,"low_brace",Vector3(delta.length(),0.055,0.070),Vector3((a.x+b.x)*0.5,(a.y+b.y)*0.5,0.091),timber)
			var angle := atan2(delta.y,delta.x)
			parts[-1]["rotation_z"] = angle
		# The projection stays behind the original shutters and below the glass.
		# Legacy flower boxes already occupy this bay on one seed out of three.
		if not door and facade.is_empty() and posmod(seed_value,3)!=0 and is_zero_approx(sin(wall.rotation.y)):
			_window_box(renderer,wall,parts,.46,timber)
	elif style=="stone":
		var stone: Color = wall_color("stone",palette[0])
		var tones := [stone.lightened(0.12),stone,stone.darkened(0.08)]
		var stone_materials: Array[StandardMaterial3D] = []
		for tone: Color in tones:
			stone_materials.append(Wall.component(renderer,tone,Wall.Kind.STONE))
		# Two clearly modelled courses below both existing window openings.
		# Door walls have two separate piers rather than a stone across the door.
		for row in range(2):
			var stagger := 0.20 if row==1 else 0.0
			for column in range(-3,3):
				var left := maxf(-HALF_WIDTH,column*0.40+stagger+0.007)
				var right := minf(HALF_WIDTH,column*0.40+stagger+0.393)
				if right-left<0.025: continue
				var material := stone_materials[posmod(seed_value+row*5+column,3)]
				if door:
					_course_piece(renderer,wall,parts,left,minf(right,-DOOR_HALF_CLEAR),row,material)
					_course_piece(renderer,wall,parts,maxf(left,DOOR_HALF_CLEAR),right,row,material)
				else: _course_piece(renderer,wall,parts,left,right,row,material)
		# Quoins stop at x=+/-0.70: outside the actual +/-0.46 window frames.
		# Existing projecting shutters keep their original plane in front.
		for row in range(6):
			var width := 0.20 if row%2==0 else 0.14
			var depth := .092 if row%2==0 else .063
			for side: float in [-1.0,1.0]:
				var material := stone_materials[posmod(seed_value+row+int(side),3)]
				_box(renderer,wall,parts,"quoin",Vector3(width,0.168,depth),Vector3(side*(HALF_WIDTH-width*0.5),0.61+row*0.20,.062+depth*.5),material)
		if door:
			_lintel(renderer,wall,parts,0.,1.345,.13,stone_materials)
		elif wall.get_meta("neoclassical_glass",false):
			var head := 1.347 if wall.position.y<1. else 1.459
			for x: float in [-.44,.44]:
				_lintel(renderer,wall,parts,x,head,.12,stone_materials)
	elif style=="classic" and wall.has_node("NeoclassicalPortico"):
		var cornice := Wall.component(renderer,palette[0].lerp(Color("dbccac"),.72),Wall.Kind.STONE)
		_box(renderer,wall,parts,"cornice_bead",Vector3(1.78,.027,.16),Vector3(0,1.487,.092),cornice)
		for x: float in [-.77,-.58,-.39,.39,.58,.77]:
			_box(renderer,wall,parts,"cornice_dentil",Vector3(.064,.055,.18),Vector3(x,1.454,.100),cornice)
	# Arrays in metadata are intentionally explicit, so geometry fixtures can
	# inspect bounds after the original MeshInstances have been merged/freed.
	# Emit indexed boxes through the existing native append path. Keep material
	# ownership on the renderer so finish preview and recoloring use its batcher.
	var batches: Dictionary = {}
	for part: Dictionary in parts:
		var material: Material = part.material
		renderer._append_road_box(batches,part.size,part.at,material,Vector3(float(part.get("rotation_x",0.)),0,float(part.rotation_z)))
		part.erase("material")
	for batch: Dictionary in batches.values():
		var instance := MeshInstance3D.new()
		instance.name = "Style_"+style+"_Batch"
		instance.mesh = batch.surface.commit()
		instance.material_override = batch.material
		wall.add_child(instance)

static func _window_box(renderer,wall:Node3D,parts:Array[Dictionary],x:float,timber:Material)->void:
	_box(renderer,wall,parts,"window_box",Vector3(.39,.095,.10),Vector3(x,.548,.187),timber)
	_box(renderer,wall,parts,"window_box_lip",Vector3(.42,.023,.12),Vector3(x,.594,.187),timber)
	var leaf := Wall.component(renderer,Color("738565"),Wall.Kind.PLASTER)
	var petal := Wall.component(renderer,Color("d29983"),Wall.Kind.PLASTER)
	for i in range(3):
		var offset := float(i-1)*.12
		_box(renderer,wall,parts,"window_box_leaf",Vector3(.089,.070,.084),Vector3(x+offset,.628,.194),leaf)
		parts[-1].rotation_z = float(i-1)*.45
		_box(renderer,wall,parts,"window_box_flower",Vector3(.042,.038,.046),Vector3(x+offset,.666,.210),petal)
		parts[-1].rotation_z = float(i-1)*.6

static func _lintel(renderer,wall:Node3D,parts:Array[Dictionary],x:float,y:float,spacing:float,stones:Array[StandardMaterial3D])->void:
	for i in range(-1,2):
		var crown := i==0
		_box(renderer,wall,parts,"voussoir",Vector3(spacing-.012,.076 if crown else .059,.089),Vector3(x+i*spacing,y+(.013 if crown else 0.),.197),stones[0 if crown else 1])
		parts[-1].rotation_z = i*.18

static func _course_piece(renderer,wall: Node3D,parts: Array[Dictionary],left: float,right: float,row: int,material: Material) -> void:
	if right-left<0.025: return
	_box(renderer,wall,parts,"stone_course",Vector3(right-left,0.174,0.072),Vector3((left+right)*0.5,0.255+row*0.185,0.092),material)

static func _box(_renderer,_wall: Node3D,parts: Array[Dictionary],kind: String,size: Vector3,at: Vector3,material: Material) -> void:
	parts.append({"kind":kind,"size":size,"at":at,"rotation_z":0.0,"color":(material as StandardMaterial3D).albedo_color,"material":material})
