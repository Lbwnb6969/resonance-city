extends Node
## Opt-in construction API. Loads on a worker, borrows one existing player.
const Sparse=preload("res://scripts/audio/city_creation_sparse_music_bundle.gd")
const Bundle=preload("res://scripts/audio/city_creation_game_music_bundle.gd")
const Affinity=preload("res://scripts/audio/city_creation_music_affinity.gd")
const Envelope=preload("res://scripts/audio/city_creation_affinity_envelope.gd")
const ExpressionGeometry=preload("res://scripts/audio/city_creation_expression_geometry.gd")
const Sequence=preload("res://scripts/audio/city_creation_game_music_sequence.gd")
const Shorts=preload("res://scripts/audio/city_creation_game_music_shorts.gd")
const TransportLease=preload("res://scripts/audio/city_creation_transport_lease.gd")
const Mastering=preload("res://scripts/audio/city_creation_music_mastering.gd")
var player_soundtrack:=false
var background_intent_trial:=false
var player_gain_scale:=1.0
var _smooth_gain_scale:=1.0
var is_candidate_record_owner:=false
var sequence:=Sequence.new()
var cues:=Shorts.new()
var geometry:=ExpressionGeometry.new()
var color_envelopes:={"flow":Envelope.new(),"craft":Envelope.new(),"civic":Envelope.new()}
var color_states:Dictionary={}
var manual_expression:=false
var last_edit:=-INF
var edit_marker:=-1
var affinity:=Affinity.new()
var envelope:=Envelope.new()
var music:Node
var manifest_path:=""
var expected_signature:=""
var worker:Thread
var prepared:Dictionary={}
var saved:Dictionary={}
var suspended:Dictionary={}
var city_id:=0
var city_epoch:=0
var preferences:Dictionary={}
var old_processing:=true
var active:=false
var retired:=false
var cancelled:=false
var paused:=false
var clock:=0.
var mix_cursor:=0.
var contour_value:=0.
var contour_envelope:=Envelope.new()
var contour_state:Dictionary={}
var expression:={"flow":0.,"craft":0.}
var values:Dictionary={}
var audition_mix:=0
var audition_weights:=Vector2.ZERO
var lost_since:Dictionary={}
var spatial_facts:Dictionary={}
var envelope_state:Dictionary={}
var city_dynamics:Dictionary={}
var dynamics_smooth:Dictionary={}
var _dynamics_revision:=-1
var _dynamics_clock:=-10.0
var _dynamics_night:=false
var player:AudioStreamPlayer
var _outgoing_player:AudioStreamPlayer
var _outgoing_prepared:Dictionary={}
var _outgoing_cap:=0.0
var _xfade_active:=false
var _xfade_elapsed:=0.0
var _xfade_duration:=2.6
var _xfade_worker:Thread
var _xfade_pending_path:=""
var _xfade_pending_sig:=""
var _xfade_pending_dur:=2.6
var _xfade_queued:Dictionary={}
var _loudness_trim:=1.0
var _enclosure_was_high:=false
var _last_enclosure_cue:=-30.0

static func request(owner:Node,path:String,signature:String="")->Dictionary:
	if TransportLease.is_busy(owner):return {"ok":false,"reason":"music_context_busy"}
	var node=load("res://scripts/audio/city_creation_game_music_player.gd").new()
	node.name="GameMusicPlayer";node.music=owner;node.manifest_path=path;node.expected_signature=signature;owner.add_child(node)
	return {"ok":true,"status":"preparing","node":node}

func _ready()->void:
	var conductor:=music.get_node_or_null("AudioConductor") if music!=null else null
	if conductor!=null:conductor.register_stem_player(self)
	city_id=music._pluck_city.get_instance_id();preferences=music_preferences().duplicate()
	city_epoch=music._pluck_city._wish_epoch
	cues.setup(self)
	music._pluck_city.set_meta("game_expression_owner",weakref(self))
	var shape_snapshot:=ExpressionGeometry.capture(music._pluck_city);var path:=manifest_path
	worker=Thread.new();worker.start(func():
		var packet:Dictionary=Bundle.read(path)
		if packet.get("ok",false) and not shape_snapshot.is_empty():packet.expression_geometry=ExpressionGeometry.prepare_snapshot(shape_snapshot)
		return packet)

func music_preferences()->Dictionary:
	# Pre-Schema20 cities retain an empty settings dictionary until explicit conversion.
	return music._pluck_city.creative_settings.get("music",{})

