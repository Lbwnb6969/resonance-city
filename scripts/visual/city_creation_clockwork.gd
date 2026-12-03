extends RefCounted
## Red brick, bronze cornices and a joined, two-slope slate mansard envelope.
const Wall = preload("res://scripts/visual/city_creation_wall_material.gd")
const Brick=preload("res://scripts/visual/shaders/creation_clockwork_brick.gdshader")
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const UNIT := 1.8
const FLOOR := 1.7
const EAVE := .10

static func palette(base: Array)->Array:
	return [base[0].lerp(Color("b86e53"),.84),Color("45585c"),base[2].lerp(Color("48665a"),.65)]

static func wall_material(renderer,color: Color)->ShaderMaterial:
	var key := "clockwork_brick/"+str(color)
	if not renderer.materials.has(key):
		var material:=ShaderMaterial.new();material.shader=Brick;material.set_shader_parameter("brick_color",color)
		renderer.materials[key]=material
	return renderer.materials[key]

static func facade(renderer,wall: Node3D,door: bool,upper: bool)->void:
	var bronze: Material=renderer._material(Color("b3975e"),.72)
	var stone: Material=Wall.component(renderer,Color("d4bd97"),Wall.Kind.STONE)
	for side: float in [-1.,1.]:
		renderer._box(wall,Vector3(.14,.13,.13),Vector3(side*.80,1.43,.11),stone)
		renderer._box(wall,Vector3(.07,.20,.15),Vector3(side*.80,1.28,.09),bronze)
	if upper and not door:
		for x: float in [-.49,.49]:renderer._box(wall,Vector3(.03,.54,.06),Vector3(x,1.0,.145),bronze)
	wall.set_meta("clockwork_bronze",true)

static func _clockwork_index(city: RefCounted) -> Dictionary:
	var key := [city.get_instance_id(), city.revision]
	var cached: Dictionary = city.get_meta("_clockwork_index", {})
	if cached.get("key") == key:
		return cached
	var bins: Dictionary = {}
	var houses_list: Array = []
	var bounds_by_id: Dictionary = {}
	for house: Dictionary in city.houses:
		var hid := str(house.id)
		var hb := Frame.house_bounds(house)
		bounds_by_id[hid] = hb
		var era: String = city.house_era(house)
		var is_cw := era == "clockwork"
		var b_lo := Vector2i((hb.position / 4.0).floor())
		var b_hi := Vector2i((hb.end / 4.0).floor())
		var entry := {"house": house, "id": hid, "bounds": hb, "era": era, "is_cw": is_cw}
		var idx := houses_list.size()
		houses_list.append(entry)
		for bz in range(b_lo.y, b_hi.y + 1):
			for bx in range(b_lo.x, b_hi.x + 1):
				var bkey := Vector2i(bx, bz)
				if not bins.has(bkey): bins[bkey] = []
				bins[bkey].append(idx)
	cached = {"key": key, "bins": bins, "houses": houses_list, "bounds": bounds_by_id}
	city.set_meta("_clockwork_index", cached)
	return cached

static func _nearby_entries(city: RefCounted, reach: Rect2) -> Array:
	var index := _clockwork_index(city)
	var bins: Dictionary = index.bins
	var houses_list: Array = index.houses
	var b_lo := Vector2i((reach.position / 4.0).floor())
	var b_hi := Vector2i((reach.end / 4.0).floor())
	var seen: Dictionary = {}
	var ordered: Array[int] = []
	for bz in range(b_lo.y, b_hi.y + 1):
		for bx in range(b_lo.x, b_hi.x + 1):
			for idx: int in bins.get(Vector2i(bx, bz), []):
				if not seen.has(idx):
					seen[idx] = true
					ordered.append(idx)
	ordered.sort()
	var result: Array = []
	for idx: int in ordered:
		var entry: Dictionary = houses_list[idx]
		if reach.intersects(entry.bounds, true):
			result.append(entry)
	return result

