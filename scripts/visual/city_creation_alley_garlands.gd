extends Node3D
## Cozy Overhead Fairy-Lantern Garlands ("巷陌灯串"):
## Strings delicate catenary cords with tiny warm amber lantern bulbs across nearby
## 1-story & multi-story houses in enclosed courtyards and cozy lanes.
## Phase-gated: subtle warm linen bulbs by day, luminous amber glow at dusk & starlit night.
## Pure read-only visual presentation; zero State writes or physics collision.

const MIN_SPAN := 1.65
const MAX_SPAN := 5.60
const MAX_STRANDS := 18

var demo: Node3D
var _root: Node3D
var _cord_mat: StandardMaterial3D
var _bulb_mat: StandardMaterial3D
var _stamp: Array = []
var _glow_val := 0.0

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_alley_garlands.gd").new()
	node.name = "AlleyFairyGarlands"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("alley_garlands", node)
	return node

func _ready() -> void:
	_cord_mat = StandardMaterial3D.new()
	_cord_mat.albedo_color = Color("524336")
	_cord_mat.roughness = 0.92
	_bulb_mat = StandardMaterial3D.new()
	_bulb_mat.albedo_color = Color("fae8b8")
	_bulb_mat.roughness = 0.25
	_bulb_mat.emission_enabled = true
	_bulb_mat.emission = Color("ffba52")
	_bulb_mat.emission_energy_multiplier = 0.0
	_root = Node3D.new()
	_root.name = "GarlandStrands"
	add_child(_root)

func _house_eave_center(house: Dictionary) -> Vector3:
	var origin := Vector2(float(house.origin[0]), float(house.origin[1]))
	var base_y := float(house.get("base_y", 0.0))
	var sum := Vector2.ZERO
	var count := 0
	var max_lvl := 0
	for cell: Dictionary in house.cells:
		if str(cell.get("kind", "room")) != "room":
			continue
		sum += Vector2(float(cell.x), float(cell.z)) * 1.8
		count += 1
		max_lvl = maxi(max_lvl, int(cell.get("level", 0)))
	var local_avg := sum / float(maxi(1, count))
	var world_xz := origin + local_avg.rotated(float(house.get("yaw", 0.0)))
	var eave_y := base_y + float(mini(max_lvl, 1) + 1) * 1.7 + 0.06
	return Vector3(world_xz.x, eave_y, world_xz.y)

func _rebuild(city: RefCounted) -> void:
	for child: Node in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	var houses: Array = city.houses
	if houses.size() < 2:
		return
	var centers: Array[Vector3] = []
	for h: Dictionary in houses:
		centers.append(_house_eave_center(h))

	var used_pairs: Dictionary = {}
	var strand_count := 0
	for i in range(houses.size()):
		if strand_count >= MAX_STRANDS:
			break
		var a := centers[i]
		var best_j := -1
		var best_d := INF
		for j in range(i + 1, houses.size()):
			var b := centers[j]
			if absf(a.y - b.y) > 1.35:
				continue
			var d := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
			if d < MIN_SPAN or d > MAX_SPAN:
				continue
			if d < best_d:
				best_d = d
				best_j = j
		if best_j < 0:
			continue
		var pk := Vector2i(i, best_j)
		if used_pairs.has(pk):
			continue
		used_pairs[pk] = true
		var b := centers[best_j]
		var dir_xz := Vector2(b.x - a.x, b.z - a.z).normalized()
		# Start & end on the facing outer eaves (inset ~0.92m from each house center)
		var p0 := Vector3(a.x + dir_xz.x * 0.90, a.y, a.z + dir_xz.y * 0.90)
		var p1 := Vector3(b.x - dir_xz.x * 0.90, b.y, b.z - dir_xz.y * 0.90)
		if p0.distance_to(p1) < 0.75:
			continue
		_build_strand(p0, p1, strand_count)
		strand_count += 1

func _build_strand(p0: Vector3, p1: Vector3, idx: int) -> void:
	var span := p0.distance_to(p1)
	var sag := clampf(span * 0.11, 0.14, 0.46)
	var strand := Node3D.new()
	strand.name = "Garland_%d" % idx
	var mid := (p0 + p1) * 0.5
	strand.position = mid
	_root.add_child(strand)

	var a := p0 - mid
	var b := p1 - mid
	var segs := 8
	var cord_cyl := CylinderMesh.new()
	cord_cyl.top_radius = 0.008
	cord_cyl.bottom_radius = 0.008
	cord_cyl.radial_segments = 4

	var prev := a
	for s in range(1, segs + 1):
		var u := float(s) / float(segs)
		var cur := a.lerp(b, u) - Vector3.UP * (4.0 * sag * u * (1.0 - u))
		var seg_vec := cur - prev
		var seg_len := seg_vec.length()
		if seg_len > 0.01:
			var seg_mesh := MeshInstance3D.new()
			var cmesh := cord_cyl.duplicate()
			cmesh.height = seg_len
			seg_mesh.mesh = cmesh
			seg_mesh.material_override = _cord_mat
			seg_mesh.position = (prev + cur) * 0.5
			seg_mesh.quaternion = Quaternion(Vector3.UP, seg_vec / seg_len)
			seg_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			strand.add_child(seg_mesh)
		prev = cur

	# Hanging warm amber paper lanterns along the catenary curve
	var bulbs := clampi(int(roundf(span / 0.58)), 3, 7)
	var bulb_sphere := SphereMesh.new()
	bulb_sphere.radius = 0.056
	bulb_sphere.height = 0.135
	bulb_sphere.radial_segments = 8
	bulb_sphere.rings = 5
	for k in range(bulbs):
		var u := float(k + 1) / float(bulbs + 1)
		var pt := a.lerp(b, u) - Vector3.UP * (4.0 * sag * u * (1.0 - u))
		var bulb := MeshInstance3D.new()
		bulb.mesh = bulb_sphere
		bulb.material_override = _bulb_mat
		bulb.position = pt - Vector3.UP * 0.068
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strand.add_child(bulb)

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.houses.size()]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	var phase := int(demo.light_phase)
	var target_glow := 2.45 if phase == 2 else (1.15 if phase == 1 else 0.0)
	_glow_val = lerpf(_glow_val, target_glow, clampf(delta * 3.0, 0.0, 1.0))
	_bulb_mat.emission_energy_multiplier = _glow_val
	# Gentle breeze sway on strands
	var t := float(Time.get_ticks_msec()) * 0.001
	var idx := 0
	for child: Node in _root.get_children():
		if child is Node3D:
			child.rotation.z = sin(t * 1.35 + float(idx) * 1.1) * 0.025
			idx += 1
