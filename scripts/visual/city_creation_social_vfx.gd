extends Node3D
## Purely visual 3D performance layer for citizen social moments:
## - Street conversations: warm golden ground ripple + 2 gently rising musical notes
## - 3+ citizen spontaneous ensembles: double concentric warm-gold ripples + spiral of 5 rising notes
## - Active vitality zones: delicate breathing golden floor aura
## Never mutates resident transforms or simulation state (100% LOD deterministic).

const MAX_EVENT_SLOTS := 12
const MAX_AURA_SLOTS := 8
const MAX_COMPANION_SLOTS := 6
const RING_SEGMENTS := 36

const COLOR_GOLD := Color(0.97, 0.84, 0.48, 1.0)
const COLOR_AMBER := Color(1.0, 0.94, 0.72, 1.0)
const COLOR_JADE := Color(0.76, 0.94, 0.84, 1.0)
const COLOR_ROSE := Color(1.0, 0.86, 0.68, 1.0)

var demo: Node3D
var _ring_mesh: ArrayMesh
var _note_mesh: ArrayMesh
var _event_slots: Array[Dictionary] = []
var _aura_slots: Array[Dictionary] = []
var _companion_slots: Array[Dictionary] = []
var _active_conv := 0
var _active_ens := 0
var _active_auras := 0
var _active_companions := 0

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_social_vfx.gd").new()
	node.name = "CitizenSocialVfx"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("citizen_social_vfx", node)
	return node

func _ready() -> void:
	_build_meshes()
	for i in range(MAX_EVENT_SLOTS):
		_event_slots.append(_make_event_slot(i))
	for i in range(MAX_AURA_SLOTS):
		_aura_slots.append(_make_aura_slot(i))
	for i in range(MAX_COMPANION_SLOTS):
		_companion_slots.append(_make_companion_slot(i))

func _build_meshes() -> void:
	# Delicate flat annulus ring mesh (inner radius 0.935, outer radius 1.0) in XZ plane
	var ring_verts := PackedVector3Array()
	var inner_r := 0.935
	var outer_r := 1.0
	for i in range(RING_SEGMENTS):
		var a0 := TAU * float(i) / float(RING_SEGMENTS)
		var a1 := TAU * float(i + 1) / float(RING_SEGMENTS)
		var p0i := Vector3(cos(a0) * inner_r, 0.0, sin(a0) * inner_r)
		var p0o := Vector3(cos(a0) * outer_r, 0.0, sin(a0) * outer_r)
		var p1i := Vector3(cos(a1) * inner_r, 0.0, sin(a1) * inner_r)
		var p1o := Vector3(cos(a1) * outer_r, 0.0, sin(a1) * outer_r)
		ring_verts.append_array([p0i, p0o, p1o, p0i, p1o, p1i])
	var r_arr: Array = []
	r_arr.resize(Mesh.ARRAY_MAX)
	r_arr[Mesh.ARRAY_VERTEX] = ring_verts
	_ring_mesh = ArrayMesh.new()
	_ring_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r_arr)

	# Crisp stylized eighth-note silhouette (matching city_creation_greetings aesthetic)
	var note_verts := PackedVector3Array([
		Vector3(-0.08, -0.02, 0.0), Vector3(0.03, 0.04, 0.0), Vector3(-0.08, 0.09, 0.0),
		Vector3(-0.08, -0.02, 0.0), Vector3(0.03, -0.02, 0.0), Vector3(0.03, 0.04, 0.0),
		Vector3(0.01, 0.0, 0.0), Vector3(0.04, 0.22, 0.0), Vector3(0.01, 0.22, 0.0),
		Vector3(0.01, 0.0, 0.0), Vector3(0.04, 0.0, 0.0), Vector3(0.04, 0.22, 0.0),
		Vector3(0.04, 0.22, 0.0), Vector3(0.14, 0.14, 0.0), Vector3(0.04, 0.13, 0.0),
	])
	var n_arr: Array = []
	n_arr.resize(Mesh.ARRAY_MAX)
	n_arr[Mesh.ARRAY_VERTEX] = note_verts
	_note_mesh = ArrayMesh.new()
	_note_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, n_arr)

