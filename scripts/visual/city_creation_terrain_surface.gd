class_name CityCreationTerrainSurface
extends Node3D
## Metric terrain: rendered triangles and picking use the same vertex buffer.
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")
const BLOCK_SIZE := 16.0
var state: RefCounted
var material: ShaderMaterial
var blocks: Dictionary = {}
var fingerprints: Dictionary = {}
var stats := {"changed":0,"triangles":0,"elapsed_ms":0.0}

func setup(city_state: RefCounted, ground_material: ShaderMaterial, defer_rebuild:bool=false) -> void:
	state = city_state
	material = ground_material
	name = "TerrainSurface"
	if not defer_rebuild:rebuild()

func rebuild() -> void:
	var started := Time.get_ticks_usec()
	for change: Array in prepare_blocks():
		var block: Vector2i = change[0]
		if blocks.has(block):
			remove_child(blocks[block])
			blocks[block].queue_free()
		blocks[block] = _build_block(change[1],block)
		add_child(blocks[block])
	stats.triangles = 0
	for root: Node3D in blocks.values(): stats.triangles += int(root.get_meta("triangles"))
	stats.elapsed_ms = float(Time.get_ticks_usec()-started)/1000.0

func prepare_blocks() -> Array:
	# CPU-only: budget workers publish these block descriptions for the main
	# thread to build. The halo includes the adjacent vertex normal samples.
	var started := Time.get_ticks_usec()
	state.prepare_ground_height()
	stats["height_field"] = state._ground_terrain.stats.duplicate()
	var changes: Array = []
	var regions: Array = state._ground_terrain.stats.get("changed_regions",[])
	var candidates: Dictionary = {}
	# A new surface has no published chunks, even when the supplied State has
	# already simulated many edits and its height cache reports only the last.
	if fingerprints.is_empty():regions=[Terrain.LAND_RECT]
	if regions.is_empty() and not fingerprints.is_empty():
		stats.changed = 0
		stats.elapsed_ms = float(Time.get_ticks_usec()-started)/1000.0
		return changes
	if regions.is_empty(): regions=[Terrain.LAND_RECT]
	for region: Rect2 in regions:
		# Normals read one vertex beyond the edited height range. Chunks share
		# their edge vertices, so include both owners of a touched boundary.
		var affected := region.grow(Terrain.STEP).intersection(Terrain.LAND_RECT)
		var low := Vector2i(ceili(affected.position.x/BLOCK_SIZE)-1,ceili(affected.position.y/BLOCK_SIZE)-1)
		var high := Vector2i(floori(affected.end.x/BLOCK_SIZE),floori(affected.end.y/BLOCK_SIZE))
		low=low.max(Vector2i(Terrain.LAND_RECT.position/BLOCK_SIZE))
		high=high.min(Vector2i(Terrain.LAND_RECT.end/BLOCK_SIZE)-Vector2i.ONE)
		for z in range(low.y,high.y+1):
			for x in range(low.x,high.x+1): candidates[Vector2i(x,z)]=true
	for block: Vector2i in candidates:
		var bounds := Rect2(Vector2(block)*BLOCK_SIZE,Vector2.ONE*BLOCK_SIZE).intersection(Terrain.LAND_RECT)
		var signature: int = state._ground_terrain.region_signature(bounds.grow(Terrain.STEP))
		if fingerprints.get(block,-1)==signature: continue
		fingerprints[block] = signature
		changes.append([block,bounds])
	stats.changed = changes.size()
	stats.elapsed_ms = float(Time.get_ticks_usec()-started)/1000.0
	return changes

func begin_meshes(changes: Array) -> Dictionary:
	if changes.is_empty(): return {}
	# The prepared height field stays immutable while each worker builds one
	# distinct chunk packet. Keep the authored publication order.
	var packets: Array = []
	packets.resize(changes.size())
	var prepare_block := func(index: int) -> void:
		packets[index] = prepare_mesh(changes[index][1])
	var task := WorkerThreadPool.add_group_task(prepare_block,changes.size(),mini(4,changes.size()),true,"Terrain chunk mesh")
	return {"task":task,"packets":packets}

func finish_meshes(changes: Array, pending: Dictionary) -> void:
	if pending.is_empty(): return
	WorkerThreadPool.wait_for_group_task_completion(pending.task)
	for index in range(changes.size()): changes[index].append(pending.packets[index])

