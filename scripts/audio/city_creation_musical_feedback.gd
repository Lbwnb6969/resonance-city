extends RefCounted
## Unified harmonic confirmation & gameplay-coupled musical feedback layer.
## Reuses the existing 4 short effect slots (`music._effects`) and `authored_bar_chords_v1`
## harmony table with zero extra AudioStreamPlayers or buses (strictly within 12/4/6/2 budget).

const Harmony = preload("res://scripts/audio/city_creation_game_music_harmony.gd")
const ScoreHarmony = preload("res://scripts/audio/city_creation_score_harmony.gd")
const Grid = preload("res://scripts/audio/city_creation_cue_grid.gd")
const CityStages = preload("res://scripts/world/city_creation_city_stages.gd")
const RATE := 22050
const MAX_PEAK := 0.13
const DEFAULT_PENTATONIC: Array[int] = [2, 4, 6, 9, 11] # D major pentatonic fallback

## Motif definitions: [timbre, offsets_semitones, step_sec, duration_sec, gain, base_midi, cooldown_ms]
const MOTIFS := {
	"house_build": ["felt_piano", [0, 4], 0.065, 0.44, 0.56, 62, 110],
	"house_expand": ["felt_piano", [0, 4, 7], 0.060, 0.54, 0.62, 60, 140],
	"house_manor": ["felt_piano", [0, 4, 7, 12], 0.058, 0.68, 0.66, 58, 180],
	"house_grand": ["harp", [0, 4, 7, 11, 12], 0.056, 0.86, 0.72, 55, 240],
	"house_rotate": ["pluck", [0, 2], 0.045, 0.26, 0.34, 66, 90],
	"door_toggle": ["harp", [0, 7], 0.055, 0.44, 0.52, 64, 120],
	"door_primary": ["harp", [0, 5, 7], 0.050, 0.46, 0.54, 65, 130],
	"door_connected": ["celesta", [0, 7], 0.065, 0.52, 0.58, 67, 180],
	"door_multi_connected": ["celesta", [0, 4, 7, 12], 0.055, 0.68, 0.64, 65, 200],
	"road_pave": ["marimba", [0, 2], 0.050, 0.32, 0.42, 60, 120],
	"road_upgrade": ["marimba", [0, 4, 7], 0.055, 0.44, 0.50, 62, 160],
	"road_closure": ["harp", [0, 7, 12], 0.055, 0.68, 0.68, 69, 320],
	"bridge_built": ["water_marimba", [0, 4, 7, 4], 0.072, 0.68, 0.66, 64, 300],
	"bridge_grand": ["water_marimba", [0, 4, 7, 12, 7], 0.068, 0.84, 0.72, 62, 340],
	"water_tap": ["water_marimba", [0, 5], 0.060, 0.42, 0.48, 69, 140],
	"landmark_tap": ["celesta", [0, 7, 12], 0.075, 0.72, 0.64, 67, 260],
	"plant_tap": ["harp", [0, 4], 0.055, 0.36, 0.40, 71, 130],
	"enclosure_echo": ["felt_piano", [0, 7], 0.110, 0.76, 0.44, 62, 1200],
	"discovery": ["harp", [0, 4, 7, 12], 0.080, 0.84, 0.66, 64, 900],
	"social_ensemble": ["celesta", [0, 4, 7], 0.095, 0.66, 0.42, 69, 2400],
	"quality_upgrade": ["celesta", [0, 4, 7, 12], 0.075, 0.80, 0.66, 67, 500],
	"stage_up": ["harp", [0, 4, 7, 11, 12], 0.085, 0.96, 0.74, 62, 1200],
	"festival_lanterns": ["celesta", [0, 7, 12], 0.090, 0.84, 0.62, 71, 600],
	"map_arrive": ["harp", [0, 4, 7, 11], 0.092, 0.92, 0.52, 60, 700],
	"atmosphere_shift": ["felt_piano", [0, 7, 11], 0.084, 0.78, 0.44, 62, 500],
}

## Optional secondary harmonic accompaniment layers:
## kind -> Array of [note_index, midi_shift, timbre, gain_mult] (all pitches snapped to active chord pcs)
const MOTIF_LAYERS := {
	"house_manor": [[0, -12, "felt_piano", 0.52], [3, 0, "harp", 0.42]],
	"house_grand": [[0, -12, "felt_piano", 0.56], [2, -12, "felt_piano", 0.44], [4, 0, "celesta", 0.45]],
	"door_multi_connected": [[0, 0, "harp", 0.45], [3, 0, "harp", 0.48]],
	"bridge_built": [[2, 0, "harp", 0.46]],
	"bridge_grand": [[0, -12, "felt_piano", 0.48], [3, 0, "harp", 0.50], [3, 0, "celesta", 0.36]],
	"stage_up": [[3, 0, "celesta", 0.42], [4, 0, "celesta", 0.48]],
	"map_arrive": [[0, -12, "felt_piano", 0.44], [3, 0, "celesta", 0.32]],
}