func valid_context()->bool:
	return music._pluck_city!=null and music._pluck_city.get_instance_id()==city_id and music._pluck_city._wish_epoch==city_epoch and Sparse.compatible_preferences(self,music_preferences())

func quiet_audition()->bool:
	return Sparse.live_mode(self) and music_preferences().get("mode")=="quiet"

func activate()->void:
	ExpressionGeometry.adopt(music._pluck_city,prepared.get("expression_geometry",{}))
	if player==null:
		player=TransportLease.acquire(music,self,"stem_player",saved,suspended)
	player.stream=prepared.stream
	_loudness_trim=Mastering.loudness_trim(prepared.manifest)
	if dynamics_smooth.is_empty():dynamics_smooth=Sparse.default_dynamics()
	refresh_city_dynamics(true)
	for id:String in prepared.ids:values[id]=Sparse.initial(prepared,id)
	apply_volumes();mix_cursor=0.;player.play();player.stream_paused=paused
	if not player.finished.is_connected(finished):player.finished.connect(finished)
	active=true

func _alternate_slot()->AudioStreamPlayer:
	if music!=null and music._players.has("wood") and player==music._players.foundation:
		return music._players.wood
	return music._players.foundation

func _finish_outgoing()->void:
	if _outgoing_player!=null:
		if _outgoing_player.finished.is_connected(finished):_outgoing_player.finished.disconnect(finished)
		_outgoing_player.stop();_outgoing_player.stream_paused=false;_outgoing_player.volume_linear=0.0
	_outgoing_player=null;_outgoing_prepared={};_outgoing_cap=0.0
	_xfade_active=false;_xfade_elapsed=0.0

func request_crossfade(path:String,signature:String="",fade_sec:float=2.6)->bool:
	if retired or cancelled or not active or not valid_context() or _is_preempted():return false
	var dur:=clampf(fade_sec,2.2,3.0)
	if path==manifest_path and not _xfade_active and _xfade_worker==null and _xfade_queued.is_empty():return true
	if _xfade_worker!=null:
		_xfade_queued={"path":path,"signature":signature,"fade_sec":dur}
		return true
	_start_xfade_worker(path,signature,dur)
	return true

func _start_xfade_worker(path:String,signature:String,dur:float)->void:
	_xfade_pending_path=path;_xfade_pending_sig=signature;_xfade_pending_dur=dur
	var shape_snapshot:=ExpressionGeometry.capture(music._pluck_city)
	_xfade_worker=Thread.new()
	_xfade_worker.start(func():
		if not signature.is_empty() and FileAccess.get_sha256(path)!=signature:
			return {"ok":false,"reason":"candidate_signature_changed"}
		var packet:Dictionary=Bundle.read(path)
		if packet.get("ok",false) and not shape_snapshot.is_empty():
			packet.expression_geometry=ExpressionGeometry.prepare_snapshot(shape_snapshot)
		return packet)

func _begin_crossfade(packet:Dictionary,path:String,signature:String,fade_sec:float)->void:
	_finish_outgoing()
	_outgoing_player=player
	_outgoing_prepared=prepared
	_outgoing_cap=maxf(player.volume_linear,0.01) if not music.muted else Mastering.effective_linear_cap(prepared.manifest,_smooth_gain_scale,1.0,player_soundtrack or bool(get_meta("player_soundtrack",false)))
	if _outgoing_player!=null and _outgoing_player.finished.is_connected(finished):
		_outgoing_player.finished.disconnect(finished)
	var next_slot:=_alternate_slot()
	next_slot.stop();next_slot.stream_paused=false;next_slot.bus="Master";next_slot.volume_linear=0.0
	cues.close();music.attention.clear();music.attention.last_sculpt_sec=-INF
	prepared=packet;manifest_path=path;expected_signature=signature;clock=0.;mix_cursor=0.;values.clear()
	audition_mix=0;audition_weights=Vector2.ZERO
	if not manual_expression:expression={"flow":0.,"craft":0.}
	color_states.clear();spatial_facts={};envelope_state={};contour_state={};contour_value=0.
	city_dynamics.clear();dynamics_smooth=Sparse.default_dynamics();_dynamics_revision=-1;_dynamics_clock=-10.0
	envelope=Envelope.new();contour_envelope=Envelope.new()
	for key:String in color_envelopes:color_envelopes[key]=Envelope.new()
	last_edit=-INF;edit_marker=music.attention.sculpt_serial;lost_since.clear()
	sequence.breathing=false;sequence.ready={};sequence.next_row={};sequence.failed=""
	sequence.record_play(str(packet.manifest.source_id))
	player=next_slot
	ExpressionGeometry.adopt(music._pluck_city,prepared.get("expression_geometry",{}))
	player.stream=prepared.stream
	_loudness_trim=Mastering.loudness_trim(prepared.manifest)
	refresh_city_dynamics(true)
	for id:String in prepared.ids:values[id]=Sparse.initial(prepared,id)
	apply_volumes();player.play();player.stream_paused=paused
	if not player.finished.is_connected(finished):player.finished.connect(finished)
	cues.setup(self)
	_xfade_active=true;_xfade_elapsed=0.0;_xfade_duration=clampf(fade_sec,2.2,3.0)

