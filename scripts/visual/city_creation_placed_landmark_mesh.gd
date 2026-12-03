extends RefCounted
## Ground architecture with a full foundation, entrance, layered materials and phase-gated lanterns.
const Plan=preload("res://scripts/world/city_creation_placed_landmarks.gd")
const Wall=preload("res://scripts/visual/city_creation_wall_material.gd")
const FacadeGlass=preload("res://scripts/visual/city_creation_facade_glass.gd")
const PhaseLamp=preload("res://scripts/visual/city_creation_phase_lamp.gd")
const GardenVines=preload("res://scripts/visual/city_creation_garden_vines.gd")
const LandmarkFX=preload("res://scripts/visual/city_creation_landmark_fx.gd")
const ArtisanTextures=preload("res://scripts/visual/city_creation_artisan_textures.gd")

static func ring(parent:Node3D,at:Vector3,radius:float,material:Material,tilt:Vector3=Vector3.ZERO,tube:float=.032)->MeshInstance3D:
	var mesh:=TorusMesh.new();mesh.inner_radius=maxf(.01,radius-tube);mesh.outer_radius=radius+tube;mesh.rings=48;mesh.ring_segments=8
	var node:=MeshInstance3D.new();parent.add_child(node);node.mesh=mesh;node.material_override=material;node.position=at;node.rotation=tilt;return node

static func _metal(color:Color,metallic:float,roughness:float,tex_key:String="")->StandardMaterial3D:
	var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.metallic=metallic;mat.roughness=roughness
	if not tex_key.is_empty():
		var tex:Texture2D=ArtisanTextures.get_texture(tex_key)
		if tex!=null:
			mat.albedo_texture=tex;mat.uv1_triplanar=true;mat.uv1_scale=Vector3(.65,.65,.65)
	return mat

static func _palette(r)->Dictionary:
	var water:=StandardMaterial3D.new();water.albedo_color=Color("389b94");water.roughness=.14;water.metallic=.06
	water.clearcoat_enabled=true;water.clearcoat=.72;water.clearcoat_roughness=.08
	var dome_glass:=StandardMaterial3D.new();dome_glass.albedo_color=Color("8cc6b8",.22);dome_glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_glass.roughness=.14;dome_glass.metallic=.04;dome_glass.clearcoat_enabled=true;dome_glass.clearcoat=.65;dome_glass.clearcoat_roughness=.08
	return {
		"stone":Wall.source(Color("e2d1b2"),null,"component",Wall.Kind.STONE),
		"plinth":Wall.source(Color("9d8d73"),null,"component",Wall.Kind.STONE),
		"trim":Wall.source(Color("eee2c9"),ArtisanTextures.get_texture("mosaic"),"component",Wall.Kind.STONE),
		"terracotta":Wall.source(Color("b66c51"),null,"component",Wall.Kind.TERRACOTTA),
		"slate":_metal(Color("42655c"),.22,.54,"slate"),
		"wood":_metal(Color("79573b"),.0,.86,"timber"),
		"soil":_metal(Color("5d4a39"),.0,.96),
		"gold":_metal(Color("c6a256"),.58,.34,"bronze"),
		"glass":FacadeGlass.material(r,1),
		"lamp":PhaseLamp.material(r,Color("f4d79b"),Color("ffb44a"),1.35),
		"beacon":PhaseLamp.material(r,Color("fce6b4"),Color("ffbd54"),1.75),
		"dial":PhaseLamp.material(r,Color("f5ebd3"),Color("ffc262"),1.05),
		"water":water,"dome_glass":dome_glass,
	}

static func _lantern(r,parent:Node3D,at:Vector3,p:Dictionary,scale:float=1.)->void:
	r._cylinder(parent,.058*scale,.045*scale,.04*scale,at-Vector3.UP*.07*scale,p.gold,8)
	r._cylinder(parent,.050*scale,.060*scale,.12*scale,at,p.lamp,8)
	r._cylinder(parent,.086*scale,.016*scale,.068*scale,at+Vector3.UP*.088*scale,p.slate,8)