func _make_mat(color: Color, billboard: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = color
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return mat

func _make_event_slot(idx: int) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "SocialFx_%d" % idx
	root_node.visible = false
	add_child(root_node)

	var rings: Array[MeshInstance3D] = []
	var ring_mats: Array[StandardMaterial3D] = []
	for r_i in range(3):
		var mi := MeshInstance3D.new()
		mi.mesh = _ring_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rcol := COLOR_GOLD if r_i == 0 else (COLOR_JADE if r_i == 1 else COLOR_AMBER)
		var mat := _make_mat(rcol, false)
		mi.material_override = mat
		root_node.add_child(mi)
		rings.append(mi)
		ring_mats.append(mat)

	var notes: Array[MeshInstance3D] = []
	var note_mats: Array[StandardMaterial3D] = []
	for n_i in range(5):
		var mi := MeshInstance3D.new()
		mi.mesh = _note_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var base_col := COLOR_JADE if (n_i % 2 == 1) else COLOR_GOLD
		var mat := _make_mat(base_col, true)
		mi.material_override = mat
		root_node.add_child(mi)
		notes.append(mi)
		note_mats.append(mat)

	return {
		"root": root_node,
		"rings": rings,
		"ring_mats": ring_mats,
		"notes": notes,
		"note_mats": note_mats,
	}

func _make_aura_slot(idx: int) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "VitalityAura_%d" % idx
	root_node.visible = false
	add_child(root_node)
	var outer := MeshInstance3D.new()
	outer.mesh = _ring_mesh
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer_mat := _make_mat(COLOR_GOLD, false)
	outer.material_override = outer_mat
	root_node.add_child(outer)
	var inner := MeshInstance3D.new()
	inner.mesh = _ring_mesh
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner_mat := _make_mat(COLOR_JADE, false)
	inner.material_override = inner_mat
	root_node.add_child(inner)
	return {"node": root_node, "outer": outer, "mat": outer_mat, "inner": inner, "inner_mat": inner_mat}

func _make_companion_slot(idx: int) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "CompanionDuo_%d" % idx
	root_node.visible = false
	add_child(root_node)
	var notes: Array[MeshInstance3D] = []
	var note_mats: Array[StandardMaterial3D] = []
	for n_i in range(2):
		var mi := MeshInstance3D.new()
		mi.mesh = _note_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := _make_mat(COLOR_ROSE if n_i == 0 else COLOR_AMBER, true)
		mi.material_override = mat
		root_node.add_child(mi)
		notes.append(mi)
		note_mats.append(mat)
	var halo := MeshInstance3D.new()
	halo.mesh = _ring_mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo_mat := _make_mat(COLOR_ROSE, false)
	halo.material_override = halo_mat
	root_node.add_child(halo)
	return {"root": root_node, "notes": notes, "note_mats": note_mats, "halo": halo, "halo_mat": halo_mat}

func _process(_delta: float) -> void:
	if demo == null or demo.life == null:
		return
	sync_from_life(demo.life)

func sync_from_life(life: Node3D) -> void:
	if life == null or life.social == null or life.state == null:
		_hide_all()
		return
	var now := float(life.time)
	var events: Array[Dictionary] = life.social.active_visual_events(now)
	var conv_count := 0
	var ens_count := 0
	var used_slots := mini(events.size(), MAX_EVENT_SLOTS)

	for i in range(MAX_EVENT_SLOTS):
		var slot: Dictionary = _event_slots[i]
		var root_node: Node3D = slot.root
		if i >= used_slots:
			root_node.visible = false
			continue
		var fx: Dictionary = events[events.size() - 1 - i]
		var dur := maxf(0.1, float(fx.get("duration", 2.6)))
		var age := now - float(fx.get("started_at", now))
		var t := clampf(age / dur, 0.0, 1.0)
		var center: Vector2 = fx.get("center", Vector2.ZERO)
		var ground_y := float(life.state.street_height(center))
		var is_ensemble := str(fx.get("kind", "conversation")) == "ensemble"
		if is_ensemble:
			ens_count += 1
		else:
			conv_count += 1
		root_node.visible = true
		root_node.position = Vector3(center.x, ground_y + 0.07, center.y)
		_animate_event_slot(slot, t, is_ensemble, int(fx.get("id", i)))

	var zones: Array = life.social.vitality_zones
	var aura_count := 0
	for i in range(MAX_AURA_SLOTS):
		var a_slot: Dictionary = _aura_slots[i]
		var root_node: Node3D = a_slot.node
		if i >= zones.size():
			root_node.visible = false
			continue
		var z: Dictionary = zones[i]
		var remain := float(z.get("until", -1.0)) - now
		if remain <= 0.0:
			root_node.visible = false
			continue
		aura_count += 1
		var center: Vector2 = z.get("center", Vector2.ZERO)
		var ground_y := float(life.state.street_height(center))
		var pulse := 0.5 + 0.5 * sin(now * 2.1 + float(i) * 1.4)
		var pulse2 := 0.5 + 0.5 * sin(now * 2.8 + float(i) * 1.4 + 1.5)
		var radius := 2.1 + pulse * 0.48
		var inner_r := 1.25 + pulse2 * 0.34
		var fade := clampf(remain / 4.0, 0.0, 1.0)
		root_node.visible = true
		root_node.position = Vector3(center.x, ground_y + 0.06, center.y)
		var outer: MeshInstance3D = a_slot.outer
		var inner: MeshInstance3D = a_slot.inner
		outer.scale = Vector3(radius, 1.0, radius)
		inner.scale = Vector3(inner_r, 1.0, inner_r)
		inner.position.y = 0.012
		var mat: StandardMaterial3D = a_slot.mat
		mat.albedo_color = Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, (0.16 + 0.14 * pulse) * fade)
		var imat: StandardMaterial3D = a_slot.inner_mat
		imat.albedo_color = Color(COLOR_JADE.r, COLOR_JADE.g, COLOR_JADE.b, (0.12 + 0.11 * pulse2) * fade)

	var comp_count := _sync_companion_sparkles(life, now)
	_active_conv = conv_count
	_active_ens = ens_count
	_active_auras = aura_count
	_active_companions = comp_count