func finished()->void:
	if not sequence.finish():stop()

func switch_packet(packet:Dictionary,path:String)->void:
	_finish_outgoing()
	cues.close();music.attention.clear()
	music.attention.last_sculpt_sec=-INF
	prepared=packet;manifest_path=path;clock=0.;values.clear()
	audition_mix=0;audition_weights=Vector2.ZERO
	if not manual_expression:expression={"flow":0.,"craft":0.}
	color_states.clear();spatial_facts={};envelope_state={};contour_state={};contour_value=0.
	city_dynamics.clear();dynamics_smooth=Sparse.default_dynamics();_dynamics_revision=-1;_dynamics_clock=-10.0
	envelope=Envelope.new();contour_envelope=Envelope.new()
	for key:String in color_envelopes:color_envelopes[key]=Envelope.new()
	last_edit=-INF;edit_marker=music.attention.sculpt_serial;lost_since.clear()
	activate()

func refresh_city_dynamics(force:bool=false)->void:
	if music==null or music._pluck_city==null:return
	var rev:int=int(music._pluck_city.revision)
	var cur_night:bool=bool(music.get("night"))
	if not force and not city_dynamics.is_empty() and rev==_dynamics_revision and cur_night==_dynamics_night and clock-_dynamics_clock<0.75:return
	_dynamics_revision=rev;_dynamics_clock=clock;_dynamics_night=cur_night
	city_dynamics=Sparse.evaluate_city_dynamics(self)

func refresh_spatial()->void:
	affinity.refresh(music._pluck_city)
	var facts:=affinity.sample(music._listener_focus,float(music.acoustic.zoom),true)
	if facts.era.is_empty():facts.era=preload("res://scripts/world/city_creation_build_brush.gd").current(music._pluck_city).era
	geometry.refresh(music._pluck_city)
	spatial_facts=facts.merged(geometry.sample(facts.weights))
	spatial_facts.merge(geometry.Civic.sample(geometry.civic,music._listener_focus,float(music.acoustic.zoom)))
	spatial_facts=geometry.Context.merge_activity(spatial_facts,geometry.Context.activity(music,facts.weights))

func _is_preempted()->bool:
	var conductor:=music.get_node_or_null("AudioConductor") if music!=null else null
	if conductor!=null:return conductor.is_preempted_for_stem(self)
	return music._loading or music.concert_active or music.phonograph.active or music.has_meta("authored_score")