static func _column(r,parent:Node3D,at:Vector3,height:float,radius:float,p:Dictionary)->void:
	var base_y:=at.y-height*.5;var top_y:=at.y+height*.5
	r._box(parent,Vector3(radius*2.7,.10,radius*2.7),Vector3(at.x,base_y+.05,at.z),p.plinth)
	r._cylinder(parent,radius*1.25,radius*1.12,.08,Vector3(at.x,base_y+.13,at.z),p.trim,12)
	r._cylinder(parent,radius*1.04,radius*.86,height-.28,Vector3(at.x,at.y,at.z),p.stone,14)
	r._cylinder(parent,radius*.96,radius*1.16,.07,Vector3(at.x,top_y-.11,at.z),p.gold,12)
	r._box(parent,Vector3(radius*2.8,.09,radius*2.8),Vector3(at.x,top_y-.03,at.z),p.trim)

static func _shrub(r,parent:Node3D,at:Vector3,scale:float,seed_idx:int,blossom:bool=true)->void:
	var greens:Array[Color]=[Color("4a6f4b"),Color("5d8354"),Color("76975d")]
	var blooms:Array[Color]=[Color("e89a91"),Color("f4d888"),Color("b6a2de"),Color("f7f0df")]
	var drift:=Vector3(sin(float(seed_idx)*1.7)*.04,0,cos(float(seed_idx)*2.1)*.04)*scale
	r._crown(parent,at+drift+Vector3(0,.12*scale,0),Vector3(.23,.18,.25)*scale,greens[seed_idx%3])
	r._crown(parent,at+Vector3(.11*scale,.10*scale,.12*scale),Vector3(.16,.14,.17)*scale,greens[(seed_idx+1)%3])
	r._crown(parent,at+Vector3(-.11*scale,.11*scale,-.11*scale),Vector3(.15,.15,.16)*scale,greens[(seed_idx+2)%3])
	r._crown(parent,at+Vector3(.03*scale,.19*scale,-.06*scale),Vector3(.13,.12,.14)*scale,greens[(seed_idx+1)%3])
	if blossom:
		for k in range(4):
			var a:=float(seed_idx*4+k)*2.39996
			r._crown(parent,at+Vector3(cos(a)*.14*scale,.20*scale+float(k%2)*.04*scale,sin(a)*.15*scale),Vector3(.062,.050,.062)*scale,blooms[(seed_idx+k)%4])

