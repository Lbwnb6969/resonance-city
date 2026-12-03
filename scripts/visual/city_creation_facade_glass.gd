extends RefCounted
## Opaque stylized glazing, independent of wall palettes and wall batching.
const PREFIX := "recessed_glass_v1/"

static func material(renderer, group: int) -> StandardMaterial3D:
	var key := PREFIX + str(group)
	if not renderer.materials.has(key):
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color("667873") if group == 3 else Color("304b52")
		glass.roughness = 0.16
		glass.metallic = 0.05
		glass.metallic_specular = 0.68
		glass.clearcoat_enabled = true
		glass.clearcoat = 0.50
		glass.clearcoat_roughness = 0.10
		glass.set_meta("creation_facade_glass", group)
		glass.emission_enabled = true
		renderer.materials[key] = glass
		phase(renderer, renderer.light_phase)
	return renderer.materials[key]

static func phase(renderer, value: int) -> void:
	for key: String in renderer.materials:
		if not key.begins_with(PREFIX):
			continue
		var glass: StandardMaterial3D = renderer.materials[key]
		var group: int = glass.get_meta("creation_facade_glass")
		if group>=4:
			var lights := [Color("f6d297"),Color("f3be82"),Color("f8d9a5")]
			var energy := [.86,.32,.59]
			glass.emission = lights[group-4]
			glass.emission_energy_multiplier = [0.,.28,1.][value]*energy[group-4]
			continue
		glass.emission = Color("ffd488") if group == 3 else Color("f8c270") if group == 1 else Color("b6c6c1")
		glass.emission_energy_multiplier = [0.0, 0.55, 1.85][value] * (1.0 if group in [1, 3] else 0.25 if group == 2 else 0.0)
