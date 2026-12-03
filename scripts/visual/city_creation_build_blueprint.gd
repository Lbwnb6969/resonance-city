extends RefCounted
## Illuminated Warm Atelier architectural blueprint preview for house placement & editing.
## Replaces flat plastic green cubes with crisp golden architectural frames, foundation outline,
## translucent warm celadon-parchment glass volume, pitched roof guide, and front-door chevron.

static func cell(renderer, house: Dictionary, cell_data: Dictionary, color: Color, valid: bool, parent: Node3D = null, show_roof_and_front: bool = false) -> MeshInstance3D:
	if parent == null:
		parent = renderer.preview
	var is_removal := color.r > 0.85 and color.g > 0.55 and valid
	var fill_col := Color(0.95, 0.72, 0.34, 0.34) if is_removal else (
		Color(0.68, 0.87, 0.76, 0.24) if valid else Color(0.93, 0.36, 0.30, 0.38)
	)
	var frame_col := Color("f2be6b") if is_removal else (Color("f5df9c") if valid else Color("f27362"))
	var base_col := Color("e4a652") if is_removal else (Color("a8d8b9") if valid else Color("e85c4c"))

	var volume_mat := StandardMaterial3D.new()
	volume_mat.albedo_color = fill_col
	volume_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	volume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	volume_mat.no_depth_test = false

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = frame_col
	frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	frame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	frame_mat.emission_enabled = true
	frame_mat.emission = frame_col
	frame_mat.emission_energy_multiplier = 0.28

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, 0.88)
	base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	base_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var unit: float = float(renderer.UNIT)
	var floor_h: float = float(renderer.FLOOR)
	var level := int(cell_data.get("level", 0))
	var is_terrace := str(cell_data.get("kind", "room")) == "terrace"
	var height := 0.16 if is_terrace else floor_h
	var cell_origin: Vector3 = renderer._cell_position(house, cell_data)
	var pos := cell_origin + Vector3(0.0, level * floor_h + height * 0.5 + 0.04, 0.0)

	var volume: MeshInstance3D = renderer._box(parent, Vector3(unit + 0.02, height + 0.02, unit + 0.02), pos, volume_mat)
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var half := unit * 0.5 + 0.03
	var top_y := pos.y + height * 0.5 + 0.01
	var bot_y := pos.y - height * 0.5 + 0.01
	# Top illuminated eave cornice frame
	for x_sign: float in [-1.0, 1.0]:
		var bar: MeshInstance3D = renderer._box(parent, Vector3(0.030, 0.034, unit + 0.09), Vector3(pos.x + x_sign * half, top_y, pos.z), frame_mat)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fbar: MeshInstance3D = renderer._box(parent, Vector3(0.036, 0.024, unit + 0.10), Vector3(pos.x + x_sign * half, bot_y, pos.z), base_mat)
		fbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z_sign: float in [-1.0, 1.0]:
		var bar2: MeshInstance3D = renderer._box(parent, Vector3(unit + 0.09, 0.034, 0.030), Vector3(pos.x, top_y, pos.z + z_sign * half), frame_mat)
		bar2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fbar2: MeshInstance3D = renderer._box(parent, Vector3(unit + 0.10, 0.024, 0.036), Vector3(pos.x, bot_y, pos.z + z_sign * half), base_mat)
		fbar2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Four slender vertical blueprint corner posts
	if not is_terrace:
		for x_sign: float in [-1.0, 1.0]:
			for z_sign: float in [-1.0, 1.0]:
				var post: MeshInstance3D = renderer._box(
					parent,
					Vector3(0.028, height + 0.03, 0.028),
					Vector3(pos.x + x_sign * half, pos.y, pos.z + z_sign * half),
					frame_mat
				)
				post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Standalone single-cell architectural gable silhouette + front doorway orientation chevron
	if show_roof_and_front and not is_terrace and not is_removal:
		var eave := top_y + 0.02
		var ridge := eave + 0.48
		var rx := half + 0.08
		var rz := half + 0.08
		var roof_mat := StandardMaterial3D.new()
		roof_mat.albedo_color = Color(0.88, 0.56, 0.40, 0.28) if valid else Color(0.95, 0.39, 0.31, 0.28)
		roof_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		roof_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var rf := Vector3(pos.x, ridge, pos.z - rz)
		var rb := Vector3(pos.x, ridge, pos.z + rz)
		var lf := Vector3(pos.x - rx, eave, pos.z - rz)
		var hf := Vector3(pos.x + rx, eave, pos.z - rz)
		var lb := Vector3(pos.x - rx, eave, pos.z + rz)
		var hb := Vector3(pos.x + rx, eave, pos.z + rz)
		for tris: Array in [[lf, rf, rb, lf, rb, lb], [rf, hf, hb, rf, hb, rb]]:
			var rmesh: MeshInstance3D = renderer._triangles(parent, tris, roof_mat.albedo_color)
			rmesh.material_override = roof_mat
			rmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ridge_bar: MeshInstance3D = renderer._box(parent, Vector3(0.034, 0.034, rz * 2.0 + 0.04), Vector3(pos.x, ridge, pos.z), frame_mat)
		ridge_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# Front-facade doorway threshold chevron along +Z so Q/E rotation is immediately obvious
		var front_z := pos.z + half + 0.14
		var chevron_y := bot_y + 0.03
		var chevron_verts := [
			Vector3(pos.x - 0.30, chevron_y, front_z - 0.04),
			Vector3(pos.x, chevron_y, front_z + 0.34),
			Vector3(pos.x + 0.30, chevron_y, front_z - 0.04),
		]
		var chevron: MeshInstance3D = renderer._triangles(parent, chevron_verts, frame_col)
		chevron.material_override = frame_mat
		chevron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	return volume