static func build(owner:Node3D,item:Dictionary,preview:bool=false)->Node3D:
	var r=owner.demo.town;var root:=Node3D.new();root.name="PlacedWonder_"+str(item.id);owner.add_child(root)
	var at:=Plan.position(item);root.position=Vector3(at.x,float(item.base_y),at.y);root.rotation.y=float(item.yaw);root.set_meta("plan",item);root.set_meta("landmark_id",item.id)
	var p:=_palette(r);var size:Vector2=Plan.SIZES[item.blueprint]
	owner._contact(root,size+Vector2.ONE*.36,Vector3(0,-.008,0))
	r._box(root,Vector3(size.x,.22,size.y),Vector3.UP*.10,p.plinth)
	r._box(root,Vector3(size.x-.10,.06,size.y-.10),Vector3.UP*.235,p.stone)
	r._box(root,Vector3(size.x-.22,.03,size.y-.22),Vector3.UP*.275,p.trim)
	for i in range(3):
		r._box(root,Vector3(1.22-i*.05,.045,.28),Vector3(0,.022+i*.07,size.y*.5+.35-i*.16),p.plinth)
		r._box(root,Vector3(1.16-i*.05,.032,.25),Vector3(0,.058+i*.07,size.y*.5+.35-i*.16),p.trim)
	match str(item.blueprint):
		"riverbank":lighthouse(r,root,p)
		"highland":theatre(r,root,p)
		"courtyard":garden(r,root,p)
		"artisan":clocktower(r,root,p)
	r._merge_meshes(root)
	if item.blueprint=="highland":
		var orbit:=Node3D.new();root.add_child(orbit);orbit.name="CelestialOrbit";orbit.position=Vector3(0,1.92,-.15);orbit.set_meta("turn",.12)
		var axes:Array[Vector3]=[Vector3(1.,0.,.3),Vector3(0.,1.,.4),Vector3(.4,.2,1.)]
		var speeds:Array[float]=[.18,-.24,.31]
		for i in range(3):
			var rnode:=ring(orbit,Vector3.ZERO,.66+i*.07,p.gold,Vector3(.65+i*.67,.4*i,.3*i),.028)
			rnode.set_meta("ring_axis",axes[i]);rnode.set_meta("ring_speed",speeds[i]);rnode.set_meta("ring_base",rnode.rotation)
		r._crown(orbit,Vector3.ZERO,Vector3(.085,.085,.085),Color("d5b263"))
	if item.blueprint=="artisan":
		for i in range(2):
			var hand:=Node3D.new();root.add_child(hand);hand.position=Vector3(0,4.75,.645);hand.set_meta("turn",.018 if i==0 else .09)
			r._box(hand,Vector3(.042,.44+i*.25,.030),Vector3(0,.16+i*.10,0),p.gold)
	if not preview:
		LandmarkFX.attach(root,str(item.blueprint),int(r.light_phase))
		var body:=StaticBody3D.new();root.add_child(body);body.collision_layer=1;body.collision_mask=0;body.set_meta("landmark_id",item.id)
		var collision:=CollisionShape3D.new();body.add_child(collision);var shape:=BoxShape3D.new();shape.size=Vector3(size.x,Plan.HEIGHTS[item.blueprint],size.y+.54);collision.shape=shape;collision.position=Vector3(0,shape.size.y*.5,.27)
		root.set_meta("footprint",Plan.footprint(item));root.set_meta("entrance",Plan.entrance(item))
	return root

static func lighthouse(r,root:Node3D,p:Dictionary)->void:
	r._cylinder(root,1.22,1.02,.34,Vector3.UP*.44,p.plinth,16)
	r._cylinder(root,1.05,.96,.09,Vector3.UP*.64,p.trim,16)
	r._cylinder(root,.84,.60,3.22,Vector3.UP*2.22,p.stone,18)
	for band_y:float in [1.65,3.05]:
		var br:float=lerpf(.84,.60,(band_y-.61)/3.22)+.025
		r._cylinder(root,br+.01,br-.01,.13,Vector3.UP*band_y,p.terracotta,18)
	for slit_i in range(3):
		var a:=-.55+float(slit_i)*2.05;var sy:=1.55+float(slit_i)*.78;var sr:float=lerpf(.84,.60,(sy-.61)/3.22)+.01
		var frame:=Node3D.new();root.add_child(frame);frame.position=Vector3(sin(a)*sr,sy,cos(a)*sr);frame.rotation.y=a
		r._box(frame,Vector3(.22,.46,.08),Vector3.ZERO,p.trim);r._box(frame,Vector3(.12,.36,.10),Vector3(0,0,.01),p.glass)
	for y:float in [1.02,2.34,3.80]:
		r._cylinder(root,.92,1.02,.12,Vector3.UP*y,p.plinth,24);r._cylinder(root,1.02,.98,.05,Vector3.UP*(y+.07),p.trim,24)
		for i in range(12):
			var ba:=i*TAU/12.
			r._cylinder(root,.026,.022,.28,Vector3(sin(ba)*.86,y+.20,cos(ba)*.86),p.gold,6)
		ring(root,Vector3.UP*(y+.33),.86,p.gold,Vector3.ZERO,.016)
	for x:float in [-.36,.36]:
		_column(r,root,Vector3(x,.88,.84),1.16,.11,p)
		_lantern(r,root,Vector3(x,1.28,.96),p,.85)
	r._box(root,Vector3(.98,.14,.46),Vector3(0,1.52,.86),p.plinth);r._box(root,Vector3(1.06,.08,.52),Vector3(0,1.62,.86),p.trim)
	r._box(root,Vector3(.48,.92,.09),Vector3(0,.78,.82),p.wood);r._box(root,Vector3(.38,.22,.10),Vector3(0,1.26,.83),p.glass)
	# Lantern room + Fresnel beacon + upright verdigris-copper conical dome + Aeolian harp
	r._cylinder(root,.54,.48,.10,Vector3.UP*3.90,p.plinth,16)
	for i in range(8):
		var la:=i*TAU/8.;r._cylinder(root,.022,.022,.62,Vector3(sin(la)*.42,4.24,cos(la)*.42),p.gold,6)
	r._cylinder(root,.29,.25,.42,Vector3(0,4.22,0),p.beacon,14)
	r._cylinder(root,.56,.05,.46,Vector3(0,4.78,0),p.slate,16);r._cylinder(root,.04,.014,.34,Vector3(0,5.16,0),p.gold,8)
	for x:float in [-.58,.58]:r._box(root,Vector3(.085,1.32,.085),Vector3(x,4.64,0),p.gold)
	var beam:MeshInstance3D=r._box(root,Vector3(1.34,.11,.15),Vector3(0,5.34,0),p.gold);beam.rotation.z=-.12
	for i in range(9):r._cylinder(root,.011,.011,1.04-i*.024,Vector3(-.4+i*.1,4.66,0),p.gold,6)
	for side:float in [-1.,1.]:_shrub(r,root,Vector3(side*.96,.30,-.88),.96,int(side+2),true)
	root.set_meta("water_lamp",Vector3(0,4.22,.14))

