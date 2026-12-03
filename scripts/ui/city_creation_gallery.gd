extends RefCounted
## Immutable full-city versions. Townscaper's actual load path first saves the
## current town; the new scene keeps original IDs, rather than importing rooms.
const Archive=preload("res://scripts/world/city_creation_acoustic_archive.gd")
const Phonograph=preload("res://scripts/audio/city_creation_phonograph.gd")
const CityLoad=preload("res://scripts/ui/city_creation_city_load.gd")
var load_stats:Dictionary={}
var load_phase:=""
var _load_phase_started:=0
var _load_phases:Dictionary={}
func _load_phase(name:String)->void:
	var now:=Time.get_ticks_usec()
	if not load_phase.is_empty():_load_phases[load_phase]=float(now-_load_phase_started)/1000.
	load_phase=name;_load_phase_started=now
var archive:=Archive.new()
var preview_id:=""
var _preview_life_processing:=false
const Library = preload("res://scripts/world/city_creation_collection.gd")
const GalleryPanel = preload("res://scripts/ui/city_creation_gallery_panel.gd")
const Examples = preload("res://scripts/world/city_creation_examples.gd")
var demo: Node3D
var panel: Control
var library := Library.new()
var busy := false
var current_title := "未命名河湾"
var last_saved_id := ""
var last_opened_id := ""
var last_auto_id := ""
var growth_opening:Dictionary={}
var authorship

func setup(owner: Node3D, parent: Control, directory: String) -> void:
	demo=owner
	library.directory=directory
	archive.directory=directory.path_join("声学图鉴")
	archive.enabled=demo.persistence or demo.archive_persistence
	archive.load_records()
	demo.state.apply_archive_unlocks(archive.awards)
	panel=GalleryPanel.new()
	panel.name="WorkCollection"
	parent.add_child(panel)
	panel.save_requested.connect(save_work)
	panel.open_requested.connect(open_work)
	panel.branch_requested.connect(branch_work)
	authorship=preload("res://scripts/ui/city_creation_work_authorship.gd").new();authorship.setup(self)
	panel.example_requested.connect(open_example)
	panel.biome_requested.connect(open_biome)
	panel.close_requested.connect(close_panel)
	panel.preview_requested.connect(play_work)
	panel.stop_requested.connect(stop_preview)
	panel.mode_requested.connect(choose_mode)
	panel.chord_tour_requested.connect(func(id:String)->void:demo.camera_rig.tour.start(demo,id))

func open_panel() -> void:
	if demo.has_meta("batch_edit"):demo.get_meta("batch_edit").close()
	if busy or demo.edit_pending():
		demo._message("小路接合完成后，即可打开存档管理。")
		return
	demo._cancel_draft()
	demo.orbiting=false
	demo.panning=false
	demo.town.clear_preview()
	demo.journal.scrollbook.close_all();demo.spatial_popover.close()
	panel.show()
	panel.title_input.text="" if current_title=="未命名河湾" else current_title
	_refresh()

func close_panel() -> void:
	if busy: return
	stop_preview()
	panel.hide()
	panel.title_input.release_focus()
	if authorship!=null:authorship.ui.closed()
	demo.preview_key=""

func _refresh() -> void:
	var result: Dictionary=library.entries()
	panel.refresh(result.get("items",[]))
	panel.refresh_examples(Examples.entries())
	panel.refresh_archive(archive.summary(),demo.state.archive_unlocks,demo.state.music_mode,demo.state.CreationPolicy.is_free(demo.state))
	panel.set_status("每次保存都会生成独立存档，原有存档都会保留。" if result.ok else str(result.message))

func _set_busy(value: bool) -> void:
	busy=value
	panel.set_busy(value)

func _view() -> Dictionary:
	return demo.camera_rig.collection_view(demo)

