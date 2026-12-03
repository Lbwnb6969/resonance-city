extends RefCounted
## Clockwork industrial through-arch truss bridge:
## Arch ribs, diagonal web members, riveted gusset plates, underside deck cross-girders,
## overhead wind X-bracing strictly above tram collector clearance (2.15m),
## monumental grounded ashlar stone abutments, bridgehead steps/curbs, and PhaseLamp brass-iron lanterns.
const Plan = preload("res://scripts/world/city_creation_bridge_plan.gd")
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const BridgeCraft = preload("res://scripts/visual/city_creation_bridge_waterfront_craft.gd")
const PhaseLamp = preload("res://scripts/visual/city_creation_phase_lamp.gd")
const BED_Y := -0.82

static func prepare(run: Dictionary, house_boxes: Array = []) -> Dictionary:
	var data: Dictionary = {"iron": [], "bronze": [], "stone": [], "lamps": [], "lamp_points": [], "run": run, "cross_braces": 0, "lane_clearance": 2.15}
	var first: float = run.start
	var last: float = run.end
	var y: float = run.deck_y
	var half := float(run.width) * 0.5 + 0.16
	var g := {"samples": run.samples, "points": {}, "house_boxes": house_boxes}
	var max_arc := float(run.samples[-1].distance) if not run.samples.is_empty() else last
	var sections := maxi(8, ceili((last - first) / 0.55))

	# 1. Arch ribs, bottom chords, web diagonals, riveted gussets, side safety rails & underside deck cross-girders
	var prev_high_arc := -INF
	var prev_high_y := 0.0
	for i in range(sections):
		var t := float(i) / sections
		var u := float(i + 1) / sections
		var arc_t := lerpf(first, last, t)
		var arc_u := lerpf(first, last, u)
		var top_t := y + 0.30 + 2.1 * sin(PI * t)
		var top_u := y + 0.30 + 2.1 * sin(PI * u)
		for side: int in [-1, 1]:
			var across := float(side) * half
			var a := _v(g, arc_t, across, top_t)
			var b := _v(g, arc_u, across, top_u)
			var c := _v(g, arc_t, across, y + 0.12)
			var d := _v(g, arc_u, across, y + 0.12)
			_beam(data.iron, a, b, 0.098)
			_beam(data.iron, c, d, 0.105)
			_beam(data.iron, a, c, 0.056)
			_beam(data.bronze, a, d, 0.046)
			if i % 2 == 0: _beam(data.bronze, c, b, 0.046)
			# Riveted truss node gusset plates & bronze rivet bosses at upper and lower panel joints
			if i > 0:
				_prism(data.iron, g, arc_t - 0.075, arc_t + 0.075, across - 0.058, across + 0.058, top_t - 0.095, top_t - 0.095, top_t + 0.075, top_t + 0.075)
				_prism(data.bronze, g, arc_t - 0.042, arc_t + 0.042, across - 0.066, across + 0.066, top_t - 0.042, top_t - 0.042, top_t + 0.042, top_t + 0.042)
				_prism(data.iron, g, arc_t - 0.080, arc_t + 0.080, across - 0.062, across + 0.062, y + 0.04, y + 0.04, y + 0.21, y + 0.21)
				_prism(data.bronze, g, arc_t - 0.042, arc_t + 0.042, across - 0.070, across + 0.070, y + 0.085, y + 0.085, y + 0.165, y + 0.165)
			# Pedestrian riveted guardrails outside walkway lane
			var rail_a := _v(g, arc_t, across, y + 0.44)
			var rail_b := _v(g, arc_u, across, y + 0.44)
			_beam(data.iron, rail_a, rail_b, 0.036)
			if minf(top_t, top_u) > y + 0.78:
				_beam(data.bronze, _v(g, arc_t, across, y + 0.74), _v(g, arc_u, across, y + 0.74), 0.042)
		# Transverse riveted floor cross-girder strictly below road deck (y - 0.020)
		_prism(data.iron, g, arc_t - 0.055, arc_t + 0.055, -half, half, y - 0.165, y - 0.165, y - 0.022, y - 0.022)
		# Above the collector and its live copper wire (>2.15m clearance), never across the lane low down.
		if i % 2 == 0 and top_t - y > 2.15:
			var left_top := _v(g, arc_t, -half, top_t)
			var right_top := _v(g, arc_t, half, top_t)
			_beam(data.iron, left_top, right_top, 0.062)
			data.cross_braces += 1
			# Overhead diagonal wind X-bracing between adjacent high portal cross-beams
			if prev_high_arc > -1e8:
				var p_left := _v(g, prev_high_arc, -half, prev_high_y)
				var p_right := _v(g, prev_high_arc, half, prev_high_y)
				_beam(data.bronze, p_left, right_top, 0.036)
				_beam(data.bronze, p_right, left_top, 0.036)
			# Portal knee gusset struts hugging the upper corners (staying well above collector wire)
			for side: int in [-1, 1]:
				var s := float(side)
				_beam(data.bronze, _v(g, arc_t, s * half, top_t - 0.24), _v(g, arc_t, s * (half - 0.26), top_t), 0.038)
			prev_high_arc = arc_t
			prev_high_y = top_t

	# 2. Monumental grounded ashlar stone abutments, cast-iron arch thrust shoes, bank steps & brass-iron bridgehead lanterns
	var apron_half := maxf(0.28, half - 0.16)
	for end_idx in range(2):
		var arc := first if end_idx == 0 else last
		var dir := -1.0 if end_idx == 0 else 1.0
		var a0 := minf(arc + dir * 0.36, arc - dir * 0.22)
		var a1 := maxf(arc + dir * 0.36, arc - dir * 0.22)
		# Deep grounded ashlar abutment & stepped waterline plinth
		_prism(data.stone, g, a0, a1, -(half + 0.14), half + 0.14, BED_Y, BED_Y, y - 0.016, y - 0.016)
		_prism(data.stone, g, a0 - 0.06, a1 + 0.06, -(half + 0.22), half + 0.22, BED_Y, BED_Y, -0.04, -0.04)
		for side: int in [-1, 1]:
			var across := float(side) * half
			# Stone bearing pedestal + riveted iron arch thrust shoe
			_prism(data.stone, g, arc - 0.22, arc + 0.22, across - 0.20, across + 0.20, BED_Y, BED_Y, y + 0.08, y + 0.08)
			_prism(data.iron, g, arc - 0.16, arc + 0.16, across - 0.14, across + 0.14, y + 0.07, y + 0.07, y + 0.26, y + 0.26)
			_prism(data.bronze, g, arc - 0.12, arc + 0.12, across - 0.16, across + 0.16, y + 0.12, y + 0.12, y + 0.22, y + 0.22)
			# Industrial clockwork bridgehead lantern post atop stone abutment flank
			var lp_acc := float(side) * (half + 0.08)
			if _clear(g, arc - 0.18, arc + 0.18, lp_acc - 0.18, lp_acc + 0.18):
				_prism(data.stone, g, arc - 0.14, arc + 0.14, lp_acc - 0.14, lp_acc + 0.14, y - 0.02, y - 0.02, y + 0.62, y + 0.62)
				_prism(data.iron, g, arc - 0.048, arc + 0.048, lp_acc - 0.048, lp_acc + 0.048, y + 0.62, y + 0.62, y + 0.96, y + 0.96)
				_prism(data.bronze, g, arc - 0.088, arc + 0.088, lp_acc - 0.088, lp_acc + 0.088, y + 0.94, y + 0.94, y + 0.99, y + 0.99)
				_prism(data.lamps, g, arc - 0.068, arc + 0.068, lp_acc - 0.068, lp_acc + 0.068, y + 0.99, y + 0.99, y + 1.18, y + 1.18)
				_prism(data.iron, g, arc - 0.105, arc + 0.105, lp_acc - 0.105, lp_acc + 0.105, y + 1.18, y + 1.18, y + 1.22, y + 1.22)
				_pyramid(data.bronze, g, arc, lp_acc, 0.092, 0.092, y + 1.22, y + 1.35)
				data.lamp_points.append(_v(g, arc, lp_acc, y + 1.085))
		# Stepped stone bridgehead curbs & bank transition apron
		var avail := arc if end_idx == 0 else (max_arc - arc)
		if avail >= 0.58:
			var steps := 3 if avail >= 0.92 else 2
			for s_idx in range(steps):
				var d0 := 0.22 + float(s_idx) * 0.24
				var w0 := minf(arc + dir * d0, arc + dir * (d0 + 0.23))
				var w1 := maxf(arc + dir * d0, arc + dir * (d0 + 0.23))
				var ya := BridgeCraft.sample_y(run.samples, w0)
				var yb := BridgeCraft.sample_y(run.samples, w1)
				_prism(data.stone, g, w0, w1, -apron_half, apron_half, ya - 0.06, yb - 0.06, ya + 0.012, yb + 0.012)
				var cheek_h := 0.36 - float(s_idx) * 0.11
				for side: int in [-1, 1]:
					var lo := minf(float(side) * (half - 0.10), float(side) * (half + 0.16))
					var hi := maxf(float(side) * (half - 0.10), float(side) * (half + 0.16))
					if not _clear(g, w0, w1, lo, hi): continue
					_prism(data.stone, g, w0, w1, lo, hi, ya - 0.36, yb - 0.36, ya + cheek_h, yb + cheek_h)
					_prism(data.iron, g, w0 - 0.01, w1 + 0.01, lo - 0.01, hi + 0.01, ya + cheek_h, yb + cheek_h, ya + cheek_h + 0.04, yb + cheek_h + 0.04)
	return data