static func theatre(r,root:Node3D,p:Dictionary)->void:
	for tier in range(4):
		var radius:=1.18+tier*.28;var ty:=.38+tier*.21
		for i in range(17):
			var angle:float=lerpf(-PI*.64,PI*.64,float(i)/16.);var pos:=Vector3(sin(angle)*radius,ty,-cos(angle)*radius)
			var riser:MeshInstance3D=r._box(root,Vector3(.37,.16,.34),pos-Vector3.UP*.03,p.plinth);riser.rotation.y=-angle
			var tread:MeshInstance3D=r._box(root,Vector3(.38,.07,.37),pos+Vector3.UP*.08,p.stone if tier%2==0 else p.trim);tread.rotation.y=-angle
	r._cylinder(root,1.10,1.04,.12,Vector3(0,.35,.45),p.plinth,32)
	r._cylinder(root,.98,.94,.18,Vector3(0,.41,.45),p.stone,32)
	ring(root,Vector3(0,.505,.45),.86,p.gold,Vector3.ZERO,.018)
	for side:float in [-1.,1.]:
		_column(r,root,Vector3(side*1.65,1.52,-1.15),2.40,.16,p)
		r._cylinder(root,.16,.23,.34,Vector3(side*1.92,.46,-.45),p.terracotta,12)
		_shrub(r,root,Vector3(side*1.92,.66,-.45),1.05,int(side+3),true)
		r._box(root,Vector3(.26,.46,.26),Vector3(side*1.42,.52,1.15),p.plinth)
		_lantern(r,root,Vector3(side*1.42,.84,1.15),p,.92)
		ring(root,Vector3(side*1.65,3.26,-1.15),.22,p.gold,Vector3(PI*.5,0,0),.026)
	r._box(root,Vector3(3.86,.16,.58),Vector3(0,2.80,-1.15),p.plinth)
	r._box(root,Vector3(3.74,.14,.52),Vector3(0,2.94,-1.15),p.terracotta)
	r._box(root,Vector3(4.02,.12,.68),Vector3(0,3.06,-1.15),p.trim)
	r._cylinder(root,.10,.018,.38,Vector3(0,3.30,-1.15),p.gold,10)
	# Central astrolabe pedestal + warm dusk/night uplight brazier
	r._cylinder(root,.44,.36,.22,Vector3(0,.42,-.15),p.plinth,16)
	r._cylinder(root,.28,.16,.66,Vector3(0,.84,-.15),p.stone,14)
	r._cylinder(root,.15,.25,.16,Vector3(0,1.22,-.15),p.gold,14)
	r._cylinder(root,.14,.18,.12,Vector3(0,1.34,-.15),p.lamp,12)
	root.set_meta("water_lamp",Vector3(0,1.36,-.15))

