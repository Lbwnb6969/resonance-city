extends RefCounted
## Era-specific Worker geometry emitters for Clockwork & Modern_Eco residential houses.
## Feeds flat primitives into C++ CityHouseMeshBaker with exact visual parity.
const AlpinePlan := preload("res://scripts/world/city_creation_alpine_plan.gd")
const ConsPlan := preload("res://scripts/world/city_creation_conservatory_plan.gd")
const Variants := preload("res://scripts/world/city_creation_architecture_variants.gd")

enum Bucket {
	SOLID = 0, SOLID_DS = 1, WALL_PLASTER = 2, COMP_STONE = 3, COMP_TIMBER = 4,
	COMP_TERRA = 5, JOINED_ROOF = 6, PHASE_LAMP = 7, CLOCKWORK_BRICK = 8,
	COMP_SLATE_DS = 9, COMP_CANTILEVER = 10, BRONZE = 11, GLASS_DARK = 12, MODERN_GLASS = 13
}

static func emit_clockwork_facade(baker: RefCounted, xf: Transform3D, level: int, is_door: bool, p: Array) -> void:
	var stone := Color("d4bd97")
	var bronze := Color("b3975e")
	for side: float in [-1.0, 1.0]:
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(side * 0.80, 1.43, 0.11)), Vector3(0.14, 0.13, 0.13), stone)
		baker.add_box(Bucket.BRONZE, xf * Transform3D(Basis.IDENTITY, Vector3(side * 0.80, 1.28, 0.09)), Vector3(0.07, 0.20, 0.15), bronze)
	if level > 0 and not is_door:
		for x: float in [-0.49, 0.49]:
			baker.add_box(Bucket.BRONZE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.0, 0.145)), Vector3(0.03, 0.54, 0.06), bronze)
	# Classic HouseStyles cornice bead & dentils (also run on classic clockwork walls)
	var cornice: Color = p[0].lerp(Color("dbccac"), 0.72)
	baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.487, 0.092)), Vector3(1.78, 0.027, 0.16), cornice)
	for dx: float in [-0.77, -0.58, -0.39, 0.39, 0.58, 0.77]:
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(dx, 1.454, 0.100)), Vector3(0.064, 0.055, 0.18), cornice)

static func emit_clockwork_roofs(context: Node3D, baker: RefCounted, house: Dictionary, records: Array, colliders: Array) -> Array:
	var metas: Array = []
	var slate_col := Color("45585c")
	var copper := Color("b3975e")
	var stone := Color("ddcba7")
	var glass := Color("718c82")
	var state: RefCounted = context.state
	var skip_dormers := Variants.dormer_supported(state, house) and not Variants.dormer(house).is_empty()
	var roof_cons: Dictionary = ConsPlan.for_house(state, house)
	var cons_cells: Array = roof_cons.get("cell_ids", []) if bool(roof_cons.get("on_roof", false)) else []
	for rec: Dictionary in records:
		metas.append(rec.metadata)
		var arr: Array = rec.arrays
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		baker.add_raw_indexed(Bucket.COMP_SLATE_DS, Transform3D.IDENTITY, verts, norms, uvs, idx, slate_col)
		if not verts.is_empty():
			var lo := verts[0]; var hi := verts[0]
			for v: Vector3 in verts:
				lo = lo.min(v); hi = hi.max(v)
			var sz := (hi - lo).max(Vector3(0.05, 0.05, 0.05))
			colliders.append({"size": sz, "at": (lo + hi) * 0.5, "cell": rec.cell})
		if skip_dormers or str(rec.cell.id) in cons_cells:
			continue
		var center: Vector2 = rec.center
		var base_h := float(rec.base)
		for side: Vector2 in [Vector2.UP, Vector2.DOWN]:
			var at := center + side * 0.68
			baker.add_box(Bucket.COMP_STONE, Transform3D(Basis.IDENTITY, Vector3(at.x, base_h + 0.63, at.y)), Vector3(0.47, 0.46, 0.12), stone)
			baker.add_box(Bucket.GLASS_DARK, Transform3D(Basis.IDENTITY, Vector3(at.x, base_h + 0.66, at.y + side.y * 0.065)), Vector3(0.30, 0.30, 0.135), glass)
			baker.add_box(Bucket.BRONZE, Transform3D(Basis.IDENTITY, Vector3(at.x, base_h + 0.90, at.y)), Vector3(0.55, 0.06, 0.22), copper)
	return metas

