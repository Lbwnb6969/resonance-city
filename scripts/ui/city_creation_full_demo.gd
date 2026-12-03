extends RefCounted
## One-click Full Demo entry (`--full-demo`):
## Builds a rich FREE-mode (`initialize_free`) 4-era riverside showcase town via public State APIs
## so players can immediately experience & critique every system (4 atmospheres, 24-suite auto-mood
## soundtrack, 5-stage/social dynamic mixing, multi-door manors/grand halls, bridges, courtyards,
## street life, concerts, and world toys) without touching personal `user://` saves.

const Brush = preload("res://scripts/world/city_creation_build_brush.gd")
const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")

static func requested() -> bool:
	return "--full-demo" in OS.get_cmdline_user_args()

static func apply_state(city: RefCounted) -> Dictionary:
	city.initialize_free()
	var built := 0
	var hill: Dictionary = city.plan_terrain_target([Vector2(-36.0, 24.0)] as Array[Vector2], 4.5, 1.35, true)
	if bool(hill.get("ok", false)):
		city.apply_terrain_target(hill)
	var house_ids: Array[String] = []
	for group: Array in [
		["pastoral", "portico", Vector2(-30.0, -24.0)],
		["renaissance", "belvedere_villa", Vector2(16.0, -24.0)],
		["clockwork", "sawtooth_atrium", Vector2(14.0, 14.0)],
		["modern_eco", "chalet", Vector2(-27.0, 14.0)],
	]:
		Brush.select(city, str(group[0]), str(group[1]))
		for hi in range(3):
			var cells: Array = []
			for x in range(3):
				for z in range(2):
					cells.append({"x": x, "z": z, "level": 0, "kind": "room"})
			if hi == 1:
				for x in range(2):
					cells.append({"x": x, "z": 0, "level": 1, "kind": "room"})
			var at: Vector2 = group[2] + Vector2(0.0, float(hi) * 4.8)
			var res: Dictionary = city.add_house_stroke(at, cells)
			if bool(res.get("ok", false)):
				house_ids.append(str(res.get("house_id", "")))
				built += 1
	# Enclosed courtyard for immediate warm body resonance
	Brush.select(city, "modern_eco", "chalet")
	var court: Array = []
	for x in range(5):
		for z in range(5):
			if x == 0 or z == 0 or x == 4 or z == 4:
				court.append({"x": x, "z": z, "level": 0, "kind": "room"})
	var court_res: Dictionary = city.add_house_stroke(Vector2(-16.0, -23.0), court)
	if bool(court_res.get("ok", false)):
		house_ids.append(str(court_res.get("house_id", "")))
		built += 1
	# Cozy cottages near the riverbank promenade for scale contrast (cottage vs manor vs grand)
	Brush.select(city, "pastoral", "portico")
	for spot: Vector2 in [Vector2(-9.0, -12.8), Vector2(-4.5, -12.8), Vector2(10.5, -12.8)]:
		var c_res: Dictionary = city.add_house(spot)
		if bool(c_res.get("ok", false)):
			house_ids.append(str(c_res.get("house_id", "")))
			built += 1
	# Connected promenades, cross-river stone arch bridges, and neighborhood loop streets
	var roads := 0
	for row: Array in [
		[Vector2(-34.0, -10.5), Vector2(32.0, -10.5), "promenade"],
		[Vector2(-34.0, 27.5), Vector2(30.0, 27.5), "promenade"],
		[Vector2(-22.2, -25.0), Vector2(-22.2, -10.5), "cobble"],
		[Vector2(23.5, -25.0), Vector2(23.5, -10.5), "cobble"],
		[Vector2(-19.5, 13.0), Vector2(-19.5, 27.5), "cobble"],
		[Vector2(21.5, 13.0), Vector2(21.5, 27.5), "cobble"],
		[Vector2(-14.0, -10.5), Vector2(-14.0, 27.5), "cobble"],
		[Vector2(28.0, -10.5), Vector2(28.0, 27.5), "cobble"],
	]:
		var r_res: Dictionary = city.add_road([row[0], row[1]] as Array[Vector2], str(row[2]), "none")
		if bool(r_res.get("ok", false)):
			roads += 1
	# Assign lively public roles so citizens bake bread, gather for tea, craft, and hold concerts
	var role_plan := [
		[2, "bakery"],
		[5, "garden_cafe"],
		[8, "workshop"],
		[11, "venue"],
	]
	for pair: Array in role_plan:
		var idx := int(pair[0])
		if idx < house_ids.size() and not house_ids[idx].is_empty():
			city.set_house_role(house_ids[idx], str(pair[1]))
	# Open a second door on two large houses to demonstrate multi-door flow
	for idx: int in [2, 5]:
		if idx < house_ids.size():
			var hidx: int = city._house_index(house_ids[idx])
			if hidx >= 0 and not city.houses[hidx].cells.is_empty():
				var cid := str(city.houses[hidx].cells[0].id)
				city.toggle_house_door(house_ids[idx], cid, Vector2i(0, -1))
	# Trees & riverside weeping willows
	for row: Array in [
		[Vector2(-33.0, -17.5), "olive"],
		[Vector2(-20.0, -29.0), "golden_tree"],
		[Vector2(12.0, -28.0), "cypress"],
		[Vector2(29.0, -16.0), "olive"],
		[Vector2(-32.0, 13.0), "cypress"],
		[Vector2(-11.0, 27.0), "golden_tree"],
		[Vector2(11.0, 14.0), "olive"],
		[Vector2(32.0, 25.0), "weeping_willow"],
		[Vector2(-5.0, 10.0), "weeping_willow"],
		[Vector2(6.0, -5.0), "weeping_willow"],
	]:
		city.place_plant(row[0], str(row[1]), 0.92)
	Brush.select(city, "pastoral", "portico")
	return {"ok": built >= 12 and roads >= 4, "houses": built, "roads": roads}

static func apply_view_and_audio(demo: Node3D) -> void:
	demo.focus = Vector3(-4.0, 1.0, -2.0)
	demo.zoom = 52.0
	demo.pitch = 0.78
	demo.yaw = 0.42
	demo._update_camera()
	AtmospherePresets.apply_to_demo(demo, "alpine_swiss", true)
	demo._message("✦ 完整体验版 · 已备好四时代街区、跨河石桥与随境伴奏（右上切换四大氛围，L 总谱，J 手记，G 放灯，T 巡礼，V 漫步）")
	demo.call_deferred("_start_full_demo_audio")

static func start_audio_when_ready(demo: Node3D) -> void:
	var tree := demo.get_tree()
	if tree == null:
		return
	var guard := 0
	while guard < 180 and (demo.edit_pending() or demo.music == null or demo.music._loading):
		await tree.process_frame
		guard += 1
	if not is_instance_valid(demo) or demo.ledger == null:
		return
	var bar: Node = demo.get_meta("player_soundtrack_bar") if demo.has_meta("player_soundtrack_bar") else null
	if bar == null and demo.ledger.scroll != null and demo.ledger.scroll.get_child_count() > 0:
		bar = preload("res://scripts/ui/city_creation_soundtrack_bar.gd").ensure(demo, demo.ledger.scroll.get_child(0))
	if bar != null and bar.has_method("start_era_music"):
		bar.start_era_music()