func _sync_companion_sparkles(life: Node3D, now: float) -> int:
	var comps: Dictionary = life.social.companions
	var pairs: Array[Dictionary] = []
	if not comps.is_empty():
		var pos_by_home: Dictionary = {}
		for r: Dictionary in life.residents:
			var hid := str(r.home_id)
			if comps.has(hid):
				pos_by_home[hid] = life.citizen_position(r)
		var keys: Array = comps.keys()
		keys.sort()
		for id_a: String in keys:
			var rec: Dictionary = comps[id_a]
			if float(rec.get("until", -1.0)) <= now:
				continue
			var id_b := str(rec.get("partner", ""))
			if id_b.is_empty() or id_a >= id_b or not pos_by_home.has(id_a) or not pos_by_home.has(id_b):
				continue
			var pa: Vector3 = pos_by_home[id_a]
			var pb: Vector3 = pos_by_home[id_b]
			var dist := Vector2(pa.x, pa.z).distance_to(Vector2(pb.x, pb.z))
			if dist <= 3.6:
				pairs.append({"mid": (pa + pb) * 0.5, "dist": dist, "seed": hash(id_a + ":" + id_b)})
				if pairs.size() >= MAX_COMPANION_SLOTS:
					break
	var used := pairs.size()
	for i in range(MAX_COMPANION_SLOTS):
		var slot: Dictionary = _companion_slots[i]
		var root_node: Node3D = slot.root
		if i >= used:
			root_node.visible = false
			continue
		var pair: Dictionary = pairs[i]
		var mid: Vector3 = pair.mid
		var closeness := clampf(1.0 - float(pair.dist) / 3.6, 0.25, 1.0)
		var phase := now * 2.4 + float(absi(int(pair.seed)) % 17) * 0.45
		root_node.visible = true
		root_node.position = Vector3(mid.x, mid.y, mid.z)
		var notes: Array = slot.notes
		var note_mats: Array = slot.note_mats
		for n_i in range(2):
			var p := phase + float(n_i) * PI
			var orbit_r := 0.20 + 0.06 * sin(p * 1.4)
			var rise_y := 1.18 + 0.16 * sin(p) + float(n_i) * 0.10
			var mi: MeshInstance3D = notes[n_i]
			mi.position = Vector3(cos(p * 0.85) * orbit_r, rise_y, sin(p * 0.85) * orbit_r)
			mi.scale = Vector3.ONE * (0.78 + 0.14 * sin(p * 1.6))
			var base_col := COLOR_ROSE if n_i == 0 else COLOR_AMBER
			var alpha := (0.48 + 0.28 * (0.5 + 0.5 * sin(p))) * closeness
			note_mats[n_i].albedo_color = Color(base_col.r, base_col.g, base_col.b, alpha)
		var halo: MeshInstance3D = slot.halo
		var h_r := 0.45 + 0.14 * (0.5 + 0.5 * sin(phase * 1.2))
		halo.position.y = 0.05
		halo.scale = Vector3(h_r, 1.0, h_r)
		var hmat: StandardMaterial3D = slot.halo_mat
		hmat.albedo_color = Color(COLOR_ROSE.r, COLOR_ROSE.g, COLOR_ROSE.b, 0.20 * closeness)
	return used

