extends SceneTree
## Isolated live OpenGL verification for the 4 artistic atmosphere presets,
## low-angle sky/moon/water reflections, Swiss chalet/lodge close-ups,
## stone arch bridge keystones/caps, and waterfront stone ghat mooring craft.
const DemoScript = preload("res://scripts/ui/city_creation_demo.gd")
const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
const ArtisanSwatches = preload("res://scripts/ui/city_creation_artisan_swatches.gd")
const WaterGhat = preload("res://scripts/world/city_creation_water_ghat.gd")


func _initialize() -> void:
	call_deferred("_run")


func _out_dir() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			return arg.trim_prefix("--out-dir=")
	return "res://验证记录/round_art_swiss"


func _run() -> void:
	var out_dir := _out_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	root.size = Vector2i(1440, 900)
	var demo := DemoScript.new()
	demo.persistence = false
	root.add_child(demo)
	await _settle(demo, 24)

	var report := {"presets": {}, "low_views": {}, "closeups": {}, "checks": {}, "errors": []}

	# Stage a scenic riverside showcase inside the isolated memory session:
	# 1) Cross-river stone bridge road
	var bridge_road_id := _spawn_cross_river_bridge(demo)
	# 2) Waterside stone ghat spur road
	var ghat_pos := _ensure_water_ghat(demo)
	# 3) 2-story Swiss chalet, 2-story Alpine lodge, and Swiss-painted pastoral cottage
	var chalet_id := _spawn_alpine_house(demo, "chalet", Vector2(-7.5, -2.5), 2)
	var lodge_id := _spawn_alpine_house(demo, "panorama", Vector2(-12.5, 2.5), 2)
	var pastoral_id := _spawn_pastoral_house(demo, Vector2(7.0, 2.5))
	var swiss_pastoral_ok := false
	if not pastoral_id.is_empty():
		var paint_res := ArtisanSwatches.apply_swiss_to_house(demo.state, pastoral_id, 0)
		swiss_pastoral_ok = bool(paint_res.get("ok", false))
	# Trigger full isolated visual rebuild through the official state restore path
	demo._after_edit(demo.state.restore(demo.state.snapshot()), "history")
	await _settle(demo, 24)

	var bridge_at := _find_bridge_focus(demo)
	report.checks["bridge_spawned"] = bridge_at != Vector3.INF and not bridge_road_id.is_empty()
	report.checks["chalet_spawned"] = not chalet_id.is_empty() and demo.town.house_roots.has(chalet_id)
	report.checks["lodge_spawned"] = not lodge_id.is_empty() and demo.town.house_roots.has(lodge_id)
	report.checks["cross_era_swiss_swatch"] = swiss_pastoral_ok and demo.town.house_roots.has(pastoral_id)
	report.checks["water_ghat_present"] = ghat_pos != Vector3.INF

	# Hide HUD for spotless scene captures
	demo.ui_layer.hide()
	demo.camera.projection = Camera3D.PROJECTION_PERSPECTIVE

	# Part A: Four unified atmosphere scenic overviews (same camera framing)
	demo.focus = Vector3(-1.5, 0.4, 1.0)
	demo.yaw = 0.56
	demo.pitch = 0.42
	demo.zoom = 23.0
	demo._update_camera()
	await _wait_frames(12)

	for pid: String in AtmospherePresets.IDS:
		if not AtmospherePresets.apply_to_demo(demo, pid, true):
			report.errors.append("Failed to apply preset: " + pid)
			continue
		await _wait_frames(26)
		var stats := _snap(out_dir, pid)
		var haze_param: Variant = demo.town.valley.ground_material.get_shader_parameter("valley_haze_color") if demo.town.valley != null else null
		report.presets[pid] = {
			"light_phase": int(demo.light_phase),
			"microclimate": str(demo.state.microclimate),
			"mean_luma": stats.mean_luma,
			"overexposed_pct": stats.overexposed_pct,
			"valley_haze": str(haze_param),
			"fog_enabled": bool(demo.environment_rig.environment.fog_enabled),
			"fog_begin": float(demo.environment_rig.environment.fog_depth_begin),
			"fog_end": float(demo.environment_rig.environment.fog_depth_end),
			"pitch": float(demo.pitch),
			"cam_pos": str(demo.camera.position),
			"image": stats.path,
		}

	# Part B: Low-angle perspective views showing clouds, high moon, stars & autumn/night water reflections
	demo.focus = Vector3(-1.0, 0.9, 3.0)
	demo.yaw = 0.46
	demo.pitch = 0.14
	demo.zoom = 17.5
	demo._update_camera()
	for pid: String in AtmospherePresets.IDS:
		AtmospherePresets.apply_to_demo(demo, pid, true)
		await _wait_frames(34)
		report.low_views[pid] = _snap(out_dir, "low_" + pid)

	# Part C: Architectural & waterfront close-ups under crisp alpine_swiss daylight
	AtmospherePresets.apply_to_demo(demo, "alpine_swiss", true)
	await _wait_frames(22)

	if not chalet_id.is_empty():
		var h: Dictionary = demo.town._house_record(chalet_id)
		demo.focus = Vector3(float(h.origin[0]) + 0.7, float(h.get("base_y", 0.0)) + 1.8, float(h.origin[1]))
		demo.yaw = 0.55
		demo.pitch = 0.24
		demo.zoom = 8.4
		demo._update_camera()
		await _wait_frames(14)
		report.closeups["swiss_chalet"] = _snap(out_dir, "closeup_swiss_chalet")

	if not lodge_id.is_empty():
		var h: Dictionary = demo.town._house_record(lodge_id)
		demo.focus = Vector3(float(h.origin[0]) + 0.7, float(h.get("base_y", 0.0)) + 1.8, float(h.origin[1]))
		demo.yaw = 0.65
		demo.pitch = 0.24
		demo.zoom = 8.4
		demo._update_camera()
		await _wait_frames(14)
		report.closeups["alpine_lodge"] = _snap(out_dir, "closeup_alpine_lodge")

	if bridge_at != Vector3.INF:
		demo.focus = bridge_at
		demo.yaw = 0.48
		demo.pitch = 0.24
		demo.zoom = 7.2
		demo._update_camera()
		await _wait_frames(14)
		report.closeups["bridge_craft"] = _snap(out_dir, "closeup_bridge_craft")

	if ghat_pos != Vector3.INF:
		demo.focus = ghat_pos
		demo.yaw = 0.68
		demo.pitch = 0.34
		demo.zoom = 5.4
		demo._update_camera()
		await _wait_frames(14)
		report.closeups["water_ghat"] = _snap(out_dir, "closeup_water_ghat")

	# Part D: UI sanity capture for HouseDetailSheet Swiss swatches on pastoral house
	demo.ui_layer.show()
	if not pastoral_id.is_empty():
		var h: Dictionary = demo.town._house_record(pastoral_id)
		demo.focus = Vector3(float(h.origin[0]), float(h.get("base_y", 0.0)) + 1.2, float(h.origin[1]))
		demo.yaw = 0.56
		demo.pitch = 0.42
		demo.zoom = 14.0
		demo._update_camera()
		await _wait_frames(8)
		demo.spatial_popover.open_for_house(pastoral_id)
		await _wait_frames(8)
		demo.spatial_popover.expand_button.pressed.emit()
		await _wait_frames(10)
		report.closeups["ui_swatches"] = _snap(out_dir, "ui_swiss_swatches")
		demo.spatial_popover.close()

	var f := FileAccess.open(ProjectSettings.globalize_path(out_dir + "/report.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("FOUR_ATMOSPHERES_REPORT ", JSON.stringify(report))
	quit(0 if report.errors.is_empty() else 1)


func _spawn_cross_river_bridge(demo: Node3D) -> String:
	for z_try: float in [-0.5, 1.5, -3.5, 4.5]:
		var pts: Array[Vector2] = [Vector2(-12.0, z_try), Vector2(12.0, z_try)]
		var res: Dictionary = demo.state.add_road(pts, "promenade")
		if bool(res.get("ok", false)):
			return str(res.road_id)
	return ""


func _spawn_alpine_house(demo: Node3D, arch: String, preferred: Vector2, levels: int) -> String:
	var candidates: Array[Vector2] = [preferred, preferred + Vector2(0, 4.5), preferred + Vector2(-4.5, 0), preferred + Vector2(0, -4.5), Vector2(-11, -7), Vector2(-11, 7), Vector2(9, -6), Vector2(10, 6)]
	for at: Vector2 in candidates:
		var built: Dictionary = demo.state.add_house(at)
		if not bool(built.get("ok", false)):
			continue
		var hid := str(built.house_id)
		demo.state.set_house_era(hid, "modern_eco")
		demo.state.set_house_architecture(hid, arch)
		if levels >= 2:
			demo.state.add_cell(hid, 0, 0, 1)
			var ext: Dictionary = demo.state.add_cell(hid, 1, 0, 0)
			if bool(ext.get("ok", false)):
				demo.state.add_cell(hid, 1, 0, 1)
		return hid
	return ""


func _spawn_pastoral_house(demo: Node3D, preferred: Vector2) -> String:
	for at: Vector2 in [preferred, Vector2(8.0, -4.5), Vector2(8.5, 5.0), Vector2(-7.5, 7.0)]:
		var built: Dictionary = demo.state.add_house(at)
		if bool(built.get("ok", false)):
			var hid := str(built.house_id)
			demo.state.add_cell(hid, 0, 0, 1)
			return hid
	return ""


func _ensure_water_ghat(demo: Node3D) -> Vector3:
	for plan: Dictionary in WaterGhat.all(demo.state):
		var s: Dictionary = plan.steps[1]
		return Vector3(float(s.center.x), float(s.y), float(s.center.y))
	for z_try: float in [7.5, -7.5, 10.5, -10.5, 4.5]:
		# Scan from right bank toward river center to find exact waterline crossing
		var dry_anchor := Vector2.INF
		for step_i in range(0, 120):
			var x := 14.0 - float(step_i) * 0.25
			var p := Vector2(x, z_try)
			var d: float = demo.state.water_clearance(p)
			if dry_anchor == Vector2.INF and d > 4.5:
				dry_anchor = p
			elif dry_anchor != Vector2.INF and d <= 1.35 and d >= 0.88:
				var start_p := p + Vector2(5.0, 0.0)
				var pts: Array[Vector2] = [start_p, p]
				var road_res: Dictionary = demo.state.add_road(pts, "cobble")
				if bool(road_res.get("ok", false)):
					var gres := WaterGhat.choose(demo.state, str(road_res.road_id), true)
					if bool(gres.get("ok", false)):
						for plan: Dictionary in WaterGhat.all(demo.state):
							var s: Dictionary = plan.steps[1]
							return Vector3(float(s.center.x), float(s.y), float(s.center.y))
				break
	return Vector3.INF


func _find_bridge_focus(demo: Node3D) -> Vector3:
	for node: Node in demo.town.roads_layer.find_children("ClassicalDoubleArchBridge", "Node3D", true, false):
		var runs: Array = node.get_meta("runs", [])
		if not runs.is_empty():
			var run: Dictionary = runs[0]
			var mid: float = (float(run.start) + float(run.end)) * 0.5
			var pt: Dictionary = preload("res://scripts/world/city_creation_bridge_plan.gd")._point(run.samples, mid)
			return Vector3(float(pt.at.x), float(run.deck_y) + 0.25, float(pt.at.y))
	return Vector3.INF


func _settle(demo: Node3D, min_frames: int) -> void:
	await _wait_frames(min_frames)
	var deadline := Time.get_ticks_msec() + 18000
	while (demo.edit_pending() or demo._edit_ui_pending) and Time.get_ticks_msec() < deadline:
		await process_frame
	await _wait_frames(10)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _snap(out_dir: String, label: String) -> Dictionary:
	var img := root.get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, label]
	img.save_png(ProjectSettings.globalize_path(path))
	var w := img.get_width(); var h := img.get_height(); var sum := 0.0; var over := 0; var n := 0
	for y in range(0, h, 8):
		for x in range(0, w, 8):
			var c := img.get_pixel(x, y)
			var lum := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			sum += lum
			if lum > 0.96: over += 1
			n += 1
	return {"mean_luma": snappedf(sum / maxf(1.0, float(n)), 0.001), "overexposed_pct": snappedf(100.0 * float(over) / maxf(1.0, float(n)), 0.01), "path": path}