static func _tops(city: RefCounted,target:Dictionary)->Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var reach := Frame.house_bounds(target).grow(UNIT * 2.0 + 0.5)
	var arch_choice = preload("res://scripts/world/city_creation_architecture_choice.gd")
	var target_id := str(target.id)
	var target_yaw := Frame.yaw(target)
	var target_hinge := Frame.Hinge.angle(target)
	var target_dir_proto: bool = target.get("architecture","") in arch_choice.CLOCKWORK
	for entry: Dictionary in _nearby_entries(city, reach):
		if not entry.is_cw: continue
		var house: Dictionary = entry.house
		var own:bool=str(entry.id)==target_id
		if not own:
			# A shared square edge must align in the target's design frame.
			# Directional prototypes also retain their roof orientation.
			var turn:=wrapf(Frame.yaw(house)-target_yaw,-PI,PI)
			if not is_zero_approx(target_hinge) or not is_zero_approx(Frame.Hinge.angle(house)):continue
			if absf(sin(turn*2.))>.00001 or (target_dir_proto and not is_zero_approx(turn)):continue
		for cell: Dictionary in house.cells:
			if cell.kind!="room":continue
			var covered := false
			for other: Dictionary in house.cells:
				if int(other.x)==int(cell.x) and int(other.z)==int(cell.z) and int(other.level)>int(cell.level):covered=true;break
			if not covered:
				var center:=Vector2(house.origin[0]+cell.x*UNIT,house.origin[1]+cell.z*UNIT) if own else Frame.inverse(target,Frame.center(house,cell))
				rows.append({"house":str(entry.id),"cell":cell,"center":center,"base":float(house.get("base_y",0.))+(int(cell.level)+1)*FLOOR})
	return rows

static func roof_height(distance: float)->float:
	return .06+minf(maxf(0.,distance)/.28,1.)*.72+clampf((distance-.28)/.72,0.,1.)*.22

static func adjacency_signature(city: RefCounted,house: Dictionary)->Array:
	if city.house_era(house)!="clockwork":return []
	var result: Array=[]
	var bounds:=Frame.house_bounds(house).grow(UNIT+.01)
	for entry: Dictionary in _nearby_entries(city, bounds):
		var other: Dictionary = entry.house
		result.append([other.id,entry.era,other.cells,other.get("base_y",0.),other.get("yaw",0.),other.get("architecture",""),other.get("roof_pitch",{}),other.get("bend_angle_deg",0.)])
	return result

static func prepare(city: RefCounted,house: Dictionary)->Array:
	if preload("res://scripts/world/city_creation_clockwork_roof_pitch.gd").authored(house):return preload("res://scripts/world/city_creation_clockwork_roof_pitch.gd").records(city,house)
	var rows:Array=_tops(city,house).filter(func(row):return not preload("res://scripts/world/city_creation_clockwork_roof_pitch.gd").authored(city.houses[city._house_index(row.house)]))
	if house.get("architecture","") in preload("res://scripts/world/city_creation_architecture_choice.gd").CLOCKWORK:return preload("res://scripts/visual/city_creation_clockwork_prototypes.gd").prepare(city,house,rows)
	var boundaries: Array=[]
	for row: Dictionary in rows:
		for side: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var neighbor := false
			for other: Dictionary in rows:
				if absf(float(other.base)-float(row.base))<.002 and Vector2(other.center).distance_to(Vector2(row.center)+side*UNIT)<.002:neighbor=true;break
			if neighbor:continue
			var tangent := Vector2(-side.y,side.x)
			boundaries.append({"a":Vector2(row.center)+side*(.9+EAVE)-tangent*(.9+EAVE),"b":Vector2(row.center)+side*(.9+EAVE)+tangent*(.9+EAVE),"base":row.base})
	var query=preload("res://scripts/visual/city_creation_clockwork_roof_query.gd").new(boundaries)
	var records: Array=[]
	for row: Dictionary in rows:
		if row.house!=str(house.id):continue
		var center: Vector2=row.center
		var rect:=Rect2(center-Vector2.ONE*.9,Vector2.ONE*UNIT)
		for side: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var neighbor := false
			for other: Dictionary in rows:
				if absf(float(other.base)-float(row.base))<.002 and Vector2(other.center).distance_to(center+side*UNIT)<.002:neighbor=true;break
			if neighbor:continue
			if side.x<0:rect.position.x-=EAVE;rect.size.x+=EAVE
			elif side.x>0:rect.size.x+=EAVE
			elif side.y<0:rect.position.y-=EAVE;rect.size.y+=EAVE
			else:rect.size.y+=EAVE
		var nx:=ceili(rect.size.x/.10);var nz:=ceili(rect.size.y/.10)
		var stride:=nx+1
		var grid:=PackedVector3Array()
		grid.resize(stride*(nz+1))
		for z in range(nz+1):
			for x in range(nx+1):
				var at:=rect.position+Vector2(x,z)/Vector2(nx,nz)*rect.size
				var distance:float=query.distance_at(at,float(row.base))
				grid[z*stride+x]=Vector3(at.x,float(row.base)+roof_height(distance),at.y)
		var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for z in range(nz):
			for x in range(nx):
				var first:=z*stride+x
				surface.add_vertex(grid[first])
				surface.add_vertex(grid[first+1])
				surface.add_vertex(grid[first+stride+1])
				surface.add_vertex(grid[first])
				surface.add_vertex(grid[first+stride+1])
				surface.add_vertex(grid[first+stride])
		surface.generate_normals();surface.index()
		var arrays:=surface.commit_to_arrays()
		var metadata:Dictionary={"cell_id":str(row.cell.id),"bounds":rect,"base":row.base,"crease_distance":.28,"triangles":2*nx*nz}
		records.append({"arrays":arrays,"cell":row.cell,"center":row.center,"base":row.base,"metadata":metadata})
	return records

