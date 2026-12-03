extends RefCounted
## Explicit transport lease backed by CityAudioConductor.
## Centralizes exclusive transport ownership (is_busy / acquire / release)
## through typed conductor state without `has_meta()` mutex chains.

static func _kind_id(kind: String) -> int:
	match kind:
		"stem_player": return 1
		"authored_score": return 2
		"phonograph": return 3
		"lyria_preview": return 4
		"concert": return 5
		_: return 1


static func _conductor(music: Node) -> Node:
	return music.get_node_or_null("AudioConductor") if music != null else null


static func is_busy(music: Node) -> bool:
	if music == null:
		return true
	var conductor := _conductor(music)
	if conductor != null:
		return conductor.is_busy()
	var imported: Node = music.get_node_or_null("AuthoredScore")
	if imported != null and imported.worker != null:
		return true
	return (
		music._loading
		or music._pluck_city == null
		or music.concert_active
		or music.phonograph.active
		or music.phonograph.candidate_player != null
		or music.get_node_or_null("LyriaSpatialPreview") != null
		or music.get_node_or_null("GameMusicPlayer") != null
	)


static func acquire(music: Node, owner: Node, kind: String, saved: Dictionary, suspended: Dictionary) -> AudioStreamPlayer:
	var conductor := _conductor(music)
	if conductor != null:
		return conductor.acquire_lease(owner, _kind_id(kind), saved, suspended)
	if saved.is_empty():
		music.set_process(false)
		for child: Node in music.get_children():
			if child == owner or child is AudioStreamPlayer:
				continue
			suspended[child] = child.is_processing()
			child.set_process(false)
		for key: String in music._players:
			var voice: AudioStreamPlayer = music._players[key]
			saved[key] = {
				"stream": voice.stream,
				"playing": voice.playing,
				"paused": voice.stream_paused,
				"position": voice.get_playback_position(),
				"db": voice.volume_db,
				"bus": voice.bus,
			}
			voice.stop()
		for voice: AudioStreamPlayer in music._effects:
			voice.stop()
		music.attention.clear()
		music.attention.last_sculpt_sec = -INF
	var leased: AudioStreamPlayer = music._players.foundation
	leased.stream_paused = false
	leased.bus = "Master"
	leased.volume_linear = 0.0
	return leased


static func release(music: Node, owner: Node, saved: Dictionary, suspended: Dictionary, same_city: bool) -> void:
	if music == null:
		return
	var conductor := _conductor(music)
	if conductor != null:
		conductor.release_lease(owner, saved, suspended, same_city)
		return
	music.attention.clear()
	music.attention.last_sculpt_sec = -INF
	var free_route := preload("res://scripts/audio/city_creation_free_music_route.gd")
	for key: String in saved:
		var voice: AudioStreamPlayer = music._players[key]
		var row: Dictionary = saved[key]
		voice.stream = row.stream if same_city else music._original_streams.get(key)
		voice.bus = row.bus
		voice.volume_db = row.db
		if voice.stream != null and (row.playing or not same_city) and not free_route.holds(music):
			voice.play(float(row.position) if same_city else 0.0)
		voice.stream_paused = bool(row.paused) if same_city else false
	for child: Node in suspended:
		if is_instance_valid(child):
			child.set_process(suspended[child])
	music.set_process(true)
	music.remove_meta("game_music")
