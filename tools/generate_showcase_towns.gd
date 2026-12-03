extends SceneTree
## Generates 3 rich, fully-validated showcase towns on the new scenic biomes
## using strict official State APIs and renders their OpenGL cover thumbnails.
const DemoScript = preload("res://scripts/ui/city_creation_demo.gd")
const State = preload("res://scripts/world/city_creation_state.gd")
const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
const ArtisanSwatches = preload("res://scripts/ui/city_creation_artisan_swatches.gd")
const WaterGhat = preload("res://scripts/world/city_creation_water_ghat.gd")
const DoorAuthoring = preload("res://scripts/world/city_creation_door_authoring.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var specs := [
		{
			"id": "example_swiss_alps",
			"file": "res://数据/瑞士晴岚雪岭样例.json",
			"cover": "res://资源/界面/示范河湾/example_swiss_alps.png",
			"biome": "terraced_peaks",
			"preset": "alpine_swiss",
			"focus": Vector3(-2.5, 1.4, 1.5),
			"yaw": 0.54,
			"pitch": 0.19,
			"zoom": 25.0,
		},
		{
			"id": "example_autumn_gorge",
			"file": "res://数据/红叶枫谷样例.json",
			"cover": "res://资源/界面/示范河湾/example_autumn_gorge.png",
			"biome": "autumn_gorge",
			"preset": "autumn_harvest",
			"focus": Vector3(-1.5, 1.2, 1.0),
			"yaw": 0.48,
			"pitch": 0.18,
			"zoom": 24.5,
		},
		{
			"id": "example_starlight_bay",
			"file": "res://数据/星夜碧湾样例.json",
			"cover": "res://资源/界面/示范河湾/example_starlight_bay.png",
			"biome": "starlight_nocturne",
			"preset": "warm_starlight",
			"focus": Vector3(-1.0, 1.2, 1.5),
			"yaw": 0.48,
			"pitch": 0.17,
			"zoom": 25.0,
		},
	]

	var built_worlds: Dictionary = {}
	for sp: Dictionary in specs:
		var city := State.new()
		city.CreationPolicy.initialize_biome(city, str(sp.biome))
		match str(sp.id):
			"example_swiss_alps":
				_build_swiss_alps(city)
			"example_autumn_gorge":
				_build_autumn_gorge(city)
			"example_starlight_bay":
				_build_starlight_bay(city)
		var snap: Dictionary = city.snapshot()
		var check_res: Dictionary = city._validate_snapshot(snap)
		if not bool(check_res.get("ok", false)):
			push_error("Validation failed for %s: %s" % [sp.id, str(check_res)])
			quit(1)
			return
		var saved_json := JSON.stringify(snap, "\t")
		var f := FileAccess.open(ProjectSettings.globalize_path(str(sp.file)), FileAccess.WRITE)
		f.store_string(saved_json)
		f.close()
		# Verify clean roundtrip load
		var verify := State.new()
		var vres: Dictionary = verify.load_city(str(sp.file))
		if not bool(vres.get("ok", false)):
			push_error("Roundtrip load failed for %s: %s" % [sp.id, str(vres)])
			quit(1)
			return
		built_worlds[str(sp.id)] = snap
		print("GENERATED %s | houses=%d roads=%d waters=%d plants=%d" % [sp.id, verify.houses.size(), verify.roads.size(), verify.waters.size(), verify.plants.size()])

	# Render crisp OpenGL cover thumbnails (960x540) for Gallery cards
	root.size = Vector2i(960, 540)
	var demo := DemoScript.new()
	demo.persistence = false
	root.add_child(demo)
	await _settle(demo, 20)
	demo.ui_layer.hide()
	demo.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	for sp: Dictionary in specs:
		var snap: Dictionary = built_worlds[str(sp.id)]
		demo._after_edit(demo.state.restore(snap), "history")
		await _settle(demo, 24)
		AtmospherePresets.apply_to_demo(demo, str(sp.preset), false)
		demo.focus = sp.focus
		demo.yaw = float(sp.yaw)
		demo.pitch = float(sp.pitch)
		demo.zoom = float(sp.zoom)
		demo._update_camera()
		await _wait_frames(30)
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(str(sp.cover)))
		print("COVER_SAVED ", sp.cover)

	quit(0)


