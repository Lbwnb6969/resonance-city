extends Node3D
## Living Garden Koi ("池中游锦"):
## Handcrafted miniature vermilion, ivory-gold & calico koi fish gliding gracefully
## beneath the clear turquoise water of player-dug ponds & quiet river shallows.
## Pure read-only visual atmosphere; zero State writes or physics collision.

const Terrain = preload("res://scripts/world/city_creation_terrain.gd")

const MAX_FISH := 14

var demo: Node3D
var _fish: Array[Dictionary] = []
var _stamp: Array = []
var _active_count := 0
var _lure_pos := Vector2.ZERO
var _lure_timer := 0.0

func attract_to(pos2: Vector2) -> void:
	_lure_pos = pos2
	_lure_timer = 4.5

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_pond_koi.gd").new()
	node.name = "LivingPondKoi"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("pond_koi", node)
	return node

func _make_mat(col: Color, rough: float = 0.32) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.08
	return m

func _build_fish(index: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Koi_%d" % index
	var palettes := [
		[Color("e5633c"), Color("f8eee0")], # Vermilion-white Kohaku
		[Color("f0b443"), Color("faefd2")], # Golden Yamabuki
		[Color("f5ede0"), Color("d95335")], # Ivory with red crown Tancho
		[Color("ea7d3e"), Color("333b40")], # Calico Sanke
	]
	var pair: Array = palettes[index % palettes.size()]
	var body_mat := _make_mat(pair[0])
	var fin_mat := _make_mat(pair[1], 0.42)

	# Streamlined tapered koi body
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.048
	cap.height = 0.24
	cap.radial_segments = 8
	cap.rings = 4
	body.mesh = cap
	body.material_override = body_mat
	body.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	body.scale = Vector3(1.0, 1.0, 0.72)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)

	# Subtle contrasting dorsal accent spot
	var spot := MeshInstance3D.new()
	var sbox := SphereMesh.new()
	sbox.radius = 0.040
	sbox.height = 0.065
	sbox.radial_segments = 6
	sbox.rings = 4
	spot.mesh = sbox
	spot.material_override = fin_mat
	spot.position = Vector3(0.0, 0.016, 0.03)
	spot.scale = Vector3(0.95, 0.55, 1.45)
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(spot)

	# Pectoral side fins
	for side: float in [-1.0, 1.0]:
		var pfin := MeshInstance3D.new()
		var pmesh := PrismMesh.new()
		pmesh.size = Vector3(0.075, 0.075, 0.014)
		pfin.mesh = pmesh
		pfin.material_override = fin_mat
		pfin.rotation = Vector3(PI * 0.5, side * 0.65, 0.0)
		pfin.position = Vector3(side * 0.055, -0.005, 0.02)
		pfin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pfin)

	# Articulated tail pivot for graceful sinusoidal swimming swish
	var tail_pivot := Node3D.new()
	tail_pivot.position = Vector3(0.0, 0.0, -0.10)
	root.add_child(tail_pivot)
	var tail := MeshInstance3D.new()
	var tmesh := PrismMesh.new()
	tmesh.size = Vector3(0.016, 0.11, 0.09)
	tail.mesh = tmesh
	tail.material_override = fin_mat
	tail.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	tail.position = Vector3(0.0, 0.0, -0.055)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail_pivot.add_child(tail)

	add_child(root)
	root.visible = false
	return {
		"node": root,
		"tail": tail_pivot,
		"center": Vector2.ZERO,
		"rx": 0.85,
		"rz": 0.62,
		"speed": 0.55 + float(index % 4) * 0.14,
		"phase": float(index) * 1.47,
		"figure8": index % 2 == 0,
		"dir": 1.0 if index % 3 != 0 else -1.0,
		"scale": 1.05 + float(index % 3) * 0.16,
		"depth_off": -0.012 - float(index % 3) * 0.004,
	}

func _ready() -> void:
	for i in range(MAX_FISH):
		_fish.append(_build_fish(i))

func _refresh_habitats(city: RefCounted) -> void:
	var pools: Array[Dictionary] = []
	for w: Dictionary in city.waters:
		var pts: Array = w.get("points", [])
		if pts.is_empty():
			continue
		var sum := Vector2.ZERO
		for pt: Variant in pts:
			sum += pt if pt is Vector2 else Vector2(float(pt[0]), float(pt[1]))
		var ctr := sum / float(pts.size())
		if float(city.ground_height(ctr)) > Terrain.WATER_LEVEL - 0.14:
			continue
		var rad := clampf(float(w.get("radius", 2.4)) * 0.44, 0.55, 1.45)
		pools.append({"center": ctr, "radius": rad})
	# Also add 1–2 gentle river-shallow koi spots near bridges or river center
	for z_spot: float in [-4.5, 7.5]:
		if pools.size() < 4:
			pools.append({"center": Vector2(float(city.river_x(z_spot)), z_spot), "radius": 0.95})

	var idx := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([city.get_instance_id(), pools.size(), 8821])
	for pool: Dictionary in pools:
		var count := 4 if pool.radius >= 0.95 else 3
		for _k in range(count):
			if idx >= MAX_FISH:
				break
			var f: Dictionary = _fish[idx]
			var r := float(pool.radius) * rng.randf_range(0.55, 0.96)
			f.center = pool.center + Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22))
			f.rx = r
			f.rz = r * rng.randf_range(0.68, 0.98)
			f.speed = rng.randf_range(0.42, 0.78)
			f.phase = rng.randf() * TAU
			idx += 1
	_active_count = idx
	for i in range(_active_count, MAX_FISH):
		_fish[i].node.visible = false

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	if _lure_timer > 0.0:
		_lure_timer = maxf(0.0, _lure_timer - delta)
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.waters.size()]
	if key != _stamp:
		_stamp = key
		_refresh_habitats(city)
	if _active_count <= 0:
		return
	var t := float(Time.get_ticks_msec()) * 0.001
	var water_y := Terrain.WATER_LEVEL
	for i in range(_active_count):
		var f: Dictionary = _fish[i]
		var node: Node3D = f.node
		node.visible = true
		var a := t * float(f.speed) * float(f.dir) + float(f.phase)
		var da := 0.06 * float(f.dir)
		var p_now := _curve_pos(f, a)
		var p_next := _curve_pos(f, a + da)
		if _lure_timer > 0.0 and p_now.distance_to(_lure_pos) < 3.6:
			var pull := smoothstep(0.0, 1.2, _lure_timer) * smoothstep(3.6, 0.4, p_now.distance_to(_lure_pos)) * 0.42
			p_now = p_now.lerp(_lure_pos, pull)
			p_next = p_next.lerp(_lure_pos, pull)
		var yaw := atan2(p_next.x - p_now.x, p_next.y - p_now.y)
		var bob := sin(t * 2.2 + float(f.phase)) * 0.006
		node.position = Vector3(p_now.x, water_y - float(f.depth_off) + bob, p_now.y)
		node.rotation = Vector3(0.0, yaw, 0.0)
		var sc := float(f.scale)
		node.scale = Vector3(sc, sc * 0.46, sc)
		var tail: Node3D = f.tail
		tail.rotation.y = sin(t * (7.2 + float(f.speed) * 4.5) + float(f.phase)) * 0.38

func _curve_pos(f: Dictionary, a: float) -> Vector2:
	var c: Vector2 = f.center
	var rx := float(f.rx)
	var rz := float(f.rz)
	if bool(f.figure8):
		return Vector2(c.x + sin(a) * rx, c.y + sin(a * 2.0) * rz * 0.52)
	return Vector2(c.x + cos(a) * rx, c.y + sin(a) * rz)