static func _clear(g: Dictionary, a: float, b: float, lo: float, hi: float) -> bool:
	var boxes: Array = g.get("house_boxes", [])
	if boxes.is_empty(): return true
	var ma := (a + b) * 0.5
	var mc := (lo + hi) * 0.5
	for pt: Array in [[a, lo], [a, hi], [ma, mc], [b, lo], [b, hi]]:
		var v := _v(g, float(pt[0]), float(pt[1]), 0.0)
		var p2 := Vector2(v.x, v.z)
		for box: Variant in boxes:
			if Frame.contains(box, p2): return false
	return true

static func _v(g: Dictionary, arc: float, across: float, y: float) -> Vector3:
	var pts: Dictionary = g.points
	if not pts.has(arc): pts[arc] = Plan._point(g.samples, arc)
	var p: Dictionary = pts[arc]
	var at: Vector2 = p.at + Vector2(-p.tangent.y, p.tangent.x) * across
	return Vector3(at.x, y, at.y)

static func _prism(faces: Array, g: Dictionary, a: float, b: float, lo: float, hi: float, ba: float, bb: float, ta: float, tb: float) -> void:
	var v: Array[Vector3] = [_v(g, a, lo, ba), _v(g, b, lo, bb), _v(g, b, hi, bb), _v(g, a, hi, ba),
		_v(g, a, lo, ta), _v(g, b, lo, tb), _v(g, b, hi, tb), _v(g, a, hi, ta)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])

