extends SceneTree

const State = preload("res://scripts/world/city_creation_state.gd")
const Renderer = preload("res://scripts/visual/city_creation_renderer.gd")
const Seams = preload("res://scripts/visual/city_creation_road_paving_seams.gd")
const RoadShader = preload("res://scripts/visual/shaders/creation_road.gdshader")
const TRUNK := Rect2(-4,-1,8,2)
const STEM := Rect2(-1,-4,2,4)
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool,label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)

func _rect(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])

func _fixture(stem: Rect2,style: String = "brick") -> RefCounted:
	var field := Seams.new()
	field.prepare([{"id":"r10","style":style},{"id":"r2","style":"fanstone"}],{"r2":[_rect(TRUNK)],"r10":[_rect(stem)]})
	return field

func _weight(field: RefCounted,at: Vector2) -> float:
	var grid: Vector4i = field.grid
	var cell := Vector2i((at/Seams.CELL).floor())-Vector2i(grid.x,grid.y)
	if not Rect2i(0,0,grid.z,grid.w).has_point(cell):
		return 1.0
	var header := (cell.y*grid.z+cell.x)*4
	var nearest := Seams.WIDTH
	for i in range(int(field.pixels[header+1])):
		var start := (int(field.pixels[header])+i)*4
		var a := Vector2(field.pixels[start],field.pixels[start+1])
		var b := Vector2(field.pixels[start+2],field.pixels[start+3])
		nearest = minf(nearest,at.distance_to(Geometry2D.get_closest_point_to_segment(at,a,b)))
	return smoothstep(0.0,Seams.WIDTH,nearest)

