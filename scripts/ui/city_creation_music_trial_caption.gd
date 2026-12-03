extends RefCounted
const Safe=preload("res://scripts/ui/city_creation_life_capsules.gd")
const Sparse=preload("res://scripts/audio/city_creation_sparse_music_bundle.gd")
const SourceFocus=preload("res://scripts/ui/city_creation_music_source_focus.gd")
const TITLES:={"background":"背景","core":"主曲","body":"温暖","motion":"流动","detail":"点缀"}
static func lines(music:Node)->PackedStringArray:
	var node:Node=music.get_node_or_null("GameMusicPlayer")
	if node==null:
		return PackedStringArray(["自然底景 · 音乐留白","可在上方「河湾伴奏」一键开启轻柔伴奏，或静听自然风声。"]) if preload("res://scripts/audio/city_creation_free_music_route.gd").holds(music) else PackedStringArray()
	var is_player_mode:bool=bool(node.get_meta("player_soundtrack",false))
	if node.has_meta("candidate_record_owner"):
		return PackedStringArray(["留声机回放 · 保存的同源混音",Safe.safe(str(node.recorded_mix.name)),"曲目已结束 · 静候收针" if node.ended else "已静音" if music.muted else "按保存的分层回放 · 待听评"])
	if node.sequence.breathing:
		var status:="曲尾呼吸留白 · 自然声"
		if node.sequence.failed=="no_era_candidate":status="当前场景暂无适配候选 · 保留自然声"
		elif not node.sequence.failed.is_empty():status="后续候选未准备好 · 保留自然声"
		elif node.paused:status="曲尾呼吸留白 · 已暂停"
		elif node.sequence.wait_reason()=="construction":status="曲尾呼吸留白 · 营造中，保留自然声"
		elif node.sequence.wait_reason()=="era_observation":status="曲尾呼吸留白 · 风貌观察中，保留自然声"
		return PackedStringArray(["河湾伴奏 · 曲尾留白" if is_player_mode else "隔离候选 · 技术通过 · 待听评",status])
	if not node.active:return PackedStringArray(["河湾伴奏 · 准备中" if is_player_mode else "隔离候选 · 准备中，尚未接管播放"])
	var raw_title:String=str(node.prepared.manifest.get("name","当前曲目")).get_basename()
	var display_title:String=raw_title.replace("背景分层候选","轻伴奏").replace("分层候选","伴奏").replace("背景候选","轻伴奏").replace("候选","").strip_edges() if is_player_mode else raw_title
	var result:=PackedStringArray(["[b]河湾伴奏 · 空间分轨[/b]" if is_player_mode else "[b]隔离候选 · 技术通过 · 待听评[/b]",Safe.safe(display_title),"声部随镜头与街区空间缓缓呼吸。" if is_player_mode else "当前为完整作品候选；稀疏背景方案尚待制作。"])
	if not is_player_mode and node.get_meta("background_intent_trial",false):result[2]="背景候选 · 旋律存在感与留白待听评。"
	var sparse:bool=node.prepared.manifest.schema==Sparse.SCHEMA
	if not is_player_mode and sparse:result[2]="同源背景分层候选 · 旋律存在感与分离品质待听评。"
	if not node.prepared.manifest.get("automatic_candidate",true):
		if sparse and not node.prepared.fallback:
			result[2]="手选分层 · 声部随空间变化"
		else:
			var has_vocal:bool="含人声" in str(node.prepared.manifest.get("manual_only_reason",""))
			result[2]="仅手选完整曲 · "+("用户标记含人声" if has_vocal else "保留完整场景作品")
	if music.muted:result.append("已静音 · 保持当前播放与空间观察")
	if node.paused:result.append("已暂停 · 空间观察与播放同步冻结")
	for id:String in node.prepared.ids:
		result.append(layer_line(music,node,id,sparse))
	if node.prepared.fallback:result.append("颜色层未采用 · 播放已校验完整原混音")
	return result

static func layer_line(music:Node,node:Node,id:String,sparse:bool)->String:
	var title:String=TITLES[id]
	var base:=id in ["background","core"]
	var observes:=not base
	var packet:Dictionary=node.envelope_state if id=="body" else node.color_states.get("flow" if id=="motion" else "craft",{})
	if sparse and not base:
		for row:Dictionary in node.prepared.manifest.layers:
			if row.id!=id:continue
			observes=float(row.automatic_max)>0.
			title=Safe.safe(str(row.get("label",title)))
			packet=Sparse.context(node,row)
			break
	elif id=="motion" and float(packet.get("value",0.))==0. and (node.contour_state.get("candidate",false) or float(node.contour_state.get("value",0.))>0.):
		packet=node.contour_state
	if node.paused:return title+" · 已暂停"
	if music.muted:return title+" · 已静音"
	var gain:float=float(node.values.get(id,0.))
	var state:="未发声"
	var sources:Array=[]
	if gain>0. and node.manual_expression and not base and id!="body":
		state="手动对照"
	elif gain>0. and packet.get("historical_tail",false) and not base:
		state="余韵";sources=packet.get("historical_source_ids",[])
	elif not base and observes and packet.get("candidate",false) and float(packet.get("value",0.))==0.:
		state="观察中";sources=packet.get("observing_source_ids",[])
	elif gain>0.:
		state="已混入" if base or sparse or float(packet.get("value",0.))>0. else "开放基线"
		if not base:sources=packet.get("mixed_source_ids",[])
	var weight:=" <1%" if gain>0. and gain<.01 else " %d%%"%roundi(gain*100.) if gain>0. else ""
	return title+" · "+state+weight+source_caption(music._pluck_city,sources)

static func source_caption(city:RefCounted,sources:Array)->String:
	var places:=PackedStringArray()
	var buildings:=PackedStringArray()
	for source:String in sources:
		var label:=""
		if source.begins_with("court_"):label="庭院"
		elif source.begins_with("open_court_"):label="半围合庭院"
		elif source=="river":label="河岸"
		elif source.begins_with("w") and source.substr(1).is_valid_int():
			for water:Dictionary in city.waters:
				if water.id==source:label="池塘" if water.kind=="pond" else "水渠";break
		elif source.begins_with("r") and source.substr(1).is_valid_int():
			if city.roads.any(func(road):return road.id==source):label="道路"
		elif source.begins_with("h") and source.substr(1).is_valid_int() and buildings.size()<3:
			var index:int=city._house_index(source)
			if index>=0:buildings.append(SourceFocus.link(city,source,str(city.houses[index].name)))
		elif source.begins_with("lm") and source.substr(2).is_valid_int() and buildings.size()<3:
			var landmark:Dictionary=city.PlacedLandmarks.row(city,source)
			if not landmark.is_empty():buildings.append(SourceFocus.link(city,source,str(city.PlacedLandmarks.Legacy.TITLES.get(landmark.blueprint,"独立地标"))))
		if not label.is_empty():places.append(SourceFocus.link(city,source,label))
	var labels:=places if not places.is_empty() else buildings
	return " · "+"、".join(labels) if not labels.is_empty() else ""