static func install(renderer,root:Node3D,house:Dictionary,data:Dictionary)->void:
	if data.get("authored_clockwork",false):preload("res://scripts/visual/city_creation_clockwork_roof_pitch.gd").build(renderer,root,house,data);return
	if data.has("prototype"):
		preload("res://scripts/visual/city_creation_clockwork_prototypes.gd").install(renderer,root,house,data);return
	var row:Dictionary=data
	var center:Vector2=data.center
	var array_mesh:=ArrayMesh.new();array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data.arrays)
	var color:=Color("45585c")
	if house.get("architecture","")=="recessed_townhouse":color=renderer.HouseColors.era_palette(renderer,house,renderer.HouseColors.base_palette(renderer,house),house.has("custom_colors"))[1]
	var key:="clockwork_slate/"+str(color)
	if not renderer.materials.has(key):
		var slate:=Wall.source(color,null,"component",Wall.Kind.SLATE)
		slate.cull_mode=BaseMaterial3D.CULL_DISABLED
		renderer.materials[key]=slate
	var mesh:=MeshInstance3D.new();mesh.mesh=array_mesh;mesh.material_override=renderer.materials[key]
	root.add_child(mesh);mesh.name="ClockworkMansard_"+str(row.cell.id)
	if house.get("architecture","")=="recessed_townhouse":mesh.set_meta("creation_detail_roof",true);mesh.set_meta("creation_detail_cell",str(row.cell.id))
	var body:=StaticBody3D.new();body.set_meta("house_id",str(house.id));body.set_meta("cell_id",str(row.cell.id));body.set_meta("cell",row.cell.duplicate(true))
	preload("res://scripts/visual/city_creation_roof_pick.gd").attach(body,array_mesh.get_aabb(),"MansardPick")
	root.add_child(body)
	if preload("res://scripts/world/city_creation_architecture_variants.gd").dormer_supported(renderer.state,house) and not preload("res://scripts/world/city_creation_architecture_variants.gd").dormer(house).is_empty():return
	# Skip mansard dormers on cells occupied by a rooftop conservatory so they never clip through glass.
	var roof_cons: Dictionary = preload("res://scripts/world/city_creation_conservatory_plan.gd").for_house(renderer.state, house)
	if bool(roof_cons.get("on_roof", false)) and str(row.cell.id) in roof_cons.get("cell_ids", []): return
	var copper: Material=renderer._material(Color("b3975e"),.7)
	var stone:=Wall.component(renderer,Color("ddcba7"),Wall.Kind.STONE)
	for side: Vector2 in [Vector2.UP,Vector2.DOWN]:
		var at:=center+side*.68
		renderer._box(root,Vector3(.47,.46,.12),Vector3(at.x,float(row.base)+.63,at.y),stone)
		renderer._box(root,Vector3(.30,.30,.135),Vector3(at.x,float(row.base)+.66,at.y+side.y*.065),renderer._material(Color("718c82"),.25))
		renderer._box(root,Vector3(.55,.06,.22),Vector3(at.x,float(row.base)+.90,at.y),copper)

static func build(renderer,root:Node3D,house:Dictionary)->void:
	var records:Array=[]
	for data:Dictionary in prepare(renderer.state,house):
		install(renderer,root,house,data);records.append(data.metadata)
	root.set_meta("clockwork_mansards",records)
