extends RefCounted
const Wall=preload("res://scripts/visual/city_creation_wall_material.gd")
const Shell=preload("res://scripts/visual/city_creation_recessed_facade.gd")
const Glass=preload("res://scripts/visual/city_creation_facade_glass.gd")
const Arch=preload("res://scripts/visual/city_creation_architecture.gd")
static func build(r,job,frame,wall:Node3D,active:bool)->void:
	var plan:Dictionary=wall.get_meta("recessed_facade");var stone:Material=Wall.component(r,job.palette[0].lerp(Color("e7d9b9"),.5),Wall.Kind.STONE)
	var timber: Material=Wall.component(r,job.palette[2],Wall.Kind.TIMBER)
	var slat_material: Material=Wall.component(r,job.palette[2].lightened(.13),Wall.Kind.TIMBER)
	var glow_panes:Array=[]
	for index in range(plan.holes.size()):
		var hole:Dictionary=plan.holes[index];var x:float=hole.x;var radius:float=hole.radius
		var group:=posmod(hash([job.house.seed,frame.cell.id,wall.rotation.y,index]),3)
		if plan.door:
			door(r,wall,job.palette,stone,Glass.material(r,group),active);continue
		var outline := Shell.outline(hole)
		var pane_key := ["pane",hole]
		var glass := Glass.material(r,group)
		var pane := Shell.install_template(r,wall,pane_key,glass)
		if pane==null:
			pane=r._triangles(wall,Arch._extrude(outline,.012),Color.WHITE);pane.material_override=glass
			Shell.remember_template(r,pane_key,pane.mesh)
		pane.position.z=-.035;pane.name="RecessedArchedGlass";pane.set_meta("creation_roof_window_glass",true)
		glow_panes.append({"at":Vector3(x,.80,-.022),"size":Vector2(radius*2.,.7),"outline":outline})
		for side:float in [-1.,1.]:
			r._box(wall,Vector3(.07,.43,.10),Vector3(x+side*(radius+.035),.805,.055),stone).name="RecessedStoneJamb"
			var leaf:=Node3D.new();wall.add_child(leaf);leaf.position=Vector3(x+side*(radius+.08),.815,.075);leaf.rotation.y=side*deg_to_rad(16.);leaf.name="AngledWoodShutter"
			r._box(leaf,Vector3(.13,.47,.028),Vector3(side*.065,0,0),timber)
			for slat in range(4):r._box(leaf,Vector3(.12,.018,.018),Vector3(side*.065,-.16+slat*.105,.022),slat_material)
		for i in range(12):
			var arch_key := ["voussoir",x,radius,i]
			var arch := Shell.install_template(r,wall,arch_key,stone)
			if arch == null:
				var a:=PI*i/12.;var b:=PI*(i+1)/12.
				var polygon:=PackedVector2Array([Vector2(x+cos(a)*radius,.99+sin(a)*radius),Vector2(x+cos(b)*radius,.99+sin(b)*radius),Vector2(x+cos(b)*(radius+.07),.99+sin(b)*(radius+.07)),Vector2(x+cos(a)*(radius+.07),.99+sin(a)*(radius+.07))])
				arch=r._triangles(wall,Arch._extrude(polygon,.10),stone.albedo_color);arch.material_override=stone
				Shell.remember_template(r,arch_key,arch.mesh)
			arch.position.z=.055;arch.name="RecessedArchVoussoir"
		r._box(wall,Vector3(radius*2.+.20,.085,.24),Vector3(x,.565,.025),stone).name="RecessedStoneSill"
		r._box(wall,Vector3(.025,.40,.035),Vector3(x,.80,-.005),timber).name="RecessedWoodMullion"
	wall.set_meta("ancient_openings",true)
	if not glow_panes.is_empty():
		var recorded:Array=job.root.get_meta("ancient_window_panes",[])
		recorded.append({"cell_id":str(frame.cell.id),"side":Vector2i(roundi(wall.basis.z.x),roundi(wall.basis.z.z)),"frame":job.root.global_transform.affine_inverse()*wall.global_transform,"windows":glow_panes})
		job.root.set_meta("ancient_window_panes",recorded)
static func door(r,wall:Node3D,palette:Array,stone:Material,glass:Material,active:bool)->void:
	var wood:Material=Wall.component(r,palette[2],Wall.Kind.TIMBER)
	for side:float in [-1.,1.]:r._box(wall,Vector3(.09,1.25,.10),Vector3(side*.295,.775,.055),stone).name="RecessedDoorJamb"
	r._box(wall,Vector3(.68,.09,.14),Vector3(0,1.365,.055),stone).name="RecessedDoorLintel"
	r._box(wall,Vector3(.43,1.00,.035),Vector3(0,.68,-.035),wood).name="RecessedDoorPanel"
	r._box(wall,Vector3(.43,.14,.012),Vector3(0,1.25,-.035),glass).name="RecessedDoorTransom"
	r._box(wall,Vector3(.50,.035,.055),Vector3(0,1.175,-.005),stone)
	for x:float in [-.11,0.,.11]:r._box(wall,Vector3(.015,.79,.012),Vector3(x,.68,-.01),Wall.component(r,palette[2].lightened(.13),Wall.Kind.TIMBER))
	r._cylinder(wall,.025,.025,.035,Vector3(.15,.67,.015),Wall.component(r,Color("d6bb74"),Wall.Kind.METAL))
	if not active:
		r._box(wall,Vector3(.96,.10,.54),Vector3(0,.055,.3),r._material(Color("d7c8a5")))
		r._box(wall,Vector3(1.04,.045,.68),Vector3(0,.022,.55),r._material(Color("bdb797")))
