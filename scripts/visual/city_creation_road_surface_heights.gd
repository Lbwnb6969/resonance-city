extends RefCounted
## Per-road immutable preparation. Cache exact queries, preserving segment ties.
const Junctions=preload("res://scripts/world/city_creation_junctions.gd")
const Bridges=preload("res://scripts/visual/city_creation_bridge.gd")
const HeightContext=preload("res://scripts/visual/city_creation_road_height_context.gd")

static func prepare(renderer,samples:Array[Vector2],vertices:Array[Vector3],width:float,bridge_spans:Array[Vector2],stone_spans:Array[Vector2])->Dictionary:
	var began:=Time.get_ticks_usec();var heights:Dictionary={};var queried:Dictionary={};var paving:Dictionary={};var paving_uv:Dictionary={}
	var segments:Array=[];var center_arc:=0.
	for i in range(samples.size()-1):
		var a: Vector2 = samples[i]; var b: Vector2 = samples[i+1]
		var ab := b - a
		var len2 := ab.length_squared()
		var seg_len := sqrt(len2)
		var tangent := ab / seg_len if seg_len > 0.0 else Vector2.ZERO
		segments.append([a, b, center_arc, Vector2(-tangent.y, tangent.x), ab, len2])
		center_arc += seg_len
	var bins:Dictionary=renderer.path_edge._bins(segments,width*.5+Junctions.EXTRA+.002)
	var ctx_key := [renderer.state.get_instance_id(), renderer.state.revision]
	var context: RefCounted
	if renderer.get_meta("_road_height_ctx_key", []) == ctx_key:
		context = renderer.get_meta("_road_height_ctx")
	else:
		context = HeightContext.new(renderer.state)
		renderer.set_meta("_road_height_ctx_key", ctx_key)
		renderer.set_meta("_road_height_ctx", context)
	var has_bridge_spans := not bridge_spans.is_empty()
	var has_stone_spans := not stone_spans.is_empty()
	for i in range(vertices.size()):
		var vx := vertices[i].x; var vz := vertices[i].z
		var at := Vector2(vx, vz)
		if heights.has(at):
			vertices[i].y = heights[at]
			continue
		var nearest := samples[0]; var distance := INF; var arc := 0.; var across := 0.
		for segment: Array in bins.get(Vector2i(floori(vx), floori(vz)), segments):
			var sa: Vector2 = segment[0]
			var ab: Vector2 = segment[4]
			var len2: float = segment[5]
			var candidate: Vector2
			if len2 <= 0.0:
				candidate = sa
			else:
				var t := clampf(((vx - sa.x) * ab.x + (vz - sa.y) * ab.y) / len2, 0.0, 1.0)
				candidate = Vector2(sa.x + ab.x * t, sa.y + ab.y * t)
			var dx := vx - candidate.x; var dz := vz - candidate.y
			var gap := dx * dx + dz * dz
			if gap < distance:
				distance = gap; nearest = candidate
				arc = float(segment[2]) + sa.distance_to(candidate)
				var n: Vector2 = segment[3]
				across = dx * n.x + dz * n.y
		if not queried.has(nearest):
			queried[nearest] = context.height_at(nearest)
		var y: float = queried[nearest]
		vertices[i].y = y
		heights[at] = y
		var bw := Bridges.paving_weight(arc, bridge_spans) if has_bridge_spans else 0.0
		var sw := Bridges.paving_weight(arc, stone_spans) if has_stone_spans else 0.0
		paving[at] = Vector2(bw, sw)
		paving_uv[at] = Vector2(arc, across)
	renderer.rebuild_stats.road_heights_ms=float(renderer.rebuild_stats.get("road_heights_ms",0.))+(Time.get_ticks_usec()-began)/1000.
	renderer.rebuild_stats.road_height_vertices=int(renderer.rebuild_stats.get("road_height_vertices",0))+heights.size()
	renderer.rebuild_stats.road_height_queries=int(renderer.rebuild_stats.get("road_height_queries",0))+queried.size()
	return {"paving":paving,"paving_uv":paving_uv}
