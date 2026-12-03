extends "res://tools/check_creation_playtest_edit_live.gd"

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="): OUT = arg.trim_prefix("--out-dir=")
	if DisplayServer.get_name() == "headless" or not "--isolated-session" in OS.get_cmdline_user_args() or not OUT.begins_with("res://验证记录/") or DirAccess.dir_exists_absolute(OUT):
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var personal := FileAccess.get_file_as_bytes(State.DEFAULT_PATH)
	root.size = Vector2i(1440, 900)
	demo = Scene.instantiate()
	demo.persistence = false
	demo.start_empty = true
	demo.collection_directory = OUT + "/works"
	root.add_child(demo)
	await settle()
	isolate_input()
	quiet()
	check(demo.undo_button.disabled and demo.redo_button.disabled, "empty history disables both arrows")
	demo.select_tool(2)
	road_tool = demo.get_meta("road_tool")
	road_tool.set_mode(0)
	var start := Vector2(-20, 25)
	var end := Vector2(-14, 26)
	await motion(start)
	await button(start, true)
	await motion(end)
	var samples: Array = road_tool.raw.duplicate()
	await key(KEY_Z, true)
	await key(KEY_Y, true)
	var alternate := InputEventKey.new()
	alternate.device = 92
	alternate.keycode = KEY_Z
	alternate.ctrl_pressed = true
	alternate.shift_pressed = true
	alternate.pressed = true
	root.push_input(alternate)
	check(samples.size() >= 2 and demo.road_drawing and road_tool.raw == samples, "all unavailable shortcuts preserve the drawn samples")
	await button(end, false)
	check(demo.state.roads.size() == 1 and not demo.undo_button.disabled and demo.redo_button.disabled, "released road immediately enables undo")
	await settle()
	await capture("road_undo")
	await ui_click(demo.undo_button)
	check(demo.state.roads.is_empty() and demo.undo_button.disabled and not demo.redo_button.disabled, "toolbar undo updates road and arrows")
	await settle()
	root.size = Vector2i(800, 540)
	await settle()
	await capture("road_redo_narrow")
	await key(KEY_Y, true)
	check(demo.state.roads.size() == 1 and demo.redo_button.disabled, "keyboard redo restores road")
	await settle()
	var city := State.new()
	city.initialize()
	await show(city, Vector2.ZERO, "换色")
	var batch = demo.get_meta("batch_edit")
	batch.select(["h1", "h2"])
	await key(KEY_Y, true)
	check(batch.selected == ["h1", "h2"] and batch.panel.visible, "unavailable redo keeps selected houses")
	batch.close()
	var original: int = demo.state.houses[0].palette
	var id: String = demo.state.houses[0].id
	demo._after_edit(demo.state.set_house_palette(id, (original + 1) % 4), "room")
	check(not demo.undo_button.disabled and demo.undo_button.tooltip_text.contains("配色"), "appearance edit names latest undo")
	await key(KEY_Z, true)
	check(not demo.redo_button.disabled, "appearance undo enables redo")
	demo._after_edit(demo.state.set_house_palette(id, (original + 2) % 4), "room")
	check(demo.redo_button.disabled and demo.state._redo.is_empty(), "alternate color immediately clears redo")
	await complete_report(personal)