func _try_house(city: State, at: Vector2, era: String = "pastoral", arch: String = "", role: String = "", floors: int = 1, wide_x: bool = false, wide_z: bool = false, style: String = "", swiss_swatch: int = -1) -> String:
	var res: Dictionary = city.add_house(at)
	if not bool(res.get("ok", false)):
		return ""
	var hid := str(res.house_id)
	if not style.is_empty():
		city.set_house_style(hid, style)
	if era != "pastoral":
		city.set_house_era(hid, era)
	if not arch.is_empty():
		city.set_house_architecture(hid, arch)
	if not role.is_empty():
		city.set_house_role(hid, role)
	if wide_x:
		city.add_cell(hid, 1, 0, 0)
	if wide_z:
		city.add_cell(hid, 0, 1, 0)
	if floors >= 2:
		city.add_cell(hid, 0, 0, 1)
		if wide_x:
			city.add_cell(hid, 1, 0, 1)
		if wide_z:
			city.add_cell(hid, 0, 1, 1)
	if floors >= 3:
		city.add_cell(hid, 0, 0, 2)
	if swiss_swatch >= 0:
		ArtisanSwatches.apply_swiss_to_house(city, hid, swiss_swatch)
	return hid


func _try_road(city: State, pts: Array[Vector2], kind: String = "cobble") -> String:
	var res: Dictionary = city.add_road(pts, kind)
	return str(res.road_id) if bool(res.get("ok", false)) else ""


func _try_plant(city: State, at: Vector2, kind: String) -> void:
	city.place_plant(at, kind)


func _build_swiss_alps(city: State) -> void:
	# Main stone promenade & cross-river double-arch bridge + northern wooden footbridge
	_try_road(city, [Vector2(-18.0, 0.5), Vector2(14.0, 0.5)], "promenade")
	_try_road(city, [Vector2(-12.0, -9.5), Vector2(11.0, -9.5)], "path")
	_try_road(city, [Vector2(-10.5, -13.0), Vector2(-10.5, 11.0)], "cobble")
	_try_road(city, [Vector2(8.5, -11.0), Vector2(8.5, 10.0)], "cobble")
	# Terraced climb road up the western alpine slope
	_try_road(city, [Vector2(-18.0, 0.5), Vector2(-24.0, 2.5), Vector2(-28.0, 5.0)], "cobble")
	# Lakeside stone ghat spur
	var ghat_rid := _try_road(city, [Vector2(8.5, 6.2), Vector2(3.6, 6.2)], "cobble")
	if not ghat_rid.is_empty():
		WaterGhat.choose(city, ghat_rid, true)

	# West bank: Alpine Swiss chalets, panoramic lodges, bakery & timber manor
	var manor := _try_house(city, Vector2(-7.8, -2.6), "modern_eco", "chalet", "bakery", 2, true)
	if not manor.is_empty():
		DoorAuthoring.toggle_door(city, manor, "c0", Vector2i(0, 1))
		DoorAuthoring.toggle_door(city, manor, "c0", Vector2i(-1, 0))
	_try_house(city, Vector2(-13.8, -2.6), "modern_eco", "panorama", "garden_cafe", 2, true)
	_try_house(city, Vector2(-7.6, 3.6), "modern_eco", "chalet", "", 2, false, false)
	_try_house(city, Vector2(-13.6, 3.6), "pastoral", "", "", 2, false, false, "timber", 0)
	_try_house(city, Vector2(-7.8, -6.4), "modern_eco", "chalet", "", 2, true)
	_try_house(city, Vector2(-13.8, -6.4), "pastoral", "", "luthier", 2, false, false, "timber", 1)
	_try_house(city, Vector2(-7.8, 7.6), "pastoral", "", "", 1, true, false, "", 0)
	_try_house(city, Vector2(-13.8, 7.8), "modern_eco", "green_lodge", "", 2, false)
	_try_house(city, Vector2(-16.5, -2.5), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(-19.5, 3.5), "modern_eco", "panorama", "", 2, false)
	# Highland chalet cluster
	_try_house(city, Vector2(-23.5, -0.5), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(-26.5, 2.5), "modern_eco", "panorama", "", 2, false)

	# East bank: Swiss-painted stone cottages, chapel venue & lookout tower
	_try_house(city, Vector2(6.0, -2.5), "pastoral", "", "venue", 2, false, false, "", 0)
	_try_house(city, Vector2(11.4, -2.5), "modern_eco", "chalet", "", 2, true)
	_try_house(city, Vector2(6.0, 3.4), "pastoral", "", "", 2, false, false, "", 1)
	_try_house(city, Vector2(11.4, 3.4), "modern_eco", "panorama", "", 2, false)
	_try_house(city, Vector2(6.0, -6.5), "pastoral", "", "", 2, false, false, "round_tower", 0)
	_try_house(city, Vector2(11.4, -6.5), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(11.4, 7.6), "pastoral", "", "", 1, true, false, "timber", 0)

	# Alpine flowerbeds, cypresses & golden trees
	for pt: Vector2 in [
		Vector2(-5.2, -5.2), Vector2(-16.0, 6.2), Vector2(-16.2, -7.8), Vector2(14.5, -5.0),
		Vector2(14.8, 2.5), Vector2(14.2, 8.8), Vector2(-21.0, -6.0), Vector2(4.2, -12.2),
	]:
		_try_plant(city, pt, "cypress")
	for pt: Vector2 in [
		Vector2(-17.5, 8.5), Vector2(15.2, -1.0), Vector2(-5.5, 9.8), Vector2(5.5, 11.2),
	]:
		_try_plant(city, pt, "golden_tree")
	for pt: Vector2 in [
		Vector2(-5.8, 1.9), Vector2(-11.8, 1.9), Vector2(6.8, -0.9), Vector2(10.0, 2.1),
	]:
		_try_plant(city, pt, "shrub")