const MAX_CACHE_SIZE := 96
const VOICE_LEAD_WINDOW_MS := 3200
const VOICE_LEAD_STEPS: Array[int] = [0, 2, 4, 7, 4, 2]

static var _cache: Dictionary = {}
static var _cache_order: Array[String] = []
static var _cooldowns: Dictionary = {}
static var _events: Array[Dictionary] = []
static var _phrase_step: Dictionary = {}
static var _phrase_last_ms: Dictionary = {}

static func pitch_classes_for(music: Node) -> Array[int]:
	var pcs: Array[int] = []
	if music != null:
		var live := Harmony.current(music)
		var raw: Array = live.get("pitch_classes", [])
		if not bool(live.get("unpitched", true)) and not raw.is_empty():
			for v in raw:
				pcs.append(posmod(int(v), 12))
			return pcs
		var clock := Grid.transport_clock(music)
		var score := ScoreHarmony.current(music, clock)
		var chord: Array = score.get("chord", [])
		if not chord.is_empty():
			for v in chord:
				var pc := posmod(int(v), 12)
				if not pc in pcs:
					pcs.append(pc)
			if not pcs.is_empty():
				return pcs
	return DEFAULT_PENTATONIC.duplicate()

static func snap_midi(midi: int, pcs: Array[int]) -> int:
	if pcs.is_empty():
		return clampi(midi, 48, 88)
	var best := midi
	var best_dist := 999
	for candidate in range(maxi(48, midi - 6), mini(88, midi + 7)):
		if posmod(candidate, 12) in pcs:
			var dist := absi(candidate - midi)
			if dist < best_dist:
				best_dist = dist
				best = candidate
	return best

static func _step_chord_tone(from_midi: int, dir: int, pcs: Array[int]) -> int:
	if pcs.is_empty():
		return clampi(from_midi + dir * 2, 48, 88)
	for step in range(1, 13):
		var cand := from_midi + dir * step
		if cand < 48 or cand > 88:
			break
		if posmod(cand, 12) in pcs:
			return cand
	return clampi(from_midi, 48, 88)

static func _phrase_family(kind: String) -> String:
	if kind.begins_with("house_"):
		return "house"
	if kind.begins_with("road_") or kind.begins_with("bridge_"):
		return "road"
	if kind.begins_with("door_"):
		return "door"
	if kind in ["plant_tap", "water_tap"]:
		return "nature"
	return ""

static func _next_phrase_shift(kind: String, now_ms: int) -> int:
	var fam := _phrase_family(kind)
	if fam.is_empty():
		return 0
	var prev_ms := int(_phrase_last_ms.get(fam, -100000))
	var step := 0
	if now_ms - prev_ms <= VOICE_LEAD_WINDOW_MS:
		step = (int(_phrase_step.get(fam, 0)) + 1) % VOICE_LEAD_STEPS.size()
	_phrase_step[fam] = step
	_phrase_last_ms[fam] = now_ms
	return VOICE_LEAD_STEPS[step]

static func _is_night_warmth(music: Node) -> bool:
	if music == null:
		return false
	if bool(music.get("night")):
		return true
	var parent_demo := music.get_parent()
	if parent_demo != null and parent_demo.get("light_phase") != null:
		return int(parent_demo.get("light_phase")) >= 2
	return int(music.get_meta("light_phase", 0)) >= 2

static func effective_timbre(music: Node, base_timbre: String) -> String:
	if not _is_night_warmth(music):
		return base_timbre
	match base_timbre:
		"celesta":
			return "harp"
		"marimba":
			return "felt_piano"
		"pluck":
			return "harp"
		_:
			return base_timbre

static func _cache_touch(key: String) -> void:
	var idx := _cache_order.find(key)
	if idx >= 0:
		_cache_order.remove_at(idx)
	_cache_order.append(key)

static func _cache_put(key: String, wave: AudioStreamWAV) -> void:
	if _cache.has(key):
		_cache[key] = wave
		_cache_touch(key)
		return
	while _cache.size() >= MAX_CACHE_SIZE and not _cache_order.is_empty():
		var oldest: String = _cache_order.pop_front()
		_cache.erase(oldest)
	_cache[key] = wave
	_cache_order.append(key)

