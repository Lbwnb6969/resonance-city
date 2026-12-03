class_name CityAudioConductor
extends Node
## Sole audio coordinator for 《共鸣之城》.
## Promotes 24 real-sampled 4-stem suites + harmonic confirmation phrases (4 short
## slots) + 2 nature voices as the default audio engine with 12/4/6/2 budget and
## zero boot-time legacy synth loading, baking, or automatic fallback.

const BankCache = preload("res://scripts/audio/city_creation_bank_cache.gd")
enum LeaseKind { NONE, STEM_PLAYER, AUTHORED_SCORE, PHONOGRAPH, LYRIA_PREVIEW, CONCERT, LEGACY_PLUGIN }
const MAX_SHORT_PEAK := 0.13
const DEFAULT_PCS: Array[int] = [2, 4, 6, 9, 11]

var music: Node
var ambience: Node
var lease_owner: Node
var lease_kind: int = LeaseKind.NONE
var lease_was_processing := false
var active_stem_player: Node
var active_lyria_preview: Node
var active_authored_score: Node
var authored_ready: Dictionary = {}
var authored_active: Dictionary = {}
var authored_stem := ""
var game_music_state: Dictionary = {}
var game_music_error := ""
var free_clock := 0.0
var legacy_bank_loaded := false
var legacy_plugin_active := false
var fast_shorts_ready := false
var boot_elapsed_ms := 0.0
var short_peak_max := 0.0
var _acoustic_timer := 0.0
var _context: Array = []
var _touch_stream: AudioStreamWAV

static func of(music_node: Node) -> Node:
	return music_node.get_node_or_null("AudioConductor") if music_node != null else null

static func boot(music_node: Node, state: RefCounted, ambience_node: Node = null) -> Node:
	var began := Time.get_ticks_usec()
	var existing := of(music_node)
	if existing != null:
		existing.ambience = ambience_node
		music_node.update_city(state)
		return existing
	music_node.reply.setup(music_node)
	music_node.canon.setup(music_node)
	music_node.update_city(state)
	music_node.bakery_cues.setup(music_node)
	if music_node._players.is_empty():
		for key: String in music_node.STEMS:
			var p := AudioStreamPlayer.new()
			p.name = "Morning_" + key
			p.volume_db = -60.0
			music_node.add_child(p)
			music_node._players[key] = p
		for _i in range(4):
			var e := AudioStreamPlayer.new()
			e.volume_db = music_node.SHORT_GAIN_DB
			music_node.add_child(e)
			music_node._effects.append(e)
		var themes: Array = []
		for key: String in music_node.STYLE_TRACKS.values():
			themes.append(music_node._players[key])
		themes.append_array([music_node._players.renaissance_fugue, music_node._players.clockwork_waltz, music_node._players.modern_symphony])
		music_node.spatial.setup(music_node, themes, music_node._players.concert, music_node._effects)
		music_node.spatial.set_listener(music_node._listener_focus, music_node._listener_right)
	music_node._loading = false
	music_node.set_process(false)
	music_node.audio_report = {
		"bank_source": "audio_conductor_native", "legacy_synth_loaded": false,
		"rate": music_node.RATE, "stem_count": music_node.STEMS.size(), "effect_peaks": {},
	}
	var conductor: Node = load("res://scripts/audio/city_audio_conductor.gd").new()
	conductor.name = "AudioConductor"
	conductor.music = music_node
	conductor.ambience = ambience_node
	music_node.add_child(conductor)
	conductor._init_fast_shorts()
	conductor.boot_elapsed_ms = float(Time.get_ticks_usec() - began) / 1000.0
	return conductor