func _capture(title: String, reason: String, is_current:Callable=Callable()) -> Dictionary:
	# A real viewport image without UI, not an artist-created thumbnail. Pause
	# actors for this one capture frame so the saved checkpoint matches it.
	var preview_mix:Dictionary=preload("res://scripts/audio/city_creation_candidate_record.gd").capture(demo.music) if demo.music.phonograph.active else {}
	stop_preview()
	var life_processing: bool=demo.life.is_processing()
	var capture_city:RefCounted=demo.state;var capture_life:Node=demo.life
	demo.life.set_process(false)
	var ui_visible: bool=demo.ui_layer.visible
	demo.ui_layer.visible=false
	demo.town.clear_preview()
	await RenderingServer.frame_post_draw
	if demo.state!=capture_city or demo.life!=capture_life or (is_current.is_valid() and not is_current.call()):
		demo.ui_layer.visible=ui_visible
		return {"ok":false,"message":"收藏会话已取消"}
	var image: Image=demo.get_viewport().get_texture().get_image()
	demo._capture_journeys()
	var mix:Dictionary=preview_mix if not preview_mix.is_empty() else preload("res://scripts/audio/city_creation_candidate_record.gd").capture(demo.music)
	if mix.is_empty():mix=Phonograph.reconstruct(demo.state,_view()) if demo.music.muted or demo.music._loading or demo.music.has_meta("authored_score") else Phonograph.capture(demo.music)
	var result: Dictionary=library.save(title,demo.state.snapshot(),_view(),image,reason,mix,authorship.capture())
	if result.ok:
		result.source_title=authorship.source_title
		authorship.saved(str(result.id),reason,str(result.title))
	demo.ui_layer.visible=ui_visible
	capture_life.set_process(life_processing)
	return result

func save_work(title: String) -> void:
	if busy or demo.edit_pending(): return
	_set_busy(true)
	panel.set_status("正在保存当前存档……")
	var result: Dictionary=await _capture(title,"manual")
	if result.ok:
		last_saved_id=str(result.id)
		current_title=str(result.title)
		_refresh()
		if result.source_title.is_empty():
			panel.set_status("已保存存档「%s」，可以继续建造。" % current_title)
		else:
			panel.set_status("已另存为「%s」，原存档「%s」已保留。" % [current_title,result.source_title])
	else: panel.set_status(str(result.message))
	_set_busy(false)

func open_work(id: String) -> void:
	if busy or demo.edit_pending(): return
	# Validate before writing a switch checkpoint or touching the live city.
	var chosen: Dictionary=library.read(id)
	await _open_chosen(chosen)

func branch_work(id:String)->void:
	if busy or demo.edit_pending():return
	var chosen:Dictionary=library.read(id);var previous:RefCounted=demo.state
	await _open_chosen(chosen)
	if demo.state!=previous and last_opened_id==id:current_title=str(chosen.title).left(58)+" · 副本";panel.title_input.text=current_title

func open_example(id: String) -> void:
	if busy or demo.edit_pending(): return
	await _open_chosen(Examples.read(id))

func open_biome(id:String)->void:
	if busy or demo.edit_pending():return
	var city:RefCounted=demo.State.new()
	var created:Dictionary=city.CreationPolicy.initialize_biome(city,id)
	if not created.ok:panel.set_status(str(created.message));return
	preload("res://scripts/world/city_creation_heritage_draft.gd").grant(city,archive.awards)
	var opening:Dictionary=preload("res://scripts/ui/city_creation_new_city.gd").begin(city,demo)
	if not opening.ok:panel.set_status(str(opening.message));return
	var world:Dictionary=city.snapshot()
	var checked:Dictionary=city._validate_snapshot(world)
	if not checked.ok:panel.set_status(str(checked.message));return
	var night:bool=city.microclimate=="starlight_fireflies"
	var features:Dictionary=city.Biomes.profile(city.biome_seed)
	var view_zoom:=48. if features.terraces or features.islands else 38.
	var preset_id:String=city.Biomes.default_atmosphere(city.biome_seed)
	var chosen:={"ok":true,"id":"biome_"+id,"title":city.Biomes.NAMES[city.Biomes.IDS.find(id)],"world":world,"view":{"focus":[-3.,0.,0.],"yaw":demo.yaw,"pitch":demo.pitch,"zoom":view_zoom,"evening":night,"light_phase":2 if night else 0,"atmosphere_preset":preset_id}}
	await _open_chosen(chosen)
	if demo.music != null and not demo.music.muted:
		preload("res://scripts/audio/city_creation_musical_feedback.gd").play(demo.music, "map_arrive", Vector2(demo.focus.x, demo.focus.z))

