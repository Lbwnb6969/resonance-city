extends RefCounted
## Handcrafted details for stone arch bridges:
## - Tapered wedge arch keystones with beveled boss relief & stepped hood cornice (桥拱锁石)
## - Carved stone baluster post caps, waisted pier urn finials & obelisk pinnacles (雕花石栏柱帽)
## - Bridgehead stone transition steps & forged antique bronze tie-rosettes/lantern finials
## Delegates waterfront ghat & pier mooring craft to city_creation_waterfront_mooring_craft.gd.

const Plan = preload("res://scripts/world/city_creation_bridge_plan.gd")
const MooringCraft = preload("res://scripts/visual/city_creation_waterfront_mooring_craft.gd")


static func sample_y(samples: Array, arc: float) -> float:
	if samples.is_empty(): return 0.0
	for i in range(samples.size() - 1):
		var d0 := float(samples[i].distance)
		var d1 := float(samples[i + 1].distance)
		if arc <= d1 or i == samples.size() - 2:
			return lerpf(float(samples[i].y), float(samples[i + 1].y), clampf((arc - d0) / maxf(0.000001, d1 - d0), 0.0, 1.0))
	return float(samples[-1].y)


static func _v(geometry: Dictionary, arc: float, across: float, y: float) -> Vector3:
	var points: Dictionary = geometry.points
	if not points.has(arc): points[arc] = Plan._point(geometry.samples, arc)
	var pt: Dictionary = points[arc]
	var at: Vector2 = pt.at + Vector2(-pt.tangent.y, pt.tangent.x) * across
	return Vector3(at.x, y, at.y)


static func _prism(faces: Array, g: Dictionary, a: float, b: float, low: float, high: float, ba: float, bb: float, ta: float, tb: float) -> void:
	var v := [_v(g, a, low, ba), _v(g, b, low, bb), _v(g, b, high, bb), _v(g, a, high, ba),
		_v(g, a, low, ta), _v(g, b, low, tb), _v(g, b, high, tb), _v(g, a, high, ta)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])


static func _wedge_prism(faces: Array, g: Dictionary, a_bot: float, b_bot: float, a_top: float, b_top: float, low: float, high: float, y_bot: float, y_top: float) -> void:
	var v := [_v(g, a_bot, low, y_bot), _v(g, b_bot, low, y_bot), _v(g, b_bot, high, y_bot), _v(g, a_bot, high, y_bot),
		_v(g, a_top, low, y_top), _v(g, b_top, low, y_top), _v(g, b_top, high, y_top), _v(g, a_top, high, y_top)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])


static func _pyramid(faces: Array, g: Dictionary, arc: float, across: float, r_arc: float, r_acc: float, y0: float, y1: float) -> void:
	var tip := _v(g, arc, across, y1)
	var ring := [_v(g, arc - r_arc, across - r_acc, y0), _v(g, arc + r_arc, across - r_acc, y0),
		_v(g, arc + r_arc, across + r_acc, y0), _v(g, arc - r_arc, across + r_acc, y0)]
	for i in range(4): faces.append_array([ring[i], tip, ring[(i + 1) % 4]])


static func _frustum(faces: Array, g: Dictionary, arc: float, across: float, rb_a: float, rb_c: float, rt_a: float, rt_c: float, y0: float, y1: float) -> void:
	var v := [_v(g, arc - rb_a, across - rb_c, y0), _v(g, arc + rb_a, across - rb_c, y0), _v(g, arc + rb_a, across + rb_c, y0), _v(g, arc - rb_a, across + rb_c, y0),
		_v(g, arc - rt_a, across - rt_c, y1), _v(g, arc + rt_a, across - rt_c, y1), _v(g, arc + rt_a, across + rt_c, y1), _v(g, arc - rt_a, across + rt_c, y1)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])


