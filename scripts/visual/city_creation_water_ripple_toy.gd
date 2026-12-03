extends Node3D
## Interactive River & Pond Water Ripple Toy:
## Clicking water in browse/empty mode creates concentric pearlescent-gold expanding ripples,
## plays a harmonic water-drop chime synced to the live chord, and gently attracts nearby koi.
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")

const POOL_SIZE := 12

var demo: Node3D
var _pool: Array[Dictionary] = []
var _down_pos := Vector2.ZERO
var _down_ok := false
var _last_spawn_msec := 0
var _last_city_id := 0

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/visual/city_creation_water_ripple_toy.gd").new()
	node.name = "WaterRippleToy"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("water_ripple_toy", node)
	return node

func _ready() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.98, 0.94, 0.80, 0.85);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float target_r = mix(0.10, 0.92, progress);
	float width = mix(0.036, 0.016, progress);
	float ring = smoothstep(width, 0.0, abs(r - target_r));
	float inner = smoothstep(width * 0.85, 0.0, abs(r - max(0.0, target_r - 0.14))) * 0.38;
	float fade = pow(1.0 - progress, 1.35) * smoothstep(0.0, 0.10, progress);
	float alpha = (ring + inner) * fade * tint.a;
	if (alpha < 0.015) discard;
	ALBEDO = tint.rgb;
	ALPHA = alpha;
}
"""
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.6, 2.6)
	for i in range(POOL_SIZE):
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("progress", 1.0)
		var mi := MeshInstance3D.new()
		mi.name = "WaterRipple_%d" % i
		mi.mesh = plane
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_pool.append({"node": mi, "mat": mat, "age": 99.0, "dur": 1.35, "delay": 0.0, "scale": 1.0})

func spawn_ripple(pos2: Vector2, play_sound: bool = true, custom_scale: float = 1.0, custom_y: float = -999.0, custom_tint: Variant = null, sound_kind: String = "water") -> void:
	var now := Time.get_ticks_msec()
	if play_sound and now - _last_spawn_msec < 160:
		return
	_last_spawn_msec = now
	var phase: int = int(demo.light_phase) if demo != null else 0
	var tint: Color = custom_tint if custom_tint is Color else (Color(0.98, 0.97, 0.90, 0.64) if phase == 0 else (Color(1.0, 0.89, 0.66, 0.76) if phase == 1 else Color(0.96, 0.88, 0.58, 0.80)))
	var y: float = custom_y if custom_y > -500.0 else (Terrain.WATER_LEVEL + 0.022)
	var spawned := 0
	for slot: Dictionary in _pool:
		if float(slot.age) < float(slot.dur):
			continue
		slot.age = -0.18 * float(spawned)
		slot.dur = 1.30 + 0.25 * float(spawned)
		slot.scale = (1.0 + 0.28 * float(spawned)) * custom_scale
		var mi: MeshInstance3D = slot.node
		mi.position = Vector3(pos2.x, y + 0.002 * float(spawned), pos2.y)
		mi.scale = Vector3(float(slot.scale), 1.0, float(slot.scale))
		var mat: ShaderMaterial = slot.mat
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("progress", 0.0)
		mi.visible = false
		spawned += 1
		if spawned >= 2:
			break
	if demo != null:
		if play_sound and demo.music != null:
			var fb_kind := "water_tap" if sound_kind == "water" else ("landmark_tap" if sound_kind == "landmark" else "plant_tap")
			var played := preload("res://scripts/audio/city_creation_musical_feedback.gd").play(demo.music, fb_kind, pos2)
			if played.is_empty() and demo.music.has_method("play_edit"):
				demo.music.play_edit(sound_kind)
		if demo.score_ribbon != null and demo.score_ribbon.has_method("receive_juice"):
			demo.score_ribbon.receive_juice(sound_kind)
		if sound_kind == "water":
			var koi: Node = demo.get_meta("pond_koi") if demo.has_meta("pond_koi") else null
			if koi != null and koi.has_method("attract_to"):
				koi.attract_to(pos2)


func trigger_world_toy(pt: Vector2, play_sound: bool = true) -> String:
	if demo == null or demo.state == null or not demo.state.WORLD_RECT.has_point(pt):
		return ""
	# 1. River boat tap -> golden double-ripple + lantern flash
	var boats: Node = demo.get_meta("river_boats", null)
	if boats != null and boats.has_method("nearest_boat_point"):
		var bpt: Variant = boats.nearest_boat_point(pt, 1.35)
		if bpt is Vector2:
			if boats.has_method("pulse_lanterns"):
				boats.pulse_lanterns()
			spawn_ripple(bpt, play_sound, 1.25, Terrain.WATER_LEVEL + 0.028, Color(1.0, 0.87, 0.52, 0.86), "water")
			return "boat"
	# 2. Placed landmark tap -> golden harmonic resonance halo
	for lm: Dictionary in demo.state.placed_landmarks:
		var lp := Vector2(float(lm.position[0]), float(lm.position[1]))
		if lp.distance_to(pt) <= 2.6:
			var ly := float(lm.get("base_y", demo.state.ground_height(lp))) + 0.08
			spawn_ripple(lp, play_sound, 2.35, ly, Color(0.98, 0.84, 0.44, 0.88), "landmark")
			return "landmark"
	# 3. Water surface ripple & koi lure
	if float(demo.state.water_clearance(pt)) <= 0.18:
		spawn_ripple(pt, play_sound)
		return "water"
	# 4. Meadow wildflower cluster tap -> pastel blossom ring + tree/harp chime
	var wf: Node = demo.get_meta("meadow_wildflowers", null)
	if wf != null and wf.has_method("nearest_flower_point"):
		var fpt: Variant = wf.nearest_flower_point(pt, 1.35)
		if fpt is Vector2:
			var fy := float(demo.state.ground_height(fpt)) + 0.06
			spawn_ripple(fpt, play_sound, 0.85, fy, Color(0.98, 0.82, 0.84, 0.78), "plant")
			return "wildflower"
	return ""


func _ground_hit(screen_pos: Vector2) -> Variant:
	if demo == null or demo.camera == null or demo.state == null:
		return null
	var orig: Vector3 = demo.camera.project_ray_origin(screen_pos)
	var dir: Vector3 = demo.camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.001:
		return null
	var t := (Terrain.WATER_LEVEL - orig.y) / dir.y
	if t <= 0.1 or t > 180.0:
		return null
	var hit := orig + dir * t
	var pt := Vector2(hit.x, hit.z)
	return pt if demo.state.WORLD_RECT.has_point(pt) else null


func _unhandled_input(event: InputEvent) -> void:
	if demo == null or demo.state == null:
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if demo.gallery != null and (demo.gallery.panel.visible or demo.gallery.busy):
		return
	if demo.guide != null and demo.guide.visible():
		return
	if demo.camera_rig != null and demo.camera_rig.strolling:
		return
	var browse_tool: bool = int(demo.tool) in [-1, 4]
	if event.pressed:
		_down_pos = event.position
		_down_ok = browse_tool and not demo.orbiting and not demo.panning and demo.candidate.is_empty()
		return
	if _down_ok and browse_tool and event.position.distance_to(_down_pos) < 6.0 and demo.candidate.is_empty():
		var hit: Variant = _ground_hit(event.position)
		if hit is Vector2:
			trigger_world_toy(hit, true)
	_down_ok = false

func _process(delta: float) -> void:
	if demo != null and demo.state != null:
		var cid: int = demo.state.get_instance_id()
		if cid != _last_city_id:
			_last_city_id = cid
			for slot: Dictionary in _pool:
				slot.age = 99.0
				slot.node.visible = false
	for slot: Dictionary in _pool:
		var age := float(slot.age)
		var dur := float(slot.dur)
		if age >= dur:
			continue
		age += delta
		slot.age = age
		var mi: MeshInstance3D = slot.node
		if age < 0.0:
			mi.visible = false
			continue
		if age >= dur:
			mi.visible = false
			continue
		mi.visible = true
		var mat: ShaderMaterial = slot.mat
		mat.set_shader_parameter("progress", clampf(age / dur, 0.0, 1.0))
