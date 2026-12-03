extends RefCounted
## Runtime activity and terrain contour are read-only inputs, never service eligibility.
const Arcade=preload("res://scripts/world/city_creation_arcade_plan.gd")
static func architecture(city:RefCounted,house:Dictionary)->bool:
	return not Arcade.for_house(city,house).is_empty()
static func quantile(rows:Array,percent:float)->float:
	var sum:=0.
	for row:Dictionary in rows:
		sum+=float(row.weight)
		if sum>=percent:return float(row.y)
	return float(rows[-1].y) if not rows.is_empty() else 0.
static func contour(records:Dictionary,weights:Dictionary)->Dictionary:
	var rows:Array=[];var ids:Array=[]
	var budget:=0.
	for id:String in weights:
		var weight:=float(weights[id])
		if weight<=0.:continue
		budget+=weight
		rows.append({"y":records[id].base_y,"weight":weight});ids.append(id)
	rows.sort_custom(func(a,b):return a.y<b.y)
	var span:=quantile(rows,budget*.9)-quantile(rows,budget*.1);ids.sort()
	return {"value":clampf((span-.8)/2.4,0.,1.)*minf(1.,budget),"span_m":span,"source_ids":ids}
static func activity(music:Node,weights:Dictionary)->Dictionary:
	var result:={"value":0.,"source_ids":[],"contributions":[]};var demo:=music.get_parent()
	var life:Node=demo.get("life")
	if life==null or life.state!=music._pluck_city:return result
	var contributions:Dictionary={}
	for r:Dictionary in life.residents:
		var visit:Dictionary=r.get("cafe_visit",{})
		if visit.get("phase","")!="seated" or not r.node.visible:continue
		if life.view_camera!=null and not life.view_camera.is_position_in_frustum(r.node.global_position+Vector3.UP*.35):continue
		var id:=str(visit.get("cafe_id",""))
		if float(weights.get(id, 0.)) <= 0.: continue
		contributions[id]=true
	for id:String in contributions:
		var weight := float(weights[id])
		result.value += weight
		result.source_ids.append(id)
		result.contributions.append({"source_ids":[id], "value":weight})
	result.source_ids.sort();return result
static func merge_activity(facts:Dictionary,activity:Dictionary)->Dictionary:
	var result:=facts.duplicate(true);result.craft=clampf(float(facts.craft)+.35*float(activity.value),0.,1.)
	for id:String in activity.source_ids:
		if not result.craft_sources.has(id):result.craft_sources.append(id)
	if result.has("craft_contributions"):
		for part: Dictionary in activity.get("contributions", []):
			result.craft_contributions.append({"source_ids":part.source_ids, "value":.35 * float(part.value)})
	result.craft_sources.sort();result.visible_activity=activity;return result
