extends "res://tools/check_creation_shore_join_live.gd"

const START := POND + Vector2(-3.,1.75)
const END := POND + Vector2(3.,1.75)

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="): OUT = arg.trim_prefix("--out-dir=")
	if DisplayServer.get_name()=="headless" or not "--isolated-session" in OS.get_cmdline_user_args() or not OUT.begins_with("res://验证记录/") or DirAccess.dir_exists_absolute(OUT):
		quit(1)
		return
	var began := Time.get_ticks_msec()
	var personal := FileAccess.get_file_as_bytes(State.DEFAULT_PATH)
	DirAccess.make_dir_recursive_absolute(OUT+"/works")
	root.size = Vector2i(1440,900)
	Engine.max_fps = 60
	demo = Scene.instantiate()
	demo.persistence = false
	demo.start_empty = true
	demo.collection_directory = OUT+"/works"
	root.add_child(demo)
	await settle()
	isolate_input()
	var city := State.new()
	city.initialize_free()
	check(city.add_water([POND] as Array[Vector2],2.,"pond").ok,"fixture pond")
	check(city.add_road([START,END] as Array[Vector2],"path","none").ok,"fixture near-bank dirt road")
	await show(city,POND,"临水土路")
	quiet()
	demo.ui_layer.hide()
	demo.weather_visual.hide()
	demo.town.wildlife.hide()
	demo.focus = Vector3(POND.x,-.02,POND.y)
	demo.yaw = -.65
	demo.pitch = .72
	demo.zoom = 9.
	demo._update_camera()
	demo._set_light_phase(0)
	await settle()
	var road: Node3D = demo.town.road_roots.r1
	var bed := road.get_node("ShoreRoadBed") as MeshInstance3D
	var original: Dictionary = demo.state.snapshot()
	facts.original = JSON.stringify(original,"",true,true).sha256_text()
	facts.road_meshes = road_mesh_hash()
	await capture("day")
	if "--isolate-layers" in OS.get_cmdline_user_args():
		for part: String in ["PathSurface","SoftRoadEdge","ShoreRoadBed"]:
			var mesh := road.get_node(part) as MeshInstance3D
			mesh.hide()
			await capture("without_"+part)
			mesh.show()
		var support_material := bed.material_override
		var mask := StandardMaterial3D.new()
		mask.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mask.albedo_color = Color.MAGENTA
		bed.material_override = mask
		await capture("support_mask")
		bed.material_override = support_material
	demo._set_light_phase(2)
	await settle()
	await capture("night")
	if "--verify-edit" in OS.get_cmdline_user_args():
		check(await support_pick(),"old dirt road retains its native side pick")
		await verify_road(original)
	check(not demo.persistence and personal==FileAccess.get_file_as_bytes(State.DEFAULT_PATH),"personal continue save is byte-identical")
	var report := {"checks":checks,"failures":failures,"facts":facts,"seconds":(Time.get_ticks_msec()-began)/1000.}
	FileAccess.open(OUT+"/report.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("DIRT_ROAD_BED ",JSON.stringify(report))
	demo.queue_free()
	await process_frame
	quit(int(not failures.is_empty()))

func road_mesh_hash() -> String:
	var meshes := {}
	for id: String in demo.town.road_roots:
		var road: Node3D = demo.town.road_roots[id]
		for node: MeshInstance3D in road.find_children("*","MeshInstance3D",true,false):
			meshes[id+"/"+str(road.get_path_to(node))] = hash(node.mesh.surface_get_arrays(0))
		var pick := road.get_node_or_null("ShoreRoadBedGroundPick/CollisionShape3D") as CollisionShape3D
		if pick!=null: meshes[id+"/pick"] = hash(pick.shape.get_faces())
	return JSON.stringify(meshes,"",true).sha256_text()

func verify_road(original: Dictionary) -> void:
	demo._set_light_phase(0)
	demo.ui_layer.show()
	demo.select_tool(2)
	await settle()
	await key(KEY_2)
	check(demo.get_meta("road_tool").mode==1,"native shortcut selects straight road mode")
	var tip := END+Vector2(1.5,1.75)
	await click_world(END)
	await motion(tip)
	await settle()
	check(demo.state.snapshot()==original,"native connected preview leaves the city unchanged")
	await click_world(tip)
	await settle()
	check(demo.state.roads.size()==2 and demo.state.roads[-1].get("style","path")=="path" and demo.state.waters==original.waters,"committed native path extension preserves the pond")
	var authored: Dictionary = demo.state.snapshot()
	var meshes := road_mesh_hash()
	await capture("connected")
	await key(KEY_Z,true)
	await settle()
	check(demo.state.roads==original.roads and road_mesh_hash()==facts.road_meshes,"Undo restores the old road and support meshes")
	await key(KEY_Y,true)
	await settle()
	check(demo.state.roads==authored.roads and road_mesh_hash()==meshes,"Redo restores the connected road and support meshes")
	check(demo.state.save_city(OUT+"/works/path_bank.json").ok,"save only to the isolated work directory")
	var cold := State.new()
	check(cold.load_city(OUT+"/works/path_bank.json").ok,"cold load the connected waterside work")
	await show(cold,POND,"重开临水土路")
	check(demo.state.roads==authored.roads and demo.state.waters==authored.waters and road_mesh_hash()==meshes,"cold publication reproduces the saved water, roads and support")
	check(await support_pick(),"cold road still supplies the native side pick")

func support_pick() -> bool:
	await physics_frame
	var center := (START+END)*.5
	var boundary := center+Vector2(0.,float(demo.state.roads[0].width)*.5)
	var height := lerpf(demo.state.ground_height(boundary),demo.state.street_height(center)-.008,.55)
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(boundary.x,height,boundary.y+.10),Vector3(boundary.x,height,boundary.y-.10),2
	)
	var hit: Dictionary = demo.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.name=="ShoreRoadBedGroundPick"
