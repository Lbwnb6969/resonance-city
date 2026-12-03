extends RefCounted
## Immutable bridges share the road profile used by geometry and journeys.
const GRADE := 0.18

static func era_signature(city: RefCounted) -> Array:
	var enabled := false
	for district: Dictionary in city.districts:
		if str(district.get("era_theme","pastoral")) in ["renaissance","clockwork","modern_eco"]: enabled=true;break
	if not enabled: return []
	var result: Array=[]
	for district: Dictionary in city.districts: result.append([district.points,district.width,district.get("era_theme","pastoral")])
	return result

static func apply(city: RefCounted,road: Dictionary,samples: Array,stones: Array,doors: Array,junctions: Array) -> Array:
	var result: Array=[]
	var cursor := 0
	while cursor<samples.size():
		if not samples[cursor].bridge: cursor+=1;continue
		var first := cursor
		while cursor+1<samples.size() and samples[cursor+1].bridge: cursor+=1
		var last := cursor
		cursor+=1
		if first==0 or last==samples.size()-1: continue
		var low: float=samples[first].distance
		var high: float=samples[last].distance
		if high-low<0.8: continue
		var middle: Vector2=_point(samples,(low+high)*.5).at
		var era: String=str(city.district_at(middle).get("era_theme","pastoral"))
		var truss := era=="clockwork"
		var modern := era=="modern_eco"
		var classical := str(road.get("style","path")) in ["promenade","avenue","tram","brick","fanstone"] or era in ["renaissance","clockwork","modern_eco"]
		if not classical: continue
		var stepping := false
		for run: Dictionary in stones:
			if float(run.start)<=high and float(run.end)>=low: stepping=true;break
		if stepping: continue
		var base := maxf(float(samples[first].y),float(samples[last].y))
		var deck := base if truss else maxf(base,-.16+minf(1.15,(high-low)*.42))
		# An existing doorstep or crossing is a hard elevation constraint.
		# Short approaches retain a low elliptical arch rather than moving doors.
		for door: Dictionary in doors:
			var gap := maxf(low-float(door.distance),float(door.distance)-high)
			deck=minf(deck,maxf(base,float(door.y)+maxf(0.0,gap-.65)*GRADE))
		for junction: Dictionary in junctions:
			var gap := INF
			for index in range(first,last+1): gap=minf(gap,Vector2(samples[index].xz).distance_to(junction.at))
			deck=minf(deck,maxf(base,float(junction.y)+maxf(0.0,gap-float(junction.radius)-.5)*GRADE))
		var run: Dictionary={"id":str(road.id)+("/truss/" if truss else "/modern_arch/" if modern else "/double_arch/")+str(first),"start":low,"end":high,"deck_y":deck,"width":float(road.width),"arch_count":1 if truss or modern else 2,"samples":samples}
		if truss:run.family="clockwork_truss"
		if modern:run.family="modern_single_arch"
		result.append(run)
	# Resolve every deck from the original profile before applying approaches.
	# A neighbouring bridge's ramp must not slope through another flat deck
	# while its arch/truss and collision still use that run's deck_y.
	for sample: Dictionary in samples:
		var height: float=sample.y
		for run: Dictionary in result:
			var gap := maxf(float(run.start)-float(sample.distance),float(sample.distance)-float(run.end))
			if gap<=0.0:
				height=float(run.deck_y)
				break
			height=maxf(height,float(run.deck_y)-gap*GRADE)
		sample.y=height
	return result

static func pastoral_runs(profile: Dictionary) -> Array:
	var samples: Array = profile.get("samples", [])
	if samples.size() < 3: return []
	var covered: Array = profile.get("bridge_runs", []) + profile.get("stepping_runs", [])
	var result: Array = []
	var cursor := 0
	while cursor < samples.size():
		if not bool(samples[cursor].get("bridge", false)): cursor += 1; continue
		var first := cursor
		while cursor + 1 < samples.size() and bool(samples[cursor + 1].get("bridge", false)): cursor += 1
		var last := cursor
		cursor += 1
		if first == 0 or last == samples.size() - 1: continue
		var low := float(samples[first].distance)
		var high := float(samples[last].distance)
		if high - low < 0.8: continue
		var skip := false
		for span: Dictionary in covered:
			var s0 := float(span.get("start", 0.0))
			var s1 := float(span.get("end", span.get("finish", 0.0)))
			if s0 <= high and s1 >= low: skip = true; break
		if skip: continue
		var deck := maxf(float(samples[first].y), float(samples[last].y))
		for idx in range(first, last + 1): deck = maxf(deck, float(samples[idx].y))
		result.append({
			"id": str(profile.get("id", "road")) + "/pastoral_timber/" + str(first),
			"family": "pastoral_timber",
			"start": low,
			"end": high,
			"deck_y": deck,
			"width": float(profile.get("width", 1.25)),
			"arch_count": 0,
			"samples": samples,
		})
	return result

static func _point(samples: Array,arc: float) -> Dictionary:
	var n := samples.size()
	if n < 2:
		return {"at": samples[0].xz if n == 1 else Vector2.ZERO, "tangent": Vector2.RIGHT}
	var lo := 0
	var hi := n - 2
	if arc > float(samples[n - 1].distance):
		return {"at": samples[-1].xz, "tangent": (Vector2(samples[-1].xz) - Vector2(samples[-2].xz)).normalized()}
	while lo < hi:
		var mid := (lo + hi) >> 1
		if arc > float(samples[mid + 1].distance):
			lo = mid + 1
		else:
			hi = mid
	var a: Vector2 = samples[lo].xz
	var b: Vector2 = samples[lo + 1].xz
	var d0 := float(samples[lo].distance)
	var d1 := float(samples[lo + 1].distance)
	var ratio := clampf((arc - d0) / maxf(0.000001, d1 - d0), 0.0, 1.0)
	return {"at": a.lerp(b, ratio), "tangent": (b - a).normalized()}