static func resolve_motif_midis(kind: String, pcs: Array[int], phrase_shift: int = 0) -> Array[int]:
	var spec: Array = MOTIFS.get(kind, MOTIFS["house_build"])
	var base := clampi(int(spec[5]) + phrase_shift, 50, 78)
	var offsets: Array = spec[1]
	var out: Array[int] = []
	var prev := -1
	var prev_off := 0
	for i in range(offsets.size()):
		var off := int(offsets[i])
		var m := snap_midi(base + off, pcs)
		if prev >= 0:
			if off > prev_off and m <= prev:
				m = _step_chord_tone(prev, 1, pcs)
			elif off < prev_off and m >= prev:
				m = _step_chord_tone(prev, -1, pcs)
		out.append(clampi(m, 48, 88))
		prev = out[-1]
		prev_off = off
	return out

static func house_motif(state: RefCounted, house_id: String, result: Dictionary = {}, network: RefCounted = null) -> String:
	if bool(result.get("rotated", false)):
		return "house_rotate"
	if state == null or house_id.is_empty():
		return "house_build"
	var sc := CityStages.evaluate_building_scale(state, house_id, network)
	if sc.is_empty():
		return "house_build"
	var tier := str(sc.get("tier", "cottage"))
	if tier == "grand":
		return "house_grand"
	if tier == "manor":
		return "house_manor"
	return "house_expand" if int(sc.get("rooms", 1)) >= 2 else "house_build"

static func door_motif(state: RefCounted, house_id: String, result: Dictionary = {}, network: RefCounted = null) -> String:
	if bool(result.get("primary", false)):
		return "door_primary"
	if state != null and not house_id.is_empty():
		var sc := CityStages.evaluate_building_scale(state, house_id, network)
		if bool(result.get("opened", true)) and int(sc.get("connected_doors", 0)) >= 2:
			return "door_multi_connected"
	return "door_toggle"

static func road_motif(state: RefCounted, result: Dictionary = {}) -> String:
	var is_bridge := bool(result.get("bridge", false))
	var width := float(result.get("width", 1.25))
	var span := float(result.get("span", 0.0))
	var rid := str(result.get("road_id", ""))
	if state != null and not rid.is_empty() and (not result.has("bridge") or span <= 0.0):
		for r: Dictionary in state.roads:
			if str(r.get("id", "")) == rid:
				is_bridge = is_bridge or bool(r.get("bridge", false))
				width = maxf(width, float(r.get("width", width)))
				if span <= 0.0:
					var pts: Array = r.get("points", [])
					for i in range(1, pts.size()):
						span += Vector2(float(pts[i - 1][0]), float(pts[i - 1][1])).distance_to(Vector2(float(pts[i][0]), float(pts[i][1])))
				break
	if is_bridge:
		return "bridge_grand" if (width >= 1.65 or span >= 9.0) else "bridge_built"
	if bool(result.get("upgraded", false)):
		return "road_upgrade"
	return "road_pave"

static func build_stream(music: Node, kind: String, pcs: Array[int], timbre_override: String = "", phrase_shift: int = 0) -> AudioStreamWAV:
	var spec: Array = MOTIFS.get(kind, MOTIFS["house_build"])
	var timbre := timbre_override if not timbre_override.is_empty() else str(spec[0])
	var step_sec := float(spec[2])
	var dur_sec := float(spec[3])
	var midis := resolve_motif_midis(kind, pcs, phrase_shift)
	var key := "%s|%s|%s" % [kind, timbre, str(midis)]
	if _cache.has(key):
		_cache_touch(key)
		return _cache[key]
	var total_sec := maxf(dur_sec, float(midis.size() - 1) * step_sec + 0.34)
	var pcm := PackedFloat32Array()
	pcm.resize(roundi(RATE * total_sec))
	var per_gain := 0.068 / sqrt(maxf(1.0, float(midis.size())))
	for i in range(midis.size()):
		var start := float(i) * step_sec
		var note_dur := maxf(0.18, total_sec - start - 0.02)
		music._add_harmony_note(pcm, start, note_dur, midis[i], per_gain, timbre, false)
	for layer: Array in MOTIF_LAYERS.get(kind, []):
		var idx := clampi(int(layer[0]), 0, midis.size() - 1)
		var layer_midi := snap_midi(clampi(midis[idx] + int(layer[1]), 48, 88), pcs)
		var lstart := float(idx) * step_sec
		var ldur := maxf(0.22, total_sec - lstart - 0.02)
		var ltimbre := effective_timbre(music, str(layer[2])) if not timbre_override.is_empty() else str(layer[2])
		music._add_harmony_note(pcm, lstart, ldur, layer_midi, per_gain * float(layer[3]), ltimbre, false)
	# Warm acoustic chamber early reflections (37ms & 76ms) so phrases blend into the live soundtrack
	var tap1 := int(round(RATE * 0.037))
	var tap2 := int(round(RATE * 0.076))
	var n_pcm := pcm.size()
	var tail := PackedFloat32Array()
	tail.resize(n_pcm)
	for i in range(n_pcm):
		var v := pcm[i]
		if i >= tap1:
			v += pcm[i - tap1] * 0.16
		if i >= tap2:
			v += pcm[i - tap2] * 0.09
		tail[i] = v
	pcm = tail
	var peak := 0.0
	for s: float in pcm:
		peak = maxf(peak, absf(s))
	if peak > MAX_PEAK:
		var scale := MAX_PEAK / peak
		for i in range(pcm.size()):
			pcm[i] *= scale
		peak = MAX_PEAK
	var wave: AudioStreamWAV = music._pcm_stream(pcm, false)
	wave.set_meta("musical_feedback_phrase", true)
	wave.set_meta("feedback_kind", kind)
	wave.set_meta("feedback_timbre", timbre)
	wave.set_meta("feedback_midis", midis)
	wave.set_meta("feedback_peak", peak)
	music.CueGrid.prepare_short_bank({"fb_" + key: wave}, {})
	_cache_put(key, wave)
	return wave

