extends RefCounted
## City policy3: depth-scaled cut shoulders; one envelope instead of repeated cuts.
const VERSION:=3
const SCHEMA:=47
static func protect(city:RefCounted,rows:Array)->Array:
	if city.terrain_policy!=VERSION:return rows
	city._prepare_raw_height()
	var terrain: RefCounted = city._ground_terrain
	for row:Dictionary in rows:
		if not row.get("cut_only",false):continue
		var a: Vector2 = row.a
		var b: Vector2 = row.b
		var side:Vector2=(b-a).normalized().orthogonal()
		var offset:Vector2=side*(float(row.radius)+.65)
		var high:float=float(row.target_y)
		var mid:Vector2=(a+b)*.5
		high=maxf(high,terrain.raw_height_at(a-offset))
		high=maxf(high,terrain.raw_height_at(a+offset))
		high=maxf(high,terrain.raw_height_at(mid-offset))
		high=maxf(high,terrain.raw_height_at(mid+offset))
		high=maxf(high,terrain.raw_height_at(b-offset))
		high=maxf(high,terrain.raw_height_at(b+offset))
		row.transition=maxf(.65,(high-float(row.target_y))*1.5)
		row.natural_cut=true
	return rows
static func height(at:Vector2,base:float,rows:Array,influence:Callable)->float:
	var hard:=0.
	for row:Dictionary in rows:
		if not row.get("cut_only",false) and float(row.get("priority",1.))>=3.:hard=maxf(hard,float(influence.call(at,row)))
	var result:=base
	for row:Dictionary in rows:
		if not row.get("natural_cut",false):continue
		var weight:float=float(influence.call(at,row))*(1.-hard)
		result=minf(result,lerpf(base,minf(base,float(row.target_y)),weight))
	return result