func _run() -> void:
	if not "--isolated-session" in OS.get_cmdline_user_args():
		quit(1)
		return
	var tee := _fixture(STEM)
	var cross := _fixture(Rect2(-1,-4,2,8))
	_check(_weight(tee,Vector2(0,-1)) < .001,"fanstone and brick share one T seam")
	_check(is_equal_approx(_weight(tee,Vector2(0,-1+Seams.WIDTH*.5)),.5),"feather rises inside the older road")
	_check(is_equal_approx(_weight(tee,Vector2(0,-1-Seams.WIDTH*.5)),.5),"feather rises inside the newer road")
	_check(_weight(tee,Vector2(1.43,-1))==1.0 and _weight(tee,Vector2(0,1))==1.0,"feather ends before exposed shoulders")
	_check(_weight(cross,Vector2(0,-1))<.001 and _weight(cross,Vector2(0,1))<.001,"X feathers both approaches")
	_check(_weight(cross,Vector2(1,0))==1.0,"the road buried under the older road contributes no seam")
	_check(_fixture(STEM,"fanstone").pixels.is_empty(),"same paving remains unmodified")
	_check(_fixture(Rect2(-1,-4,2,2)).pixels.is_empty(),"nearby separated roads have no blend")
	_check(_weight(_fixture(STEM,"path"),Vector2(0,-1))<.001,"dirt blends with laid paving")
	var covered := Seams.new()
	covered.prepare([{"id":"r1","style":"promenade"},{"id":"r2","style":"fanstone"},{"id":"r3","style":"brick"}],
		{"r1":[_rect(Rect2(-2,-2,4,2))],"r2":[_rect(TRUNK)],"r3":[_rect(STEM)]})
	_check(covered.pixels.is_empty(),"an older stone street occludes a hidden seam")
	await _town()
	if "--gpu" in OS.get_cmdline_user_args():
		await _gpu()
	print("ROAD_PAVING_SEAMS ",JSON.stringify({"ok":failures.is_empty(),"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _town() -> void:
	var city := State.new()
	city.initialize_free()
	var trunk: Array[Vector2] = [Vector2(-26,-12),Vector2(-10,-12)]
	var branch: Array[Vector2] = [Vector2(-18,-18),Vector2(-18,-12)]
	_check(city.add_road(trunk,"fanstone","none",2.1).ok,"author fanstone trunk")
	_check(city.add_road(branch,"fanstone","none",2.1).ok,"author same-style branch")
	var town := Renderer.new()
	root.add_child(town)
	town.setup(city)
	var flat_field: RefCounted = town.road_paving_seams
	var original: Dictionary = city.snapshot()
	var original_vertices := _geometry(town)
	var original_pick: String = city.road_at(Vector2(-18,-15))
	_check(flat_field.pixels.is_empty(),"cold same-style town has no seam")
	_check(city.add_road(branch,"brick","none",2.1).ok,"style-only retrace")
	var edited: Dictionary = city.snapshot()
	town.request_budget_rebuild()
	_check(await _poll(town,false),"worker reaches ready")
	_check(town.road_paving_seams==flat_field,"ready worker leaves published seam field intact")
	town.cancel_budget_rebuild()
	_check(town.road_paving_seams==flat_field,"cancel leaves published seam field intact")
	town.request_budget_rebuild()
	_check(await _poll(town,true),"style-only edit publishes")
	var active: RefCounted = town.road_paving_seams
	_check(not active.pixels.is_empty() and active.texture!=null,"publication uploads the new seam data")
	_check(city.snapshot()==edited and city.road_at(Vector2(-18,-15))==original_pick,"publication preserves save and picking")
	_check(_geometry(town)==original_vertices,"material-only edit preserves vertices, indices, and normals")
	var restored := State.new()
	_check(restored.restore(edited).ok,"restore mixed roads from snapshot")
	var cold := Renderer.new()
	root.add_child(cold)
	cold.setup(restored)
	var independent: RefCounted = cold.road_paving_seams
	_check(independent.grid==active.grid and independent.image_size==active.image_size and independent.pixels==active.pixels,"worker field equals independent cold renderer")
	_check(_geometry(cold)==_geometry(town),"worker geometry equals independent cold renderer")
	cold.free()
	_check(city.undo().ok and city.roads==original.roads,"Undo restores authored roads")
	town.request_budget_rebuild()
	_check(await _poll(town,true) and town.road_paving_seams.pixels.is_empty(),"Undo publishes an empty field")
	_check(city.redo().ok and city.roads==edited.roads,"Redo restores authored roads")
	town.request_budget_rebuild()
	_check(await _poll(town,true) and town.road_paving_seams.pixels==active.pixels,"Redo publishes the same field")
	town.free()

func _geometry(town: Node3D) -> Dictionary:
	var result := {}
	for id: String in town.road_roots:
		var surface: MeshInstance3D = town.road_roots[id].get_node("PathSurface")
		var arrays := surface.mesh.surface_get_arrays(0)
		result[id] = [arrays[Mesh.ARRAY_VERTEX],arrays[Mesh.ARRAY_INDEX],arrays[Mesh.ARRAY_NORMAL]]
	return result

func _poll(town: Node3D,commit: bool) -> bool:
	var deadline := Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		var report: Dictionary = town.poll_budget_rebuild(3.5,commit)
		if report.get("committed" if commit else "ready",false):
			return true
		await process_frame
	return false

func _gpu() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960,720)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.position = Vector3(0,8,0)
	camera.rotation.x = -PI/2.0
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.0
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation.x = -PI/2.0
	viewport.add_child(sun)
	var material := ShaderMaterial.new()
	material.shader = RoadShader
	_add_surface(viewport,TRUNK,.75,material)
	_add_surface(viewport,Rect2(-1,-4,2,3),.5,material)
	_add_surface(viewport,Rect2(-1,1,2,3),0.0,material)
	var before := await _capture(viewport)
	var field := Seams.new()
	field.prepare([{"id":"r1","style":"fanstone"},{"id":"r2","style":"brick"},{"id":"r3","style":"path"}],
		{"r1":[_rect(TRUNK)],"r2":[_rect(STEM)],"r3":[_rect(Rect2(-1,0,2,4))]})
	field.bind(material)
	var after := await _capture(viewport)
	for seam: float in [-1.0,1.0]:
		var north := Vector2i(camera.unproject_position(Vector3(0.2,0,seam-.025)))
		var south := Vector2i(camera.unproject_position(Vector3(0.2,0,seam+.025)))
		var old_gap := _difference(before.get_pixelv(north),before.get_pixelv(south))
		var new_gap := _difference(after.get_pixelv(north),after.get_pixelv(south))
		print("ROAD_PAVING_GPU seam=%.1f rgb_delta=%.5f -> %.5f" % [seam,old_gap,new_gap])
		_check(old_gap>.04 and new_gap<old_gap*.55,"GPU softens both material pairs at seam %.1f" % seam)
	for world_z: float in [-1.7,-.35,.35,1.7]:
		var point := Vector2i(camera.unproject_position(Vector3(.2,0,world_z)))
		_check(before.get_pixelv(point)==after.get_pixelv(point),"GPU keeps authored material outside feather")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir=res://验证记录/"):
			var path := arg.trim_prefix("--out-dir=")
			DirAccess.make_dir_recursive_absolute(path)
			_check(before.save_png(path+"/before.png")==OK and after.save_png(path+"/after.png")==OK,"save isolated GPU evidence")
	viewport.free()

func _add_surface(parent: Node,rect: Rect2,code: float,material: ShaderMaterial) -> void:
	var points := _rect(rect)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in [0,1,2,0,2,3]:
		tool.set_color(Color(0.0,0.0,code,1.0))
		tool.set_normal(Vector3.UP)
		tool.add_vertex(Vector3(points[i].x,0,points[i].y))
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.material_override = material
	parent.add_child(instance)

func _capture(viewport: SubViewport) -> Image:
	for frame in range(2):
		await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func _difference(a: Color,b: Color) -> float:
	return Vector3(a.r-b.r,a.g-b.g,a.b-b.b).length()
