extends RefCounted
## Small weathering and structural details. Roof picking uses the original shell.
const Joinery = preload("res://scripts/visual/city_creation_clockwork_parts.gd")
const Wall = preload("res://scripts/visual/city_creation_wall_material.gd")

static func brackets(renderer, frame: Node3D, y: float, side: float, wood: Material) -> void:
	for x: float in [-.73,.73]:
		# Outside the window opening. The beam starts inside the wall and ends
		# beneath the aligned cantilever, with one short knee behind it.
		var roof_top := lerpf(.03,.73,(x+1.06)/1.29) if x<0. else lerpf(.73,.16,(x-.23)/.83)
		var height := y+roof_top-.08-.032
		var beam: MeshInstance3D = renderer._box(frame,Vector3(.095,.094,.276),Vector3(x,height,side*.956),wood)
		beam.name = "AlpineGableOutrigger"
		Joinery.beam(renderer,frame,Vector3(x,y-.07,side*.866),Vector3(x,height-.030,side*1.045),.065,wood)

static func terrace_coping(renderer, frame: Node3D, y: float) -> void:
	var metal := Wall.component(renderer,Color("68776e"),Wall.Kind.METAL)
	# The front edge of the lower slab is visible below the raised planted bed.
	renderer._box(frame,Vector3(1.91,.033,.039),Vector3(0,y+.103,1.002),metal).name="TerraceFrontCoping"
	renderer._box(frame,Vector3(1.90,.033,.039),Vector3(0,y+.402,-.903),metal).name="RaisedTerraceRearCoping"

static func hoist(renderer, roof: Node3D, wall_z: float, side: float, color: Color) -> void:
	var timber := Wall.component(renderer,color.lerp(Color("76543d"),.50),Wall.Kind.TIMBER)
	var iron := Wall.component(renderer,Color("515651"),Wall.Kind.METAL)
	var x := .09
	renderer._box(roof,Vector3(.086,.101,.157),Vector3(x,.716,wall_z+side*.055),timber).name="GuildHoistWallBlock"
	renderer._box(roof,Vector3(.079,.079,.397),Vector3(x,.774,wall_z+side*.161),timber).name="GuildHoistBeam"
	Joinery.beam(renderer,roof,Vector3(x,.594,wall_z+side*.051),Vector3(x,.744,wall_z+side*.286),.047,timber)
	renderer._box(roof,Vector3(.089,.089,.028),Vector3(x,.774,wall_z+side*.334),iron).name="GuildHoistIronEnd"
	renderer._box(roof,Vector3(.018,.133,.018),Vector3(x,.686,wall_z+side*.333),iron).name="GuildHoistEye"
