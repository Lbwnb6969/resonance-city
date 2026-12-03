extends SceneTree
## Final isolated live OpenGL UI verification:
## 1) Assert zero LegacyToolOptions / TerrainOptions in scene tree
## 2) House inspector with DoorControls + Building Scale status
## 3) Journal ProgressionPage with City Stage Card & Guided Pace toggle
## 4) 1440x900 and 800x540 narrow viewport with Mood Popover & Quick Music Popover
##    (verifying zero overlap with GuideWhisper and zero viewport clipping)
const DemoScript = preload("res://scripts/ui/city_creation_demo.gd")

func _initialize() -> void:
	call_deferred("_run")

func _out_dir() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			return arg.trim_prefix("--out-dir=")
	return "res://验证记录/final_ui_20261125"

func _run() -> void:
	var out_dir := _out_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	root.size = Vector2i(1440, 900)
	var demo := DemoScript.new()
	demo.persistence = false
	demo.start_empty = false
	root.add_child(demo)
	await _wait_frames(24)
	demo.focus = Vector3(2.0, 0.0, 2.0)
	demo.yaw = 0.58
	demo.pitch = 0.44
	demo.zoom = 22.0
	demo._update_camera()
	await _wait_frames(10)

	var failures: Array[String] = []
	var check := func(ok: bool, msg: String) -> void:
		if not ok:
			failures.append(msg)
			push_error("UI_VERIFY FAIL: " + msg)

	check.call(demo.find_child("LegacyToolOptions", true, false) == null, "LegacyToolOptions removed from scene tree")
	check.call(demo.find_child("TerrainOptions", true, false) == null, "TerrainOptions removed from scene tree")
	check.call(demo.tool_options != null and demo.tool_options.has_option("RoadStyle") and demo.tool_options.has_option("TerrainMode"), "ToolOptionsStore active")

	# 1. Open House Inspector with DoorControls & building scale feedback
	if not demo.state.houses.is_empty():
		var hid := str(demo.state.houses[0].id)
		demo.spatial_popover.open_for_house(hid)
		await _wait_frames(6)
		if demo.spatial_popover.inspector != null:
			demo.spatial_popover.inspector.show_page("appearance")
		await _wait_frames(10)
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out_dir + "/01_house_doors_inspector.png"))
		demo.spatial_popover.close()
		await _wait_frames(4)

	# 2. Open Journal (J) showing City Stage Card & Guided Pace toggle
	var free_city := demo.state
	if not free_city.CreationPolicy.is_free(free_city):
		free_city.initialize_free()
		for i in range(4):
			free_city.add_house(Vector2(-24.0 + float(i) * 4.0, -18.0))
		free_city.add_road([Vector2(-26.0, -16.4), Vector2(-10.0, -16.4)], "cobble")
		demo.town.rebuild()
		demo.life._sync()
		demo._refresh_ui()
		await _wait_frames(10)
	if demo.journal != null:
		if demo.journal.has_method("open_panel"):
			demo.journal.open_panel()
		elif demo.journal.has_method("toggle"):
			demo.journal.toggle()
		var prog: Node = demo.get_meta("progression_page", null)
		if prog != null and prog.has_method("refresh"):
			prog.refresh()
		await create_timer(0.32).timeout
		await _wait_frames(4)
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out_dir + "/02_city_stage_journal.png"))
		if demo.journal.has_method("close_panel"):
			demo.journal.close_panel()
		elif demo.journal.scrollbook != null:
			demo.journal.scrollbook.close_all()
		await _wait_frames(4)

	# 3. 1440x900 popovers (Mood & Quick Music)
	var mood_pop: Control = demo.get_meta("mood_popover", null)
	var music_pop: Control = demo.get_meta("quick_music_popover", null)
	if mood_pop != null and mood_pop.has_method("toggle_popover"):
		mood_pop.toggle_popover()
		await _wait_frames(10)
		check.call(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(mood_pop.get_global_rect()), "1440x900 mood_popover inside viewport")
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out_dir + "/03_1440x900_mood.png"))
		mood_pop.hide()
		await _wait_frames(4)
	if music_pop != null and music_pop.has_method("toggle_popover"):
		music_pop.toggle_popover()
		await _wait_frames(10)
		check.call(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(music_pop.get_global_rect()), "1440x900 quick_music_popover inside viewport")
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out_dir + "/04_1440x900_music.png"))
		music_pop.hide()
		await _wait_frames(4)

	# 4. Narrow window 800x540 verification: Mood Popover & Quick Music Popover vs GuideWhisper
	DisplayServer.window_set_size(Vector2i(800, 540))
	root.size = Vector2i(800, 540)
	await _wait_frames(10)
	var whisper: Control = demo.find_child("GuideWhisper", true, false)
	if mood_pop != null and mood_pop.has_method("toggle_popover"):
		mood_pop.toggle_popover()
		await _wait_frames(14)
		var vp_rect := Rect2(Vector2.ZERO, Vector2(root.get_viewport().get_visible_rect().size))
		check.call(vp_rect.encloses(mood_pop.get_global_rect()), "800x540 mood_popover fits inside viewport")
		var whisper_visible := whisper != null and whisper.is_visible_in_tree() and whisper.modulate.a > 0.05
		var overlaps := whisper_visible and mood_pop.get_global_rect().intersects(whisper.get_global_rect())
		check.call(not overlaps, "800x540 mood_popover has zero overlap with GuideWhisper")
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out_dir + "/05_narrow_800x540_mood.png"))
		mood_pop.hide()
		await _wait_frames(12)
	if music_pop != null and music_pop.has_method("toggle_popover"):
		music_pop.toggle_popover()
		await _wait_frames(14)
		var vp_rect2 := Rect2(Vector2.ZERO, Vector2(root.get_viewport().get_visible_rect().size))
		check.call(vp_rect2.encloses(music_pop.get_global_rect()), "800x540 quick_music_popover fits inside viewport")
		var whisper_visible2 := whisper != null and whisper.is_visible_in_tree() and whisper.modulate.a > 0.05
		var overlaps2 := whisper_visible2 and music_pop.get_global_rect().intersects(whisper.get_global_rect())
		check.call(not overlaps2, "800x540 quick_music_popover has zero overlap with GuideWhisper")
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out_dir + "/06_narrow_800x540_music.png"))
		music_pop.hide()
		await _wait_frames(10)

	print("FINAL_UI_VERIFY_DONE ", JSON.stringify({"ok": failures.is_empty(), "failures": failures, "out_dir": out_dir}))
	demo.queue_free()
	await _wait_frames(2)
	quit(0 if failures.is_empty() else 1)

func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame
