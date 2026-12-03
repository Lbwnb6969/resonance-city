extends RefCounted
## Read-only free-city guidance; historical business status remains classic-only.
const Zones=preload("res://scripts/world/city_creation_functional_zones.gd")
const Description=preload("res://scripts/ui/city_creation_space_description.gd")
const GuidedProgression=preload("res://scripts/world/city_creation_guided_progression.gd")
const CityStages=preload("res://scripts/world/city_creation_city_stages.gd")
static func inspector(city:RefCounted,id:String)->Dictionary:
	var result:={"text":"","action":"","tool":-1,"target":id,"command":""}
	var report:Dictionary=city.functional_zones()
	if not report.houses.has(id):return result
	if not report.network_ready:
		result.text="道路正在更新，空间连接即将刷新。";return result
	var house:Dictionary=report.houses[id];var names:PackedStringArray=[]
	for kind:String in house.kinds:names.append(Zones.NAMES[kind])
	result.text=" / ".join(names)
	var spaces:Array=report.spaces.filter(func(space):return id in space.members)
	var ranks:={"trait":0,"cluster":1,"district":2}
	spaces.sort_custom(func(a,b):return ranks[a.stage]>ranks[b.stage])
	var descriptions:PackedStringArray=[]
	for space:Dictionary in spaces:
		var line:String=Description.STAGES[space.stage]+" · "+Description.detail(space,report.network_ready)
		if not line in descriptions:descriptions.append(line)
	if not descriptions.is_empty():result.text="\n".join(descriptions)
	if not house.connected:
		result.text+=" · 门前尚未接路。";result.action="到门前接路";result.tool=2;return result
	result.text+=" · 门前已接路。"
	result.action="看城市总谱";result.command="spatial_ledger"
	return result
static func hint(city:RefCounted,network:RefCounted=null)->Dictionary:
	if GuidedProgression.is_enabled(city):
		return {"stage":"wander","text":GuidedProgression.opening_guidance_text(city,network)}
	var social:Dictionary=city.get_meta("citizen_social_summary",{})
	var report:Dictionary=CityStages.evaluate_city(city,network,social)
	if not str(report.get("burden_note","")).is_empty():
		return {"stage":"wander","text":GuidedProgression.opening_guidance_text(city,network)}
	if city.houses.is_empty() and city.roads.is_empty():
		return {"stage":"wander","text":"点地落下一座小屋，或沿河轻绘小路 · F1 翻阅手札"}
	if city.houses.size()<=2 and city.roads.is_empty():
		return {"stage":"wander","text":"靠屋自动吸附加建 · 切「修路」为门前铺条小路"}
	return {"stage":"wander","text":"按 L 观总谱与伴奏 · 按 B 坐长椅听城 · 按 U 纯净赏景"}
static func apply(guide:Control)->void:
	guide.bubble.hide()
	for child:Node in guide.markers.get_children():guide.markers.remove_child(child);child.queue_free()
	guide.banner.text=""
	if guide.demo.state.creative_settings.guidance:
		var net:RefCounted=guide.demo.life._network if guide.demo.life!=null else null
		var step:=hint(guide.demo.state,net);guide.stage=step.stage;guide.banner.text=step.text
	if guide.demo.tactile_dock!=null:guide.demo.tactile_dock.refresh()
