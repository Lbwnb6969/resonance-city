extends RefCounted
## Pre-build 3D doorway orientation indicator and expected road-apron highlight.
## Drawn inside renderer.preview so Q/E rotation and auto-road-facing recommendations
## are immediately clear before the player places a new house.
const DoorAuthoring = preload("res://scripts/world/city_creation_door_authoring.gd")
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const Frontage = preload("res://scripts/world/city_creation_frontage.gd")

static func resolve_yaw(demo: Node3D, at: Vector2) -> float:
	if demo != null and bool(demo.get_meta("prebuild_door_manual", false)):
		return float(demo.get_meta("prebuild_door_yaw", 0.0))
	if demo != null and demo.state != null:
		return DoorAuthoring.recommended_prebuild_yaw(demo.state, at)
	return 0.0

static func preview_yaw(renderer, cell: Dictionary) -> float:
	if cell.has("yaw") and is_finite(float(cell.yaw)):
		return float(cell.yaw)
	if renderer != null and renderer.has_meta("prebuild_door_yaw") and bool(renderer.get_meta("prebuild_door_manual", false)):
		return float(renderer.get_meta("prebuild_door_yaw", 0.0))
	if renderer != null and renderer.state != null and cell.has("origin"):
		var orig: Array = cell.origin
		return DoorAuthoring.recommended_prebuild_yaw(renderer.state, Vector2(float(orig[0]), float(orig[1])))
	return 0.0

static func find_expected_road_link(state: RefCounted, origin: Vector2, base_y: float, yaw: float) -> Dictionary:
	if state == null or state.roads.is_empty():
		return {}
	var normal := Vector2(0.0, 1.0).rotated(-yaw)
	var wall_at := origin + normal * 0.9
	var probe := wall_at + normal * 0.95
	var best_d := Frontage.APRON_REACH + 0.05
	var best_point := Vector2.ZERO
	var best_road_id := ""
	var best_outward := INF
	for road: Dictionary in state.roads:
		var pts: Array = road.get("points", [])
		var half_w := float(road.get("width", 1.25)) * 0.5
		for i in range(1, pts.size()):
			var a := Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))
			var b := Vector2(float(pts[i][0]), float(pts[i][1]))
			var nearest := Geometry2D.get_closest_point_to_segment(probe, a, b)
			var delta := nearest - wall_at
			var outward := delta.dot(normal)
			var lateral := absf(delta.cross(normal))
			if outward < 0.05 or outward > Frontage.APRON_REACH + half_w * 0.45:
				continue
			if lateral > Frontage.APRON_LATERAL + half_w * 0.35:
				continue
			if state.water_clearance(wall_at.lerp(nearest, 0.5)) <= 0.14:
				continue
			var road_y: float = float(state.street_height(nearest))
			if absf(road_y - base_y) > 0.65:
				continue
			var edge_dist := maxf(0.0, outward - half_w * 0.35)
			if edge_dist <= Frontage.APRON_REACH and outward < best_outward:
				best_outward = outward
				best_d = wall_at.distance_to(nearest)
				best_point = nearest
				best_road_id = str(road.get("id", ""))
	if best_road_id.is_empty():
		return {}
	return {
		"road_id": best_road_id,
		"wall_at": wall_at,
		"road_at": best_point,
		"normal": normal,
		"distance": best_d,
		"needs_apron": best_d >= 0.52,
	}