static func emit_modern_facade(baker: RefCounted, xf: Transform3D, kind: int, is_door: bool, p: Array, direction: Vector2i, glow_panes: Array) -> void:
	var wood: Color = p[2].lerp(Color("ad845b"), 0.48)
	var stone: Color = p[0].lerp(Color("b8b3a0"), 0.55)
	if kind == AlpinePlan.Kind.SPLIT_GABLE_CHALET:
		for side: float in [-1.0, 1.0]:
			baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(side * 0.72, 0.85, 0.06)), Vector3(0.34, 1.47, 0.17), wood)
		for y: float in [0.29, 0.45, 1.39, 1.55]:
			baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.06)), Vector3(1.76, 0.11, 0.16), wood)
		if not is_door:
			baker.add_box(Bucket.MODERN_GLASS, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.95, 0.10)), Vector3(1.06, 0.78, 0.04), Color.WHITE)
			glow_panes.append({"xf": xf, "at": Vector3(0.0, 0.95, 0.125), "size": Vector2(1.06, 0.78)})
	else:
		baker.add_box(Bucket.MODERN_GLASS, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.86, 0.02)), Vector3(1.65, 1.38, 0.035), Color.WHITE)
		glow_panes.append({"xf": xf, "at": Vector3(0.0, 0.86, 0.045), "size": Vector2(1.65, 1.38)})
		var side := -1.0 if direction.x + direction.y < 0 else 1.0
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(side * 0.77, 0.84, 0.07)), Vector3(0.22, 1.47, 0.26), stone)
		for x: float in [-0.82, 0.0, 0.82]:
			baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.85, 0.08)), Vector3(0.045, 1.46, 0.08), wood)
		baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.55, 0.08)), Vector3(1.82, 0.09, 0.22), wood)
	if is_door:
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.72, 0.12)), Vector3(0.50, 1.16, 0.045), Color("526d60"))
		baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(0.17, 0.75, 0.16)), Vector3(0.025, 0.22, 0.06), wood)

static func _emit_prism(baker: RefCounted, xf: Transform3D, top: Array[Vector3], col: Color) -> void:
	var low: Array[Vector3] = []
	for pt: Vector3 in top: low.append(pt - Vector3(0.0, 0.08, 0.0))
	var tris := PackedVector3Array([
		top[0], top[1], top[2], top[0], top[2], top[3],
		low[0], low[2], low[1], low[0], low[3], low[2],
	])
	for i in range(4):
		var j := (i + 1) % 4
		tris.append_array(PackedVector3Array([low[i], top[i], top[j], low[i], top[j], low[j]]))
	baker.add_triangles(Bucket.COMP_SLATE_DS, xf, tris, PackedVector2Array(), col, true)

static func _emit_beam(baker: RefCounted, xf: Transform3D, a: Vector3, b: Vector3, thickness: float, col: Color) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.0001: return
	var up := Vector3.UP if absf(delta.normalized().y) < 0.95 else Vector3.RIGHT
	var bmat := Basis.looking_at(delta.normalized(), up)
	baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(bmat, (a + b) * 0.5), Vector3(thickness, thickness, length), col)