func prepare_mesh(bounds:Rect2)->Dictionary:
	# Values only: budget workers prepare the exact visible and collision
	# buffers. No RenderingServer/PhysicsServer resource is created here.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var columns := roundi(bounds.size.x/Terrain.STEP)+1
	var rows := roundi(bounds.size.y/Terrain.STEP)+1
	var heights: PackedFloat32Array = state._ground_terrain.vertices
	var start := Vector2i(((bounds.position-Terrain.LAND_RECT.position)/Terrain.STEP).round())
	vertices.resize(columns*rows)
	normals.resize(vertices.size())
	indices.resize((columns-1)*(rows-1)*6)
	for z in range(rows):
		var row := start.y+z
		var row_index := row*Terrain.COLUMNS
		var previous := maxi(row-1,0)*Terrain.COLUMNS
		var following := mini(row+1,Terrain.ROWS-1)*Terrain.COLUMNS
		for x in range(columns):
			var column := start.x+x
			var at := bounds.position+Vector2(x,z)*Terrain.STEP
			var index := z*columns+x
			var dx := heights[row_index+mini(column+1,Terrain.COLUMNS-1)]-heights[row_index+maxi(column-1,0)]
			var dz := heights[following+column]-heights[previous+column]
			vertices[index] = Vector3(at.x,heights[row_index+column],at.y)
			normals[index] = Vector3(-dx,2.0*Terrain.STEP,-dz).normalized()
	var cursor := 0
	for z in range(rows-1):
		for x in range(columns-1):
			var a := z*columns+x
			var b := a+1
			var d := a+columns
			var c := d+1
			# Clockwise winding preserves State's a-c height diagonal.
			indices[cursor] = a
			indices[cursor+1] = b
			indices[cursor+2] = c
			indices[cursor+3] = a
			indices[cursor+4] = c
			indices[cursor+5] = d
			cursor += 6
	# Close the outer land slab; internal chunk edges have no skirts.
	for z in range(rows-1):
		if bounds.position.x==Terrain.LAND_RECT.position.x: _skirt(vertices,normals,indices,z*columns,(z+1)*columns,Vector3.LEFT)
		if bounds.end.x==Terrain.LAND_RECT.end.x: _skirt(vertices,normals,indices,(z+2)*columns-1,(z+1)*columns-1,Vector3.RIGHT)
	for x in range(columns-1):
		if bounds.position.y==Terrain.LAND_RECT.position.y: _skirt(vertices,normals,indices,x+1,x,Vector3.FORWARD)
		if bounds.end.y==Terrain.LAND_RECT.end.y: _skirt(vertices,normals,indices,(rows-1)*columns+x,(rows-1)*columns+x+1,Vector3.BACK)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var faces:=PackedVector3Array();faces.resize(indices.size())
	for index:int in indices.size():faces[index]=vertices[indices[index]]
	# Mesh.create_trimesh_shape passes through this CPU triangle builder,
	# including its vertex welding/precision. Preserve those exact old faces.
	var triangles:=TriangleMesh.new();triangles.create_from_faces(faces)
	return {"arrays":arrays,"faces":triangles.get_faces(),"triangles":indices.size()/3}

func _build_block(bounds: Rect2, block: Vector2i, prepared:Dictionary={}) -> Node3D:
	if prepared.is_empty():prepared=prepare_mesh(bounds)
	var root := Node3D.new()
	root.name = "Terrain_%d_%d" % [block.x,block.y]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,prepared.arrays)
	var instance := MeshInstance3D.new()
	instance.name = "GroundMesh"
	instance.mesh = mesh
	instance.material_override = material
	# Flat ground must receive city shadows without shadowing its own coplanar
	# triangles. Compatibility exposes that self-shadow as diagonal bands at
	# street height. Steep faces retain a separate, exact silhouette caster.
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	var source_vertices:PackedVector3Array=prepared.arrays[Mesh.ARRAY_VERTEX]
	var source_indices:PackedInt32Array=prepared.arrays[Mesh.ARRAY_INDEX]
	var shadow_indices:=PackedInt32Array()
	for index:int in range(0,source_indices.size(),3):
		var a:int=source_indices[index];var b:int=source_indices[index+1];var c:int=source_indices[index+2]
		var normal:Vector3=(source_vertices[c]-source_vertices[a]).cross(source_vertices[b]-source_vertices[a]).normalized()
		if normal.y<.72:shadow_indices.append_array(PackedInt32Array([a,b,c]))
	if not shadow_indices.is_empty():
		var shadow_arrays:Array=[];shadow_arrays.resize(Mesh.ARRAY_MAX)
		shadow_arrays[Mesh.ARRAY_VERTEX]=source_vertices;shadow_arrays[Mesh.ARRAY_INDEX]=shadow_indices
		var shadow_mesh:=ArrayMesh.new();shadow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shadow_arrays)
		var caster:=MeshInstance3D.new();caster.name="CliffShadow";caster.mesh=shadow_mesh
		caster.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		root.add_child(caster)
	var body := StaticBody3D.new()
	body.name = "GroundPick"
	body.collision_layer = 2
	body.set_meta("ground",true)
	var shape := CollisionShape3D.new()
	var collision:=ConcavePolygonShape3D.new();collision.set_faces(prepared.faces);shape.shape=collision
	body.add_child(shape)
	root.add_child(body)
	root.set_meta("triangles",prepared.triangles)
	return root

func _skirt(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, normal: Vector3) -> void:
	var start := vertices.size()
	var top_a := vertices[a]
	var top_b := vertices[b]
	vertices.append_array(PackedVector3Array([top_a,top_b,Vector3(top_b.x,-0.9,top_b.z),Vector3(top_a.x,-0.9,top_a.z)]))
	for i in range(4): normals.append(normal)
	indices.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
