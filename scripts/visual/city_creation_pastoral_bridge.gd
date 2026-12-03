extends RefCounted
## Handcrafted pastoral timber footbridge:
## rustic plank joists, chamfered timber pilings reaching the riverbed,
## weathered stone bank abutments, carved wood balustrades, and PhaseLamp bridgehead lanterns.
const Plan = preload("res://scripts/world/city_creation_bridge_plan.gd")
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const BridgeCraft = preload("res://scripts/visual/city_creation_bridge_waterfront_craft.gd")
const PhaseLamp = preload("res://scripts/visual/city_creation_phase_lamp.gd")
const WATER := -0.16
const BED_Y := -0.82

static func prepare(run: Dictionary, house_boxes: Array = []) -> Dictionary:
	var data := {"timber": [], "dark": [], "stone": [], "iron": [], "lamps": [], "lamp_points": [], "run": run}
	var start := float(run.start); var finish := float(run.end); var span := finish - start
	var y := float(run.deck_y); var rw := float(run.width) * 0.5; var half := rw + 0.09
	var g := {"samples": run.samples, "points": {}, "house_boxes": house_boxes}
	var max_arc := float(run.samples[-1].distance) if not run.samples.is_empty() else finish

	# 1. Underside timber stringers, wheel-guard curbs, molded handrails & protruding rustic deck joists
	var segs := maxi(4, ceili(span / 0.55))
	for i in range(segs):
		var a := lerpf(start, finish, float(i) / segs); var b := lerpf(start, finish, float(i + 1) / segs)
		for s: float in [-1.0, 1.0]:
			var s_lo := minf(s * (rw - 0.14), s * (rw - 0.02)); var s_hi := maxf(s * (rw - 0.14), s * (rw - 0.02))
			_prism(data.dark, g, a, b, s_lo, s_hi, y - 0.21, y - 0.21, y - 0.105, y - 0.105)
			var c_lo := minf(s * (rw - 0.03), s * (half + 0.015)); var c_hi := maxf(s * (rw - 0.03), s * (half + 0.015))
			if _clear(g, a, b, c_lo, c_hi):
				_prism(data.timber, g, a, b, c_lo, c_hi, y - 0.015, y - 0.015, y + 0.092, y + 0.092)
				var r_lo := minf(s * (rw - 0.044), s * (rw + 0.072)); var r_hi := maxf(s * (rw - 0.044), s * (rw + 0.072))
				_prism(data.dark, g, a, b, r_lo, r_hi, y + 0.440, y + 0.440, y + 0.544, y + 0.544)
				var m_lo := minf(s * (rw - 0.024), s * (rw + 0.056)); var m_hi := maxf(s * (rw - 0.024), s * (rw + 0.056))
				_prism(data.timber, g, a, b, m_lo, m_hi, y + 0.245, y + 0.245, y + 0.295, y + 0.295)
	var joists := maxi(3, ceili(span / 0.34))
	for i in range(joists + 1):
		var arc := lerpf(start + 0.10, finish - 0.10, float(i) / joists)
		_prism(data.timber, g, arc - 0.055, arc + 0.055, -(half + 0.055), half + 0.055, y - 0.115, y - 0.115, y - 0.020, y - 0.020)

	# 2. Chamfered timber pilings reaching riverbed + pile caps + diagonal X-bracing + iron straps
	var bents := maxi(1, int(floor(span / 1.75)))
	for b_idx in range(bents):
		var arc := lerpf(start, finish, float(b_idx + 1) / float(bents + 1))
		_prism(data.dark, g, arc - 0.095, arc + 0.095, -(half + 0.075), half + 0.075, y - 0.295, y - 0.295, y - 0.175, y - 0.175)
		for side: int in [-1, 1]:
			var across := float(side) * (rw + 0.025)
			_oct_pile(data.dark, g, arc, across, 0.092, BED_Y, y - 0.175)
			_oct_pile(data.iron, g, arc, across, 0.100, WATER + 0.04, WATER + 0.105)
		var lb := _v(g, arc, -(rw + 0.025), WATER - 0.04); var rb := _v(g, arc, rw + 0.025, WATER - 0.04)
		var lt := _v(g, arc, -(rw + 0.025), y - 0.24); var rt := _v(g, arc, rw + 0.025, y - 0.24)
		if lt.y - lb.y > 0.14:
			_beam(data.timber, lb, rt, 0.058); _beam(data.timber, rb, lt, 0.058)

	# 3. Carved timber balustrade posts & turned vertical spindles
	var posts := maxi(2, ceili(span / 0.95))
	for i in range(1, posts):
		var arc := lerpf(start, finish, float(i) / posts)
		for side: int in [-1, 1]:
			var across := float(side) * (rw + 0.016)
			if not _clear(g, arc - 0.07, arc + 0.07, across - 0.07, across + 0.07): continue
			_prism(data.dark, g, arc - 0.058, arc + 0.058, across - 0.058, across + 0.058, y + 0.05, y + 0.05, y + 0.568, y + 0.568)
			_pyramid(data.timber, g, arc, across, 0.068, 0.068, y + 0.568, y + 0.635)
	var spindles := maxi(4, ceili(span / 0.30))
	for i in range(1, spindles):
		var arc := lerpf(start, finish, float(i) / spindles)
		for side: int in [-1, 1]:
			var across := float(side) * (rw + 0.015)
			if not _clear(g, arc - 0.03, arc + 0.03, across - 0.03, across + 0.03): continue
			_prism(data.timber, g, arc - 0.022, arc + 0.022, across - 0.024, across + 0.024, y + 0.09, y + 0.09, y + 0.442, y + 0.442)

	# 4. Grounded stone bank abutments, stepped flanking wing walls & iron-bracket bridgehead lanterns
	for end_idx in range(2):
		var arc := start if end_idx == 0 else finish
		var dir := -1.0 if end_idx == 0 else 1.0
		var a0 := minf(arc + dir * 0.26, arc - dir * 0.16); var a1 := maxf(arc + dir * 0.26, arc - dir * 0.16)
		_prism(data.stone, g, a0, a1, -(half + 0.065), half + 0.065, BED_Y, BED_Y, y - 0.018, y - 0.018)
		var avail := arc if end_idx == 0 else (max_arc - arc)
		if avail >= 0.52:
			for step in range(2):
				var w0 := minf(arc + dir * (0.20 + float(step) * 0.24), arc + dir * (0.44 + float(step) * 0.24))
				var w1 := maxf(arc + dir * (0.20 + float(step) * 0.24), arc + dir * (0.44 + float(step) * 0.24))
				var ya := BridgeCraft.sample_y(run.samples, w0); var yb := BridgeCraft.sample_y(run.samples, w1)
				var h_top := 0.26 - float(step) * 0.12
				for side: int in [-1, 1]:
					var lo := minf(float(side) * (rw - 0.02), float(side) * (half + 0.08))
					var hi := maxf(float(side) * (rw - 0.02), float(side) * (half + 0.08))
					if _clear(g, w0, w1, lo, hi):
						_prism(data.stone, g, w0, w1, lo, hi, ya - 0.36, yb - 0.36, ya + h_top, yb + h_top)
		for side: int in [-1, 1]:
			var across := float(side) * (rw + 0.024)
			if not _clear(g, arc - 0.12, arc + 0.12, across - 0.12, across + 0.12): continue
			_prism(data.dark, g, arc - 0.082, arc + 0.082, across - 0.082, across + 0.082, y - 0.04, y - 0.04, y + 0.78, y + 0.78)
			_prism(data.timber, g, arc - 0.098, arc + 0.098, across - 0.098, across + 0.098, y + 0.72, y + 0.72, y + 0.78, y + 0.78)
			_prism(data.iron, g, arc - 0.036, arc + 0.036, across - 0.036, across + 0.036, y + 0.78, y + 0.78, y + 0.855, y + 0.855)
			_prism(data.iron, g, arc - 0.072, arc + 0.072, across - 0.072, across + 0.072, y + 0.855, y + 0.855, y + 0.880, y + 0.880)
			_prism(data.lamps, g, arc - 0.056, arc + 0.056, across - 0.056, across + 0.056, y + 0.880, y + 0.880, y + 1.025, y + 1.025)
			_prism(data.iron, g, arc - 0.084, arc + 0.084, across - 0.084, across + 0.084, y + 1.025, y + 1.025, y + 1.050, y + 1.050)
			_pyramid(data.iron, g, arc, across, 0.082, 0.082, y + 1.050, y + 1.135)
			data.lamp_points.append(_v(g, arc, across, y + 0.955))
	return data

