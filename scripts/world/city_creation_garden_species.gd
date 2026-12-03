extends RefCounted
const IDS := ["olive","cypress","shrub","golden_tree","pink_flower","white_flower","yellow_flower","weeping_willow"]
const NAMES := ["橄榄树","地中海柏","低矮灌木","金叶落叶树","粉色花丛","白色花丛","金黄花丛","亲水垂柳"]
static func flower(kind:String)->bool:return kind.ends_with("_flower")
static func clearance(kind:String,scale_value:float)->float:
	return scale_value*(.18 if flower(kind) else .42 if kind=="shrub" else .95 if kind=="weeping_willow" else .72)
static func road_blocks(city:RefCounted,at:Vector2,radius:float,road:Dictionary)->bool:
	for index:int in range(1,road.points.size()):
		var a:=Vector2(road.points[index-1][0],road.points[index-1][1])
		var b:=Vector2(road.points[index][0],road.points[index][1])
		if city._distance_to_segment(at,a,b)<=float(road.width)*.5+.45+radius:return true
	return false
