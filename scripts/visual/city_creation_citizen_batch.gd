extends Node3D
## Screen-height-based MultiMesh batching layer for far-range citizens.
## Uses projected pixel height (FOV- and ortho-aware) so 30° telephoto gameplay
## views keep full Node3D avatars, while distant overview crowds (< 14 px tall)
## batch into a single grounded head+coat silhouette MultiMesh draw call.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MAX_BATCHED := 640
const CITIZEN_HEIGHT_M := 0.62
const ENTER_BATCH_PX := 14.0
const EXIT_BATCH_PX := 17.0

var demo: Node3D
var _mm_node: MultiMeshInstance3D
var _mm: MultiMesh
var _batched_ids: Dictionary = {}
var _batched_count := 0
var _detailed_count := 0
var _accum := 0.0

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_citizen_batch.gd").new()
	node.name = "CitizenFarBatchLayer"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("citizen_batch_layer", node)
	return node

static func _build_silhouette_mesh() -> ArrayMesh:
	# Grounded head + tapered coat figurine silhouette (feet at y = 0.0, top at ~0.62m).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coat := CylinderMesh.new()
	coat.top_radius = 0.095
	coat.bottom_radius = 0.145
	coat.height = 0.42
	coat.radial_segments = 8
	coat.rings = 1
	st.set_color(Color(1.0, 1.0, 1.0))
	st.append_from(coat, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.21, 0.0)))
	var head := SphereMesh.new()
	head.radius = 0.095
	head.height = 0.19
	head.radial_segments = 8
	head.rings = 4
	st.set_color(Color(1.38, 1.24, 1.12))
	st.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.515, 0.0)))
	st.generate_normals()
	return st.commit()

func _ready() -> void:
	_mm_node = MultiMeshInstance3D.new()
	_mm_node.name = "CitizenFarMultiMesh"
	_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = _build_silhouette_mesh()
	SafeInstances.initialize(_mm, MAX_BATCHED)
	_mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	_mm_node.material_override = mat
	_mm_node.multimesh = _mm
	add_child(_mm_node)

func _coat_color(seed_val: int) -> Color:
	const PALETTE := [
		Color("355e50"), Color("b86b4b"), Color("c99b4c"),
		Color("4d6b8a"), Color("8d5c6c"), Color("6c7f52"),
	]
	return PALETTE[posmod(seed_val, PALETTE.size())]

func _process(delta: float) -> void:
	if demo == null or demo.life == null or demo.camera == null:
		return
	_accum += delta
	if _accum < 0.05: # 20Hz smooth far-crowd update
		return
	_accum = 0.0
	sync_from_life(demo.life, demo.camera)

func sync_from_life(life: Node3D, cam: Camera3D) -> void:
	if life == null or cam == null:
		return
	var cam_pos := cam.global_position
	var vp := cam.get_viewport()
	var vp_h := float(vp.get_visible_rect().size.y) if vp != null else 0.0
	var viewport_h := vp_h if vp_h >= 240.0 else 900.0
	var ortho := cam.projection == Camera3D.PROJECTION_ORTHOGONAL
	var proj_scale := (viewport_h / maxf(0.1, cam.size)) if ortho else (viewport_h / maxf(0.01, 2.0 * tan(deg_to_rad(clampf(cam.fov, 5.0, 140.0)) * 0.5)))
	var t := float(life.time)
	var batch_idx := 0
	var detailed := 0
	var next_batched := {}
	for i in range(life.residents.size()):
		var r: Dictionary = life.residents[i]
		var node: Node3D = r.get("node")
		if node == null or not is_instance_valid(node) or node.get_child_count() == 0:
			continue
		var body: Node3D = node.get_child(0)
		var motion: RefCounted = r.get("offscreen_motion")
		if motion != null:
			# Already offscreen-culled by CitizenSchedule
			continue
		var hid := str(r.home_id)
		var special: bool = r.has("cafe_visit") or r.has("solo_listen") or r.has("balcony_visit") or r.has("bench_visit") or r.has("greeting_until")
		var pos := node.position
		var dist := maxf(0.5, cam_pos.distance_to(pos))
		var px_height := (CITIZEN_HEIGHT_M * proj_scale) if ortho else (CITIZEN_HEIGHT_M * proj_scale / dist)
		var was_batched := _batched_ids.has(hid)
		var should_batch := (not special) and ((was_batched and px_height <= EXIT_BATCH_PX) or (not was_batched and px_height <= ENTER_BATCH_PX))
		if should_batch and batch_idx < MAX_BATCHED:
			body.visible = false
			var bob := absf(sin(t * 7.5 + float(i) * 1.37)) * 0.045 if not bool(r.get("paused", false)) else 0.0
			var xform := Transform3D(Basis(Vector3.UP, node.rotation.y), pos + Vector3(0.0, bob, 0.0))
			SafeInstances.safe_set_instance(_mm, batch_idx, xform)
			_mm.set_instance_color(batch_idx, _coat_color(hash(hid)))
			next_batched[hid] = true
			batch_idx += 1
		else:
			if was_batched:
				body.visible = true
			detailed += 1
	_batched_ids = next_batched
	_batched_count = batch_idx
	_detailed_count = detailed
	_mm.visible_instance_count = batch_idx
	_mm_node.visible = batch_idx > 0

func stats() -> Dictionary:
	return {
		"batched_count": _batched_count,
		"detailed_count": _detailed_count,
		"draw_calls_saved": maxi(0, _batched_count - (1 if _batched_count > 0 else 0)),
	}
