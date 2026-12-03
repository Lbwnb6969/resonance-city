extends SceneTree
## Headless CPU verification for unified harmonic musical feedback & bug fixes:
## 1) All motifs synthesize within peak <= 0.13 and snap to active chord pitch classes
## 2) Unpitched / empty harmony tables fall back safely without index out of bounds
## 3) GameMusicShorts.play("terrace") works without crashing
## 4) FreeMusicRoute & Shorts pass through musical_feedback_phrase streams
## 5) Audio pool budget remains strictly 12 long / 4 short / 6 buses
const State = preload("res://scripts/world/city_creation_state.gd")
const Network = preload("res://scripts/world/city_creation_network.gd")
const Music = preload("res://scripts/audio/city_creation_music.gd")
const AudioConductor = preload("res://scripts/audio/city_audio_conductor.gd")
const Feedback = preload("res://scripts/audio/city_creation_musical_feedback.gd")
const FreeRoute = preload("res://scripts/audio/city_creation_free_music_route.gd")
const Shorts = preload("res://scripts/audio/city_creation_game_music_shorts.gd")
const Sparse = preload("res://scripts/audio/city_creation_sparse_music_bundle.gd")
const SoundtrackBar = preload("res://scripts/ui/city_creation_soundtrack_bar.gd")
const Mastering = preload("res://scripts/audio/city_creation_music_mastering.gd")
const Sequence = preload("res://scripts/audio/city_creation_game_music_sequence.gd")
const EraFit = preload("res://scripts/audio/city_creation_music_era_fit.gd")
const CueGrid = preload("res://scripts/audio/city_creation_cue_grid.gd")
const Ambience = preload("res://scripts/audio/city_creation_ambience.gd")
const AmbiencePCM = preload("res://scripts/audio/city_creation_ambience_pcm.gd")
const GameMusicPlayer = preload("res://scripts/audio/city_creation_game_music_player.gd")

var checks := 0
var failures: Array = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _wav_peak(wave: AudioStreamWAV) -> float:
	var bytes: PackedByteArray = wave.data
	var peak := 0.0
	var i := 0
	while i + 1 < bytes.size():
		var sample := bytes.decode_s16(i)
		peak = maxf(peak, absf(float(sample)) / 32768.0)
		i += 2
	return peak

func _make_fake_host(music: Node) -> Node:
	var holder_script := GDScript.new()
	holder_script.source_code = """extends Node
var music: Node
var active := true
var manual_expression := false
var audition_mix := 0
var audition_weights := Vector2.ZERO
var envelope_state := {"value": 0.35}
var contour_state := {"value": 0.0}
var color_states := {"flow": {"value": 0.30}, "craft": {"value": 0.25}, "civic": {"value": 0.20}}
var expression := {"flow": 0.30, "craft": 0.25}
var city_dynamics: Dictionary = {}
var dynamics_smooth: Dictionary = {}
var values: Dictionary = {"background": 1.0, "body": 0.0, "motion": 0.0, "detail": 0.0}
var prepared: Dictionary = {
	"manifest": {
		"schema": "city_sparse_music_v2",
		"layers": [
			{"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0},
			{"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.48},
			{"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36},
			{"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30},
		]
	}
}
"""
	holder_script.reload()
	var fake_host := Node.new()
	fake_host.set_script(holder_script)
	fake_host.music = music
	fake_host.dynamics_smooth = Sparse.default_dynamics()
	return fake_host

func _run() -> void:
	var city := State.new()
	city.initialize_free()
	var music := Music.new()
	root.add_child(music)
	AudioConductor.boot(music, city)
	await process_frame

	# 1. Budget redline check (12 long / 4 short / 6 spatial buses)
	var bus_count_before := AudioServer.bus_count
	check(music._players.size() == 12, "audio budget preserves 12 long track slots")
	check(music._effects.size() == 4, "audio budget preserves 4 short effect slots")
	check(music.spatial._names.size() == 6, "audio budget preserves exactly 6 spatial buses")

	# 2. Harmony snapping, arch contour & PCM peak <= 0.13 across all motifs
	var c_major_pcs: Array[int] = [0, 4, 7]
	for kind: String in Feedback.MOTIFS:
		var midis := Feedback.resolve_motif_midis(kind, c_major_pcs)
		check(not midis.is_empty(), "motif produces notes: " + kind)
		var all_in_chord := true
		for m: int in midis:
			if not (posmod(m, 12) in c_major_pcs):
				all_in_chord = false
		check(all_in_chord, "motif notes snap strictly to chord pitch classes: " + kind)
		var wave := Feedback.build_stream(music, kind, c_major_pcs)
		check(wave != null and wave.get_meta("musical_feedback_phrase", false), "motif builds tagged AudioStreamWAV: " + kind)
		var pcm_peak := _wav_peak(wave)
		check(pcm_peak > 0.008 and pcm_peak <= 0.1305, "motif PCM peak is audible and <= 0.13 without clipping: %s (%.4f)" % [kind, pcm_peak])
		check(FreeRoute.resolve(music, wave) == wave, "FreeMusicRoute passes through musical_feedback_phrase: " + kind)

	# 2b. Bridge arched motifs truly ascend then descend
	var bridge_midis := Feedback.resolve_motif_midis("bridge_built", c_major_pcs)
	check(bridge_midis.size() == 4 and bridge_midis[2] > bridge_midis[1] and bridge_midis[3] < bridge_midis[2], "bridge_built forms true rising-and-falling musical arch")
	var grand_bridge_midis := Feedback.resolve_motif_midis("bridge_grand", c_major_pcs)
	check(grand_bridge_midis.size() == 5 and grand_bridge_midis[3] > grand_bridge_midis[2] and grand_bridge_midis[4] < grand_bridge_midis[3], "bridge_grand forms true vaulted 5-note arch")

	# 2c. Building scale, multi-door, and bridge motif selectors
	var scale_city := State.new()
	scale_city.initialize_free()
	var h1_res: Dictionary = scale_city.add_house(Vector2(-20.0, -16.0))
	var h1_id := str(h1_res.get("house_id", ""))
	check(bool(h1_res.get("ok", false)) and Feedback.house_motif(scale_city, h1_id, {}) == "house_build", "1-cell cottage resolves to house_build")
	check(Feedback.house_motif(scale_city, h1_id, {"rotated": true}) == "house_rotate", "rotated edit resolves to house_rotate")
	scale_city.add_cell(h1_id, 1, 0, 0, "room")
	check(Feedback.house_motif(scale_city, h1_id, {}) == "house_expand", "2-cell house resolves to house_expand")
	scale_city.add_cell(h1_id, 0, 1, 0, "room")
	check(Feedback.house_motif(scale_city, h1_id, {}) == "house_manor", "3-cell manor resolves to house_manor")
	scale_city.add_cell(h1_id, 1, 1, 0, "room")
	scale_city.add_cell(h1_id, 0, 0, 1, "room")
	scale_city.add_cell(h1_id, 0, 0, 2, "room")
	check(Feedback.house_motif(scale_city, h1_id, {}) == "house_grand", "6-cell / 3-floor grand hall resolves to house_grand")
	check(Feedback.door_motif(scale_city, h1_id, {"primary": true}) == "door_primary", "primary door assignment resolves to door_primary")
	check(Feedback.door_motif(scale_city, h1_id, {"opened": true}) == "door_toggle", "single-door toggle resolves to door_toggle")
	check(Feedback.road_motif(scale_city, {"bridge": false, "upgraded": false}) == "road_pave", "normal road resolves to road_pave")
	check(Feedback.road_motif(scale_city, {"bridge": false, "upgraded": true}) == "road_upgrade", "upgraded road resolves to road_upgrade")
	check(Feedback.road_motif(scale_city, {"bridge": true, "width": 1.25, "span": 6.0}) == "bridge_built", "standard bridge resolves to bridge_built")
	check(Feedback.road_motif(scale_city, {"bridge": true, "width": 1.85, "span": 10.5}) == "bridge_grand", "wide/long bridge resolves to bridge_grand")

	# 3. Playback through shared 4-slot pool without adding players or buses
	Feedback.clear_history()
	Feedback._cache.clear()
	Feedback._cache_order.clear()
	var rec1 := Feedback.play(music, "road_closure", Vector2(0, 0))
	check(not rec1.is_empty() and rec1.kind == "road_closure" and not bool(rec1.unpitched), "road_closure plays pitched harmonic fifth in free city")
	check(Feedback._cache.size() >= 1, "Feedback.play synthesizes & caches genuine harmonic phrase even when _edit_streams is present")
	var rec2 := Feedback.play(music, "bridge_grand", Vector2(2, 0))
	check(not rec2.is_empty() and rec2.kind == "bridge_grand", "bridge_grand plays vaulted water_marimba confirmation")
	var rec3 := Feedback.play(music, "door_multi_connected", Vector2(-2, 0))
	check(not rec3.is_empty() and rec3.kind == "door_multi_connected", "door_multi_connected plays multi-door celesta confirmation")
	var rec4 := Feedback.play(music, "house_grand", Vector2(0, 3))
	check(not rec4.is_empty() and rec4.kind == "house_grand", "house_grand plays grand hall arpeggio")
	for v: AudioStreamPlayer in music._effects:
		v.stop()
	var rec5 := Feedback.play(music, "map_arrive", Vector2(0, 0))
	var rec6 := Feedback.play(music, "atmosphere_shift", Vector2(0, 0))
	check(not rec5.is_empty() and rec5.kind == "map_arrive" and not rec6.is_empty() and rec6.kind == "atmosphere_shift", "map_arrive & atmosphere_shift motifs play cleanly")
	check(music._effects.size() == 4 and music._players.size() == 12 and AudioServer.bus_count == bus_count_before, "no extra AudioStreamPlayers or buses created after motif playback")

	# 4. Shorts.play("terrace") regression fix
	for v: AudioStreamPlayer in music._effects:
		v.stop()
	Feedback.clear_history()
	var fake_host := _make_fake_host(music)
	var shorts := Shorts.new()
	shorts.host = fake_host
	var enc_res := shorts.play("terrace")
	check(not enc_res.is_empty() and enc_res.kind == "enclosure_echo", "Shorts.play('terrace') maps cleanly to enclosure_echo without runtime error")

	# 5. Four-atmosphere soundtrack calibration across 24 crafted suites
	var p_alpine := SoundtrackBar.match_atmosphere_suite("alpine_swiss", "pastoral", "meadow", 0, false, 24)
	var p_autumn := SoundtrackBar.match_atmosphere_suite("autumn_harvest", "pastoral", "meadow", 0, false, 24)
	var p_midnight := SoundtrackBar.match_atmosphere_suite("deep_midnight", "pastoral", "meadow", 2, false, 24)
	var p_starlight := SoundtrackBar.match_atmosphere_suite("warm_starlight", "pastoral", "meadow", 2, false, 24)
	check(p_alpine == 20, "alpine_swiss matches suite 20 (雪霁暖窗)")
	check(p_autumn == 8, "autumn_harvest matches suite 8 (秋林晚钟)")
	check(p_midnight == 17, "deep_midnight matches suite 17 (月影水榭)")
	check(p_starlight == 1, "warm_starlight matches suite 1 (星河桥影)")
	var unique_four := {p_alpine: true, p_autumn: true, p_midnight: true, p_starlight: true}
	check(unique_four.size() == 4, "all four primary atmospheres map to distinct crafted suites")
	check(SoundtrackBar.match_atmosphere_suite("alpine_swiss", "clockwork", "meadow", 0, false, 24) == 22, "alpine_swiss clockwork matches suite 22 (钟表集市)")
	check(SoundtrackBar.match_atmosphere_suite("alpine_swiss", "modern_eco", "meadow", 0, false, 24) == 18, "alpine_swiss eco matches suite 18 (风铃小院)")
	check(SoundtrackBar.match_atmosphere_suite("deep_midnight", "clockwork", "meadow", 2, false, 24) == 14, "deep_midnight clockwork matches suite 14 (星港钟楼)")
	check(SoundtrackBar.match_atmosphere_suite("warm_starlight", "clockwork", "meadow", 2, false, 24) == 19, "warm_starlight clockwork matches suite 19 (星象穹顶)")

	# 6. City five-stage + citizen social dynamic stem mixing
	var empty_city := State.new()
	empty_city.initialize_free()
	music._pluck_city = empty_city
	var d_empty := Sparse.evaluate_city_dynamics(fake_host)
	check(bool(d_empty.empty) and float(d_empty.floor.body) == 0.0 and float(d_empty.floor.detail) == 0.0 and float(d_empty.background) == 1.0, "empty city keeps zero dynamic floor and unit background")

	# Build a Stage III town on dry bank with a manor & streets, compare against empty/Stage I & social inspiration boost
	var town_city := State.new()
	town_city.initialize_free()
	for i in range(13):
		var row_i := int(i / 5)
		var col_i := i % 5
		var gx := -30.0 + float(col_i) * 4.2
		var gz := -26.0 + float(row_i) * 5.2
		var res: Dictionary = town_city.add_house(Vector2(gx, gz))
		if i == 0 and res.ok:
			town_city.add_cell(str(res.house_id), 1, 0, 0, "room")
			town_city.add_cell(str(res.house_id), 0, 0, 1, "room")
	town_city.add_road([Vector2(-32.0, -24.4), Vector2(-10.0, -24.4)], "cobble")
	town_city.add_road([Vector2(-32.0, -19.2), Vector2(-10.0, -19.2)], "cobble")
	town_city.add_road([Vector2(-32.0, -14.0), Vector2(-18.0, -14.0)], "cobble")
	var net_town := Network.new()
	net_town.state = town_city
	net_town._build_graph()
	var life_stub_script := GDScript.new()
	life_stub_script.source_code = "extends Node3D\nvar _network: RefCounted\n"
	life_stub_script.reload()
	var life_stub := Node3D.new()
	life_stub.set_script(life_stub_script)
	life_stub._network = net_town
	music.life_source = life_stub
	music._pluck_city = town_city
	var d_stage3_calm := Sparse.evaluate_city_dynamics(fake_host)
	check(int(d_stage3_calm.stage) >= 3, "13-house town with manor evaluates to stage >= III (got %d, houses=%d)" % [int(d_stage3_calm.stage), town_city.houses.size()])
	check(float(d_stage3_calm.floor.body) > float(d_empty.floor.body) and float(d_stage3_calm.floor.detail) > float(d_empty.floor.detail), "stage III elevates body & detail dynamic floors over empty/stage I")
	check(float(d_stage3_calm.access_factor) < 1.0, "single-door strained manor gently damps access_factor")

	town_city.set_meta("citizen_social_summary", {
		"tracked_citizens": 14,
		"avg_mood": 0.84,
		"avg_inspiration": 0.78,
		"conversations": 9,
		"ensembles": 2,
		"active_vitality_zones": 2,
	})
	var d_stage3_social := Sparse.evaluate_city_dynamics(fake_host)
	check(float(d_stage3_social.social_warmth) > 0.5, "high-inspiration social summary yields strong social_warmth")
	check(float(d_stage3_social.floor.detail) > float(d_stage3_calm.floor.detail) + 0.12, "high-inspiration gathering softly lifts detail warmth")

	# Step Sparse mixer and verify smooth convergence & strict automatic_max ceiling
	fake_host.city_dynamics = d_stage3_social
	for _s in range(40):
		Sparse.step(fake_host, 0.2, false)
	var detail_social_val := float(fake_host.values.detail)
	check(detail_social_val > 0.0 and detail_social_val <= 0.30, "detail voice respects automatic_max ceiling (0.30)")
	check(float(fake_host.values.body) <= 0.48 and float(fake_host.values.motion) <= 0.36, "body & motion voices respect automatic_max ceilings")

	# Deep midnight nocturnal convergence
	music.night = true
	var d_night := Sparse.evaluate_city_dynamics(fake_host)
	check(float(d_night.background) < 1.0 and float(d_night.floor.detail) < float(d_stage3_social.floor.detail), "night mode softly converges background and detail layers")
	fake_host.city_dynamics = d_night
	for _s in range(40):
		Sparse.step(fake_host, 0.2, false)
	check(float(fake_host.values.detail) < detail_social_val, "Sparse.step smoothly attenuates detail during nocturnal quietude")
	music.night = false

	# 7. Fallback safety when pitch_classes is empty
	music.life_source = null
	life_stub.free()
	music._pluck_city = city
	var fb_pcs := Feedback.pitch_classes_for(music)
	check(not fb_pcs.is_empty(), "pitch_classes_for never returns empty array")

	# 8. Post-song sequencer non-stall across all 28 crafted suites & 4 eras
	var crafted_cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SoundtrackBar.CRAFTED_CATALOG))
	var crafted_packs: Array = crafted_cat.get("packs", [])
	check(crafted_packs.size() == 28, "crafted catalog has all 28 suites (got %d)" % crafted_packs.size())
	var seq_host := _make_fake_host(music)
	var seq_script := GDScript.new()
	seq_script.source_code = """extends Node
var music: Node
var active := true
var retired := false
var cancelled := false
var paused := false
var clock := 0.0
var prepared: Dictionary = {}
var spatial_facts: Dictionary = {}
var player: AudioStreamPlayer
var sequence: RefCounted
func valid_context() -> bool:
	return true
"""
	seq_script.reload()
	var s_host := Node.new()
	s_host.set_script(seq_script)
	s_host.music = music
	var seq := Sequence.new()
	seq.configure(s_host, crafted_packs)
	check(seq.rows.size() == 28, "Sequence.configure registers all 28 crafted suites")
	for era_name: String in EraFit.ERAS:
		var era_rows := EraFit.eligible(seq.rows, seq.era_fit, era_name)
		check(era_rows.size() >= 5, "crafted catalog supplies >=5 eligible suites for era " + era_name)
		var first_row: Dictionary = era_rows[0]
		s_host.prepared = {"manifest": {"source_id": str(first_row.source_id), "schema": Sparse.SCHEMA, "era": era_name}, "signature": str(first_row.manifest_sha256)}
		s_host.spatial_facts = {"era": era_name, "enclosure": 0.4, "flow": 0.3, "craft": 0.2, "highland": {"value": 0.1}, "civic": 0.2}
		seq.era_observation.established = era_name
		var nxt := seq.select_next()
		check(not nxt.is_empty() and str(nxt.source_id) != str(first_row.source_id), "sequencer advances without stalling in era " + era_name)
	seq.close()
	s_host.free()
	seq_host.free()

	# 9. Per-suite loudness normalization bounds, peak safety & suites 4/5 harmony fallback
	var min_eff_rms := INF
	var max_eff_rms := 0.0
	var all_trim_safe := true
	for i in range(crafted_packs.size()):
		var mp := str(crafted_packs[i].manifest)
		var mdata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(mp))
		var trim := Mastering.loudness_trim(mdata)
		var pk := Mastering.manifest_peak_bound(mdata)
		var rms := float(mdata.get("evidence", {}).get("background_rms", 0.03))
		if pk * trim > 0.6405:
			all_trim_safe = false
		var cap := Mastering.effective_linear_cap(mdata, 1.0, 1.0, true)
		if cap > 0.6601 or pk * cap > 0.6405:
			all_trim_safe = false
		min_eff_rms = minf(min_eff_rms, rms * cap)
		max_eff_rms = maxf(max_eff_rms, rms * cap)
	var spread_db := 20.0 * log(max_eff_rms / maxf(min_eff_rms, 0.00001)) / log(10.0)
	check(all_trim_safe, "all 24 suites satisfy loudness trim & peak_bound * trim <= 0.64")
	check(spread_db < 5.0, "per-suite loudness normalization tightens bed spread well below 5 dB (got %.2f dB)" % spread_db)
	var xfade_mid := Mastering.crossfade_gains(0.5, 0.60, 0.65, 0.60, 0.65)
	check(xfade_mid.x * 0.65 + xfade_mid.y * 0.65 <= 0.6405, "equal-power crossfade midpoint strictly respects 0.64 combined peak bound")

	# Suites 4 & 5 fallback authored_bars
	var m4: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(crafted_packs[4].manifest)))
	var m5: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(crafted_packs[5].manifest)))
	var tl4 := Mastering.fallback_timeline(m4, int(m4.frames))
	var tl5 := Mastering.fallback_timeline(m5, int(m5.frames))
	check(tl4.has("authored_bars") and tl4.authored_bars.size() == 32, "suite 4 (breezy_reprise) provides 32-bar fallback chord timeline")
	check(tl5.has("authored_bars") and tl5.authored_bars.size() == 32, "suite 5 (sylvan_strings) provides 32-bar fallback chord timeline")
	var tl5_pcs: Array = tl5.authored_bars[0].pitch_classes
	var tl5_has_f: bool = tl5_pcs.has(5)
	check(tl5_has_f and not tl5_pcs.has(6), "suite 5 fallback timeline matches F major / D minor instead of clashing F#")
	check(Mastering.fallback_timeline({"source_id": "synthetic_unknown", "name": "test"}, 44100).is_empty(), "unknown manifests do not invent fallback harmony")

	# 10. Multi-factor Sparse dynamics: Biome, Dusk, Warm Starlight vs Deep Midnight, Camera-Local Social & Acoustic Weight
	music._pluck_city = town_city
	music.night = false
	music.set_meta("light_phase", 0)
	music.set_meta("atmosphere_preset", "")
	town_city.biome_seed = {"id": "sunny_banks"}
	var d_sunny := Sparse.evaluate_city_dynamics(fake_host)
	town_city.biome_seed = {"id": "misty_archipelago"}
	var d_misty := Sparse.evaluate_city_dynamics(fake_host)
	town_city.biome_seed = {"id": "sylvan_sanctuary"}
	var d_sylvan := Sparse.evaluate_city_dynamics(fake_host)
	town_city.biome_seed = {"id": "autumn_gorge"}
	var d_autumn_b := Sparse.evaluate_city_dynamics(fake_host)
	check(float(d_misty.scale.motion) > float(d_sunny.scale.motion), "misty_archipelago biome lifts motion warmth")
	check(float(d_sylvan.scale.detail) > float(d_sunny.scale.detail), "sylvan_sanctuary biome lifts woodland detail")
	check(float(d_autumn_b.scale.body) > float(d_sunny.scale.body), "autumn_gorge biome warms chamber body")
	check(float(d_sunny.acoustic_weight) > 1.0, "town with manor reflects CityStages acoustic_weight > 1.0")

	town_city.biome_seed = {}
	music.set_meta("light_phase", 1)
	var d_dusk := Sparse.evaluate_city_dynamics(fake_host)
	check(str(d_dusk.night_mode) == "dusk" and float(d_dusk.scale.body) > float(d_sunny.scale.body) * 1.05, "dusk lifts warm body by ~10%")
	music.night = true
	music.set_meta("light_phase", 2)
	music.set_meta("atmosphere_preset", "warm_starlight")
	var d_warm_star := Sparse.evaluate_city_dynamics(fake_host)
	music.set_meta("atmosphere_preset", "deep_midnight")
	var d_deep_mid := Sparse.evaluate_city_dynamics(fake_host)
	check(str(d_warm_star.night_mode) == "warm_starlight" and str(d_deep_mid.night_mode) == "deep_midnight", "warm_starlight and deep_midnight register distinct nocturnal modes")
	check(float(d_warm_star.scale.detail) > float(d_deep_mid.scale.detail) * 1.35, "warm_starlight preserves sparkling detail (~0.90x) vs deep_midnight hush (~0.58x)")
	music.night = false
	music.set_meta("light_phase", 0)
	music.set_meta("atmosphere_preset", "")

	# Camera-local social hotspot bloom
	town_city.set_meta("citizen_social_summary", {
		"tracked_citizens": 8, "avg_mood": 0.65, "avg_inspiration": 0.55,
		"conversations": 4, "ensembles": 1, "active_vitality_zones": 1,
		"vitality_zones": [{"center": Vector2(10.0, 10.0), "strength": 0.18}],
		"hotspots": [{"center": Vector2(10.0, 10.0), "kind": "ensemble", "count": 4}],
	})
	music._listener_focus = Vector2(-50.0, -50.0)
	var d_far := Sparse.evaluate_city_dynamics(fake_host)
	music._listener_focus = Vector2(11.0, 10.5)
	var d_near := Sparse.evaluate_city_dynamics(fake_host)
	check(float(d_near.local_social_warmth) > 0.4 and float(d_far.local_social_warmth) < 0.05, "camera focus proximity drives local_social_warmth")
	check(float(d_near.floor.detail) > float(d_far.floor.detail) + 0.05 and float(d_near.floor.body) > float(d_far.floor.body) + 0.03, "panning near active ensemble gently blooms local detail & body")

	# 11. Full 28-suite reachability in SoundtrackBar.resolve_ideal_suite
	var reach_scenarios: Array[Dictionary] = [
		{"pack_count": 28, "houses": 2, "era": "pastoral", "stage": 1}, # 0
		{"pack_count": 28, "preset": "warm_starlight", "era": "pastoral", "light_phase": 2}, # 1
		{"pack_count": 28, "houses": 6, "era": "clockwork", "stage": 2}, # 2
		{"pack_count": 28, "houses": 6, "era": "modern_eco", "stage": 2}, # 3
		{"pack_count": 28, "houses": 6, "biome": "terraced_peaks", "era": "pastoral"}, # 4
		{"pack_count": 28, "houses": 6, "biome": "sylvan_sanctuary", "era": "modern_eco"}, # 5
		{"pack_count": 28, "houses": 6, "weather": "sun_shower"}, # 6
		{"pack_count": 28, "houses": 10, "landmarks": 2, "era": "pastoral", "stage": 3}, # 7
		{"pack_count": 28, "preset": "autumn_harvest", "era": "pastoral"}, # 8
		{"pack_count": 28, "houses": 8, "scene": "river", "era": "pastoral"}, # 9
		{"pack_count": 28, "houses": 8, "biome": "misty_archipelago", "era": "pastoral"}, # 10
		{"pack_count": 28, "houses": 8, "festival_lanterns": true}, # 11
		{"pack_count": 28, "houses": 14, "era": "clockwork", "stage": 3}, # 12
		{"pack_count": 28, "houses": 8, "light_phase": 1, "era": "pastoral"}, # 13
		{"pack_count": 28, "preset": "deep_midnight", "era": "clockwork", "light_phase": 2}, # 14
		{"pack_count": 28, "houses": 16, "era": "modern_eco", "stage": 3}, # 15
		{"pack_count": 28, "houses": 8, "dominant_role": "bakery", "era": "pastoral"}, # 16
		{"pack_count": 28, "preset": "deep_midnight", "era": "pastoral", "light_phase": 2}, # 17
		{"pack_count": 28, "preset": "alpine_swiss", "era": "modern_eco"}, # 18
		{"pack_count": 28, "preset": "warm_starlight", "era": "clockwork", "light_phase": 2}, # 19
		{"pack_count": 28, "preset": "alpine_swiss", "era": "pastoral"}, # 20
		{"pack_count": 28, "houses": 8, "dominant_role": "courtyard", "era": "renaissance"}, # 21
		{"pack_count": 28, "preset": "alpine_swiss", "era": "clockwork"}, # 22
		{"pack_count": 28, "preset": "autumn_harvest", "era": "pastoral", "light_phase": 1}, # 23
		{"pack_count": 28, "houses": 8, "biome": "coastal_bay", "era": "pastoral"}, # 24
		{"pack_count": 28, "houses": 8, "biome": "twin_citadel", "era": "pastoral"}, # 25
		{"pack_count": 28, "houses": 8, "biome": "autumn_gorge", "era": "pastoral"}, # 26
		{"pack_count": 28, "houses": 8, "biome": "starlight_nocturne", "era": "pastoral"}, # 27
	]
	var reached: Dictionary = {}
	for sc: Dictionary in reach_scenarios:
		var idx := SoundtrackBar.resolve_ideal_suite(sc)
		reached[idx] = true
	check(reached.size() == 28, "all 28/28 crafted suites are organically reachable (reached %d/28)" % reached.size())

	# 12. Spatial Short0..Short3 reverb (0 extra buses), CueGrid live quantization, Feedback voice-leading/night-timbre/LRU
	var short_reverbs := 0
	for bname: StringName in music.spatial._names:
		if str(bname).contains("Short"):
			var bidx := AudioServer.get_bus_index(bname)
			if bidx >= 0 and AudioServer.get_bus_effect_count(bidx) >= 3 and AudioServer.get_bus_effect(bidx, 2) is AudioEffectReverb:
				var rev: AudioEffectReverb = AudioServer.get_bus_effect(bidx, 2)
				if rev.wet >= 0.14 and rev.wet <= 0.22:
					short_reverbs += 1
	check(short_reverbs == 4, "all 4 existing Short0..Short3 buses have subtle low-wet reverb with zero new buses")
	check(is_equal_approx(CueGrid.live_grid(music), CueGrid.GRID), "CueGrid falls back cleanly to 0.1875s when no suite is active")

	# Voice-leading ascending progression & night timbre warmth & LRU cache
	var m_step0 := Feedback.resolve_motif_midis("house_build", c_major_pcs, 0)
	var m_step2 := Feedback.resolve_motif_midis("house_build", c_major_pcs, 4)
	check(m_step2[0] > m_step0[0], "voice-leading phrase shift gently ascends motif pitch within chord")
	music.night = true
	check(Feedback.effective_timbre(music, "celesta") == "harp" and Feedback.effective_timbre(music, "marimba") == "felt_piano", "night mode warms confirmation feedback timbres to harp/felt_piano")
	music.night = false
	check(Feedback.effective_timbre(music, "celesta") == "celesta", "daytime keeps crisp celesta timbre")
	# LRU cache eviction keeps cache populated instead of clearing all 96
	Feedback._cache.clear()
	Feedback._cache_order.clear()
	for idx in range(Feedback.MAX_CACHE_SIZE + 5):
		Feedback._cache_put("lru_key_%d" % idx, AudioStreamWAV.new())
	check(Feedback._cache.size() == Feedback.MAX_CACHE_SIZE and not Feedback._cache.has("lru_key_0") and Feedback._cache.has("lru_key_100"), "LRU cache evicts oldest entries without wiping cache")
	Feedback._cache.clear()
	Feedback._cache_order.clear()

	# 13. Stereo Ambience PCM decorrelation & Biome-aware Ambience caps
	var amb_pcm := AmbiencePCM.render(true)
	check(amb_pcm.has("samples_r") and amb_pcm.samples_r.has("wind") and amb_pcm.samples_r.has("birds"), "AmbiencePCM renders stereo R channels for forest mixer")
	var stereo_diff := 0.0
	var peak_r := 0.0
	var wl: PackedFloat32Array = amb_pcm.samples.wind
	var wr: PackedFloat32Array = amb_pcm.samples_r.wind
	for j in range(0, mini(wl.size(), 22050), 17):
		stereo_diff = maxf(stereo_diff, absf(wl[j] - wr[j]))
		peak_r = maxf(peak_r, absf(wr[j]))
	check(stereo_diff > 0.02 and peak_r <= 0.825, "forest wind has genuine stereo decorrelation within 0.82 peak cap")
	var amb := Ambience.new()
	root.add_child(amb)
	amb.setup(town_city)
	amb.set_view(Vector2(0.0, 0.0), 18.0, 0)
	town_city.biome_seed = {"id": "sunny_banks"}
	amb._query()
	var wind_sunny := float(amb.weights.wind)
	town_city.biome_seed = {"id": "terraced_peaks"}
	amb._query()
	var wind_peaks := float(amb.weights.wind)
	check(wind_peaks > wind_sunny, "terraced_peaks biome boosts highland breeze ambience weight")
	var cap_sum := 0.0
	for k: String in Ambience.CAPS:
		check(float(amb.targets[k]) <= float(Ambience.CAPS[k]) + 0.00001, "ambience target stays within CAP for " + k)
		cap_sum += float(amb.targets[k])
	check(amb.players.size() == 2 and cap_sum <= 0.0301, "ambience preserves strictly 2 voices and <=0.030 total gain cap")
	amb.free()

	# 14. Live GameMusicPlayer dual-slot crossfade (foundation <-> wood, 0 extra players) + live CueGrid quantization
	music._pluck_city = city
	var p0: Dictionary = crafted_packs[0]
	var p1: Dictionary = crafted_packs[4] # breezy_reprise (tests fallback timeline in Bundle.read too!)
	var ticket: Dictionary = GameMusicPlayer.request(music, str(p0.manifest), str(p0.manifest_sha256))
	check(bool(ticket.get("ok", false)), "GameMusicPlayer.request succeeds for suite 0")
	var gmp: Node = ticket.node
	gmp.player_soundtrack = true
	gmp.set_meta("player_soundtrack", true)
	var waited := 0
	while not gmp.active and waited < 240:
		await process_frame
		waited += 1
	check(gmp.active and gmp.player == music._players.foundation, "initial suite activates on pooled foundation slot")
	var live_q := CueGrid.live_grid(music, 1.0)
	check(live_q >= CueGrid.MIN_LIVE_GRID and live_q <= CueGrid.GRID and not is_equal_approx(live_q, CueGrid.GRID), "CueGrid derives live bar-subdivision grid (%.4fs) from active authored_bar_chords_v1" % live_q)
	check(gmp.request_crossfade(str(p1.manifest), str(p1.manifest_sha256), 2.4), "request_crossfade accepts suite 4 while suite 0 plays")
	var xwaited := 0
	while not gmp._xfade_active and xwaited < 240:
		await process_frame
		xwaited += 1
	check(gmp._xfade_active and gmp.player == music._players.wood and gmp._outgoing_player == music._players.foundation, "crossfade alternates cleanly onto pooled wood slot while foundation fades out")
	check(gmp.prepared.timeline.has("authored_bars") and gmp.prepared.timeline.authored_bars.size() == 32, "Bundle.read populates fallback authored_bars for suite 4 (breezy_reprise)")
	# Advance crossfade halfway and verify equal-power dual-slot volumes stay strictly bounded
	gmp._process(1.2)
	check(gmp._outgoing_player != null and gmp._outgoing_player.volume_linear > 0.0 and gmp.player.volume_linear > 0.0, "crossfade midpoint keeps both outgoing and incoming slots active")
	check(gmp._outgoing_player.volume_linear <= 0.66 and gmp.player.volume_linear <= 0.66, "crossfade midpoint volumes stay strictly below 0.66 cap")
	# Finish crossfade and verify outgoing slot stops cleanly
	gmp._process(1.4)
	check(not gmp._xfade_active and gmp._outgoing_player == null and not music._players.foundation.playing, "completed crossfade stops and releases outgoing foundation slot")
	gmp.stop()
	await process_frame
	check(not music._players.wood.playing and not music._players.foundation.playing, "stop() cleanly stops and releases both alternating slots")

	# Final strict 12/4/6/2 audio pool budget check
	check(music._players.size() == 12 and music._effects.size() == 4 and music.spatial._names.size() == 6 and AudioServer.bus_count == bus_count_before, "final audio budget strictly preserves 12 long / 4 short / 6 spatial buses")

	fake_host.free()
	music.queue_free()
	await process_frame
	await process_frame
	print("MUSICAL_FEEDBACK ", JSON.stringify({"ok": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