static func emit_modern_roof(context: Node3D, baker: RefCounted, house: Dictionary, cell: Dictionary, cell_pos: Vector3, kind: int, front: Vector2i, p: Array, colliders: Array) -> Dictionary:
	var xf := Transform3D(Basis(Vector3.UP, atan2(float(front.x), float(front.y))), cell_pos)
	var y := (int(cell.level) + 1) * 1.7
	var wood: Color = p[2].lerp(Color("ad845b"), 0.48)
	var slate := Color("52636a")
	var join: Array[bool] = AlpinePlan.seams(context.state, house, cell, front)
	var back := -0.9 if join[0] else -1.08
	var forward := 0.9 if join[1] else 1.08
	if kind == AlpinePlan.Kind.SPLIT_GABLE_CHALET:
		var a := Vector3(-1.06, y + 0.03, back); var b := Vector3(0.23, y + 0.73, back); var c := Vector3(1.06, y + 0.16, back)
		var dz := Vector3(0.0, 0.0, forward - back)
		_emit_prism(baker, xf, [a, a + dz, b + dz, b], slate)
		_emit_prism(baker, xf, [b, b + dz, c + dz, c], slate)
		for x: float in [-1.02, 1.02]:
			baker.add_box(Bucket.COMP_CANTILEVER, xf * Transform3D(Basis.IDENTITY, Vector3(x, y + (0.10 if x > 0.0 else -0.02), (back + forward) * 0.5)), Vector3(0.10, 0.085, forward - back), p[2])
		for side: float in [-1.0, 1.0]:
			for i in range(6):
				var z := lerpf(back + 0.15, forward - 0.15, float(i) / 5.0)
				baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(side * 0.948, y + (0.046 if side > 0.0 else -0.032), z)), Vector3(0.20, 0.046, 0.074), wood)
		baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(0.23, y + 0.69, (back + forward) * 0.5)), Vector3(0.095, 0.095, forward - back), wood)
		for index in range(2):
			if join[index]: continue
			var z := back + 0.08 if index == 0 else forward - 0.08
			var pts := PackedVector3Array([Vector3(-0.91, y, z), Vector3(0.91, y + 0.13, z), Vector3(0.23, y + 0.69, z)])
			if index == 0: pts = PackedVector3Array([pts[2], pts[1], pts[0]])
			baker.add_triangles(Bucket.COMP_TIMBER, xf, pts, PackedVector2Array(), wood, true)
			for i in range(4):
				var t := float(i + 1) / 5.0
				baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(0.23 * t, y + 0.69 * t, z + 0.025 * (1.0 if index == 1 else -1.0))), Vector3(1.70 * (1.0 - t), 0.035, 0.06), wood)
			var side_s := 1.0 if index == 1 else -1.0
			for x: float in [-0.73, 0.73]:
				var roof_top := lerpf(0.03, 0.73, (x + 1.06) / 1.29) if x < 0.0 else lerpf(0.73, 0.16, (x - 0.23) / 0.83)
				var h := y + roof_top - 0.08 - 0.032
				baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(x, h, side_s * 0.956)), Vector3(0.095, 0.094, 0.276), wood)
				_emit_beam(baker, xf, Vector3(x, y - 0.07, side_s * 0.866), Vector3(x, h - 0.030, side_s * 1.045), 0.065, wood)
		colliders.append({"size": Vector3(2.12, 0.78, forward - back), "at": xf * Vector3(0.0, y + 0.34, (back + forward) * 0.5), "cell": cell})
	else:
		_emit_prism(baker, xf, [Vector3(-1.07, y + 0.07, -1.02), Vector3(-1.07, y + 0.60, 1.12), Vector3(1.07, y + 0.60, 1.12), Vector3(1.07, y + 0.07, -1.02)], slate)
		baker.add_box(Bucket.MODERN_GLASS, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y + 0.31, 0.90)), Vector3(1.74, 0.47, 0.035), Color.WHITE)
		for side: float in [-1.0, 1.0]:
			var pts := PackedVector3Array([Vector3(side * 0.9, y, -0.9), Vector3(side * 0.9, y, 0.9), Vector3(side * 0.9, y + 0.55, 0.9)])
			baker.add_triangles(Bucket.MODERN_GLASS, xf, pts, PackedVector2Array(), Color.WHITE, true)
			baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis(Vector3.RIGHT, -atan2(0.53, 2.14)), Vector3(side * 0.90, y + 0.31, 0.02)), Vector3(0.065, 0.065, 2.18), wood)
		baker.add_box(Bucket.COMP_TIMBER, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, y + 0.56, 1.08)), Vector3(2.14, 0.09, 0.12), wood)
		colliders.append({"size": Vector3(2.14, 0.62, 2.14), "at": xf * Vector3(0.0, y + 0.30, 0.05), "cell": cell})
	return {"cell_id": str(cell.id), "roof_y": float(house.get("base_y", 0.0)) + y, "cantilever": [0.16, 0.17, 0.12][kind],
		"alpine_kind": kind, "archetype": posmod(hash([str(house.id), int(cell.x), int(cell.z), int(cell.level)]), 4),
		"front": front, "joined_ends": join, "lawn": false}

