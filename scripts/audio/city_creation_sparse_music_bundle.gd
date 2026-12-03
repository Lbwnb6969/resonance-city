extends RefCounted
## Explicit v2: independent background plus optional same-source voices; no full-mix fallback.
const SCHEMA="city_sparse_music_v2"
const Wave=preload("res://scripts/audio/city_creation_lyria_bundle.gd")
const Harmony=preload("res://scripts/audio/city_creation_game_music_harmony.gd")
const CityStages=preload("res://scripts/world/city_creation_city_stages.gd")
const Mastering=preload("res://scripts/audio/city_creation_music_mastering.gd")
static func read_data(path:String,data:Dictionary)->Dictionary:
	var frames:=int(data.get("frames",0));var rows:Array=data.get("layers",[])
	if frames<=0 or data.get("sample_rate")!=44100 or data.get("channels")!=2 or data.get("operations",{}).get("loop_enabled",true):return {"ok":false,"reason":"invalid_sparse_timeline"}
	if rows.size()<1 or rows.size()>4:return {"ok":false,"reason":"invalid_sparse_layers"}
	var ids:Array=[];var streams:Array=[];var lead_count:=0
	for row:Dictionary in rows:
		var id:=str(row.get("id",""));var role:=str(row.get("role",""));var layer:=int(row.get("layer",-1));var cap:=float(row.get("automatic_max",-1.))
		if id not in ["background","body","motion","detail"] or ids.has(id) or row.get("source_id")!=data.get("source_id") or not is_finite(cap) or cap<0. or cap>1.:return {"ok":false,"reason":"invalid_sparse_voice"}
		if id=="background":
			if role!="background" or layer!=1 or cap!=1. or not ids.is_empty():return {"ok":false,"reason":"invalid_background"}
		elif role=="lead":
			lead_count+=1
			if layer!=3 or cap>.35:return {"ok":false,"reason":"invalid_sparse_lead"}
		elif role=="unassigned":
			if layer!=0 or cap!=0.:return {"ok":false,"reason":"unassigned_voice_enabled"}
		elif role not in ["response","motion"] or layer not in [2,4]:return {"ok":false,"reason":"invalid_sparse_role"}
		if control(row) not in ["none","enclosure","flow","craft","highland","civic"]:return {"ok":false,"reason":"invalid_sparse_control"}
		if control(row)=="civic" and (role!="response" or cap>.35):return {"ok":false,"reason":"invalid_civic_response"}
		var stream:=Wave.wave(row,frames,44100)
		if stream==null:return {"ok":false,"reason":"invalid_sparse_audio"}
		ids.append(id);streams.append(stream)
	if ids[0]!="background" or lead_count>1:return {"ok":false,"reason":"invalid_sparse_roles"}
	var synced:=AudioStreamSynchronized.new();synced.stream_count=streams.size()
	for i in range(streams.size()):synced.set_sync_stream(i,streams[i]);synced.set_sync_stream_volume(i,0. if i==0 else -INF)
	var timeline:Dictionary=Harmony.authored_timeline(data,frames)
	if timeline.is_empty():timeline=Mastering.fallback_timeline(data,frames)
	return {"ok":true,"stream":synced,"ids":ids,"fallback":false,"manifest":data,"signature":FileAccess.get_sha256(path),"timeline":timeline}
static func initial(packet:Dictionary,id:String)->float:
	return (1. if id=="background" else 0.) if packet.manifest.schema==SCHEMA else (1. if id=="core" else .35)
static func live_mode(host:Node)->bool:
	return host.active and host.prepared.manifest.schema==SCHEMA and not host.has_meta("candidate_record_owner")
static func compatible_preferences(host:Node,prefs:Dictionary)->bool:
	if prefs==host.preferences:return true
	if not live_mode(host) or prefs.size()!=host.preferences.size():return false
	# The first switch to fixed writes the default style into a previously empty field.
	var style:String=prefs.get("style","")
	var opened_style:String=host.preferences.get("style","")
	var default_styles:=["","pastoral_breeze"]
	var same_style:=style==opened_style or (style in default_styles and opened_style in default_styles)
	return same_style and prefs.get("seed")==host.preferences.get("seed")
static func control(row:Dictionary)->String:
	return str(row.get("control","enclosure" if row.id=="body" else "flow" if row.id=="motion" else "craft"))
static func context(host:Node,row:Dictionary)->Dictionary:
	var name:=control(row)
	if name=="enclosure":return host.envelope_state
	if name=="highland":return host.contour_state
	if name in ["flow","craft","civic"]:
		return {"value":host.expression.get(name,0.)} if host.manual_expression else host.color_states.get(name,{})
	return {}
static func default_dynamics()->Dictionary:
	return {
		"stage":1,"stage_title":"河湾初舍","empty":true,"social_warmth":0.,"local_social_warmth":0.,"acoustic_weight":1.,"biome_id":"","access_factor":1.,"strained_large":0,"night_mode":"day",
		"background":1.,"detail_headroom":1.0,
		"floor":{"body":0.,"motion":0.,"detail":0.},
		"scale":{"body":1.,"motion":1.,"detail":1.},
	}
static func _extract_point_xz(item:Variant)->Variant:
	if not item is Dictionary:return null
	var c:Variant=item.get("center",item.get("at",null))
	if c is Vector2:return c
	if c is Array and c.size()>=2:return Vector2(float(c[0]),float(c[1]))
	if c is Vector3:return Vector2(c.x,c.z)
	return null
static func _local_social_proximity(focus_xz:Vector2,social:Dictionary,life_source:Node)->float:
	var local_warmth:=0.0
	var spots:Array=[]
	var vz:Variant=social.get("vitality_zones",[])
	if vz is Array:
		for item in vz:spots.append({"item":item,"w":0.55})
	var hs:Variant=social.get("hotspots",[])
	if hs is Array:
		for item in hs:spots.append({"item":item,"w":0.38})
	if spots.is_empty() and is_instance_valid(life_source):
		var live_social:Variant=life_source.get("social")
		if live_social!=null:
			var live_vz:Variant=live_social.get("vitality_zones")
			if live_vz is Array:
				for item in live_vz:spots.append({"item":item,"w":0.55})
			var live_hs:Variant=live_social.get("hotspots")
			if live_hs is Array:
				for item in live_hs:spots.append({"item":item,"w":0.38})
	for entry:Dictionary in spots:
		var pt:Variant=_extract_point_xz(entry.item)
		if pt==null:continue
		var dist:float=focus_xz.distance_to(pt)
		var prox:float=1.0-smoothstep(4.0,22.0,dist)
		if prox>0.0:
			var kind_mult:float=1.25 if str(entry.item.get("kind",""))=="ensemble" else 1.0
			local_warmth=clampf(local_warmth+prox*float(entry.w)*kind_mult,0.0,1.0)
	return local_warmth