func _process(delta:float)->void:
	if cancelled and worker==null:
		if sequence.worker!=null and sequence.worker.is_alive():return
		if _xfade_worker!=null and _xfade_worker.is_alive():return
		stop();return
	if worker!=null:
		if worker.is_alive():return
		prepared=worker.wait_to_finish();worker=null
		if cancelled or not valid_context() or _is_preempted():stop();return
		if not prepared.get("ok",false):
			var c_err:=music.get_node_or_null("AudioConductor") if music!=null else null
			if c_err!=null:c_err.game_music_error=str(prepared.get("reason","candidate_unavailable"))
			music.set_meta("game_music_error",str(prepared.get("reason","candidate_unavailable")));stop();return
		if not expected_signature.is_empty() and prepared.signature!=expected_signature:
			var c_sig:=music.get_node_or_null("AudioConductor") if music!=null else null
			if c_sig!=null:c_sig.game_music_error="candidate_signature_changed"
			music.set_meta("game_music_error","candidate_signature_changed");stop();return
		if prepared.manifest.kind!="music":
			var c_kind:=music.get_node_or_null("AudioConductor") if music!=null else null
			if c_kind!=null:c_kind.game_music_error="dedicated_ambience_or_note_pipeline_required"
			music.set_meta("game_music_error","dedicated_ambience_or_note_pipeline_required");stop();return
		activate()
	if _xfade_worker!=null and not _xfade_worker.is_alive():
		var xpkt:Dictionary=_xfade_worker.wait_to_finish();_xfade_worker=null
		if cancelled or retired or not active or not valid_context() or _is_preempted():
			_xfade_queued.clear()
		elif not _xfade_queued.is_empty():
			var next_q:Dictionary=_xfade_queued.duplicate();_xfade_queued.clear()
			_start_xfade_worker(str(next_q.path),str(next_q.signature),float(next_q.fade_sec))
		elif xpkt.get("ok",false) and xpkt.manifest.kind=="music":
			_begin_crossfade(xpkt,_xfade_pending_path,_xfade_pending_sig,_xfade_pending_dur)
	if not active:return
	if not valid_context() or player.stream!=prepared.stream or _is_preempted():stop();return
	if not paused:refresh_spatial()
	sequence.step()
	if not paused and spatial_facts.is_empty():refresh_spatial()
	cues.step(delta)
	if not paused and not sequence.breathing:
		# Playback continues across slow render frames. A seek rebases this cursor.
		var played:float=maxf(mix_cursor,player.get_playback_position())
		var mix_delta:float=played-mix_cursor
		mix_cursor=played;clock+=mix_delta
		sequence.observe()
		var marker:int=music.attention.sculpt_serial
		if music.attention.dragging or marker!=edit_marker:last_edit=clock
		edit_marker=marker
		var observing:bool=clock-last_edit>=3.
		contour_state=contour_envelope.step({"city":city_id,"enclosure":spatial_facts.highland.value,"source_ids":spatial_facts.highland.source_ids},clock,mix_delta,observing)
		contour_value=contour_state.value
		var warmth:=envelope.step(spatial_facts,clock,mix_delta,observing)
		envelope_state=warmth
		# Subtle enclosed-space acoustic resonance when gliding into a courtyard or narrow alley
		var enc_val := float(warmth.value)
		var is_soundtrack := player_soundtrack or bool(get_meta("player_soundtrack", false))
		if enc_val >= 0.28 and not _enclosure_was_high and clock - _last_enclosure_cue >= 20.0 and not music.muted and is_soundtrack:
			_enclosure_was_high = true
			_last_enclosure_cue = clock
			cues.play("terrace")
		elif enc_val < 0.14:
			_enclosure_was_high = false
		if not manual_expression:
			for kind:String in color_envelopes:
				var input:={"city":city_id,"enclosure":spatial_facts[kind],"source_ids":spatial_facts[kind+"_sources"],
					"contributions":spatial_facts[kind+"_contributions"]}
				color_states[kind]=color_envelopes[kind].step(input,clock,mix_delta,observing)
				expression[kind]=color_states[kind].value
		if prepared.manifest.schema==Sparse.SCHEMA:
			refresh_city_dynamics()
			Sparse.step(self,mix_delta,quiet_audition())
		else:
			for id:String in values:
				if id=="core":continue
				var target:=.35+.65*float(warmth.value if id=="body" else expression.get("flow" if id=="motion" else "craft",0.))
				if id=="body":target=minf(target,1.-.25*contour_value)
				if id=="motion" and not manual_expression:target=.35+.65*clampf(float(expression.flow)+.25*contour_value,0.,1.)
				values[id]=target if id=="body" or not manual_expression else lerpf(float(values[id]),target,1.-exp(-mix_delta/3.2))
				if lost_since.has(id) and clock-float(lost_since[id])>=6.:values[id]=.35
		apply_volumes()
	var is_player_st := player_soundtrack or bool(get_meta("player_soundtrack", false))
	var target_scale:=float(get_meta("player_gain_scale",player_gain_scale))
	var intimacy := 1.0
	if is_player_st and music._pluck_city != null:
		# Tiny towns (1-3 houses) whisper extra softly so drone + sparse plucks stay an understated dark-line.
		var hcount: int = music._pluck_city.houses.size()
		intimacy = 0.72 if hcount <= 2 else (0.86 if hcount <= 5 else 1.0)
	_smooth_gain_scale = lerpf(_smooth_gain_scale, target_scale, clampf(delta * 8.0, 0.0, 1.0))
	# Per-suite loudness normalization strictly bounded under 0.66 linear cap & 0.64 peak bound.
	var linear_cap := Mastering.effective_linear_cap(prepared.manifest, _smooth_gain_scale, intimacy, is_player_st)
	if _xfade_active and _outgoing_player != null:
		if not paused:
			_xfade_elapsed += delta
		var progress := clampf(_xfade_elapsed / maxf(0.01, _xfade_duration), 0.0, 1.0)
		var out_pk := Mastering.manifest_peak_bound(_outgoing_prepared.get("manifest", {}))
		var in_pk := Mastering.manifest_peak_bound(prepared.manifest)
		var xgains := Mastering.crossfade_gains(progress, _outgoing_cap, out_pk, linear_cap, in_pk)
		_outgoing_player.volume_linear = 0.0 if music.muted else xgains.x
		_outgoing_player.stream_paused = paused
		player.volume_linear = 0.0 if music.muted else xgains.y
		if progress >= 1.0:
			_finish_outgoing()
	else:
		player.volume_linear=0. if music.muted else linear_cap*minf(1.,clock/.8)
	var state_pkt := {"source_id":prepared.manifest.source_id,"position":player.get_playback_position(),"values":values.duplicate(),"clock":clock,"paused":paused,"fallback":prepared.fallback,"voices":prepared.ids.size(),"signature":prepared.signature,"spatial_envelope":envelope.value,"spatial_facts":spatial_facts,"color_states":color_states,"city_dynamics":city_dynamics.duplicate(true),"manual_expression":manual_expression,"breathing":sequence.breathing,"next_error":sequence.failed,"crossfading":_xfade_active,"loudness_trim":_loudness_trim,"slot":"wood" if (music!=null and music._players.has("wood") and player==music._players.wood) else "foundation"}
	var cond:=music.get_node_or_null("AudioConductor") if music!=null else null
	if cond!=null:cond.game_music_state=state_pkt
	music.set_meta("game_music",state_pkt)