static func emit_passage_wall(baker: RefCounted, wall_xf: Transform3D, opening: Dictionary, wall_bucket: int, wall_col: Color, cell_id: String, ridge_colliders: Array) -> void:
	const Arch := preload("res://scripts/visual/city_creation_architecture.gd")
	var offset := float(opening.offset)
	var radius := float(opening.half_width)
	var half := Arch.HALF; var height := Arch.HEIGHT; var spring := Arch.SPRING; var rise := Arch.RISE; var segs := Arch.SEGMENTS
	var polygons: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(-half, 0.0), Vector2(offset - radius, 0.0), Vector2(offset - radius, height), Vector2(-half, height)]),
		PackedVector2Array([Vector2(offset + radius, 0.0), Vector2(half, 0.0), Vector2(half, height), Vector2(offset + radius, height)]),
	]
	for i in range(segs):
		var a := Arch._arch(offset, radius, float(i) / float(segs))
		var b := Arch._arch(offset, radius, float(i + 1) / float(segs))
		polygons.append(PackedVector2Array([a, b, Vector2(b.x, height), Vector2(a.x, height)]))
	var faces := PackedVector3Array()
	for poly: PackedVector2Array in polygons:
		faces.append_array(PackedVector3Array(Arch._extrude(poly, 0.13)))
	baker.add_triangles(wall_bucket, wall_xf, faces, PackedVector2Array(), wall_col, true)
	var world_faces := PackedVector3Array()
	world_faces.resize(faces.size())
	for i in range(faces.size()): world_faces[i] = wall_xf * faces[i]
	ridge_colliders.append({"cell_id": cell_id, "faces": world_faces, "arch": true})
	var trim := Color("e4d4b2")
	var thickness := 0.075; var depth := 0.19
	for sign_val: float in [-1.0, 1.0]:
		var w := minf(thickness, half - absf(offset + sign_val * radius))
		if w <= 0.001: continue
		for course in range(4):
			var ch := spring / 4.0 - 0.012
			baker.add_box(Bucket.SOLID, wall_xf * Transform3D(Basis.IDENTITY, Vector3(offset + sign_val * (radius + w * 0.5), float(course) * spring / 4.0 + ch * 0.5, 0.028)), Vector3(w, ch, depth), trim.darkened(float(course % 2) * 0.035))
	for i in range(segs):
		var t0 := (float(i) + 0.045) / float(segs); var t1 := (float(i + 1) - 0.045) / float(segs)
		var a := Arch._arch(offset, radius, t0); var b := Arch._arch(offset, radius, t1)
		var c := Arch._arch(offset, radius + thickness, t1, rise + thickness)
		var d := Arch._arch(offset, radius + thickness, t0, rise + thickness)
		c.x = clampf(c.x, -half, half); d.x = clampf(d.x, -half, half)
		baker.add_triangles(Bucket.SOLID_DS, wall_xf, PackedVector3Array(Arch._extrude(PackedVector2Array([a, b, c, d]), depth)), PackedVector2Array(), trim.darkened(float(i % 3) * 0.025), true)
	baker.add_box(Bucket.SOLID, wall_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, height - 0.06, 0.02)), Vector3(1.8 + 0.07, 0.11, 0.20), Color("f1e5cc"))

