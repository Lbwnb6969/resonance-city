extends RefCounted
## Wall-supported volumes: no ground furniture, no authored role changes.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const Zones=preload("res://scripts/world/city_creation_functional_zones.gd")
const SpatialChunks=preload("res://scripts/world/city_creation_spatial_chunks.gd")
const WIDTH:=1.62
const DEPTH:=1.10
const LOW:=1.38
const HIGH:=1.63
const SUPPORT_LOW:=1.32
const SUPPORT_HIGH:=1.66
static func prepare(city:RefCounted)->Dictionary:
	if not city.CreationPolicy.is_free(city) or not city.creative_settings.presentation.automatic_decoration:return {}
	var key := [city.revision, city._wish_epoch]
	var cached: Dictionary = city.get_meta("market_frontages_cache", {})
	if cached.get("key", []) == key: return cached.value
	var result:Dictionary={}
	var accepted:Array=[]
	var houses:Array=city.houses.duplicate();houses.sort_custom(func(a,b):return str(a.id)<str(b.id))
	for house:Dictionary in houses:
		var id:String=house.id
		if house.has("signature") or house.role not in ["residential","bakery","garden_cafe"] or not Zones.waterfront_house(city,house):continue
		var rows:Array=[]
		for entry:Dictionary in city.house_entrances(id):
			if entry.get("passage",false):continue
			var normal:Vector2=Frame.normal(entry);var base:float=house.get("base_y",0.)
			var road_id:=_road(city,entry)
			if road_id.is_empty():continue
			var row:Dictionary={"house_id":id,"cell_id":str(entry.cell_id),"road_id":road_id,"wall":entry.wall_at,"normal":normal,"base_y":base,"yaw":atan2(normal.x,normal.y)}
			if house.role=="garden_cafe":row["cafe_cloth"]=true
			row.footprint={"center":Vector2(entry.wall_at)+normal*DEPTH*.5,"half":Vector2(WIDTH*.5,DEPTH*.5),"angle":row.yaw}
			if not clear(city,row,accepted):continue
			rows.append(row);accepted.append(row)
		if not rows.is_empty():result[id]=rows
	city.set_meta("market_frontages_cache", {"key": key, "value": result})
	return result
static func _road(city:RefCounted,entry:Dictionary)->String:
	if entry.active:return str(entry.road_id)
	var eb := Rect2(Vector2(entry.at), Vector2.ZERO).grow(3.0)
	for road:Dictionary in SpatialChunks.query_roads(city, eb):
		for i in range(1,road.points.size()):
			var a:=Vector2(road.points[i-1][0],road.points[i-1][1]);var b:=Vector2(road.points[i][0],road.points[i][1])
			var nearest:=Geometry2D.get_closest_point_to_segment(entry.at,a,b)
			if nearest.distance_to(entry.at)<=float(road.width)*.5+.35 and (nearest-Vector2(entry.wall_at)).dot(Frame.normal(entry))>.1:return str(road.id)
	return ""
static func clear(city:RefCounted,row:Dictionary,accepted:Array=[])->bool:
	var fp:Dictionary=row.footprint;var low:float=row.base_y+SUPPORT_LOW;var high:float=row.base_y+SUPPORT_HIGH
	for at:Vector2 in Frame.corners(fp):
		if not city.WORLD_RECT.has_point(at):return false
	for other:Dictionary in accepted:
		if other.base_y+SUPPORT_HIGH>low and other.base_y+SUPPORT_LOW<high and Frame.boxes_overlap(fp,other.footprint):return false
	for landmark:Dictionary in city.placed_landmarks:
		if Frame.boxes_overlap(fp,city.PlacedLandmarks.footprint(landmark,.1)):return false
	for house:Dictionary in SpatialChunks.query_houses(city, Frame.bounds(fp).grow(0.1)):
		for cell:Dictionary in house.cells:
			if house.id==row.house_id and str(cell.id)==row.cell_id:continue
			var bottom:float=float(house.get("base_y",0.))+int(cell.level)*1.7
			if bottom>=high or bottom+1.7<=low:continue
			if Frame.boxes_overlap(fp,Frame.footprint(house,cell,.04)):return false
	for plant:Dictionary in city.plants:
		if plant.kind in ["olive","cypress"] and city.vegetation_visible(plant) and Frame.distance(fp,Vector2(plant.position[0],plant.position[1]))<.70:return false
	for at:Vector2 in Frame.corners(fp):
		if low-city.street_height(at)<.95:return false
	for x in range(5):
		for z in range(4):
			var at:Vector2=Frame.sample(fp,Vector2(x/4.,z/3.))
			if not city.WORLD_RECT.has_point(at) or low-city.street_height(at)<.95:return false
	return true