static func _cache_key(kind: String, pcs: Array[int], timbre_override: String = "", phrase_shift: int = 0) -> String:
	var spec: Array = MOTIFS.get(kind, MOTIFS["house_build"])
	var timbre := timbre_override if not timbre_override.is_empty() else str(spec[0])
	return "%s|%s|%s" % [kind, timbre, str(resolve_motif_midis(kind, pcs, phrase_shift))]


static func _fallback_edit_stream(music: Node, kind: String) -> AudioStream:
	var edit_key := "road" if kind.begins_with("road") or kind.begins_with("bridge") else ("terrace" if kind in ["plant_tap", "water_tap"] else "extend")
	return music._edit_streams.get(edit_key)


static func play(music: Node, kind: String, at: Vector2 = Vector2.ZERO, gain_scale: float = 1.0) -> Dictionary:
	if music == null or music.muted or music._loading or music.concert_active or music.phonograph.active:
		return {}
	if not MOTIFS.has(kind):
		return {}
	var spec: Array = MOTIFS[kind]
	var now_ms := Time.get_ticks_msec()
	var cooldown := int(spec[6])
	if now_ms - int(_cooldowns.get(kind, -100000)) < cooldown:
		return {}
	var free_player: AudioStreamPlayer = null
	for player: AudioStreamPlayer in music._effects:
		if not player.playing:
			free_player = player
			break
	if free_player == null:
		return {}
	var pcs := pitch_classes_for(music)
	var timbre := effective_timbre(music, str(spec[0]))
	var shift := _next_phrase_shift(kind, now_ms)
	var key := _cache_key(kind, pcs, timbre, shift)
	var wave: AudioStream = _cache.get(key)
	if wave != null:
		_cache_touch(key)
	else:
		# Synthesize and cache the exact chord-aligned harmonic phrase (fast ~1.5ms, cached up to 96).
		# Fall back to pre-baked edit stream only if synthesis fails.
		wave = build_stream(music, kind, pcs, timbre, shift)
		if wave == null:
			wave = _fallback_edit_stream(music, kind)
		if wave == null:
			return {}
	var night_soft := 0.90 if _is_night_warmth(music) else 1.0
	var gain := clampf(float(spec[4]) * gain_scale * night_soft, 0.12, 0.85)
	_cooldowns[kind] = now_ms
	music.play_effect_at(free_player, wave, at, gain)
	var midis: Array = wave.get_meta("feedback_midis", resolve_motif_midis(kind, pcs, shift))
	var rec := {
		"kind": kind,
		"timbre": timbre,
		"midis": midis,
		"phrase_shift": shift,
		"at": at,
		"gain": gain,
		"player_id": free_player.get_instance_id(),
		"serial": free_player.get_meta("creation_voice_serial", 0),
		"stream_id": free_player.stream.get_instance_id() if free_player.stream != null else 0,
		"unpitched": false,
	}
	_events.append(rec)
	if _events.size() > 64:
		_events.pop_front()
	return rec

static func recent_events() -> Array[Dictionary]:
	return _events.duplicate(true)

static func clear_history() -> void:
	_events.clear()
	_cooldowns.clear()
	_phrase_step.clear()
	_phrase_last_ms.clear()
