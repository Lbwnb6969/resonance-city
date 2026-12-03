extends RefCounted
## Eco-modernist single-arch bridge: sculpted concrete arch barrel with proud outer arch ribs,
## grounded limestone abutments & bank wing curbs, structural stanchion glass parapets, and PhaseLamp lantern pylons.
const Plan = preload("res://scripts/world/city_creation_bridge_plan.gd")
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const BridgeCraft = preload("res://scripts/visual/city_creation_bridge_waterfront_craft.gd")
const PhaseLamp = preload("res://scripts/visual/city_creation_phase_lamp.gd")
const BED_Y := -0.82

static func prepare(run: Dictionary, house_boxes: Array = []) -> Dictionary:
	var data: Dictionary = {"shell": [], "plinth": [], "glass": [], "rails": [], "lamps": [], "lamp_points": [], "run": run}
	var first: float = run.start
	var last: float = run.end
	var span := last - first
	var y: float = run.deck_y
	var half := float(run.width) * 0.5 + 0.15
	var spring := -0.19
	var rise := maxf(0.10, y - 0.20 - spring)
	var g := {"samples": run.samples, "points": {}, "house_boxes": house_boxes}
	var max_arc := float(run.samples[-1].distance) if not run.samples.is_empty() else last

	# 1. Clean arch barrel (exterior faces only to prevent internal soffit z-fighting) + proud architectural arch ribs
	for i in range(32):
		var t := float(i) / 32.0
		var u := float(i + 1) / 32.0
		var a := lerpf(first, last, t)
		var b := lerpf(first, last, u)
		var low0 := spring + rise * sin(PI * t)
		var low1 := spring + rise * sin(PI * u)
		_arch_segment(data.shell, g, a, b, -half, half, low0, low1, y - 0.012, y - 0.012)
		for side: float in [-1.0, 1.0]:
			# Sculpted proud architectural arch rib & fascia shadow line
			var r_lo := minf(side * (half - 0.004), side * (half + 0.044))
			var r_hi := maxf(side * (half - 0.004), side * (half + 0.044))
			_prism(data.plinth, g, a, b, r_lo, r_hi, low0 - 0.012, low1 - 0.012, minf(y - 0.012, low0 + 0.12), minf(y - 0.012, low1 + 0.12))
			_prism(data.rails, g, a, b, r_lo, r_hi, y - 0.068, y - 0.068, y - 0.014, y - 0.014)
			# Curb base, molded handrail & double-faced safety glass parapet
			var inner := side * (half - 0.07)
			var outer := side * (half + 0.025)
			var lo := minf(inner, outer)
			var hi := maxf(inner, outer)
			if not _clear(g, a, b, lo - 0.02, hi + 0.02): continue
			_prism(data.shell, g, a, b, lo, hi, y, y, y + 0.115, y + 0.115)
			_prism(data.rails, g, a, b, lo, hi, y + 0.56, y + 0.56, y + 0.618, y + 0.618)
			var mid_c := side * (half - 0.028)
			_prism(data.rails, g, a, b, mid_c - 0.010, mid_c + 0.010, y + 0.34, y + 0.34, y + 0.362, y + 0.362)
			var p := _v(g, a, mid_c, y + 0.12)
			var q := _v(g, b, mid_c, y + 0.12)
			data.glass.append_array([p, q + Vector3.UP * 0.44, q, p, p + Vector3.UP * 0.44, q + Vector3.UP * 0.44])
			data.glass.append_array([p, q, q + Vector3.UP * 0.44, p, q + Vector3.UP * 0.44, p + Vector3.UP * 0.44])

	# 2. Vertical anodized structural stanchions & underside transverse tension ribs
	var stanchions := maxi(4, ceili(span / 0.85))
	for i in range(1, stanchions):
		var arc := lerpf(first, last, float(i) / stanchions)
		var t := float(i) / stanchions
		var rib_y := spring + rise * sin(PI * t)
		if y - rib_y > 0.24:
			_prism(data.rails, g, arc - 0.036, arc + 0.036, -(half + 0.02), half + 0.02, rib_y - 0.022, rib_y - 0.022, rib_y + 0.024, rib_y + 0.024)
		for side: float in [-1.0, 1.0]:
			var across := side * (half - 0.028)
			if not _clear(g, arc - 0.04, arc + 0.04, across - 0.05, across + 0.05): continue
			_prism(data.rails, g, arc - 0.026, arc + 0.026, across - 0.036, across + 0.036, y + 0.11, y + 0.11, y + 0.57, y + 0.57)

	# 3. Grounded concrete/stone abutments, waterline collars, bridgehead transition steps/curbs & lantern pylons
	var apron_half := maxf(0.28, half - 0.16)
	for end_idx in range(2):
		var arc := first if end_idx == 0 else last
		var dir := -1.0 if end_idx == 0 else 1.0
		var a0 := minf(arc + dir * 0.30, arc - dir * 0.20)
		var a1 := maxf(arc + dir * 0.30, arc - dir * 0.20)
		_prism(data.shell, g, a0, a1, -(half + 0.04), half + 0.04, BED_Y, BED_Y, y - 0.012, y - 0.012)
		_prism(data.plinth, g, a0 - 0.05, a1 + 0.05, -(half + 0.10), half + 0.10, BED_Y, BED_Y, -0.05, -0.05)
		var avail := arc if end_idx == 0 else (max_arc - arc)
		if avail >= 0.58:
			var steps := 3 if avail >= 0.90 else 2
			for s_idx in range(steps):
				var d0 := 0.18 + float(s_idx) * 0.24
				var w0 := minf(arc + dir * d0, arc + dir * (d0 + 0.23))
				var w1 := maxf(arc + dir * d0, arc + dir * (d0 + 0.23))
				var ya := BridgeCraft.sample_y(run.samples, w0)
				var yb := BridgeCraft.sample_y(run.samples, w1)
				_prism(data.plinth, g, w0, w1, -apron_half, apron_half, ya - 0.06, yb - 0.06, ya + 0.012, yb + 0.012)
				var wing_h := 0.34 - float(s_idx) * 0.105
				for side: float in [-1.0, 1.0]:
					var lo := minf(side * (half - 0.10), side * (half + 0.08))
					var hi := maxf(side * (half - 0.10), side * (half + 0.08))
					if not _clear(g, w0, w1, lo, hi): continue
					_prism(data.shell, g, w0, w1, lo, hi, ya - 0.34, yb - 0.34, ya + wing_h, yb + wing_h)
					_prism(data.rails, g, w0 - 0.01, w1 + 0.01, lo - 0.01, hi + 0.01, ya + wing_h, yb + wing_h, ya + wing_h + 0.036, yb + wing_h + 0.036)
		for side: float in [-1.0, 1.0]:
			var across := side * (half - 0.025)
			if not _clear(g, arc - 0.14, arc + 0.14, across - 0.14, across + 0.14): continue
			# Architectural tapered limestone-and-metal bridgehead lantern pylon
			_prism(data.shell, g, arc - 0.11, arc + 0.11, across - 0.11, across + 0.11, y, y, y + 0.84, y + 0.84)
			_prism(data.rails, g, arc - 0.125, arc + 0.125, across - 0.125, across + 0.125, y + 0.84, y + 0.84, y + 0.885, y + 0.885)
			_prism(data.lamps, g, arc - 0.072, arc + 0.072, across - 0.072, across + 0.072, y + 0.885, y + 0.885, y + 1.08, y + 1.08)
			_prism(data.rails, g, arc - 0.118, arc + 0.118, across - 0.118, across + 0.118, y + 1.08, y + 1.08, y + 1.135, y + 1.135)
			_prism(data.shell, g, arc - 0.095, arc + 0.095, across - 0.095, across + 0.095, y + 1.135, y + 1.135, y + 1.185, y + 1.185)
			data.lamp_points.append(_v(g, arc, across, y + 0.985))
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