func open_maps() -> void:
	if busy or demo.edit_pending(): return
	open_panel()
	if panel != null and panel.has_method("select_biomes"):
		panel.select_biomes()

func _open_chosen(chosen: Dictionary) -> void:
	if busy or demo.edit_pending():return
	if not chosen.ok:
		panel.set_status(str(chosen.message))
		return
	_load_phases={};_load_phase("validate")
	var city:RefCounted=demo.State.new()
	var restored:Dictionary=city.restore(chosen.world)
	if not restored.ok:
		_load_phase("");panel.set_status(str(restored.message));return
	growth_opening=preload("res://scripts/world/city_creation_growth_opening.gd").ensure(city,library.directory,str(chosen.get("path","")))
	if not growth_opening.ok:
		_load_phase("");panel.set_status(str(growth_opening.message));return
	demo.camera_rig.tour.stop(demo)
	_load_phase("archive")
	city.apply_archive_unlocks(archive.awards)
	stop_preview()
	_set_busy(true)
	panel.set_status("正在自动保存当前进度并读取存档……")
	_load_phase("checkpoint")
	var kept: Dictionary=await _capture(current_title,"before_open")
	if not kept.ok:
		panel.set_status(str(kept.message))
		_set_busy(false)
		_load_phase("")
		return
	last_auto_id=str(kept.id)
	demo.camera_rig.bench_view.leave(demo)
	if demo.camera_rig.strolling:demo.camera_rig.toggle(demo)
	demo.life.set_process(false)
	demo._cancel_draft()
	panel.show()
	_load_phase("prepare")
	# Old works store only the evening boolean.
	var wanted_phase := int(chosen.view.get("light_phase",1 if bool(chosen.view.evening) else 0))
	var loading:=CityLoad.new()
	await loading.prepare(demo,city,wanted_phase,panel.set_status)
	load_stats=loading.stats
	_load_phase("publish")
	# A different work can reuse h1/c1. Fresh life/geometry contexts prevent
	# residents or pending render caches from leaking between those identities.
	demo.remove_child(demo.life)
	demo.life.queue_free()
	demo.remove_child(demo.town)
	demo.town.queue_free()
	demo.state=city
	# Selecting a work changes what "continue my bay" should reopen even if
	# every resident is paused and the player makes no further construction.
	city.dirty=true
	demo.town=loading.town
	demo.town.name="Town"
	demo.town.show()
	demo.town.set_process(true)
	demo.town.show_districts(demo.tool==7)
	demo._setup_life(loading.life)
	demo.life.set_process(false)
	_load_phase("music")
	demo.music.update_city(city,demo.town.music_catalog)
	# Reuse the four environmental voices and PCM bank, but sample the new
	# city's water/trees. setup retargets its cache without restarting audio.
	_load_phase("ambience")
	demo.ambience.setup(city)
	_load_phase("ui")
	demo._rendered_waters=city.waters.duplicate(true)
	demo._rendered_terrain=city.terrain_strokes.duplicate(true)
	demo.selected_house=""
	demo.selected_district=""
	demo.spatial_popover.close()
	demo.house_module_mode=false
	demo.select_tool(0)
	demo.place_panel.hide()
	demo._save_requested=false
	demo._edit_ui_pending=false
	demo.save_delay=3.0
	demo.life_save_timer=15.0
	demo.focus=Vector3(float(chosen.view.focus[0]),float(chosen.view.focus[1]),float(chosen.view.focus[2]))
	demo.yaw=float(chosen.view.yaw)
	demo.pitch=float(chosen.view.pitch)
	demo.zoom=float(chosen.view.zoom)
	demo.weather_visual.restore_phase(wanted_phase)
	var preset_id := str(chosen.view.get("atmosphere_preset", ""))
	if preset_id.is_empty() and city.biome_seed is Dictionary and not city.biome_seed.is_empty():
		preset_id = city.Biomes.default_atmosphere(city.biome_seed)
	if demo.town != null and demo.town.valley != null and demo.town.valley.has_method("set_biome"):
		demo.town.valley.set_biome(str(city.biome_seed.get("id", "")) if city.biome_seed is Dictionary else "")
	var presets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
	if not preset_id.is_empty() and presets.is_valid(preset_id):
		presets.apply_to_demo(demo, preset_id, false)
	elif demo.has_meta("atmosphere_preset"):
		demo.remove_meta("atmosphere_preset")
	demo._update_camera()
	demo._refresh_ui()
	# Keep restored actors paused through the publication frame. Saved work
	# and performance time must not advance by any loading/publication delay.
	_load_phase("first_draw")
	await RenderingServer.frame_post_draw
	demo.music.restore_city_transport(demo.life.concert_view())
	demo.life.set_process(true)
	current_title=str(chosen.title)
	last_opened_id=str(chosen.id)
	authorship.opened(chosen)
	_set_busy(false)
	close_panel()
	var arrive_msg := "已读取存档「%s」，切换前的进度已自动保存。" % current_title
	if last_opened_id.begins_with("biome_"):
		arrive_msg = "已抵达新河湾「%s」，切换前的进度已自动留存。" % current_title
	elif last_opened_id.begins_with("example_"):
		arrive_msg = "已踏入示范城镇「%s」，可自由漫步、巡礼或继续营造。" % current_title
	demo._message(arrive_msg)
	_load_phase("")
	load_stats.phases=_load_phases.duplicate()

