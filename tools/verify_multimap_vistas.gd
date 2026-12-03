extends SceneTree
## Isolated live OpenGL visual verifier for:
## 1) 9-Map Illustrated World Selector UI (1440x900 & 800x540 narrow window)
## 2) Distinct distant vistas & terrain across terraced_peaks, autumn_gorge, coastal_bay & starlight_nocturne
## 3) Pastoral timber bridge, round-tower sloped porch & narrow-window HUD sanity
const DemoScript = preload("res://scripts/ui/city_creation_demo.gd")


func _initialize() -> void:
	call_deferred("_run")


func _out_dir() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			return arg.trim_prefix("--out-dir=")
	return "res://验证记录/multimap_vistas_20261203"


func _run() -> void:
	var out_dir := _out_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	root.size = Vector2i(1440, 900)
	var demo := DemoScript.new()
	demo.persistence = false
	root.add_child(demo)
	await _settle(demo, 24)

	var report := {"maps": {}, "ui": {}, "checks": {}, "errors": []}

	# 1) Capture 9-Map Illustrated World Selector UI at 1440x900
	demo.gallery.open_maps()
	await _wait_frames(14)
	report.checks["map_cards_9"] = demo.gallery.panel.biome_buttons.size() == 9
	report.ui["map_selector_1440"] = _snap(out_dir, "map_selector_1440")
	demo.gallery.close_panel()
	await _wait_frames(8)

	# 2) Capture 4 distinct maps with scenic low-angle vistas + sample houses/pastoral bridge
	var showcase := [
		{"id": "terraced_peaks", "focus": Vector3(-8.0, 1.2, 2.0), "yaw": 0.62, "pitch": 0.16, "zoom": 22.0},
		{"id": "autumn_gorge", "focus": Vector3(-2.0, 0.8, 2.0), "yaw": 0.50, "pitch": 0.15, "zoom": 21.0},
		{"id": "coastal_bay", "focus": Vector3(0.0, 0.8, 12.0), "yaw": 2.95, "pitch": 0.16, "zoom": 24.0},
		{"id": "starlight_nocturne", "focus": Vector3(-2.0, 0.8, 2.0), "yaw": 0.48, "pitch": 0.15, "zoom": 21.0},
	]
	for spec: Dictionary in showcase:
		var id := str(spec.id)
		await demo.gallery.open_biome(id)
		await _settle(demo, 20)
		# Build a starter pastoral cottage + cross-river wooden path bridge to showcase living map craft
		var h_res: Dictionary = demo.state.add_house(Vector2(-7.0, 0.0))
		if bool(h_res.get("ok", false)):
			demo.state.add_cell(str(h_res.house_id), 0, 0, 1)
		demo.state.add_road([Vector2(-10.0, 2.0), Vector2(10.0, 2.0)] as Array[Vector2], "path")
		demo._after_edit(demo.state.restore(demo.state.snapshot()), "history")
		await _settle(demo, 20)
		demo.ui_layer.hide()
		demo.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		demo.focus = spec.focus
		demo.yaw = float(spec.yaw)
		demo.pitch = float(spec.pitch)
		demo.zoom = float(spec.zoom)
		demo._update_camera()
		await _wait_frames(22)
		var vista_style := ""
		if demo.town != null and demo.town.valley != null and demo.town.valley.vista_layers != null:
			vista_style = str(demo.town.valley.vista_layers.style_id)
		var snap := _snap(out_dir, "map_" + id)
		snap["vista_style"] = vista_style
		snap["atmosphere_preset"] = str(demo.get_meta("atmosphere_preset", ""))
		snap["trees"] = demo.state.plants.size()
		snap["waters"] = demo.state.waters.size()
		snap["terrain_strokes"] = demo.state.terrain_strokes.size()
		report.maps[id] = snap
		demo.ui_layer.show()

	# 3) Narrow window (800x540) UI sanity check: HUD + Mood Popover + Map Selector
	root.size = Vector2i(800, 540)
	await _wait_frames(14)
	report.ui["hud_800x540"] = _snap(out_dir, "hud_800x540")
	if demo.has_meta("mood_popover"):
		demo.get_meta("mood_popover").toggle_popover()
		await _wait_frames(10)
		report.ui["mood_800x540"] = _snap(out_dir, "mood_800x540")
		demo.get_meta("mood_popover").hide()
		await _wait_frames(6)
	demo.gallery.open_maps()
	await _wait_frames(12)
	report.ui["map_selector_800x540"] = _snap(out_dir, "map_selector_800x540")
	demo.gallery.close_panel()

	var f := FileAccess.open(ProjectSettings.globalize_path(out_dir + "/report.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("MULTIMAP_VISTAS_REPORT ", JSON.stringify(report))
	quit(0 if report.errors.is_empty() and bool(report.checks.get("map_cards_9", false)) else 1)


func _settle(demo: Node3D, min_frames: int) -> void:
	await _wait_frames(min_frames)
	var deadline := Time.get_ticks_msec() + 18000
	while (demo.edit_pending() or demo._edit_ui_pending or demo.gallery.busy) and Time.get_ticks_msec() < deadline:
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