static func emit_arcade_outer(baker: RefCounted, outer_xf: Transform3D, p: Array, cell_id: String, side: Vector2i, ridge_colliders: Array) -> Dictionary:
	const Arcade := preload("res://scripts/visual/city_creation_arcade.gd")
	const Arch := preload("res://scripts/visual/city_creation_architecture.gd")
	var base_col: Color = p[0].lerp(Color("c9c5ae"), 0.72)
	var trim_col := Color("ded4b9")
	var half := Arcade.HALF; var half_op := Arcade.HALF_OPENING; var spring := Arcade.SPRING
	var rise := Arcade.RISE; var height := Arcade.HEIGHT; var depth := Arcade.DEPTH; var segs := Arcade.SEGMENTS
	var upper := PackedVector3Array()
	for s: float in [-1.0, 1.0]:
		var lo := -half if s < 0.0 else half_op
		var hi := -half_op if s < 0.0 else half
		upper.append_array(PackedVector3Array(Arch._extrude(PackedVector2Array([Vector2(lo, spring), Vector2(hi, spring), Vector2(hi, height), Vector2(lo, height)]), depth)))
	for i in range(segs):
		var a := Arcade._arch(float(i) / float(segs), half_op, rise, false)
		var b := Arcade._arch(float(i + 1) / float(segs), half_op, rise, false)
		upper.append_array(PackedVector3Array(Arch._extrude(PackedVector2Array([a, b, Vector2(b.x, height), Vector2(a.x, height)]), depth)))
	baker.add_triangles(Bucket.COMP_STONE, outer_xf, upper, PackedVector2Array(), base_col, true)
	var world_faces := PackedVector3Array()
	world_faces.resize(upper.size())
	for i in range(upper.size()): world_faces[i] = outer_xf * upper[i]
	ridge_colliders.append({"cell_id": cell_id, "faces": world_faces, "arch": true})
	var courses: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in range(segs):
		var t0 := (float(i) + 0.035) / float(segs); var t1 := (float(i + 1) - 0.035) / float(segs)
		var a := Arcade._arch(t0, half_op, rise, false); var b := Arcade._arch(t1, half_op, rise, false)
		var c := Arcade._arch(t1, half_op + 0.075, rise + 0.075, false); var d := Arcade._arch(t0, half_op + 0.075, rise + 0.075, false)
		courses[i % 3].append_array(PackedVector3Array(Arch._extrude(PackedVector2Array([a, b, c, d]), depth + 0.035)))
	for tone in range(3):
		baker.add_triangles(Bucket.COMP_STONE, outer_xf, courses[tone], PackedVector2Array(), trim_col.darkened(float(tone) * 0.025), true)
	var key_cut := PackedVector2Array([Vector2(-0.054, 1.386), Vector2(0.054, 1.386), Vector2(0.080, 1.496), Vector2(-0.080, 1.496)])
	baker.add_triangles(Bucket.COMP_STONE, outer_xf, PackedVector3Array(Arch._extrude(key_cut, depth + 0.075)), PackedVector2Array(), trim_col.lightened(0.12), true)
	for s: float in [-1.0, 1.0]:
		var x := s * 0.775
		baker.add_cylinder(Bucket.COMP_STONE, outer_xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.445, 0.0)), 0.067, 0.075, 0.57, 12, base_col)
		baker.add_box(Bucket.COMP_STONE, outer_xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.0425, 0.0)), Vector3(0.22, 0.085, 0.20), trim_col)
		baker.add_box(Bucket.COMP_STONE, outer_xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.1275, 0.0)), Vector3(0.17, 0.085, 0.17), base_col)
		baker.add_cylinder(Bucket.COMP_STONE, outer_xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.169, 0.0)), 0.095, 0.079, 0.031, 8, trim_col)
		baker.add_cylinder(Bucket.COMP_STONE, outer_xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.748, 0.0)), 0.087, 0.087, 0.055, 12, trim_col)
		baker.add_box(Bucket.COMP_STONE, outer_xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.792, 0.0)), Vector3(0.225, 0.070, 0.20), trim_col)
	baker.add_box(Bucket.COMP_STONE, outer_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, height - 0.055, 0.0)), Vector3(1.8, 0.10, 0.205), trim_col)
	return {"cell_id": cell_id, "side": side, "retreat": Arcade.RETREAT, "clear_height": spring + rise, "opening_width": half_op * 2.0, "names": ["ArcadeSpandrel", "ArcadeColumn", "ArcadeCornice"]}