static func _pcm_stream_raw(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 44100
	stream.stereo = false
	stream.data = bytes
	return stream

func _init_fast_shorts() -> void:
	var shorts_cls = load("res://scripts/audio/city_creation_game_music_shorts.gd")
	var cue_cls = load("res://scripts/audio/city_creation_cue_grid.gd")
	var touch_pcm: PackedFloat32Array = shorts_cls.wood_pcm()
	var max_peak := 0.0
	for s: float in touch_pcm:
		max_peak = maxf(max_peak, absf(s))
	_touch_stream = _pcm_stream_raw(touch_pcm)
	_touch_stream.set_meta("unpitched_touch", true)
	cue_cls.prepare_short_bank({"free_physical_touch": _touch_stream}, {})
	music._edit_streams["free_physical_touch"] = _touch_stream
	music._base_edit_streams["free_physical_touch"] = _touch_stream
	short_peak_max = max_peak
	if music.audio_report is Dictionary:
		music.audio_report["effect_peaks"] = {"free_physical_touch": max_peak}
	fast_shorts_ready = true

func touch_stream() -> AudioStreamWAV:
	if _touch_stream == null and music != null:
		var wave: AudioStreamWAV = music._pcm_stream(load("res://scripts/audio/city_creation_game_music_shorts.gd").wood_pcm(), false)
		wave.set_meta("unpitched_touch", true)
		load("res://scripts/audio/city_creation_cue_grid.gd").prepare_short_bank({"touch": wave}, {})
		_touch_stream = wave
	return _touch_stream

func is_busy() -> bool:
	if music == null:
		return true
	if (lease_owner != null and is_instance_valid(lease_owner)) or (active_stem_player != null and is_instance_valid(active_stem_player)) or (active_lyria_preview != null and is_instance_valid(active_lyria_preview)):
		return true
	if active_authored_score != null and is_instance_valid(active_authored_score) and active_authored_score.worker != null:
		return true
	return not authored_ready.is_empty() or not authored_active.is_empty() or music._loading or music._pluck_city == null or music.concert_active or music.phonograph.active or music.phonograph.candidate_player != null

func is_preempted_for_stem(stem_node: Node) -> bool:
	if music == null or music._loading or music.concert_active or music.phonograph.active or not authored_active.is_empty() or not authored_ready.is_empty():
		return true
	return lease_owner != null and is_instance_valid(lease_owner) and lease_owner != stem_node

func register_stem_player(node: Node) -> void: active_stem_player = node
func unregister_stem_player(node: Node) -> void:
	if active_stem_player == node:
		active_stem_player = null
		game_music_state.clear()
func register_lyria_preview(node: Node) -> void: active_lyria_preview = node
func unregister_lyria_preview(node: Node) -> void:
	if active_lyria_preview == node: active_lyria_preview = null
func register_authored_score(node: Node) -> void: active_authored_score = node
func set_authored_ready(data: Dictionary) -> void: authored_ready = data
func set_authored_active(data: Dictionary, stem: String = "") -> void:
	authored_active = data
	if not stem.is_empty(): authored_stem = stem
func clear_authored() -> void:
	authored_ready = {}; authored_active = {}; authored_stem = ""

func acquire_lease(owner: Node, kind: int, saved: Dictionary, suspended: Dictionary) -> AudioStreamPlayer:
	if saved.is_empty():
		lease_was_processing = music.is_processing()
		lease_owner = owner; lease_kind = kind
		music.set_process(false)
		for child: Node in music.get_children():
			if child == owner or child == self or child is AudioStreamPlayer: continue
			suspended[child] = child.is_processing()
			child.set_process(false)
		for key: String in music._players:
			var v: AudioStreamPlayer = music._players[key]
			saved[key] = {"stream": v.stream, "playing": v.playing, "paused": v.stream_paused, "position": v.get_playback_position(), "db": v.volume_db, "bus": v.bus}
			v.stop()
		for v: AudioStreamPlayer in music._effects: v.stop()
		music.attention.clear(); music.attention.last_sculpt_sec = -INF
	var leased: AudioStreamPlayer = music._players.foundation
	leased.stream_paused = false; leased.bus = "Master"; leased.volume_linear = 0.0
	return leased

func release_lease(owner: Node, saved: Dictionary, suspended: Dictionary, same_city: bool) -> void:
	if music == null: return
	music.attention.clear(); music.attention.last_sculpt_sec = -INF
	var allow_legacy_resume: bool = legacy_plugin_active and legacy_bank_loaded and music._pluck_city != null and not bool(music._pluck_city.CreationPolicy.is_free(music._pluck_city))
	for key: String in saved:
		var v: AudioStreamPlayer = music._players[key]
		var row: Dictionary = saved[key]
		v.stream = row.stream if same_city else music._original_streams.get(key)
		v.bus = row.bus; v.volume_db = row.db
		if allow_legacy_resume and v.stream != null and (row.playing or not same_city):
			v.play(float(row.position) if same_city else 0.0)
		else:
			v.stop()
		v.stream_paused = bool(row.paused) if (same_city and allow_legacy_resume) else false
	for child: Node in suspended:
		if is_instance_valid(child): child.set_process(suspended[child])
	if lease_owner == owner: lease_owner = null; lease_kind = LeaseKind.NONE
	if active_stem_player == owner: active_stem_player = null
	if active_lyria_preview == owner: active_lyria_preview = null
	game_music_state.clear(); music.remove_meta("game_music")
	music.set_process(legacy_plugin_active)

func retire_active_lease() -> void:
	if active_stem_player != null and is_instance_valid(active_stem_player): active_stem_player.stop()
	if active_lyria_preview != null and is_instance_valid(active_lyria_preview): active_lyria_preview.stop()

func ensure_legacy_bank_sync() -> bool:
	if legacy_bank_loaded: return true
	if music == null: return false
	var cached := BankCache.load_bank()
	if cached.is_empty(): return false
	music.audio_report = cached.report
	music._base_edit_streams = cached.edits.duplicate()
	music._edit_streams = music._base_edit_streams
	music._harmony_streams = cached.harmony
	for key: String in music._harmony_streams:
		if key.begins_with("house_pluck_"): music._base_edit_streams[key] = music._harmony_streams[key]
	music._original_streams = cached.streams
	music._variation_streams = cached.get("variations", {})
	legacy_bank_loaded = true
	return true

func activate_legacy_plugin() -> bool:
	if not ensure_legacy_bank_sync(): return false
	legacy_plugin_active = true
	music.set_process(true)
	return true

func budget_report() -> Dictionary:
	return {
		"long_players": music._players.size() if music != null else 0,
		"short_players": music._effects.size() if music != null else 0,
		"spatial_buses": music.spatial._names.size() if (music != null and music.spatial != null) else 0,
		"ambience_players": ambience.players.size() if (ambience != null and ambience.get("players") is Dictionary) else 0,
		"boot_elapsed_ms": boot_elapsed_ms, "legacy_bank_loaded": legacy_bank_loaded,
		"legacy_plugin_active": legacy_plugin_active, "fast_shorts_ready": fast_shorts_ready,
		"short_peak_max": short_peak_max, "lease_kind": lease_kind,
	}

func _process(delta: float) -> void:
	if music == null: return
	if music.phonograph.active:
		music.phonograph.tick(music, delta); return
	_acoustic_timer -= delta
	if _acoustic_timer <= 0.0:
		_acoustic_timer = 0.25; music._refresh_acoustic()
	if legacy_plugin_active or (lease_owner != null and is_instance_valid(lease_owner)) or music._pluck_city == null:
		return
	var ctx := [music._pluck_city.get_instance_id(), music._pluck_city._wish_epoch]
	if _context != ctx:
		_context = ctx; free_clock = 0.0
		music.attention.clear(); music.attention.last_sculpt_sec = -INF
		music.canon.clear(); music.bakery_cues.clear(); music.reply.clear()
		for v: AudioStreamPlayer in music._effects: v.stop()
	free_clock += delta
	for v: AudioStreamPlayer in music._players.values():
		if v.playing: v.stop()
	music.attention.evaluate_mode(float(music.acoustic.zoom), false, music.attention_strolling, delta, free_clock)
	music.attention.step(free_clock, func(cat: String, pl: Dictionary) -> bool: return music._play_queued_house(pl) if cat == "pluck_arp" else false)
	music._prune_plucks()