static func _clear(g: Dictionary, a: float, b: float, lo: float, hi: float) -> bool:
	var boxes: Array = g.get("house_boxes", [])
	if boxes.is_empty(): return true
	var ma := (a + b) * 0.5; var mc := (lo + hi) * 0.5
	for pt: Array in [[a, lo], [a, hi], [ma, mc], [b, lo], [b, hi]]:
		var v := _v(g, float(pt[0]), float(pt[1]), 0.0)
		for box: Variant in boxes:
			if Frame.contains(box, Vector2(v.x, v.z)): return false
	return true

static func _v(g: Dictionary, arc: float, across: float, y: float) -> Vector3:
	var pts: Dictionary = g.points
	if not pts.has(arc): pts[arc] = Plan._point(g.samples, arc)
	var p: Dictionary = pts[arc]
	var at: Vector2 = p.at + Vector2(-p.tangent.y, p.tangent.x) * across
	return Vector3(at.x, y, at.y)

static func _prism(faces: Array, g: Dictionary, a: float, b: float, lo: float, hi: float, ba: float, bb: float, ta: float, tb: float) -> void:
	var v := [_v(g, a, lo, ba), _v(g, b, lo, bb), _v(g, b, hi, bb), _v(g, a, hi, ba),
		_v(g, a, lo, ta), _v(g, b, lo, tb), _v(g, b, hi, tb), _v(g, a, hi, ta)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])

static func _pyramid(faces: Array, g: Dictionary, arc: float, across: float, ra: float, rc: float, y0: float, y1: float) -> void:
	var tip := _v(g, arc, across, y1)
	var ring := [_v(g, arc - ra, across - rc, y0), _v(g, arc + ra, across - rc, y0),
		_v(g, arc + ra, across + rc, y0), _v(g, arc - ra, across + rc, y0)]
	for i in range(4): faces.append_array([ring[i], tip, ring[(i + 1) % 4]])

static func _oct_pile(faces: Array, g: Dictionary, arc: float, across: float, radius: float, y0: float, y1: float) -> void:
	var c := _v(g, arc, across, 0.0)
	for i in range(8):
		var a0 := float(i) * TAU / 8.0; var a1 := float(i + 1) * TAU / 8.0
		var p0 := Vector3(c.x + cos(a0) * radius, y0, c.z + sin(a0) * radius)
		var p1 := Vector3(c.x + cos(a1) * radius, y0, c.z + sin(a1) * radius)
		var q0 := Vector3(p0.x, y1, p0.z); var q1 := Vector3(p1.x, y1, p1.z)
		faces.append_array([p0, q1, p1, p0, q0, q1])

static func _beam(faces: Array, a: Vector3, b: Vector3, width: float) -> void:
	var along := (b - a).normalized()
	var side := Vector3.UP.cross(along)
	if side.length_squared() < 0.0001: side = Vector3.RIGHT.cross(along)
	side = side.normalized() * width * 0.5
	var up := along.cross(side).normalized() * width * 0.5
	var v: Array[Vector3] = [a - side - up, b - side - up, b + side - up, a + side - up, a - side + up, b - side + up, b + side + up, a + side + up]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])

static func install(renderer, parent: Node3D, data: Dictionary, road: Dictionary) -> void:
	if data.get("timber", []).is_empty() and data.get("stone", []).is_empty(): return
	var root := Node3D.new(); root.name = "PastoralTimberBridge"; parent.add_child(root)
	root.set_meta("run", data.run); root.set_meta("family", "pastoral_timber")
	var all: Array[Vector3] = []
	var mats := {
		"timber": BridgeCraft.timber_material(renderer, Color("b38859")),
		"dark": BridgeCraft.timber_material(renderer, Color("725236")),
		"stone": renderer._material(Color("a39e89")),
		"iron": BridgeCraft.iron_material(renderer),
		"lamps": PhaseLamp.material(renderer, Color("f4d79b"), Color("ffb44a"), 1.05),
	}
	for part: String in ["timber", "dark", "stone", "iron", "lamps"]:
		var faces: Array[Vector3] = []; faces.assign(data.get(part, []))
		if faces.is_empty(): continue
		all.append_array(faces)
		var mesh: MeshInstance3D = renderer._triangles(root, faces, Color.WHITE)
		mesh.name = part; mesh.material_override = mats[part]
		if part == "stone": preload("res://scripts/visual/city_creation_wet_stone.gd").bridge(renderer, mesh)
	var lamp_points: Array[Vector3] = []
	for pt: Vector3 in data.get("lamp_points", []): lamp_points.append(pt)
	if not lamp_points.is_empty() and renderer.promenade != null:
		renderer.promenade._glows(root, lamp_points, false)
	var body := StaticBody3D.new(); body.name = "PastoralBridgeGroundPick"; body.collision_layer = 2
	body.set_meta("ground", true); body.set_meta("road_id", str(road.id))
	var shape := ConcavePolygonShape3D.new(); shape.backface_collision = true; shape.set_faces(PackedVector3Array(all))
	var collision := CollisionShape3D.new(); collision.shape = shape; body.add_child(collision); root.add_child(body)