func _build_autumn_gorge(city: State) -> void:
	# Cross-river timber footbridge & southern stone bridge + village lanes
	_try_road(city, [Vector2(-15.0, 1.2), Vector2(14.0, 1.2)], "path")
	_try_road(city, [Vector2(-14.0, -7.5), Vector2(13.0, -7.5)], "cobble")
	_try_road(city, [Vector2(-9.5, -11.0), Vector2(-9.5, 10.5)], "cobble")
	_try_road(city, [Vector2(9.0, -10.5), Vector2(9.0, 9.5)], "path")
	# Small village lotus pond on the sunny east meadow
	city.add_water([Vector2(14.5, 4.5), Vector2(17.5, 5.5), Vector2(15.5, 8.0)], 3.0)

	# Closed courtyard cluster on west bank
	_try_house(city, Vector2(-6.6, -2.0), "pastoral", "", "bakery", 2, false, false, "timber")
	_try_house(city, Vector2(-6.6, -4.4), "pastoral", "", "", 2, false, false, "timber")
	_try_house(city, Vector2(-12.2, -2.0), "pastoral", "", "garden_cafe", 2, false, false, "timber")
	_try_house(city, Vector2(-12.2, -4.4), "pastoral", "", "luthier", 2, false, false, "timber")
	_try_house(city, Vector2(-9.4, -4.6), "pastoral", "", "", 2, false, false, "classic")
	# South-west autumn street
	_try_house(city, Vector2(-6.6, 4.2), "renaissance", "oriel", "", 2, true)
	_try_house(city, Vector2(-12.4, 4.2), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(-6.6, 8.2), "pastoral", "", "", 1, true, false, "timber")
	_try_house(city, Vector2(-12.4, 8.2), "pastoral", "", "", 2, false, false, "round_tower")
	_try_house(city, Vector2(-15.5, -1.5), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(-6.8, -10.2), "renaissance", "townhouse", "", 2, false)

	# East bank: riverside cottages overlooking the koi pond & maple gorge
	_try_house(city, Vector2(6.2, -2.0), "pastoral", "", "venue", 2, true, false, "timber")
	_try_house(city, Vector2(11.8, -2.0), "renaissance", "belvedere_villa", "", 2, false)
	_try_house(city, Vector2(6.2, 4.2), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(11.6, 4.2), "pastoral", "", "", 1, false, false, "timber")
	_try_house(city, Vector2(6.2, -10.2), "pastoral", "", "", 2, false, false, "classic")
	_try_house(city, Vector2(11.6, -10.2), "modern_eco", "panorama", "", 2, false)
	_try_house(city, Vector2(6.4, 8.4), "pastoral", "", "", 1, true, false, "timber")

	for pt: Vector2 in [
		Vector2(-15.8, 5.5), Vector2(-4.5, 6.4), Vector2(13.5, 1.5), Vector2(17.5, -3.5),
		Vector2(-15.5, -8.5), Vector2(4.6, -4.8), Vector2(15.2, 10.8), Vector2(-11.2, 11.8),
	]:
		_try_plant(city, pt, "golden_tree")
	for pt: Vector2 in [Vector2(-4.8, -0.4), Vector2(12.8, 7.5), Vector2(4.8, 6.2)]:
		_try_plant(city, pt, "shrub")


