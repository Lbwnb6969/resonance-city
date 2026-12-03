extends RefCounted
## Small strips share house-local meshes. Their mounting points come from
## exposed bays and actual fascia edges before the house frame is installed.
const Wall = preload("res://scripts/visual/city_creation_wall_material.gd")
const Styles = preload("res://scripts/visual/city_creation_house_styles.gd")
const Trim = preload("res://scripts/visual/city_creation_gable_trim.gd")
const Hinge = preload("res://scripts/world/city_creation_house_hinge.gd")
const SHOPS := ["bakery", "garden_cafe", "workshop", "atelier"]

static func bay(r, job, frame, wall: Node3D, side: Vector2i, view: Dictionary, width: float) -> void:
	var house: Dictionary = job.house
	var role: String = house.get("role", "residential")
	if house.cells.size()==1 and role not in SHOPS: return
	if not frame.cuts.is_empty() or job.era not in ["pastoral", "renaissance"]: return
	if house.get("architecture", "") not in ["", "townhouse", "recessed_townhouse"]: return
	if not is_zero_approx(Hinge.angle(house)) or int(house.get("corner_bevel", 0)) != 0: return
	var above: Dictionary = r._neighbor_cell(house, frame.cell, Vector2i.ZERO, 1)
	var arcade: bool = frame.retreats.has(side)
	var full_bay := width >= 1.79
	var belt: bool = (full_bay or arcade) and above.get("kind") == "room" and r._neighbor_cell(house, above, side).is_empty()
	var eave: bool = full_bay and frame.retreats.is_empty() and frame.level > 0 and above.is_empty() and not job.tower_ids.has(str(frame.cell.id)) and not job.dome_cells.has(str(frame.cell.id))
	var shop: bool = (full_bay or arcade and role == "atelier") and frame.level == 0 and role in SHOPS and job.primary.get("cell_id") == frame.cell.id and job.primary.get("side") == side
	if not belt and not eave and not shop: return
	var pending: Dictionary = job.root.get_meta("facade_craft_pending", {})
	if pending.is_empty():
		pending = {"batches":{},"eaves":[],"belts":0,"gutters":0,"pipes":0,"shops":0,"triangles":0}
		job.root.set_meta("facade_craft_pending", pending)
	var mounting: Transform3D = frame.node.transform * wall.transform
	if belt:
		var timber: bool = job.style == "timber"
		var color: Color = Styles.TIMBER if timber else job.palette[0].lerp(Color("d9c7a2"), .55)
		var material := Wall.component(r, color, Wall.Kind.TIMBER if timber else Wall.Kind.STONE)
		box(r, pending, mounting, material, Vector3(1.8, .068, .182), Vector3(0, r.FLOOR-.016, .065+float(frame.retreats.get(side,0.))))
		pending.belts += 1
	if eave:
		var corner := 0.
		if not view.right: corner = .825
		pending.eaves.append({"wall":mounting,"cell":frame.cell,"side":side,"corner":corner})
	if shop:
		storefront(r, pending, mounting, role, arcade)
		pending.shops += 1

static func storefront(r, pending: Dictionary, wall: Transform3D, role: String, arcade: bool) -> void:
	var iron: Material = r._material(Color("596459"))
	if role == "bakery":
		if arcade:
			box(r,pending,wall,iron,Vector3(.48,.038,.09),Vector3(.58,1.176,.087))
			return
		for x: float in [-.68, .68]:
			bar(r, pending, wall, iron, Vector3(x,1.24,.068), Vector3(x,1.275,.51), .028)
		box(r, pending, wall, iron, Vector3(1.54,.027,.019), Vector3(0,1.17,.669))
	elif role == "garden_cafe":
		# The window-side cup gets its own shallow ledge below the door canopy.
		var cedar: Material = r._material(Color("806443"))
		box(r, pending, wall, cedar, Vector3(.43,.042,.23), Vector3(.635,.875,.137))
		for x: float in [.50,.77]:
			bar(r,pending,wall,iron,Vector3(x,.792,.073),Vector3(x,.859,.217),.023)
	elif role == "workshop":
		# Bracket meets the existing half-lute's iron hanger and stays clear of
		# the door. No extra ground prop or cap across the egress.
		bar(r,pending,wall,iron,Vector3(.824,1.42,.066),Vector3(.824,1.58,.47),.028)
		box(r,pending,wall,iron,Vector3(.083,.14,.032),Vector3(.824,1.47,.079))
	else:
		var oak: Material = r._material(Color("7b6048"))
		# A folded canvas hood shades the legacy fabric sign at the side.
		var cloth: Material = r._material(Color("ad8571"))
		box(r,pending,wall,cloth,Vector3(.46,.026,.28),Vector3(-.65,1.427,.182),Basis(Vector3.RIGHT,.19))
		box(r,pending,wall,oak,Vector3(.47,.042,.028),Vector3(-.65,1.385,.315))
		for x: float in [-.84,-.46]:
			bar(r,pending,wall,iron,Vector3(x,1.353,.070),Vector3(x,1.386,.304),.024)

