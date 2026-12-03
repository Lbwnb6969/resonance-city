extends Node3D
## Living River Currents & Bridge Pier Eddies ("桥墩水花"):
## Places animated translucent whitewater foam rings & downstream V-eddies hugging
## every real stone bridge pier and waterside pier post on the river surface.
## Pure read-only visual presentation; zero State writes or physics collision.

const Terrain = preload("res://scripts/world/city_creation_terrain.gd")
const Bridges = preload("res://scripts/world/city_creation_bridge_plan.gd")

const EDDY_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform float night_dim = 0.0;

void fragment() {
	// UV.x: 0..1 across width; UV.y: 0 upstream (+Z), 1 downstream (-Z)
	float u = abs(UV.x * 2.0 - 1.0);
	float v = clamp(UV.y, 0.0, 1.0);
	// Upstream bow-collar ring hugging the stone pier cutwater
	float bow_d = length(vec2((UV.x - 0.5) * 2.2, (v - 0.24) * 3.0));
	float bow_foam = exp(-pow((bow_d - 0.34) / 0.14, 2.0)) * (0.72 + 0.28 * sin(TIME * 3.6 - bow_d * 10.0));
	// Downstream gentle V-current ripples trailing past the pier
	float v_edge = mix(0.20, 0.72, smoothstep(0.22, 1.0, v));
	float trail = exp(-pow((u - v_edge) / 0.15, 2.0)) * smoothstep(0.20, 0.36, v) * pow(1.0 - v, 1.25);
	float pulse = 0.68 + 0.32 * sin(v * 16.0 - TIME * 3.9);
	float alpha = (bow_foam * 0.68 + trail * pulse * 0.62) * mix(0.55, 0.28, night_dim);
	ALBEDO = mix(vec3(0.92, 0.97, 0.96), vec3(0.62, 0.78, 0.86), night_dim);
	ALPHA = clamp(alpha, 0.0, 0.58);
}
"""

var demo: Node3D
var _root: Node3D
var _mat: ShaderMaterial
var _stamp: Array = []
var _night_val := 0.0

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_river_currents.gd").new()
	node.name = "RiverBridgeCurrents"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("river_currents", node)
	return node

func _ready() -> void:
	var shader := Shader.new()
	shader.code = EDDY_SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_root = Node3D.new()
	_root.name = "BridgePierEddies"
	add_child(_root)

func _rebuild(city: RefCounted) -> void:
	for child: Node in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.1, 3.6)
	var count := 0
	for road: Dictionary in city.roads:
		var spawned_for_road := false
		var profile: Dictionary = city.road_profile(road)
		for bridge: Dictionary in profile.get("bridge_runs", []):
			var mid_s := (float(bridge.get("start", 0.0)) + float(bridge.get("end", 0.0))) * 0.5
			var sample: Dictionary = Bridges._point(bridge.samples, mid_s)
			var at: Vector2 = sample.at
			_spawn_eddy(city, plane, at, count)
			count += 1
			spawned_for_road = true
		if not spawned_for_road and bool(road.get("bridge", false)):
			var pts: Array = road.get("points", [])
			var wet_pts: Array[Vector2] = []
			for i in range(pts.size() - 1):
				var p0: Vector2 = pts[i] if pts[i] is Vector2 else Vector2(float(pts[i][0]), float(pts[i][1]))
				var p1: Vector2 = pts[i + 1] if pts[i + 1] is Vector2 else Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
				var steps := maxi(2, ceili(p0.distance_to(p1) / 0.8))
				for k in range(steps + 1):
					var pt := p0.lerp(p1, float(k) / float(steps))
					if float(city.water_clearance(pt)) < -0.02:
						wet_pts.append(pt)
			if not wet_pts.is_empty():
				var at := wet_pts[wet_pts.size() / 2]
				_spawn_eddy(city, plane, at, count)
				count += 1

func _spawn_eddy(city: RefCounted, plane: PlaneMesh, at: Vector2, idx: int) -> void:
	var rx_now := float(city.river_x(at.y))
	var rx_next := float(city.river_x(at.y + 1.2))
	var river_yaw := atan2(rx_next - rx_now, 1.2)
	var eddy := MeshInstance3D.new()
	eddy.name = "BridgeEddy_%d" % idx
	eddy.mesh = plane
	eddy.material_override = _mat
	eddy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eddy.position = Vector3(at.x, Terrain.WATER_LEVEL + 0.017, at.y)
	eddy.rotation = Vector3(0.0, river_yaw, 0.0)
	_root.add_child(eddy)

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.roads.size()]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	var target_night := 1.0 if int(demo.light_phase) == 2 else (0.35 if int(demo.light_phase) == 1 else 0.0)
	_night_val = lerpf(_night_val, target_night, clampf(delta * 2.8, 0.0, 1.0))
	_mat.set_shader_parameter("night_dim", _night_val)