static func append_bridge_craft(data: Dictionary, geometry: Dictionary, run: Dictionary, half: float, spring: float, rise: float) -> void:
	if not data.has("bronze"):
		data["bronze"] = []
	if not data.has("mooring_anchors"):
		data["mooring_anchors"] = []
	var start: float = run.start
	var finish: float = run.end
	var middle := (start + finish) * 0.5
	var pier := minf(0.28, (finish - start) * 0.1)
	var y: float = run.deck_y
	var max_arc := float(run.samples[-1].distance) if not run.samples.is_empty() else finish

	# 1. Carved Tapered Wedge Arch Keystones (桥拱锁石) at the crown of each arch span, both faces.
	for interval: Vector2 in [Vector2(start + 0.12, middle - pier * 0.5), Vector2(middle + pier * 0.5, finish - 0.12)]:
		var crown := (interval.x + interval.y) * 0.5
		var span_w := clampf((interval.y - interval.x) * 0.095, 0.105, 0.170)
		var intrados := spring + rise
		var key_bot := intrados - 0.036
		var key_top := minf(y + 0.068, maxf(intrados + 0.23, y + 0.025))
		for side: int in [-1, 1]:
			var s := float(side)
			var lo := minf(s * (half - 0.080), s * (half + 0.064))
			var hi := maxf(s * (half - 0.080), s * (half + 0.064))
			# True trapezoidal keystone wedge: narrower at intrados, wider toward coping
			_wedge_prism(data.stones, geometry, crown - span_w * 0.66, crown + span_w * 0.66, crown - span_w * 1.06, crown + span_w * 1.06, lo, hi, key_bot, key_top - 0.055)
			# Molded crown cornice hood over the keystone
			_prism(data.caps, geometry, crown - span_w * 1.18, crown + span_w * 1.18, lo - (0.018 if side < 0 else 0.0), hi + (0.018 if side > 0 else 0.0), key_top - 0.055, key_top - 0.055, key_top, key_top)
			# Sculpted beveled outer medallion boss
			var boss_lo := minf(s * (half + 0.058), s * (half + 0.084))
			var boss_hi := maxf(s * (half + 0.058), s * (half + 0.084))
			_wedge_prism(data.caps, geometry, crown - span_w * 0.36, crown + span_w * 0.36, crown - span_w * 0.56, crown + span_w * 0.56, boss_lo, boss_hi, key_bot + 0.045, key_top - 0.072)

	# 2. Carved Stone Baluster Post Caps (雕花石栏柱帽) & Sculpted Pier Urn Finials.
	var bridges := preload("res://scripts/visual/city_creation_bridge.gd")
	var posts := maxi(2, ceili((finish - start) / 0.65))
	for index in range(1, posts):
		var arc := lerpf(start, finish, float(index) / posts)
		if absf(arc - middle) < 0.24 or absf(arc - start) < 0.30 or absf(arc - finish) < 0.30: continue
		for side: int in [-1, 1]:
			var across := float(side) * (half - 0.06)
			if not bridges.rail_clear(geometry, arc - 0.10, arc + 0.10, across - 0.11, across + 0.11): continue
			# Molded base plinth + top necking collar on every baluster post
			_prism(data.caps, geometry, arc - 0.076, arc + 0.076, across - 0.076, across + 0.076, y + 0.12, y + 0.12, y + 0.160, y + 0.160)
			_prism(data.caps, geometry, arc - 0.074, arc + 0.074, across - 0.074, across + 0.074, y + 0.490, y + 0.490, y + 0.53, y + 0.53)
			if index % 2 == 1:
				# Stepped pedestal cap + waisted carved acorn/lotus stone finial
				_prism(data.stones, geometry, arc - 0.098, arc + 0.098, across - 0.104, across + 0.104, y + 0.61, y + 0.61, y + 0.658, y + 0.658)
				_frustum(data.caps, geometry, arc, across, 0.062, 0.064, 0.084, 0.088, y + 0.658, y + 0.704)
				_pyramid(data.caps, geometry, arc, across, 0.084, 0.088, y + 0.704, y + 0.758)
			else:
				# Low beveled stone saddle cap on alternating posts
				_pyramid(data.caps, geometry, arc, across, 0.078, 0.084, y + 0.61, y + 0.648)

	# Sculpted central pier urn finials & bronze spandrel anchor rosettes
	for side: int in [-1, 1]:
		var across := float(side) * (half - 0.06)
		if bridges.rail_clear(geometry, middle - 0.18, middle + 0.18, across - 0.14, across + 0.14):
			_prism(data.stones, geometry, middle - 0.145, middle + 0.145, across - 0.112, across + 0.112, y + 0.71, y + 0.71, y + 0.760, y + 0.760)
			_frustum(data.caps, geometry, middle, across, 0.082, 0.072, 0.112, 0.096, y + 0.760, y + 0.875)
			_prism(data.stones, geometry, middle - 0.122, middle + 0.122, across - 0.104, across + 0.104, y + 0.875, y + 0.875, y + 0.908, y + 0.908)
			_pyramid(data.caps, geometry, middle, across, 0.102, 0.088, y + 0.908, y + 0.985)
		# Forged bronze tie-rod rosette on the pier spandrel face
		var s := float(side)
		var r_lo := minf(s * (half + 0.005), s * (half + 0.042))
		var r_hi := maxf(s * (half + 0.005), s * (half + 0.042))
		var r_y := lerpf(spring + rise * 0.48, y - 0.12, 0.55)
		_prism(data.bronze, geometry, middle - 0.065, middle + 0.065, r_lo, r_hi, r_y - 0.065, r_y - 0.065, r_y + 0.065, r_y + 0.065)

	# Bridgehead obelisk lantern cornices, pinnacle caps & forged bronze finial spikes
	for arc: float in [start, finish]:
		for side: int in [-1, 1]:
			var across := float(side) * (half - 0.055)
			if bridges.rail_clear(geometry, arc - 0.17, arc + 0.17, across - 0.17, across + 0.17):
				_prism(data.stones, geometry, arc - 0.160, arc + 0.160, across - 0.160, across + 0.160, y + 0.735, y + 0.735, y + 0.785, y + 0.785)
				_prism(data.bronze, geometry, arc - 0.092, arc + 0.092, across - 0.092, across + 0.092, y + 1.015, y + 1.015, y + 1.040, y + 1.040)
				_pyramid(data.bronze, geometry, arc, across, 0.036, 0.036, y + 1.215, y + 1.325)
			# Record waterline abutment anchor for forged iron mooring rings
			var pt_info: Dictionary = geometry.points[arc] if geometry.points.has(arc) else Plan._point(geometry.samples, arc)
			var normal_2d := Vector2(-pt_info.tangent.y, pt_info.tangent.x) * float(side)
			var anchor_at := _v(geometry, arc, float(side) * (half + 0.025), maxf(spring + 0.10, -0.02))
			data.mooring_anchors.append({"at": anchor_at, "yaw": atan2(normal_2d.x, normal_2d.y)})

	# 3. Bridgehead Small Stone Steps Transition (桥头小石阶过渡).
	var apron_half := maxf(0.26, half - 0.18)
	for end_idx in range(2):
		var anchor := start if end_idx == 0 else finish
		var dir := -1.0 if end_idx == 0 else 1.0
		var max_extend := anchor if end_idx == 0 else (max_arc - anchor)
		if max_extend < 0.60: continue
		var steps := 3 if max_extend >= 0.92 else 2
		for s_idx in range(steps):
			var d0 := 0.14 + float(s_idx) * 0.25
			var lo_arc := minf(anchor + dir * d0, anchor + dir * (d0 + 0.24))
			var hi_arc := maxf(anchor + dir * d0, anchor + dir * (d0 + 0.24))
			var ya := sample_y(run.samples, lo_arc)
			var yb := sample_y(run.samples, hi_arc)
			_prism(data.stones, geometry, lo_arc, hi_arc, -apron_half, apron_half, ya - 0.06, yb - 0.06, ya + 0.015, yb + 0.015)
			var rise_step := 0.36 - float(s_idx) * 0.115
			for side: int in [-1, 1]:
				var w_lo := minf(float(side) * (half - 0.16), float(side) * (half + 0.04))
				var w_hi := maxf(float(side) * (half - 0.16), float(side) * (half + 0.04))
				if not bridges.rail_clear(geometry, lo_arc - 0.012, hi_arc + 0.012, w_lo - 0.015, w_hi + 0.015): continue
				_prism(data.faces, geometry, lo_arc, hi_arc, w_lo, w_hi, ya - 0.32, yb - 0.32, ya + rise_step, yb + rise_step)
				_prism(data.caps, geometry, lo_arc - 0.012, hi_arc + 0.012, w_lo - 0.015, w_hi + 0.015, ya + rise_step, yb + rise_step, ya + rise_step + 0.055, yb + rise_step + 0.055)