static func _arch_segment(faces: Array, g: Dictionary, a: float, b: float, lo: float, hi: float, ba: float, bb: float, ta: float, tb: float) -> void:
	var v: Array[Vector3] = [_v(g, a, lo, ba), _v(g, b, lo, bb), _v(g, b, hi, bb), _v(g, a, hi, ba),
		_v(g, a, lo, ta), _v(g, b, lo, tb), _v(g, b, hi, tb), _v(g, a, hi, ta)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])

static func _prism(faces: Array, g: Dictionary, a: float, b: float, lo: float, hi: float, low_a: float, low_b: float, top_a: float, top_b: float) -> void:
	var v: Array[Vector3] = [_v(g, a, lo, low_a), _v(g, b, lo, low_b), _v(g, b, hi, low_b), _v(g, a, hi, low_a),
		_v(g, a, lo, top_a), _v(g, b, lo, top_b), _v(g, b, hi, top_b), _v(g, a, hi, top_a)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])

static func install(renderer, parent: Node3D, data: Dictionary, road: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "ModernSingleArchBridge"
	parent.add_child(root)
	root.set_meta("run", data.run)
	root.set_meta("arch_count", 1)
	var all: Array[Vector3] = []
	var colors := {"shell": Color("ebe8db"), "plinth": Color("d4d1c2"), "glass": Color("bec8b5"), "rails": Color("86948a"), "lamps": Color("f6e4bc")}
	for part: String in ["shell", "plinth", "glass", "rails", "lamps"]:
		var faces: Array[Vector3] = []
		faces.assign(data.get(part, []))
		if faces.is_empty(): continue
		all.append_array(faces)
		var mesh: MeshInstance3D = renderer._triangles(root, faces, colors[part])
		mesh.name = part
		if part == "glass":
			mesh.material_override = renderer.conservatory.ensure_material()
			mesh.set_meta("creation_live_visual", true)
		elif part == "lamps":
			mesh.material_override = PhaseLamp.material(renderer, Color("f6e4bc"), Color("ffc768"), 1.05)
		elif part == "shell" or part == "plinth":
			preload("res://scripts/visual/city_creation_wet_stone.gd").bridge(renderer, mesh)
	var lamp_points: Array[Vector3] = []
	for pt: Vector3 in data.get("lamp_points", []): lamp_points.append(pt)
	if not lamp_points.is_empty() and renderer.promenade != null:
		renderer.promenade._glows(root, lamp_points, false)
	var body := StaticBody3D.new()
	body.name = "ModernBridgeGroundPick"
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