static func garden(r,root:Node3D,p:Dictionary)->void:
	for side:float in [-1.,1.]:
		r._box(root,Vector3(.54,.14,3.72),Vector3(side*1.78,.34,-.05),p.plinth)
		r._box(root,Vector3(.48,.34,3.64),Vector3(side*1.78,.56,-.05),p.stone)
		r._box(root,Vector3(.56,.06,3.74),Vector3(side*1.78,.75,-.05),p.trim)
		r._box(root,Vector3(.38,.05,3.48),Vector3(side*1.78,.76,-.05),p.soil)
		for i in range(8):
			var z:=-1.56+float(i)*.435
			_shrub(r,root,Vector3(side*1.78,.80,z),1.10+float(i%3)*.11,i+(0 if side<0 else 4),true)
			GardenVines.append(r,root,Vector3(side*2.02,.76,z),PI*.5 if side>0 else -PI*.5,i+(0 if side<0 else 5))
	for x:float in [-1.4,1.4]:
		for z:float in [-1.4,1.4]:
			_column(r,root,Vector3(x,1.38,z),2.18,.13,p)
			_lantern(r,root,Vector3(x*.82,2.24,z*.82),p,.95)
	for side in range(4):
		var frame:=Node3D.new();root.add_child(frame);frame.rotation.y=side*PI*.5
		r._box(frame,Vector3(3.26,.14,.22),Vector3(0,2.50,1.4),p.stone)
		r._box(frame,Vector3(3.16,.07,.24),Vector3(0,2.58,1.4),p.terracotta)
		r._box(frame,Vector3(3.38,.08,.28),Vector3(0,2.65,1.4),p.trim)
		for i in range(18):
			var a:=i*PI/18.;var b:=(i+1)*PI/18.;var from:=Vector3(cos(a)*1.48,2.62+sin(a)*.92,0);var to:=Vector3(cos(b)*1.48,2.62+sin(b)*.92,0)
			var rib:MeshInstance3D=r._cylinder(frame,.024,.024,from.distance_to(to),(from+to)*.5,p.gold,6);rib.quaternion=Quaternion(Vector3.UP,(to-from).normalized())
	var pane:=MeshInstance3D.new();root.add_child(pane);var dome:=SphereMesh.new()
	dome.radius=1.45;dome.height=1.45;dome.is_hemisphere=true;dome.radial_segments=32;dome.rings=14
	pane.mesh=dome;pane.material_override=p.dome_glass;pane.position.y=2.62;pane.scale.y=.62
	r._cylinder(root,.10,.018,.30,Vector3(0,3.62,0),p.gold,10)
	# Tiered fountain with crisp recessed rim and clean turquoise water (no z-fighting)
	r._cylinder(root,.76,.68,.16,Vector3.UP*.36,p.plinth,24)
	r._cylinder(root,.68,.64,.16,Vector3.UP*.50,p.stone,24)
	ring(root,Vector3.UP*.61,.61,p.trim,Vector3.ZERO,.048)
	r._cylinder(root,.57,.57,.03,Vector3.UP*.605,p.water,24)
	r._cylinder(root,.30,.19,.52,Vector3.UP*.86,p.trim,18)
	r._cylinder(root,.16,.34,.11,Vector3.UP*1.15,p.stone,18)
	r._cylinder(root,.27,.27,.02,Vector3.UP*1.21,p.water,18)
	ring(root,Vector3.UP*1.29,.34,p.gold,Vector3.ZERO,.026)
	root.set_meta("water_lamp",Vector3(0,2.24,0))