static func install_bridge_hardware(r, root: Node3D, data: Dictionary) -> void:
	var bronze_faces: Array[Vector3] = []
	bronze_faces.assign(data.get("bronze", []))
	var iron: Material = MooringCraft.iron_material(r)
	if not bronze_faces.is_empty():
		var hw: MeshInstance3D = r._triangles(root, bronze_faces, Color("585c5d"))
		hw.name = "BridgeBronzeHardware"
		hw.material_override = iron
	for anchor: Dictionary in data.get("mooring_anchors", []):
		MooringCraft.add_mooring_ring(r, root, anchor.at, float(anchor.yaw), iron)


static func timber_material(r, tint: Color = Color("c59f72")) -> StandardMaterial3D:
	return MooringCraft.timber_material(r, tint)


static func iron_material(r) -> StandardMaterial3D:
	return MooringCraft.iron_material(r)


static func add_mooring_ring(r, parent: Node3D, at: Vector3, yaw: float, iron: Material) -> void:
	MooringCraft.add_mooring_ring(r, parent, at, yaw, iron)


static func install_water_ghat_craft(r, node: Node3D, plan: Dictionary) -> void:
	MooringCraft.install_water_ghat_craft(r, node, plan)


static func enrich_waterside_pier(r, root: Node3D, length: float) -> void:
	MooringCraft.enrich_waterside_pier(r, root, length)