func _build_starlight_bay(city: State) -> void:
	# Illuminated grand promenade + double-arch stone bridge + clockwork street
	_try_road(city, [Vector2(-18.0, 0.8), Vector2(16.0, 0.8)], "promenade")
	_try_road(city, [Vector2(-15.0, -8.2), Vector2(14.0, -8.2)], "promenade")
	_try_road(city, [Vector2(-9.8, -12.5), Vector2(-9.8, 11.5)], "cobble")
	_try_road(city, [Vector2(8.8, -12.0), Vector2(8.8, 10.5)], "cobble")
	_try_road(city, [Vector2(-16.5, 7.5), Vector2(-4.5, 7.5)], "cobble")
	# Starlight reflecting pool
	city.add_water([Vector2(-16.5, -13.0), Vector2(-13.5, -13.5), Vector2(-14.5, -16.0)], 2.8)

	# West bank: Renaissance lantern quarter + clockwork observatory + bakery/cafe
	var hall := _try_house(city, Vector2(-6.8, -2.4), "renaissance", "venetian_loggia", "venue", 2, true)
	if not hall.is_empty():
		DoorAuthoring.toggle_door(city, hall, "c0", Vector2i(0, 1))
		DoorAuthoring.toggle_door(city, hall, "c0", Vector2i(-1, 0))
	_try_house(city, Vector2(-13.2, -2.4), "renaissance", "belvedere_villa", "garden_cafe", 3, false)
	_try_house(city, Vector2(-6.8, 3.8), "renaissance", "oriel", "bakery", 2, true)
	_try_house(city, Vector2(-13.2, 3.8), "clockwork", "clock_turret", "clockmaker", 3, false)
	_try_house(city, Vector2(-6.8, -5.4), "renaissance", "townhouse", "", 2, false)
	_try_house(city, Vector2(-13.2, -5.4), "clockwork", "iron_conservatory", "", 2, true)
	_try_house(city, Vector2(-6.8, -11.0), "pastoral", "", "", 2, false, false, "round_tower")
	_try_house(city, Vector2(-12.8, -11.0), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(-6.8, 10.2), "renaissance", "townhouse", "", 2, false)
	_try_house(city, Vector2(-12.8, 10.2), "modern_eco", "panorama", "", 2, true)

	# East bank: Moonlit waterfront salon, atelier, eco glass atrium & residences
	_try_house(city, Vector2(5.8, -2.4), "renaissance", "rotunda", "luthier", 2, false)
	_try_house(city, Vector2(11.6, -2.4), "modern_eco", "panorama", "", 3, true)
	_try_house(city, Vector2(5.8, 3.8), "renaissance", "townhouse", "", 2, true)
	_try_house(city, Vector2(11.6, 3.8), "clockwork", "guild_arcade", "", 2, false)
	_try_house(city, Vector2(5.8, -5.4), "pastoral", "", "", 2, false, false, "timber")
	_try_house(city, Vector2(11.6, -5.4), "modern_eco", "chalet", "", 2, false)
	_try_house(city, Vector2(5.8, -11.0), "renaissance", "oriel", "", 2, false)
	_try_house(city, Vector2(11.6, -11.0), "modern_eco", "green_lodge", "", 2, false)
	_try_house(city, Vector2(5.8, 7.6), "pastoral", "", "", 2, false, false, "round_tower")
	_try_house(city, Vector2(11.6, 7.6), "renaissance", "townhouse", "", 2, false)

	for pt: Vector2 in [
		Vector2(-16.5, -5.0), Vector2(-16.5, 4.0), Vector2(15.2, -5.0), Vector2(15.2, 5.0),
		Vector2(-4.5, 11.2), Vector2(4.6, 10.8), Vector2(15.5, -11.5),
	]:
		_try_plant(city, pt, "cypress")
	for pt: Vector2 in [Vector2(-16.8, 10.5), Vector2(15.6, 9.2), Vector2(-4.6, -12.5)]:
		_try_plant(city, pt, "olive")


func _settle(demo: Node3D, min_frames: int) -> void:
	await _wait_frames(min_frames)
	var deadline := Time.get_ticks_msec() + 18000
	while (demo.edit_pending() or demo._edit_ui_pending) and Time.get_ticks_msec() < deadline:
		await process_frame
	await _wait_frames(10)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame
