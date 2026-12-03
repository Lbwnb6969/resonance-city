extends RefCounted
## Handcrafted waterfront stone ghat & pier details reusing ArtisanTextures
## ("stone", "timber", "slate", "bronze", "linen"):
## - Paired grounded timber mooring bollards with iron hoop bands & coiled hemp ropes
## - Forged iron/bronze mooring rings with riveted backplates
## - Slate-capped stone cheek curbs & timber duckboard treads (zero collision changes)

const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")
const WetStone = preload("res://scripts/visual/city_creation_wet_stone.gd")


static func _textured_mat(r, key: String, tex_key: String, tint: Color, uv_scale: float, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	if not r.materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		var tex: Texture2D = ArtisanTextures.get_texture(tex_key)
		if tex != null:
			mat.albedo_texture = tex
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.texture_repeat = true
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
		mat.roughness = roughness
		mat.metallic = metallic
		r.materials[key] = mat
	return r.materials[key]


static func timber_material(r, tint: Color = Color("c59f72")) -> StandardMaterial3D:
	return _textured_mat(r, "artisan_craft_timber/" + tint.to_html(), "timber", tint, 1.15, 0.84, 0.0)


static func slate_material(r, tint: Color = Color("6d787d")) -> StandardMaterial3D:
	return _textured_mat(r, "artisan_craft_slate/" + tint.to_html(), "slate", tint, 0.90, 0.78, 0.0)


static func iron_material(r) -> StandardMaterial3D:
	return _textured_mat(r, "artisan_craft_wrought_iron", "bronze", Color("585c5d"), 1.4, 0.42, 0.74)


static func rope_material(r) -> StandardMaterial3D:
	return _textured_mat(r, "artisan_craft_hemp_rope", "linen", Color("baa278"), 2.2, 0.92, 0.0)


static func add_mooring_ring(r, parent: Node3D, at: Vector3, yaw: float, iron: Material) -> void:
	var mount := Node3D.new()
	mount.name = "IronMooringRing"
	mount.position = at
	mount.rotation.y = yaw
	parent.add_child(mount)
	# Forged rosette backplate + eye bolt + hanging torus ring
	r._box(mount, Vector3(0.088, 0.088, 0.018), Vector3(0.0, 0.0, 0.008), iron)
	r._cylinder(mount, 0.036, 0.042, 0.020, Vector3(0.0, 0.0, 0.015), iron, 8).rotation.x = PI * 0.5
	r._cylinder(mount, 0.014, 0.014, 0.040, Vector3(0.0, 0.0, 0.026), iron, 6).rotation.x = PI * 0.5
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.036
	torus.outer_radius = 0.056
	torus.rings = 14
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = iron
	ring.position = Vector3(0.0, -0.044, 0.048)
	ring.rotation.x = PI * 0.5 - 0.22
	mount.add_child(ring)


static func add_mooring_bollard(r, parent: Node3D, at: Vector3, yaw: float, height: float, timber_dark: Material, timber_cap: Material, iron: Material, rope: Material, with_ring: bool = true) -> void:
	var post := Node3D.new()
	post.name = "GhatTimberBollard"
	post.position = at
	post.rotation.y = yaw
	parent.add_child(post)
	# Tapered weathered timber pile anchored deeply into stone cheek / waterbed
	r._cylinder(post, 0.066, 0.078, height, Vector3.ZERO, timber_dark, 10).name = "BollardShaft"
	var top_y := height * 0.5
	# Chamfered crown cap + twin forged iron hoop bands
	r._cylinder(post, 0.054, 0.070, 0.042, Vector3(0.0, top_y + 0.018, 0.0), timber_cap, 10).name = "BollardCap"
	r._cylinder(post, 0.072, 0.073, 0.034, Vector3(0.0, top_y - 0.055, 0.0), iron, 10).name = "GhatBollardIronBand"
	r._cylinder(post, 0.075, 0.076, 0.028, Vector3(0.0, top_y - 0.165, 0.0), iron, 10).name = "BollardLowerBand"
	# Coiled hemp mooring rope wraps around the bollard neck
	for turn in range(2):
		var coil := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.068
		torus.outer_radius = 0.088
		torus.rings = 14
		torus.ring_segments = 6
		coil.mesh = torus
		coil.material_override = rope
		coil.position = Vector3(0.0, top_y - 0.102 - float(turn) * 0.026, 0.0)
		coil.rotation.z = 0.08 if turn == 0 else -0.06
		coil.name = "BollardRopeCoil_%d" % (turn + 1)
		post.add_child(coil)
	if with_ring:
		add_mooring_ring(r, post, Vector3(0.0, top_y - 0.095, 0.070), 0.0, iron)


static func install_water_ghat_craft(r, node: Node3D, plan: Dictionary) -> void:
	var stone: Material = WetStone.material(r, Color("d4ceba"), ArtisanTextures.get_texture("stone"))
	var slate: Material = slate_material(r, Color("727d82"))
	var timber: Material = timber_material(r, Color("c6a275"))
	var timber_dark: Material = timber_material(r, Color("9a754e"))
	var iron: Material = iron_material(r)
	var rope: Material = rope_material(r)
	var angle := atan2(plan.normal.x, plan.normal.y)
	var half_w := float(plan.width) * 0.5
	var depth := float(plan.depth)
	var basis := Basis(Vector3.UP, angle)

	# Stepped stone cheek curbs with slate capstones along outer flanks (walkable width stays 100% clear)
	for rank in range(4):
		var step: Dictionary = plan.steps[rank]
		var center := Vector3(step.center.x, step.y, step.center.y)
		var curb_h := 0.145 if rank < 2 else (0.115 if rank == 2 else 0.075)
		for side: float in [-1.0, 1.0]:
			var sx := side * (half_w - 0.085)
			var curb: MeshInstance3D = r._box(node, Vector3(0.17, curb_h + 0.05, depth + 0.012), center + basis * Vector3(sx, curb_h * 0.5 - 0.025, 0.0), stone)
			curb.rotation.y = angle
			curb.name = "GhatCheek_%d_%d" % [rank + 1, int(side)]
			var cap: MeshInstance3D = r._box(node, Vector3(0.195, 0.032, depth + 0.026), center + basis * Vector3(sx, curb_h + 0.012, 0.0), slate)
			cap.rotation.y = angle
			cap.name = "GhatCheekSlateCap_%d_%d" % [rank + 1, int(side)]

	# Embedded cheek-wall forged iron mooring rings along steps 1 & 2
	for rank_idx: int in [1, 2]:
		var step: Dictionary = plan.steps[rank_idx]
		var center := Vector3(step.center.x, step.y, step.center.y)
		var side_sign := -1.0 if rank_idx == 1 else 1.0
		add_mooring_ring(r, node, center + basis * Vector3(side_sign * (half_w - 0.17), 0.065, 0.0), angle + (-side_sign) * PI * 0.5, iron)
		if rank_idx == 2:
			add_mooring_ring(r, node, center + basis * Vector3(-side_sign * (half_w - 0.085), 0.055, depth * 0.5), angle, iron)

	# Handcrafted timber duckboard treads on lower landing (purely visual, no extra colliders)
	var step2: Dictionary = plan.steps[2]
	var s2_c := Vector3(step2.center.x, step2.y, step2.center.y)
	for bx: float in [-0.46, 0.0, 0.46]:
		r._box(node, Vector3(0.05, 0.012, depth - 0.06), s2_c + basis * Vector3(bx, 0.006, 0.0), timber_dark).rotation.y = angle
	for p in range(4):
		var pz := lerpf(-depth * 0.36, depth * 0.36, float(p) / 3.0)
		var plank: MeshInstance3D = r._box(node, Vector3(1.18, 0.018, 0.082), s2_c + basis * Vector3(0.0, 0.020, pz), timber if p % 2 == 0 else timber_dark)
		plank.rotation.y = angle
		plank.name = "GhatTimberTread_%d" % (p + 1)

	for rank_idx: int in [0, 1]:
		var st_c := Vector3(plan.steps[rank_idx].center.x, plan.steps[rank_idx].y, plan.steps[rank_idx].center.y)
		for p in range(3):
			var pz := lerpf(-depth * 0.32, depth * 0.32, float(p) / 2.0)
			r._box(node, Vector3(0.42, 0.018, 0.095), st_c + basis * Vector3(0.54, 0.010, pz), timber if (p + rank_idx) % 2 == 0 else timber_dark).rotation.y = angle

	# Paired grounded timber mooring bollards on outer flanks (tall main right + lower twin left)
	add_mooring_bollard(r, node, s2_c + basis * Vector3(half_w - 0.085, 0.16, depth * 0.16), angle, 0.56, timber_dark, timber, iron, rope, true)
	var s3_c := Vector3(plan.steps[3].center.x, plan.steps[3].y, plan.steps[3].center.y)
	add_mooring_bollard(r, node, s3_c + basis * Vector3(-(half_w - 0.085), 0.12, -depth * 0.08), angle, 0.48, timber_dark, timber, iron, rope, true)


static func enrich_waterside_pier(r, root: Node3D, length: float) -> void:
	var iron: Material = iron_material(r)
	var rope: Material = rope_material(r)
	var cap_wood: Material = timber_material(r, Color("b99265"))
	# Corner piling iron hoops, beveled caps, and coiled hemp mooring lines
	for z: float in [-length * 0.27, length * 0.36]:
		for x: float in [-0.37, 0.37]:
			var is_lamp_post := x > 0.0 and z > 0.0
			r._cylinder(root, 0.052, 0.054, 0.028, Vector3(x, 0.115, z), iron, 8)
			if not is_lamp_post:
				r._cylinder(root, 0.038, 0.052, 0.032, Vector3(x, 0.175, z), cap_wood, 8)
				var coil := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = 0.050
				torus.outer_radius = 0.068
				torus.rings = 12
				torus.ring_segments = 6
				coil.mesh = torus
				coil.material_override = rope
				coil.position = Vector3(x, 0.138, z)
				root.add_child(coil)
	for side: float in [-1.0, 1.0]:
		add_mooring_ring(r, root, Vector3(side * 0.37, 0.02, length * 0.36 + 0.050), 0.0, iron)
		add_mooring_ring(r, root, Vector3(side * 0.415, 0.04, 0.0), side * PI * 0.5, iron)
