extends Node3D
## Daytime Meadow & Garden Watercolor Butterflies ("花间粉蝶"):
## Handcrafted miniature butterflies with articulated flapping twin wings fluttering gently
## around player-planted trees/flowers and sunlit riverside meadows. Rests at night & in rain.
## Pure read-only visual atmosphere; zero State writes or physics cost.

const MAX_BUTTERFLIES := 16

var demo: Node3D
var _fliers: Array[Dictionary] = []
var _stamp: Array = []
var _active_count := 0
var _vis_blend := 1.0

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/visual/city_creation_garden_butterflies.gd").new()
	node.name = "GardenButterflies"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("garden_butterflies", node)
	return node

func _wing_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.42
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.24
	return m

func _build_butterfly(idx: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Butterfly_%d" % idx
	var palettes := [
		[Color("f8efe0"), Color("e8b95a")], # Cream swallowtail
		[Color("f29a4b"), Color("6c3b20")], # Warm monarch amber
		[Color("f8c5d0"), Color("f5ece4")], # Cherry-blossom pink
		[Color("b9dfd9"), Color("f4f1e6")], # Pale sky celadon
	]
	var pair: Array = palettes[idx % palettes.size()]
	var wmat := _wing_mat(pair[0])
	var bmat := _wing_mat(pair[1])

	# Slender body
	var body := MeshInstance3D.new()
	var bmesh := CapsuleMesh.new()
	bmesh.radius = 0.012
	bmesh.height = 0.085
	bmesh.radial_segments = 4
	bmesh.rings = 2
	body.mesh = bmesh
	body.material_override = bmat
	body.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)

	# Articulated twin wing pivots (forewing + tiny hindwing silhouette)
	var pivots: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(side * 0.01, 0.0, 0.0)
		root.add_child(piv)
		var fore := MeshInstance3D.new()
		var fmesh := PrismMesh.new()
		fmesh.size = Vector3(0.095, 0.078, 0.008)
		fore.mesh = fmesh
		fore.material_override = wmat
		fore.rotation = Vector3(PI * 0.5, side * 0.28, 0.0)
		fore.position = Vector3(side * 0.052, 0.0, 0.018)
		fore.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piv.add_child(fore)
		var hind := MeshInstance3D.new()
		var hmesh := PrismMesh.new()
		hmesh.size = Vector3(0.068, 0.056, 0.008)
		hind.mesh = hmesh
		hind.material_override = wmat
		hind.rotation = Vector3(PI * 0.5, -side * 0.35, 0.0)
		hind.position = Vector3(side * 0.038, 0.0, -0.024)
		hind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piv.add_child(hind)
		pivots.append(piv)

	add_child(root)
	root.visible = false
	return {
		"node": root,
		"left": pivots[0],
		"right": pivots[1],
		"anchor": Vector3.ZERO,
		"rx": 1.6,
		"rz": 1.2,
		"speed": 0.65 + float(idx % 4) * 0.16,
		"flap": 9.2 + float(idx % 5) * 1.15,
		"phase": float(idx) * 1.73,
		"scale": 1.05 + float(idx % 3) * 0.16,
	}

func _ready() -> void:
	for i in range(MAX_BUTTERFLIES):
		_fliers.append(_build_butterfly(i))

func _refresh_anchors(city: RefCounted) -> void:
	var spots: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([city.get_instance_id(), city.plants.size(), 4419])
	for pl: Dictionary in city.plants:
		var pos: Array = pl.get("position", [0.0, 0.0])
		var p2 := Vector2(float(pos[0]), float(pos[1]))
		var gy: float = maxf(0.0, float(city.ground_height(p2)))
		spots.append(Vector3(p2.x, gy + 1.05, p2.y))
		if spots.size() >= MAX_BUTTERFLIES:
			break
	# Ensure even fresh towns have a few joyful riverside meadow butterflies
	var defaults := [Vector2(-6.5, 2.5), Vector2(-9.0, -3.0), Vector2(6.0, 1.5), Vector2(8.5, -4.5), Vector2(-5.5, 8.5), Vector2(5.2, 7.2)]
	for d: Vector2 in defaults:
		if spots.size() >= 8:
			break
		var p2 := Vector2(float(city.river_x(d.y)) + d.x, d.y)
		var gy: float = maxf(0.0, float(city.ground_height(p2)))
		spots.append(Vector3(p2.x, gy + 0.95, p2.y))
	_active_count = mini(MAX_BUTTERFLIES, spots.size())
	for i in range(_active_count):
		var fl: Dictionary = _fliers[i]
		var anc: Vector3 = spots[i]
		# Per-slot deterministic orbit so placing an unrelated house/plant never teleports existing butterflies.
		var srng := RandomNumberGenerator.new()
		srng.seed = hash([int(round(anc.x * 10.0)), int(round(anc.z * 10.0)), i, 4419])
		fl.anchor = anc
		fl.rx = srng.randf_range(1.15, 2.35)
		fl.rz = srng.randf_range(0.95, 2.05)
		fl.speed = srng.randf_range(0.55, 1.05)
	for j in range(_active_count, MAX_BUTTERFLIES):
		_fliers[j].node.visible = false

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var last_plant_id := str(city.plants[-1].get("id", "")) if not city.plants.is_empty() else ""
	var key := [city.get_instance_id(), city.plants.size(), last_plant_id]
	if key != _stamp:
		_stamp = key
		_refresh_anchors(city)
	var sunny: bool = int(demo.light_phase) < 2 and str(city.microclimate) != "sun_shower"
	_vis_blend = lerpf(_vis_blend, 1.0 if sunny else 0.0, 1.0 - exp(-delta * 3.0))
	if _vis_blend < 0.05 or _active_count <= 0:
		for i in range(_active_count):
			_fliers[i].node.visible = false
		return
	var t := float(Time.get_ticks_msec()) * 0.001
	for i in range(_active_count):
		var fl: Dictionary = _fliers[i]
		var node: Node3D = fl.node
		node.visible = true
		var a := t * float(fl.speed) + float(fl.phase)
		var da := 0.08
		var anc: Vector3 = fl.anchor
		var p_now := Vector3(anc.x + sin(a) * float(fl.rx), anc.y + sin(a * 2.4 + float(fl.phase)) * 0.34, anc.z + sin(a * 1.5) * float(fl.rz))
		var p_next := Vector3(anc.x + sin(a + da) * float(fl.rx), anc.y + sin((a + da) * 2.4 + float(fl.phase)) * 0.34, anc.z + sin((a + da) * 1.5) * float(fl.rz))
		var yaw := atan2(p_next.x - p_now.x, p_next.z - p_now.z)
		node.position = p_now
		node.rotation = Vector3(0.0, yaw, 0.0)
		var sc := float(fl.scale) * _vis_blend
		node.scale = Vector3.ONE * sc
		var wing_ang := sin(t * float(fl.flap) + float(fl.phase)) * 0.92 + 0.12
		fl.left.rotation.z = -wing_ang
		fl.right.rotation.z = wing_ang