static func evaluate_city_dynamics(host:Node)->Dictionary:
	if host==null or host.get("music")==null or host.music._pluck_city==null:return default_dynamics()
	var city:RefCounted=host.music._pluck_city
	if city.houses.is_empty() and city.placed_landmarks.is_empty():return default_dynamics()
	var net:RefCounted=host.music.life_source._network if is_instance_valid(host.music.life_source) else null
	var social:Dictionary=city.get_meta("citizen_social_summary",{})
	var report:Dictionary=CityStages.evaluate_city(city,net,social)
	var stage:int=clampi(int(report.get("stage",1)),1,5)
	var has_bridge:bool=bool(report.get("has_bridge",false))
	var has_water:bool=has_bridge or not city.waters.is_empty()
	var stage_floors:Array=[
		[0.0,0.0,0.0],
		[0.08,0.04 if has_water else 0.02,0.04],
		[0.16,0.14 if has_bridge else 0.10,0.10],
		[0.24,0.24 if has_bridge else 0.18,0.18],
		[0.30,0.30 if has_bridge else 0.24,0.24],
	]
	var stage_scales:Array=[
		[1.0,1.0,0.92],
		[1.05,1.05,1.00],
		[1.12,1.10,1.08],
		[1.18,1.18,1.16],
		[1.24,1.22,1.24],
	]
	var fl_row:Array=stage_floors[stage-1];var sc_row:Array=stage_scales[stage-1]
	var body_floor:float=float(fl_row[0]);var motion_floor:float=float(fl_row[1]);var detail_floor:float=float(fl_row[2])
	var body_scale:float=float(sc_row[0]);var motion_scale:float=float(sc_row[1]);var detail_scale:float=float(sc_row[2])
	# Building acoustic_weight from CityStages gently deepens chamber resonance for manors & grand halls.
	var acoustic_weight:float=float(report.get("acoustic_weight",0.0))
	if acoustic_weight<=0.0 and not city.houses.is_empty():
		var sum_ac:=0.0
		for h:Dictionary in city.houses:
			var sc:Dictionary=CityStages.evaluate_building_scale(city,str(h.id),net)
			sum_ac+=float(sc.get("acoustic_weight",1.0))
		acoustic_weight=sum_ac/float(city.houses.size())
	acoustic_weight=clampf(acoustic_weight if acoustic_weight>0.0 else 1.0,1.0,1.55)
	var acoustic_lift:=clampf((acoustic_weight-1.0)/0.55,0.0,1.0)
	body_scale*=1.0+acoustic_lift*0.08;detail_scale*=1.0+acoustic_lift*0.08
	body_floor+=acoustic_lift*0.04
	# Map/Biome awareness: subtly shape body/motion/detail balance per biome.
	var biome_id:String=str(city.biome_seed.get("id","")) if city.biome_seed is Dictionary else ""
	match biome_id:
		"sunny_banks":
			body_scale*=1.02;motion_scale*=1.03
		"terraced_peaks":
			body_scale*=0.96;motion_scale*=1.08;detail_scale*=1.06
		"misty_archipelago":
			body_scale*=0.98;motion_scale*=1.14;detail_scale*=1.04;motion_floor+=0.04
		"autumn_gorge":
			body_scale*=1.10;motion_scale*=0.96;detail_scale*=1.05;body_floor+=0.03
		"sylvan_sanctuary":
			body_scale*=1.06;motion_scale*=0.98;detail_scale*=1.08;body_floor+=0.02;detail_floor+=0.03
		"coastal_bay":
			body_scale*=0.97;motion_scale*=1.14;detail_scale*=1.03;motion_floor+=0.04
		"starlight_nocturne":
			body_scale*=1.06;motion_scale*=0.90;detail_scale*=1.05
		"daily_resonance":
			var prof:Dictionary=city.Biomes.profile(city.biome_seed)
			if bool(prof.get("islands",false)):motion_scale*=1.08;motion_floor+=0.02
			if bool(prof.get("forest",false)):body_scale*=1.05;detail_scale*=1.05
			if bool(prof.get("terraces",false)):detail_scale*=1.05
			if bool(prof.get("night",false)):motion_scale*=0.94;body_scale*=1.04
	# Citizen social warmth: global gatherings + camera-local ensemble/hotspot bloom.
	var tracked:int=int(social.get("tracked_citizens",0))
	var conv:int=int(social.get("conversations",0))
	var ens:int=int(social.get("ensembles",0))
	var zones:int=int(social.get("active_vitality_zones",0))
	var social_warmth:=0.0
	if tracked>0 or conv>0 or ens>0 or zones>0:
		var insp_lift:=clampf((float(social.get("avg_inspiration",0.34))-0.34)/0.42,0.0,1.0)
		var mood_lift:=clampf((float(social.get("avg_mood",0.56))-0.56)/0.34,0.0,1.0)
		var activity_lift:=clampf(float(zones)*0.35+float(mini(ens,4))*0.12+float(mini(conv,12))*0.025,0.0,1.0)
		social_warmth=clampf(insp_lift*0.45+activity_lift*0.40+mood_lift*0.15,0.0,1.0)
	var focus_xz:Vector2=host.music._listener_focus if host.music.get("_listener_focus") is Vector2 else Vector2.ZERO
	var local_social_warmth:=_local_social_proximity(focus_xz,social,host.music.life_source)
	detail_floor+=social_warmth*0.32+local_social_warmth*0.14
	detail_scale+=social_warmth*0.22+local_social_warmth*0.12
	body_floor+=social_warmth*0.10+local_social_warmth*0.08
	body_scale+=local_social_warmth*0.08
	motion_floor+=social_warmth*0.06
	# Strained large-building doors or disconnected streets gently hush upper layers until opened up.
	var large:int=int(report.get("large_houses",0));var strained:int=int(report.get("strained_large_houses",0))
	var strain_pen:float=clampf(float(strained)/float(large)*0.26,0.0,0.26) if large>0 else 0.0
	var conn_ratio:float=float(report.get("connectivity_ratio",1.0))
	var disc_pen:float=clampf((0.80-conn_ratio)*0.25,0.0,0.18) if (int(report.get("houses",0))>=4 and not city.roads.is_empty() and conn_ratio<0.80) else 0.0
	var access_factor:=clampf(1.0-strain_pen-disc_pen,0.66,1.0)
	body_scale*=lerpf(1.0,access_factor,0.45)
	motion_scale*=access_factor;motion_floor*=access_factor
	detail_scale*=lerpf(1.0,access_factor,0.85);detail_floor*=lerpf(1.0,access_factor,0.85)
	# Time-of-day, atmosphere & microclimate warmth curves.
	var is_night:bool=bool(host.music.get("night"))
	var parent_demo:Node=host.music.get_parent()
	var preset:String=str(parent_demo.get_meta("atmosphere_preset","")) if (parent_demo!=null and parent_demo.has_meta("atmosphere_preset")) else str(host.music.get_meta("atmosphere_preset",""))
	var fl_node:Node=parent_demo.get_meta("festival_lanterns") if (parent_demo!=null and parent_demo.has_meta("festival_lanterns")) else null
	var lanterns_on:bool=fl_node!=null and bool(fl_node.get("active"))
	var light_phase:int=int(parent_demo.get("light_phase")) if (parent_demo!=null and parent_demo.get("light_phase")!=null) else (int(host.music.get_meta("light_phase",2 if is_night else 0)))
	var weather:String=str(city.microclimate)
	var deep_night:bool=preset=="deep_midnight"
	var warm_star:bool=preset=="warm_starlight" or (not deep_night and (is_night or light_phase>=2) and weather=="starlight_fireflies")
	var bg_target:=1.0
	var night_mode:="day"
	if weather=="sun_shower":
		body_scale*=1.06;body_floor+=0.02
		motion_scale*=0.92;detail_scale*=1.05
	if deep_night:
		night_mode="deep_midnight"
		bg_target=0.88
		var n_body:=0.86;var n_motion:=0.62
		var n_detail:=0.72 if lanterns_on else 0.58
		body_scale*=n_body;body_floor*=n_body
		motion_scale*=n_motion;motion_floor*=n_motion
		detail_scale*=n_detail;detail_floor*=n_detail
	elif warm_star:
		night_mode="warm_starlight"
		bg_target=0.95
		var s_body:=0.96;var s_motion:=0.80
		var s_detail:=0.92 if lanterns_on else 0.90
		body_scale*=s_body;body_floor*=s_body
		motion_scale*=s_motion;motion_floor*=s_motion
		detail_scale*=s_detail;detail_floor*=s_detail
	elif is_night or light_phase>=2:
		night_mode="night"
		bg_target=0.94
		var n_body2:=0.94;var n_motion2:=0.78
		var n_detail2:=0.88 if lanterns_on else 0.76
		body_scale*=n_body2;body_floor*=n_body2
		motion_scale*=n_motion2;motion_floor*=n_motion2
		detail_scale*=n_detail2;detail_floor*=n_detail2
	elif light_phase==1:
		night_mode="dusk"
		body_scale*=1.10;body_floor=body_floor*1.10+0.03
		motion_scale*=0.95;detail_scale*=1.04
	var manifest:Dictionary=host.prepared.get("manifest",{}) if host.get("prepared") is Dictionary else {}
	var detail_headroom:float=Mastering.detail_headroom_cap(manifest,stage)
	return {
		"stage":stage,"stage_title":str(report.get("title","河湾初舍")),"empty":false,
		"social_warmth":snappedf(social_warmth,0.001),"local_social_warmth":snappedf(local_social_warmth,0.001),
		"acoustic_weight":snappedf(acoustic_weight,0.01),"biome_id":biome_id,
		"access_factor":snappedf(access_factor,0.001),"strained_large":strained,"night_mode":night_mode,
		"background":bg_target,"detail_headroom":snappedf(detail_headroom,0.001),
		"floor":{"body":clampf(body_floor,0.0,0.55),"motion":clampf(motion_floor,0.0,0.55),"detail":clampf(detail_floor,0.0,0.60)},
		"scale":{"body":body_scale,"motion":motion_scale,"detail":detail_scale},
	}
