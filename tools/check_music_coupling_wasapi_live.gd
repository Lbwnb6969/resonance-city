extends "res://tools/check_game_music_live.gd"
## Real OpenGL + WASAPI live verification for this round:
## 1) Four atmospheres (alpine_swiss / autumn_harvest / deep_midnight / warm_starlight) match calibrated suites
## 2) CityStages (stage III) + citizen_social_summary elevate sparse stems & deep_midnight softly converges
## 3) Layered confirmation motifs (house_manor / house_grand / door_multi_connected / bridge_grand) play over WASAPI with zero clipping
## 4) Strict 12 long / 4 short / 6 spatial bus budget and personal save byte integrity
const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
const Feedback = preload("res://scripts/audio/city_creation_musical_feedback.gd")
const SoundtrackBar = preload("res://scripts/ui/city_creation_soundtrack_bar.gd")

func run() -> void:
	OUT = "res://验证记录/20261125_music_coupling_wasapi"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			OUT = arg.trim_prefix("--out-dir=")
	if not OS.get_cmdline_user_args().has("--isolated-session") or not OUT.begins_with("res://验证记录/") or DirAccess.dir_exists_absolute(OUT):
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size = Vector2i(1024, 768)
	Engine.max_fps = 60
	var began := Time.get_ticks_msec()
	var personal := FileAccess.get_file_as_bytes(State.DEFAULT_PATH) if FileAccess.file_exists(State.DEFAULT_PATH) else PackedByteArray()

	demo = Scene.instantiate()
	demo.persistence = false
	demo.start_empty = true
	demo.collection_directory = OUT + "/works"
	root.add_child(demo)
	await settle()
	isolate_input()
	quiet()
	var voices := pool()

	# Build a Stage III free town with a manor + streets
	var town := State.new()
	town.initialize_free()
	for i in range(13):
		var row_i := int(i / 5)
		var col_i := i % 5
		var res: Dictionary = town.add_house(Vector2(-30.0 + float(col_i) * 4.2, -26.0 + float(row_i) * 5.2))
		if i == 0 and res.ok:
			town.add_cell(str(res.house_id), 1, 0, 0, "room")
			town.add_cell(str(res.house_id), 0, 0, 1, "room")
	town.add_road([Vector2(-32.0, -24.4), Vector2(-10.0, -24.4)], "cobble")
	town.add_road([Vector2(-32.0, -19.2), Vector2(-10.0, -19.2)], "cobble")
	town.add_road([Vector2(-32.0, -14.0), Vector2(-18.0, -14.0)], "cobble")
	await show(town, Vector2(-22.0, -20.0), "五阶段声景与氛围联动实窗校验")
	quiet()

	# 1. Verify four-atmosphere soundtrack matching live on real demo + SoundtrackBar
	demo.ledger.open_panel()
	await create_timer(0.25).timeout
	var bar: Node = demo.get_meta("player_soundtrack_bar") if demo.has_meta("player_soundtrack_bar") else null
	check(bar != null, "PlayerSoundtrackBar mounted inside L drawer")
	var expected := {
		"alpine_swiss": 20,
		"autumn_harvest": 8,
		"deep_midnight": 17,
		"warm_starlight": 1,
	}
	var matched_map: Dictionary = {}
	for preset_id: String in AtmospherePresets.IDS:
		AtmospherePresets.apply_to_demo(demo, preset_id, true)
		await process_frame
		var idx: int = bar._ideal_suite_index()
		matched_map[preset_id] = idx
		check(idx == int(expected[preset_id]), "live atmosphere %s matches suite %d (got %d)" % [preset_id, int(expected[preset_id]), idx])
	facts.atmosphere_suites = matched_map

	# 2. Start crafted suite via SoundtrackBar over real WASAPI & observe Stage III + social lift
	AtmospherePresets.apply_to_demo(demo, "alpine_swiss", true)
	await process_frame
	bar.start_era_music()
	check(await wait_for(func():
		var p: Node = demo.music.get_node_or_null("GameMusicPlayer")
		return p != null and p.active, 25000), "crafted 4-stem suite activates on shared GameMusicPlayer")
	var conductor: Node = demo.music.get_node_or_null("GameMusicPlayer")
	if conductor == null or not conductor.active:
		demo.queue_free()
		quit(1)
		return
	demo.state.set_meta("citizen_social_summary", {
		"tracked_citizens": 14,
		"avg_mood": 0.86,
		"avg_inspiration": 0.80,
		"conversations": 10,
		"ensembles": 2,
		"active_vitality_zones": 2,
	})
	var record := Span.start()
	await create_timer(3.2).timeout
	var day_pkt := game_packet()
	var day_dyn: Dictionary = day_pkt.get("city_dynamics", {})
	check(int(day_dyn.get("stage", 0)) >= 3, "live GameMusicPlayer reads CityStages stage >= III")
	check(float(day_dyn.get("social_warmth", 0.0)) > 0.5, "live GameMusicPlayer reads high-inspiration citizen_social_summary")
	var day_detail := float(day_pkt.get("values", {}).get("detail", 0.0))
	check(day_detail > 0.05, "stage III + social inspiration lifts live detail stem (%.4f)" % day_detail)

	# 3. Play layered confirmation motifs on top of active WASAPI background music
	Feedback.clear_history()
	var played_kinds: Array[String] = []
	for motif: String in ["house_manor", "house_grand", "door_multi_connected", "bridge_grand"]:
		var rec := Feedback.play(demo.music, motif, Vector2(-22.0, -20.0))
		if not rec.is_empty():
			played_kinds.append(str(rec.kind))
		await create_timer(0.45).timeout
	check(played_kinds.size() == 4, "all 4 scale/door/bridge confirmation motifs play cleanly over live WASAPI")

	# 4. Switch to deep_midnight & verify nocturnal convergence
	AtmospherePresets.apply_to_demo(demo, "deep_midnight", true)
	await create_timer(2.8).timeout
	var night_pkt := game_packet()
	var night_dyn: Dictionary = night_pkt.get("city_dynamics", {})
	check(str(night_dyn.get("night_mode", "")) == "deep_midnight", "live GameMusicPlayer detects deep_midnight")
	check(float(night_pkt.get("values", {}).get("detail", 1.0)) < day_detail, "deep_midnight softly converges live detail stem")
	facts.day_values = day_pkt.get("values", {})
	facts.night_values = night_pkt.get("values", {})
	facts.day_dynamics = day_dyn
	facts.night_dynamics = night_dyn

	facts.pcm = Span.finish(record, OUT + "/coupling_wasapi_Master.wav")
	check(bool(facts.pcm.get("ok", false)), "WASAPI Master PCM non-silent and zero-clipping")
	await capture("wasapi_coupling_live")
	bar.stop_music()
	await process_frame

	check(pool() == voices, "12 long / 4 short / 6 spatial bus identities strictly preserved")
	check(personal == (FileAccess.get_file_as_bytes(State.DEFAULT_PATH) if FileAccess.file_exists(State.DEFAULT_PATH) else PackedByteArray()), "personal save bytes untouched")

	var report := {
		"ok": failures.is_empty(),
		"checks": checks,
		"failures": failures,
		"seconds": (Time.get_ticks_msec() - began) / 1000.0,
		"subjective_listening": "未进行人工主观听评（本轮仅完成自动化 WASAPI 实窗播音与 PCM 峰值/响度客观核验）",
		"facts": facts,
	}
	FileAccess.open(OUT + "/report.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	print("WASAPI_COUPLING ", JSON.stringify({"ok": report.ok, "checks": checks, "failures": failures, "pcm": facts.pcm, "seconds": report.seconds}))
	demo.queue_free()
	await process_frame
	quit(0 if report.ok else 1)