func apply_volumes()->void:
	if prepared.fallback:return
	for i:int in prepared.ids.size():prepared.stream.set_sync_stream_volume(i,linear_to_db(float(values[prepared.ids[i]])))

func set_expression(flow:float,craft:float)->void:
	manual_expression=true
	var next:={"flow":clampf(flow,0.,1.),"craft":clampf(craft,0.,1.)}
	for key:String in next:
		var id:="motion" if key=="flow" else "detail"
		if next[key]>0.:lost_since.erase(id)
		elif expression[key]>0.:lost_since[id]=clock
	expression=next

func set_paused(value:bool)->void:
	sequence.pause_changed(paused)
	paused=value
	if active:player.stream_paused=value
	if _outgoing_player!=null:_outgoing_player.stream_paused=value

func seek(seconds:float)->bool:
	if not active or not is_finite(seconds):return false
	var end:float=float(prepared.manifest.frames)/44100.
	music.attention.clear();music.attention.last_sculpt_sec=-INF
	mix_cursor=clampf(seconds,0.,maxf(0.,end-.05))
	player.play(mix_cursor);player.stream_paused=paused;return true

func stop()->void:
	if retired:return
	release()
	if worker!=null and worker.is_alive():cancelled=true;return
	if _xfade_worker!=null and _xfade_worker.is_alive():cancelled=true;return
	if sequence.worker!=null and sequence.worker.is_alive():
		cancelled=true
		return
	retired=true
	sequence.close()
	cues.close()
	if worker!=null:worker.wait_to_finish();worker=null
	if _xfade_worker!=null:_xfade_worker.wait_to_finish();_xfade_worker=null
	_xfade_queued.clear()
	queue_free()

func release()->void:
	var conductor:=music.get_node_or_null("AudioConductor") if music!=null else null
	if conductor!=null:conductor.unregister_stem_player(self)
	_finish_outgoing()
	if active:
		if player.finished.is_connected(finished):player.finished.disconnect(finished)
		player.stop();player.stream_paused=false
		TransportLease.release(music,self,saved,suspended,valid_context())
	active=false

func _exit_tree()->void:
	if worker!=null:worker.wait_to_finish();worker=null
	if _xfade_worker!=null:_xfade_worker.wait_to_finish();_xfade_worker=null
	_finish_outgoing()
	sequence.close()
	if not retired:stop()