func observe_archive(completed:Dictionary={})->void:
	if not preview_id.is_empty() or not archive.enabled:return
	var result:Dictionary=archive.observe(demo.state,completed)
	if not result.ok:
		panel.set_status(str(result.message));return
	demo.state.apply_archive_unlocks(archive.awards)
	if result.get("changed",false):panel.refresh_archive(archive.summary(),demo.state.archive_unlocks,demo.state.music_mode,demo.state.CreationPolicy.is_free(demo.state))
	for id:String in result.get("earned",[]):demo._message("声学图鉴 · "+str(archive.Rewards.NAMES[id])+" · 新饰色与调式已可选")

func choose_mode(mode:String)->void:
	if busy or demo.edit_pending():return
	stop_preview()
	var stairs:bool=preload("res://scripts/world/city_creation_stair_keys.gd").enabled(demo.state)
	demo._after_edit(demo.state.set_music_mode(mode),"terrace",stairs)
	panel.refresh_archive(archive.summary(),demo.state.archive_unlocks,demo.state.music_mode,demo.state.CreationPolicy.is_free(demo.state))

func play_work(id:String)->void:
	if busy or demo.edit_pending() or demo.music._loading:return
	if preview_id==id:stop_preview();return
	var selected:Dictionary=library.read(id)
	if not selected.ok:panel.set_status(str(selected.message));return
	var value:Dictionary=selected.get("phonograph_mix",{})
	if value.is_empty():
		var city:RefCounted=demo.State.new();city.restore(selected.world)
		value=Phonograph.reconstruct(city,selected.view)
	stop_preview()
	var result:Dictionary=demo.music.phonograph.begin(demo.music,value)
	if not result.ok:panel.set_status(str(result.message));return
	_preview_life_processing=demo.life.is_processing()
	demo.life.set_process(false);demo.ambience.set_muted(true)
	preview_id=id
	panel.set_playing(id,str(selected.title),"保存的同源混音 · 待听评" if value.version==2 else str(demo.music.Palette.NAMES[maxi(0,int(value.mode))]))

func tick_preview()->void:
	if not demo.music.phonograph.active and demo.music.phonograph.candidate_player==null:
		var error:bool=demo.music.has_meta("candidate_record_error");stop_preview()
		if error:demo.music.remove_meta("candidate_record_error");panel.set_status("保存的本地曲目未准备好，未改播其他音乐")
		return
	if demo.music.phonograph.mix.get("version")==2:
		panel.playback_progress.max_value=float(demo.music.phonograph.mix.frames)/44100.
		panel.playback_progress.value=float(demo.music.get_meta("candidate_record",{}).get("position",demo.music.phonograph.mix.position));return
	panel.playback_progress.max_value=24.
	panel.playback_progress.value=demo.music._players.concert.get_playback_position()

func stop_preview()->void:
	if preview_id.is_empty():return
	demo.music.phonograph.stop(demo.music)
	preview_id=""
	demo.life.set_process(_preview_life_processing)
	demo.ambience.set_muted(demo.music.muted)
	panel.set_playing("","","")