static func finish(r, root: Node3D, house: Dictionary) -> void:
	if not root.has_meta("facade_craft_pending"): return
	var pending: Dictionary = root.get_meta("facade_craft_pending")
	root.remove_meta("facade_craft_pending")
	if not pending.eaves.is_empty(): drainage(r, root, house, pending)
	for material: Material in pending.batches:
		var part := MeshInstance3D.new()
		part.name = "FacadeCraft"
		part.mesh = pending.batches[material].commit()
		part.material_override = material
		root.add_child(part)
	pending.erase("batches")
	pending.erase("eaves")
	root.set_meta("facade_craft", pending)

static func drainage(r, root: Node3D, house: Dictionary, pending: Dictionary) -> void:
	var surfaces: Array = root.get_meta("gable_trim_surfaces", [])
	if surfaces.is_empty(): surfaces = Trim.simple_parts(root, house)
	var copper: Material = r._material(Color("80664f"))
	var fixing: Material = r._material(Color("664f40"))
	var downspouts: Array[Vector3] = []
	for bay_record: Dictionary in pending.eaves:
		var mounting: Transform3D = bay_record.wall
		var inverse := mounting.affine_inverse()
		for patch: Dictionary in surfaces:
			if patch.surface != "fascia" or patch.side != bay_record.side: continue
			var edge := Trim.fascia_edge(patch)
			if edge.size() != 2: continue
			var a := inverse * edge[0]
			var b := inverse * edge[1]
			# Exclude ridge courses, recessed edges, and edges on another floor.
			if a.y < r.FLOOR-.15 or a.y > r.FLOOR+.20 or a.z < .065 or a.z > .24: continue
			var left := maxf(-.901, minf(a.x,b.x))
			var right := minf(.901, maxf(a.x,b.x))
			if right-left < .65: continue
			var top := a.y-.046
			var front := a.z+.033
			var x := (left+right)*.5
			box(r,pending,mounting,copper,Vector3(right-left,.036,.078),Vector3(x,top,front))
			box(r,pending,mounting,fixing,Vector3(right-left,.045,.018),Vector3(x,top+.014,front+.034))
			pending.gutters += 1
			var corner: float = bay_record.corner
			var corner_at := mounting * Vector3(corner,0,.232)
			if downspouts.size() < 2 and corner > left and corner < right and corner > 0. and not downspouts.any(func(at):return at.distance_squared_to(corner_at)<.17) and aligned_stack(r,house,bay_record):
				downspout(r,pending,mounting,copper,fixing,corner,top,front,int(bay_record.cell.level))
				downspouts.append(corner_at)
			break

static func aligned_stack(r,house: Dictionary,bay_record: Dictionary) -> bool:
	var cell: Dictionary = bay_record.cell
	var outward: Vector2i = bay_record.side
	var tangent := Vector2i(outward.y,-outward.x)*int(signf(bay_record.corner))
	while int(cell.level) > 0:
		cell = r._neighbor_cell(house,cell,Vector2i.ZERO,-1)
		if cell.get("kind") != "room": return false
		if not r.building_context.neighbor(house,cell,outward).is_empty(): return false
		if not r.building_context.neighbor(house,cell,tangent).is_empty(): return false
	return true

static func downspout(r,pending: Dictionary,wall: Transform3D,copper: Material,fixing: Material,x: float,top: float,front: float,level: int) -> void:
	var foot: float = .205-level*r.FLOOR
	var pipe_z := .232
	bar(r,pending,wall,copper,Vector3(x,top,front),Vector3(x,top-.17,pipe_z),.045)
	bar(r,pending,wall,copper,Vector3(x,top-.16,pipe_z),Vector3(x,foot,pipe_z),.043)
	bar(r,pending,wall,copper,Vector3(x,foot+.012,pipe_z),Vector3(x,foot-.056,.284),.043)
	for floor_index in range(level+1):
		var y: float = .41-floor_index*r.FLOOR
		box(r,pending,wall,fixing,Vector3(.066,.032,.232),Vector3(x,y,.136))
	pending.pipes += 1

static func bar(r,pending: Dictionary,wall: Transform3D,material: Material,a: Vector3,b: Vector3,width: float) -> void:
	var axis := b-a
	var angle := atan2(axis.z,axis.y)
	box(r,pending,wall,material,Vector3(width,axis.length()+.012,width),(a+b)*.5,Basis(Vector3.RIGHT,angle))

static func box(r,pending: Dictionary,wall: Transform3D,material: Material,size: Vector3,at: Vector3,basis: Basis=Basis.IDENTITY) -> void:
	var batches: Dictionary = pending.batches
	if not batches.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[material] = tool
	var surface: SurfaceTool = batches[material]
	surface.append_from(Styles.box_mesh(r,size),0,wall*Transform3D(basis,at))
	pending.triangles += 12