func _animate_event_slot(slot: Dictionary, t: float, is_ensemble: bool, seed_id: int) -> void:
	var ease_out := 1.0 - pow(1.0 - t, 2.2)
	var rings: Array = slot.rings
	var ring_mats: Array = slot.ring_mats
	var notes: Array = slot.notes
	var note_mats: Array = slot.note_mats

	# Primary golden ripple ring
	var r0 := lerpf(0.55, 3.8, ease_out) if is_ensemble else lerpf(0.32, 1.18, ease_out)
	var a0 := sin(clampf(t * 1.15, 0.0, 1.0) * PI) * (0.72 if is_ensemble else 0.54) * (1.0 - t * 0.45)
	rings[0].visible = a0 > 0.01
	rings[0].scale = Vector3(r0, 1.0, r0)
	var c0 := COLOR_GOLD
	ring_mats[0].albedo_color = Color(c0.r, c0.g, c0.b, clampf(a0, 0.0, 0.85))

	# Secondary staggered jade ripple ring (only for 3+ ensembles)
	if is_ensemble and t > 0.12:
		var t2 := clampf((t - 0.12) / 0.88, 0.0, 1.0)
		var ease2 := 1.0 - pow(1.0 - t2, 2.0)
		var r1 := lerpf(0.45, 2.75, ease2)
		var a1 := sin(t2 * PI) * 0.56 * (1.0 - t2 * 0.35)
		rings[1].visible = a1 > 0.01
		rings[1].scale = Vector3(r1, 1.0, r1)
		ring_mats[1].albedo_color = Color(COLOR_JADE.r, COLOR_JADE.g, COLOR_JADE.b, clampf(a1, 0.0, 0.76))
	else:
		rings[1].visible = false

	# Tertiary soft amber harmonic crest ring (only for 3+ ensembles)
	if is_ensemble and t > 0.26:
		var t3 := clampf((t - 0.26) / 0.74, 0.0, 1.0)
		var ease3 := 1.0 - pow(1.0 - t3, 1.9)
		var r2 := lerpf(0.38, 1.85, ease3)
		var a2 := sin(t3 * PI) * 0.46 * (1.0 - t3 * 0.30)
		rings[2].visible = a2 > 0.01
		rings[2].scale = Vector3(r2, 1.0, r2)
		ring_mats[2].albedo_color = Color(COLOR_AMBER.r, COLOR_AMBER.g, COLOR_AMBER.b, clampf(a2, 0.0, 0.65))
	else:
		rings[2].visible = false

	# Floating musical notes (2 for conversation, 5 spiral notes for 3+ ensemble)
	var note_count := 5 if is_ensemble else 2
	for n_i in range(notes.size()):
		var mi: MeshInstance3D = notes[n_i]
		if n_i >= note_count:
			mi.visible = false
			continue
		var phase_off := float(n_i) * (0.11 if is_ensemble else 0.18)
		var nt := clampf((t - phase_off) / maxf(0.25, 1.0 - phase_off), 0.0, 1.0)
		if nt <= 0.0 or nt >= 1.0:
			mi.visible = false
			continue
		mi.visible = true
		var angle := float(seed_id) * 1.1 + float(n_i) * (TAU / float(note_count)) + nt * (2.6 if is_ensemble else 0.75)
		var orbit_r := (0.65 + nt * 0.45) if is_ensemble else (0.24 + sin(nt * PI) * 0.14)
		var rise_y := lerpf(0.88, 2.35, nt) if is_ensemble else lerpf(0.86, 1.48, nt)
		mi.position = Vector3(cos(angle) * orbit_r, rise_y, sin(angle) * orbit_r)
		var sc := (1.42 if is_ensemble else 1.12) * (0.80 + 0.30 * sin(nt * PI))
		mi.scale = Vector3.ONE * sc
		var alpha := sin(nt * PI) * (0.96 if is_ensemble else 0.88)
		var base_col := COLOR_JADE if (is_ensemble and n_i % 2 == 1) else COLOR_AMBER
		note_mats[n_i].albedo_color = Color(base_col.r, base_col.g, base_col.b, clampf(alpha, 0.0, 0.95))

func _hide_all() -> void:
	for slot: Dictionary in _event_slots:
		slot.root.visible = false
	for a_slot: Dictionary in _aura_slots:
		a_slot.node.visible = false
	for c_slot: Dictionary in _companion_slots:
		c_slot.root.visible = false
	_active_conv = 0
	_active_ens = 0
	_active_auras = 0
	_active_companions = 0

func stats() -> Dictionary:
	return {
		"active_events": _active_conv + _active_ens,
		"active_conversation_fx": _active_conv,
		"active_ensemble_fx": _active_ens,
		"active_vitality_rings": _active_auras,
		"active_companion_fx": _active_companions,
	}
