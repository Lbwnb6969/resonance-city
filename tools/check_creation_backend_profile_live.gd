extends "res://tools/check_creation_policy_scale_live.gd"
## Read-only timing of the normal gallery and edit publication paths.
const FIXTURE := "res://tests/fixtures/regression_baselines/quiet_street_300.json"

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="): OUT = arg.trim_prefix("--out-dir=")
	if not "--isolated-session" in OS.get_cmdline_user_args() or not OUT.begins_with("res://验证记录/") or DirAccess.dir_exists_absolute(OUT):
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size = Vector2i(1440, 900)
	Engine.max_fps = 60
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if not world is Dictionary or world.houses.size() != 300:
		push_error("300-house fixture is missing or invalid")
		quit(1)
		return
	demo = Scene.instantiate()
	demo.persistence = false
	demo.start_empty = true
	demo.collection_directory = OUT.path_join("works")
	root.add_child(demo)
	await settle()
	isolate_input()
	quiet()
	var chosen := {"ok":true, "id":"backend300", "title":"Backend 300", "world":world,
		"view":{"focus":[-14.,1.,-2.], "zoom":30., "yaw":.4, "pitch":.7, "evening":false, "light_phase":0}}
	var started := Time.get_ticks_usec()
	await demo.gallery._open_chosen(chosen)
	var cold_ms := elapsed(started)
	var cold := {"wall_ms":cold_ms, "gallery":demo.gallery.load_stats.duplicate(true),
		"life":demo.life.budget_commit_stats.duplicate(true)}
	check(demo.state.houses.size() == 300 and demo.town.house_roots.size() == 300 and demo.life.last_revision == demo.state.revision, "gallery published all 300 houses and Life")
	await settle()
	quiet()
	var old_zone_key: Array = demo.state.get_meta("functional_zones", {}).get("key", [])
	var before_edit_key: Array = [demo.state.revision, demo.state._region_network_revision]
	started = Time.get_ticks_usec()
	var edit: Dictionary = demo.state.add_road(remote_bridge_points(), "promenade", "none")
	var command_ms := elapsed(started)
	check(edit.ok, "public API places a real bridge")
	if not edit.ok:
		push_error(str(edit))
		quit(1)
		return
	var publish_started := Time.get_ticks_usec()
	demo._after_edit(edit, "road")
	var dispatch_ms := elapsed(publish_started)
	var published: bool = await wait_for(func(): return not demo.edit_pending(), 90000)
	var publish_ms := elapsed(publish_started)
	check(published and demo.life.last_revision == demo.state.revision, "latest Life and renderer generation published")
	var road: Dictionary = demo.state.roads.filter(func(row): return row.id == edit.road_id)[0]
	check(road.bridge and demo.town.road_roots.has(edit.road_id) and not demo.state.road_profile(road).bridge_runs.is_empty(), "published road contains physical bridge runs")
	var network: RefCounted = demo.life._network
	check(not network._route(network.connected_houses.h1, network._key(Vector2(16,-38.5))).is_empty(), "live network reaches the far bridge endpoint")
	var report := {"ok":failures.is_empty(), "checks":checks, "failures":failures,
		"renderer":RenderingServer.get_current_rendering_method(), "persistence":demo.persistence,
		"user_dir":OS.get_user_data_dir(), "fixture":FIXTURE, "fixture_sha256":FileAccess.get_sha256(FIXTURE),
		"cold":cold, "bridge":{"command_ms":command_ms, "dispatch_ms":dispatch_ms, "publish_ms":publish_ms,
			"total_ms":command_ms+publish_ms, "outgoing_zone_key":old_zone_key, "outgoing_revision":before_edit_key,
			"render":demo.town.budget_rebuild.stats.duplicate(true),
			"life":demo.life.budget_commit_stats.duplicate(true)}}
	FileAccess.open(OUT.path_join("report.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "\t", true, true))
	print("BACKEND_PROFILE ", JSON.stringify({"ok":report.ok, "open_ms":cold_ms, "bridge_publish_ms":publish_ms}))
	demo.queue_free()
	await process_frame
	quit(0 if report.ok else 1)

func elapsed(started: int) -> float:
	return float(Time.get_ticks_usec() - started) / 1000.0