static func _pyramid(faces: Array, g: Dictionary, arc: float, across: float, ra: float, rc: float, y0: float, y1: float) -> void:
	var tip := _v(g, arc, across, y1)
	var ring := [_v(g, arc - ra, across - rc, y0), _v(g, arc + ra, across - rc, y0),
		_v(g, arc + ra, across + rc, y0), _v(g, arc - ra, across + rc, y0)]
	for i in range(4): faces.append_array([ring[i], tip, ring[(i + 1) % 4]])

static func _beam(faces: Array, a: Vector3, b: Vector3, width: float) -> void:
	var along: Vector3 = (b - a).normalized()
	var side := Vector3.UP.cross(along)
	if side.length_squared() < 0.0001: side = Vector3.RIGHT.cross(along)
	side = side.normalized() * width * 0.5
	var up := along.cross(side).normalized() * width * 0.5
	var v: Array[Vector3] = [a - side - up, b - side - up, b + side - up, a + side - up, a - side + up, b - side + up, b + side + up, a + side + up]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])

static func install(renderer, parent: Node3D, data: Dictionary, road: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "ClockworkTrussBridge"
	parent.add_child(root)
	root.set_meta("run", data.run)
	root.set_meta("lane_clearance", data.lane_clearance)
	root.set_meta("cross_braces", data.cross_braces)
	var all: Array[Vector3] = []
	var colors := {"iron": Color("36574c"), "bronze": Color("a48c5c"), "stone": Color("b6b19a"), "lamps": Color("f6d99a")}
	for part: String in ["iron", "bronze", "stone", "lamps"]:
		var faces: Array[Vector3] = []
		faces.assign(data.get(part, []))
		if faces.is_empty(): continue
		all.append_array(faces)
		var mesh: MeshInstance3D = renderer._triangles(root, faces, colors[part])
		mesh.name = part
		if part == "lamps":
			mesh.material_override = PhaseLamp.material(renderer, Color("f6d99a"), Color("ffad42"), 1.15)
		elif part == "stone":
			preload("res://scripts/visual/city_creation_wet_stone.gd").bridge(renderer, mesh)
	var lamp_points: Array[Vector3] = []
	for pt: Vector3 in data.get("lamp_points", []): lamp_points.append(pt)
	if not lamp_points.is_empty() and renderer.promenade != null:
		renderer.promenade._glows(root, lamp_points, false)
	var body := StaticBody3D.new()
	body.name = "TrussGroundPick"
	body.collision_layer = 2
	body.set_meta("ground", true)
	body.set_meta("road_id", str(road.id))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(PackedVector3Array(all))
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
