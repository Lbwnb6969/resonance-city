extends RefCounted
## Shared three-phase light rig; light changes never rebuild geometry or PCM.
## Tuned for painterly sunlit warmth, golden-hour dusk, velvety starlit night & subtle HDR window bloom.
const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var view_pitch := 0.8
var active_preset := ""

func setup(parent: Node3D) -> void:
	var world := WorldEnvironment.new()
	world.name = "ValleyEnvironment"
	environment = Environment.new()
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_curve = 0.16
	sky_material.ground_curve = 0.08
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.14
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.62
	# Grounded short-range contact shadows under eaves, porches, stairs and trees.
	environment.ssao_enabled = true
	environment.ssao_radius = 0.60
	environment.ssao_intensity = 1.50
	environment.ssao_power = 1.25
	environment.ssao_detail = 0.55
	environment.ssao_light_affect = 0.06
	# Subtle high-threshold bloom: daylight plaster stays crisp; night windows & lanterns softly halo.
	environment.glow_enabled = true
	environment.glow_hdr_threshold = 1.06
	environment.glow_hdr_scale = 1.5
	environment.glow_intensity = 0.20
	environment.glow_strength = 0.85
	environment.glow_bloom = 0.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# Gentle painterly color balance.
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.01
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 1.07
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 2.45
	world.environment = environment
	parent.add_child(world)
	sun = DirectionalLight3D.new()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.12
	sun.directional_shadow_split_2 = 0.28
	sun.directional_shadow_split_3 = 0.54
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_normal_bias = 1.15
	sun.shadow_opacity = 0.78
	sun.shadow_blur = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 110.0
	sun.shadow_bias = 0.032
	parent.add_child(sun)
	apply(0)

func apply(phase: int) -> void:
	active_preset = ""
	# [sky_top, sky_horizon, bg, sun_color, sun_energy, ambient_energy, exposure, sun_rot, ambient_color]
	var row: Array = [
		["6ea2c9", "f3e5cc", "d6e2dc", "fff3da", 1.14, 0.43, 0.68, Vector3(-44, -26, 0), "b4d2e6"],
		["4a6a9c", "f6b07c", "b69d94", "ffac68", 1.04, 0.40, 0.78, Vector3(-22, -32, 0), "8689b8"],
		["101e30", "223952", "172739", "6a8bc0", 0.34, 0.43, 0.98, Vector3(-38, 25, 0), "819cc4"]
	][clampi(phase, 0, 2)]
	sky_material.sky_top_color = Color(row[0])
	sky_material.sky_horizon_color = Color(row[1])
	sky_material.ground_horizon_color = Color(row[1])
	sky_material.ground_bottom_color = Color(row[1]).darkened(0.28 if phase == 2 else 0.14)
	sky_material.sky_curve = 0.16 if phase == 0 else (0.12 if phase == 1 else 0.22)
	sky_material.sun_angle_max = 16.0 if phase == 0 else (28.0 if phase == 1 else 6.0)
	sky_material.sun_curve = 0.14 if phase == 0 else (0.22 if phase == 1 else 0.06)
	environment.background_color = Color(row[2])
	environment.ambient_light_color = Color(row[8])
	environment.ambient_light_sky_contribution = 0.38 if phase == 2 else 0.60
	environment.ambient_light_energy = row[5]
	environment.tonemap_exposure = row[6]
	environment.tonemap_white = [2.48, 2.28, 2.15][clampi(phase, 0, 2)]
	environment.glow_intensity = [0.16, 0.32, 0.56][clampi(phase, 0, 2)]
	environment.glow_bloom = [0.0, 0.04, 0.14][clampi(phase, 0, 2)]
	environment.adjustment_saturation = [1.07, 1.10, 1.06][clampi(phase, 0, 2)]
	environment.adjustment_contrast = 1.04
	sun.light_color = Color(row[3])
	sun.light_energy = row[4]
	sun.rotation_degrees = row[7]
	set_view(view_pitch)

func apply_preset(preset_id: String) -> void:
	if not AtmospherePresets.is_valid(preset_id):
		return
	var cfg: Dictionary = AtmospherePresets.spec(preset_id)
	active_preset = preset_id
	var phase := int(cfg.get("light_phase", 0))
	sky_material.sky_top_color = Color(str(cfg.sky_top))
	sky_material.sky_horizon_color = Color(str(cfg.sky_horizon))
	sky_material.ground_horizon_color = Color(str(cfg.sky_horizon))
	sky_material.ground_bottom_color = Color(str(cfg.sky_horizon)).darkened(0.32 if phase == 2 else 0.12)
	sky_material.sky_curve = 0.15 if preset_id == "alpine_swiss" else (0.13 if preset_id == "autumn_harvest" else 0.22)
	sky_material.sun_angle_max = 15.0 if preset_id == "alpine_swiss" else (24.0 if preset_id == "autumn_harvest" else 4.0)
	sky_material.sun_curve = 0.12 if preset_id == "alpine_swiss" else (0.20 if preset_id == "autumn_harvest" else 0.05)
	environment.background_color = Color(str(cfg.bg))
	environment.ambient_light_color = Color(str(cfg.ambient_color))
	environment.ambient_light_sky_contribution = float(cfg.ambient_sky)
	environment.ambient_light_energy = float(cfg.ambient_energy)
	environment.tonemap_exposure = float(cfg.exposure)
	environment.tonemap_white = float(cfg.tonemap_white)
	environment.glow_intensity = float(cfg.glow_intensity)
	environment.glow_bloom = float(cfg.glow_bloom)
	environment.adjustment_saturation = float(cfg.saturation)
	environment.adjustment_contrast = float(cfg.contrast)
	sun.light_color = Color(str(cfg.sun_color))
	sun.light_energy = float(cfg.sun_energy)
	sun.rotation_degrees = cfg.sun_rot
	set_view(view_pitch)

func set_view(pitch: float) -> void:
	view_pitch = pitch
	var is_alpine := active_preset == "alpine_swiss"
	var low := 1.0 - smoothstep(0.10 if is_alpine else 0.14, 0.36 if is_alpine else 0.50, pitch)
	environment.fog_enabled = low > 0.001
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	if is_alpine:
		# Keep Swiss Alpine foreground crisp; start aerial perspective softly past the valley town.
		environment.fog_depth_begin = lerpf(118.0, 92.0, low)
		environment.fog_depth_end = lerpf(420.0, 340.0, low)
		environment.fog_depth_curve = 1.95
		environment.fog_light_energy = 0.52
	else:
		environment.fog_depth_begin = lerpf(104.0, 74.0, low)
		environment.fog_depth_end = lerpf(380.0, 290.0, low)
		environment.fog_depth_curve = 1.85
		environment.fog_light_energy = 0.62
	if not active_preset.is_empty() and AtmospherePresets.is_valid(active_preset):
		var haze := AtmospherePresets.valley_haze_for(active_preset, int(AtmospherePresets.spec(active_preset).get("light_phase", 0)), 1.0 if active_preset == "autumn_harvest" else 0.0)
		environment.fog_light_color = haze.lerp(sky_material.sky_horizon_color, 0.45)
	else:
		environment.fog_light_color = sky_material.sky_horizon_color.lerp(sky_material.sky_top_color, 0.44).lerp(environment.background_color, 0.22)
	environment.fog_sky_affect = 0.0