static func clocktower(r,root:Node3D,p:Dictionary)->void:
	r._box(root,Vector3(1.86,.56,1.76),Vector3(0,.56,-.2),p.plinth)
	r._box(root,Vector3(1.60,3.52,1.50),Vector3(0,2.52,-.2),p.stone)
	for cx:float in [-.78,.78]:
		for cz:float in [-.93,.53]:r._box(root,Vector3(.16,3.56,.16),Vector3(cx,2.52,cz),p.trim)
	for y:float in [.84,2.14,3.88]:
		r._box(root,Vector3(1.98,.12,1.88),Vector3(0,y,-.2),p.plinth)
		r._box(root,Vector3(1.90,.07,1.80),Vector3(0,y+.08,-.2),p.terracotta)
	for side:float in [-1.,1.]:
		for y:float in [1.46,2.86]:
			r._box(root,Vector3(.08,.74,.56),Vector3(side*.81,y,-.2),p.trim)
			r._box(root,Vector3(.06,.60,.42),Vector3(side*.83,y,-.2),p.glass)
	r._box(root,Vector3(.76,1.22,.09),Vector3(0,.88,.55),p.trim);r._box(root,Vector3(.58,1.02,.10),Vector3(0,.82,.56),p.wood)
	r._box(root,Vector3(.54,.24,.11),Vector3(0,1.42,.57),p.glass)
	for x:float in [-.56,.56]:_column(r,root,Vector3(x,.96,.80),1.32,.10,p)
	r._box(root,Vector3(1.48,.14,.54),Vector3(0,1.66,.80),p.plinth);r._box(root,Vector3(1.56,.09,.60),Vector3(0,1.76,.80),p.trim)
	_lantern(r,root,Vector3(0,1.50,1.02),p,.90)
	# Belfry & backlit astronomical clockface
	r._box(root,Vector3(1.74,1.62,1.48),Vector3(0,4.78,-.2),p.stone)
	r._box(root,Vector3(1.92,.14,1.66),Vector3(0,5.60,-.2),p.trim)
	var dial_front:MeshInstance3D=r._cylinder(root,.58,.58,.05,Vector3(0,4.75,.55),p.dial,24);dial_front.rotation.x=PI*.5
	ring(root,Vector3(0,4.75,.57),.64,p.gold,Vector3(PI*.5,0,0),.036)
	for i in range(12):
		var a:=i*TAU/12.;var tick:MeshInstance3D=r._box(root,Vector3(.036,.11,.032),Vector3(sin(a)*.50,4.75+cos(a)*.50,.595),p.gold);tick.rotation.z=-a
	for side:float in [-1.,1.]:
		var oculus:MeshInstance3D=r._cylinder(root,.34,.34,.05,Vector3(side*.88,4.75,-.2),p.dial,18);oculus.rotation.z=PI*.5
		ring(root,Vector3(side*.90,4.75,-.2),.37,p.gold,Vector3(0,0,PI*.5),.026)
	# Upright verdigris-copper pyramidal spire + brass finials + carillon pipes
	var spire:MeshInstance3D=r._cylinder(root,1.22,.05,1.15,Vector3(0,6.24,-.2),p.slate,4);spire.rotation.y=PI*.25
	r._cylinder(root,.045,.014,.48,Vector3(0,6.96,-.2),p.gold,8)
	for sx:float in [-.78,.78]:
		for sz:float in [-.90,.50]:r._cylinder(root,.065,.014,.34,Vector3(sx,5.84,sz),p.gold,6)
	r._box(root,Vector3(1.38,.20,.32),Vector3(-.70,.38,-1.20),p.plinth)
	for i in range(7):r._cylinder(root,.05,.04,.48+sin(i*PI/6.)*.48,Vector3(-1.28+i*.19,.68+sin(i*PI/6.)*.22,-1.20),p.gold,8)
	root.set_meta("water_lamp",Vector3(0,4.75,.64))

static func animate(root:Node3D,time:float,light_phase:int=0)->void:
	for child:Node3D in root.get_children():
		if not child.has_meta("turn"):continue
		if child.name=="CelestialOrbit":child.rotation.y=time*float(child.get_meta("turn"))
		else:child.rotation.z=-time*float(child.get_meta("turn"))
	LandmarkFX.animate(root,time,light_phase)