static func step(host:Node,mix_delta:float,quiet:bool=false)->void:
	var target:=Vector2.ZERO
	if quiet or host.audition_mix==1:target.x=1.
	elif host.audition_mix==2:target.y=1.
	host.audition_weights=host.audition_weights.move_toward(target,mix_delta/.65)
	var weights:Vector2=host.audition_weights
	var spatial_weight:=1.-weights.x-weights.y
	var dyn:Dictionary=host.city_dynamics if host.get("city_dynamics") is Dictionary and not host.city_dynamics.is_empty() else evaluate_city_dynamics(host)
	var smooth:Dictionary=host.dynamics_smooth if host.get("dynamics_smooth") is Dictionary and not host.dynamics_smooth.is_empty() else default_dynamics()
	var step_rate:=maxf(mix_delta,0.0)/2.4
	smooth.background=move_toward(float(smooth.get("background",1.0)),float(dyn.get("background",1.0)),step_rate)
	smooth.detail_headroom=move_toward(float(smooth.get("detail_headroom",1.0)),float(dyn.get("detail_headroom",1.0)),step_rate)
	for voice:String in ["body","motion","detail"]:
		smooth.floor[voice]=move_toward(float(smooth.floor.get(voice,0.0)),float(dyn.floor.get(voice,0.0)),step_rate)
		smooth.scale[voice]=move_toward(float(smooth.scale.get(voice,1.0)),float(dyn.scale.get(voice,1.0)),step_rate)
	if host.get("dynamics_smooth") is Dictionary:host.dynamics_smooth=smooth
	for row:Dictionary in host.prepared.manifest.layers:
		var id:String=row.id
		if id=="background":
			host.values[id]=1. if host.manual_expression else clampf(lerpf(1.,float(smooth.background),spatial_weight),0.75,1.)
			continue
		var influence:float=float(context(host,row).get("value",0.))
		if not host.manual_expression:
			influence=clampf(influence*float(smooth.scale.get(id,1.0))+float(smooth.floor.get(id,0.0)),0.,1.)
			if id=="detail":
				influence=minf(influence,float(smooth.get("detail_headroom",1.0)))
		host.values[id]=float(row.automatic_max)*clampf(influence*spatial_weight+weights.y,0.,1.)
