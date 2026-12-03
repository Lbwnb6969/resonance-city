extends RefCounted
## Final protected terrain, real road treads, and small furniture support only.
const SUPPORT_TOLERANCE:=.035
const MAX_GRADE:=.45
const Boathouse=preload("res://scripts/world/city_creation_boathouse_plan.gd")
const TeaDeck=preload("res://scripts/world/city_creation_tea_deck_plan.gd")
static func enabled(city)->bool:return city.TerrainPolicy.enabled(city)
static func stamp(city)->Array:
	if not enabled(city):return []
	city.prepare_ground_height()
	return [city.terrain_policy,city._ground_terrain.generation]
static func support(city,at:Vector2,radius:float)->Dictionary:
	var boat:Dictionary=Boathouse.floor_support(city,at,radius)
	if not boat.is_empty():return boat
	var deck:Dictionary=TeaDeck.floor_support(city,at,radius)
	if not deck.is_empty():return deck
	var low:=INF;var high:=-INF
	var points:Array[Vector2]=[at]
	for index in range(12):points.append(at+Vector2.from_angle(index*TAU/12.)*radius)
	for p:Vector2 in points:
		if city.water_clearance(p)<=.05:return {}
		var height:float=city.ground_height(p);low=minf(low,height);high=maxf(high,height)
	return {"base_y":high-.08} if high-low<=SUPPORT_TOLERANCE else {}
static func fit(city,plan:Dictionary)->bool:
	var supports:Array[Vector2]=[plan.center];supports.append_array(plan.seats)
	var low:=INF;var high:=-INF
	for index in range(supports.size()):
		var result:=support(city,supports[index],.43 if index==0 else .25)
		if result.is_empty():return false
		low=minf(low,result.base_y);high=maxf(high,result.base_y)
	if high-low>SUPPORT_TOLERANCE:return false
	plan.base_y=high
	return true
static func walkable(city,a:Vector2,b:Vector2,structural:bool=false)->bool:
	var policy_on:=enabled(city)
	if not policy_on and not structural:return true
	var steps:=ceili(a.distance_to(b)/.12)
	if steps<=0:return true
	if city._ground_revision!=city.revision:city.prepare_ground_height()
	if city._street_marker_revision!=city.revision:city._street_markers=city.Roundabouts.all(city.roads);city._street_marker_revision=city.revision
	var has_boat:=not Boathouse.all(city).is_empty()
	var has_deck:=not TeaDeck.all(city).is_empty()
	var fast_path:bool=policy_on and not has_boat and not has_deck and city._street_markers.is_empty()
	var road_heights=city._road_heights
	var ground=city._ground_terrain
	var previous:Vector2=a
	var old:float
	if fast_path:
		var ry0:float=road_heights.height_at(a,NAN)
		old=ry0 if not is_nan(ry0) else ground.height_at(a)+.075
	else:
		old=city.street_height(a)
	for step in range(1,steps+1):
		var at:Vector2=a.move_toward(b,step*.12)
		var height:float
		if fast_path:
			var ry:float=road_heights.height_at(at,NAN)
			height=ry if not is_nan(ry) else ground.height_at(at)+.075
		else:
			height=city.street_height(at)
		var rise:=absf(height-old)
		if rise>previous.distance_to(at)*MAX_GRADE+.00001:
			var board_step:bool=false
			if has_deck:board_step=not is_nan(TeaDeck.height(city,at)) or not is_nan(TeaDeck.height(city,previous))
			if not board_step and has_boat:board_step=not is_nan(Boathouse.height(city,at)) or not is_nan(Boathouse.height(city,previous))
			if rise>.13 or (not board_step and (is_nan(road_heights.height_at(at,NAN)) or is_nan(road_heights.height_at(previous,NAN)))):return false
		previous=at;old=height
	return true
static func decorate(city,extras:Dictionary,base:float)->Dictionary:
	var result:Dictionary={}
	if not enabled(city):return result
	for name:String in extras:
		var footprint:=support(city,extras[name],.35)
		if not footprint.is_empty():result[name]=float(footprint.base_y)-base
	return result