static func apply(renderer, root: Node3D, house: Dictionary, cell: Dictionary, valid: bool, yaw: float) -> void:
	if renderer == null or root == null or not cell.has("origin"):
		return
	var origin := Vector2(float(cell.origin[0]), float(cell.origin[1]))
	var base_y := float(cell.get("base_y", house.get("base_y", 0.0)))
	var unit: float = float(renderer.UNIT)
	var half := unit * 0.5 + 0.03
	var gold := Color("f5cf72") if valid else Color("f27362")
	var gold_deep := Color("d99e3e") if valid else Color("d95244")
	var apron_col := Color("f2d586") if valid else Color("f27362")

	var mat_solid := _glow_mat(Color(gold.r, gold.g, gold.b, 0.94), gold, 0.42)
	var mat_pad := _glow_mat(Color(gold_deep.r, gold_deep.g, gold_deep.b, 0.46), gold, 0.25)
	var mat_frame := _glow_mat(Color(gold.r, gold.g, gold.b, 0.96), gold, 0.55)

	# Local-space front door indicator (root is already rotated by Frame.apply to `yaw`, so +Z is front)
	var indicator := Node3D.new()
	indicator.name = "PrebuildDoorIndicator"
	root.add_child(indicator)

	var ox := origin.x
	var oz := origin.y
	var y_ground := base_y + 0.055
	var z_wall := oz + half

	# 1. Warm-gold doorway frame outline on the front wall so door face is unmistakable at any pitch
	var door_w := 0.68
	var door_h := 1.18
	for sx: float in [-0.5, 0.5]:
		var jamb: MeshInstance3D = renderer._box(indicator, Vector3(0.048, door_h, 0.048), Vector3(ox + sx * door_w, base_y + door_h * 0.5 + 0.04, z_wall + 0.02), mat_frame)
		jamb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lintel: MeshInstance3D = renderer._box(indicator, Vector3(door_w + 0.08, 0.055, 0.055), Vector3(ox, base_y + door_h + 0.04, z_wall + 0.02), mat_frame)
	lintel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sill: MeshInstance3D = renderer._box(indicator, Vector3(door_w + 0.14, 0.04, 0.09), Vector3(ox, base_y + 0.05, z_wall + 0.05), mat_frame)
	sill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 2. Warm golden welcome mat + crisp outward pointing arrow on the ground outside front wall
	var mat_mesh: MeshInstance3D = renderer._box(indicator, Vector3(0.92, 0.026, 0.48), Vector3(ox, y_ground, z_wall + 0.28), mat_pad)
	mat_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx: float in [-0.46, 0.46]:
		var edge: MeshInstance3D = renderer._box(indicator, Vector3(0.036, 0.032, 0.48), Vector3(ox + sx, y_ground + 0.004, z_wall + 0.28), mat_solid)
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var front_edge: MeshInstance3D = renderer._box(indicator, Vector3(0.95, 0.032, 0.036), Vector3(ox, y_ground + 0.004, z_wall + 0.52), mat_solid)
	front_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Outward arrow shaft + wide bright arrowhead
	var shaft: MeshInstance3D = renderer._box(indicator, Vector3(0.14, 0.032, 0.34), Vector3(ox, y_ground + 0.012, z_wall + 0.30), mat_solid)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var arrow_y := y_ground + 0.032
	var arrow_verts := [
		Vector3(ox - 0.34, arrow_y, z_wall + 0.44),
		Vector3(ox, arrow_y, z_wall + 0.88),
		Vector3(ox + 0.34, arrow_y, z_wall + 0.44),
	]
	var head: MeshInstance3D = renderer._triangles(indicator, arrow_verts, gold)
	head.material_override = mat_frame
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3. Expected road connection apron ribbon (in world coordinates converted to root local space)
	var link := find_expected_road_link(renderer.state, origin, base_y, yaw) if valid else {}
	if not link.is_empty():
		_build_apron_preview(renderer, root, link, apron_col, gold)

	var normal := Vector2(0.0, 1.0).rotated(-yaw)
	root.set_meta("prebuild_door_preview", {
		"yaw": yaw,
		"origin": origin,
		"wall_at": origin + normal * 0.9,
		"normal": normal,
		"road_link": link,
	})

static func _build_apron_preview(renderer, root: Node3D, link: Dictionary, apron_col: Color, border_col: Color) -> void:
	var inv := root.transform.affine_inverse()
	var wall_at: Vector2 = link.wall_at
	var road_at: Vector2 = link.road_at
	var normal: Vector2 = link.normal
	var start_p := wall_at + normal * 0.24
	var span := start_p.distance_to(road_at)
	if span < 0.12:
		return
	var dir := (road_at - start_p).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var half_w := 0.44
	var steps := clampi(ceili(span / 0.35), 2, 7)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var border_st := SurfaceTool.new()
	border_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in range(steps):
		var t0 := float(s) / float(steps)
		var t1 := float(s + 1) / float(steps)
		var p0 := start_p.lerp(road_at, t0)
		var p1 := start_p.lerp(road_at, t1)
		var w0 := half_w * lerpf(1.0, 1.18, t0)
		var w1 := half_w * lerpf(1.0, 1.18, t1)
		var pts := [
			_local_surface(renderer.state, inv, p0 - perp * w0, 0.055),
			_local_surface(renderer.state, inv, p0 + perp * w0, 0.055),
			_local_surface(renderer.state, inv, p1 + perp * w1, 0.055),
			_local_surface(renderer.state, inv, p1 - perp * w1, 0.055),
		]
		_add_quad(st, pts[0], pts[1], pts[2], pts[3])
		# Glowing curb edges on both sides of the expected stone apron
		for side_sign: float in [-1.0, 1.0]:
			var e0a := _local_surface(renderer.state, inv, p0 + perp * (side_sign * (w0 - 0.04)), 0.068)
			var e0b := _local_surface(renderer.state, inv, p0 + perp * (side_sign * (w0 + 0.04)), 0.068)
			var e1b := _local_surface(renderer.state, inv, p1 + perp * (side_sign * (w1 + 0.04)), 0.068)
			var e1a := _local_surface(renderer.state, inv, p1 + perp * (side_sign * (w1 - 0.04)), 0.068)
			_add_quad(border_st, e0a, e0b, e1b, e1a)

	var ribbon := MeshInstance3D.new()
	ribbon.name = "PrebuildDoorApronPreview"
	ribbon.mesh = st.commit()
	ribbon.material_override = _glow_mat(Color(apron_col.r, apron_col.g, apron_col.b, 0.44), apron_col, 0.35)
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ribbon)

	var borders := MeshInstance3D.new()
	borders.name = "PrebuildDoorApronBorders"
	borders.mesh = border_st.commit()
	borders.material_override = _glow_mat(Color(border_col.r, border_col.g, border_col.b, 0.92), border_col, 0.52)
	borders.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(borders)

	# Road-side landing beacon disc at road_at
	var road_local := _local_surface(renderer.state, inv, road_at, 0.07)
	var beacon: MeshInstance3D = renderer._cylinder(root, 0.24, 0.24, 0.03, road_local, _glow_mat(Color(border_col.r, border_col.g, border_col.b, 0.90), border_col, 0.62), 18)
	beacon.name = "PrebuildDoorRoadBeacon"
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _local_surface(state: RefCounted, inv: Transform3D, p: Vector2, lift: float) -> Vector3:
	var y: float = float(state.street_height(p)) + lift
	return inv * Vector3(p.x, y, p.y)

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)

static func _glow_mat(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat
