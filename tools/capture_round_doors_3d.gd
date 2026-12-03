extends SceneTree
## Isolated real-OpenGL visual verification for round_doors_3d:
## 1) Steep slope-adaptive porch foundation + 3-cell un-authored longhouse anti-crowding
## 2) Built stone door apron + live pre-build 3D golden door mat/arrow & expected road-apron preview
## 3) Live 3D raycast wall-door picking ghost + House Inspector at 1440x900
## 4) House Inspector with "点墙设门" button at 800x540 narrow window
const Scene = preload("res://scenes/city_creation.tscn")
const DoorAuthoring = preload("res://scripts/world/city_creation_door_authoring.gd")

func _initialize() -> void:
	_capture.call_deferred()

func _wait_settled(demo: Node3D) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while demo.edit_pending() and Time.get_ticks_msec() < deadline:
		await process_frame
	for _i in range(4):
		await process_frame

func _capture() -> void:
	var out := "res://验证记录/round_doors_3d"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			out = arg.trim_prefix("--out-dir=")
	if not "--isolated-session" in OS.get_cmdline_user_args() or not out.begins_with("res://验证记录/"):
		push_error("Must run with --isolated-session and --out-dir=res://验证记录/...")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.size = Vector2i(1440, 900)
	var demo = Scene.instantiate()
	demo.persistence = false
	demo.collection_directory = out + "/tmp_gallery"
	root.add_child(demo)
	await _wait_settled(demo)

	demo.state.initialize_free()
	# Pronounced hillside slope from west (-25) down toward east (-16) so porch plinth grounding is obvious
	var hill_pts: Array[Vector2] = [Vector2(-24.8, -15.8), Vector2(-24.8, -21.5)]
	demo.state.add_terrain_stroke(hill_pts, "raise", 4.8, 1.85)
	var dip_pts: Array[Vector2] = [Vector2(-18.2, -15.4), Vector2(-18.2, -17.2)]
	demo.state.add_terrain_stroke(dip_pts, "lower", 3.2, 0.55)

	# 3-cell continuous un-authored longhouse on the sloped hillside
	var long_cells := [
		{"x": 0, "z": 0, "level": 0, "kind": "room"},
		{"x": 1, "z": 0, "level": 0, "kind": "room"},
		{"x": 2, "z": 0, "level": 0, "kind": "room"},
	]
	var hl: Dictionary = demo.state.add_house_stroke(Vector2(-22.2, -18.2), long_cells)
	demo.state.set_house_role(str(hl.house_id), "workshop")
	var street_pts: Array[Vector2] = [Vector2(-26.0, -16.25), Vector2(-9.5, -16.25)]
	demo.state.add_road(street_pts, "cobble")

	# Built house set back 1.78m from street center (wall at -18.03, road at -16.25) -> clear stone door apron!
	var ha: Dictionary = demo.state.add_house(Vector2(-13.8, -18.93))
	var ha_cid := ""
	for h: Dictionary in demo.state.houses:
		if str(h.id) == str(ha.house_id):
			ha_cid = str(h.cells[0].id)
			break
	if not ha_cid.is_empty():
		demo.state.toggle_house_door(str(ha.house_id), ha_cid, Vector2i(1, 0))

	demo._after_edit({"ok": true, "message": "showcase"}, "road")
	await _wait_settled(demo)
	for _i in range(8):
		await process_frame

	# Shot 1: Steep slope porch plinth + 3-cell longhouse (1 full canopy vs 2 compact stone thresholds)
	demo.ui_layer.visible = false
	demo.town.clear_preview()
	demo.focus = Vector3(-20.4, 0.95, -17.1)
	demo.zoom = 8.8
	demo.pitch = 0.44
	demo.yaw = 0.48
	demo._update_camera()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/01_slope_porch_and_longhouse.png")

	# Shot 2: Built stone door apron + live pre-build 3D golden door mat/arrow & expected road-apron preview
	var pre_pos := Vector2(-11.4, -13.95)
	var pre_yaw := DoorAuthoring.recommended_prebuild_yaw(demo.state, pre_pos)
	demo.set_meta("prebuild_door_yaw", pre_yaw)
	demo.set_meta("prebuild_door_manual", true)
	demo.focus = Vector3(-12.6, 0.55, -16.4)
	demo.zoom = 9.6
	demo.pitch = 0.58
	demo.yaw = -0.35
	demo._update_camera()
	# Pause demo._process briefly so ui_layer.visible=false does not clear our live preview during capture
	demo.set_process(false)
	demo.town.set_preview("", {
		"x": 0, "z": 0, "level": 0, "kind": "room",
		"origin": [pre_pos.x, pre_pos.y],
		"base_y": demo.state.sample_house_base_y(pre_pos),
		"yaw": pre_yaw,
	}, true)
	var pre_meta: Dictionary = demo.town.preview.get_meta("prebuild_door_preview", {})
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/02_door_apron_and_prebuild_preview.png")
	demo.set_process(true)

	# Shot 3: 1440x900 with House Inspector "点墙设门" active + REAL raycast 3D glowing wall-door ghost
	demo.town.clear_preview()
	demo.ui_layer.visible = true
	demo.select_tool(4)
	demo.selected_house = str(ha.house_id)
	demo.spatial_popover.open_for_house(str(ha.house_id))
	if demo.spatial_popover.inspector != null:
		demo.spatial_popover.inspector.show_page("appearance")
	demo.focus = Vector3(-13.8, 0.85, -18.5)
	demo.zoom = 9.2
	demo.pitch = 0.50
	demo.yaw = -0.78
	demo._update_camera()
	for _i in range(4):
		await process_frame
	var wmode = demo.get_meta("wall_door_mode")
	wmode.start()
	# Aim pointer directly at the exposed west wall of ha so real PhysicsRayQuery3D picks it!
	var ha_base_y: float = demo.state.sample_house_base_y(Vector2(-13.8, -18.93))
	var west_wall_world := Vector3(-13.8 - 0.9, ha_base_y + 0.72, -18.93)
	demo.pointer = demo.camera.unproject_position(west_wall_world)
	wmode.hover()
	for _i in range(3):
		await process_frame
	var ghost_hover: Dictionary = wmode._hover.duplicate(true)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/03_wall_door_pick_mode_1440.png")

	# Shot 4: Narrow window 800x540 inspector layout verification
	wmode.stop()
	root.size = Vector2i(800, 540)
	for _i in range(4):
		await process_frame
	if demo.spatial_popover.inspector != null:
		demo.spatial_popover.inspector.fit()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/04_inspector_narrow_800x540.png")

	var summary := {
		"ok": true,
		"aprons": demo.life._network.door_aprons.size() if demo.life != null and demo.life._network != null else 0,
		"pre_yaw_deg": rad_to_deg(pre_yaw),
		"pre_road_link": not Dictionary(pre_meta.get("road_link", {})).is_empty(),
		"ghost_valid": bool(ghost_hover.get("valid", false)),
		"ghost_action": str(ghost_hover.get("action", "")),
		"ghost_side": str(ghost_hover.get("side", "")),
	}
	FileAccess.open(out + "/report.json", FileAccess.WRITE).store_string(JSON.stringify(summary, "\t"))
	print("ROUND_DOORS_3D_CAPTURE ", JSON.stringify(summary))

	demo.set_process(false); demo.life.set_process(false); demo.music.set_process(false); demo.ambience.set_process(false)
	for player: AudioStreamPlayer in demo.music._players.values(): player.stop()
	for player: AudioStreamPlayer in demo.music._effects: player.stop()
	for player: AudioStreamPlayer in demo.ambience.players.values(): player.stop()
	await create_timer(0.15).timeout
	demo.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(0)
