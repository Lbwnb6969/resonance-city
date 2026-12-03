extends Node
## Read-only observer that celebrates the first emergence of spatial archetypes in a free city.
## Never mutates State, never spams on city load or Undo.

const MILESTONES := {
	"first_house": "✦ 初屋落成 · 河湾有了第一缕烟火，靠屋可吸附加建",
	"first_bridge": "✦ 跨河成桥 · 石拱桥连起两岸，街坊可以过河漫步了",
	"courtyard": "✦ 小院初成 · 屋舍围合出一方静谧庭院，温暖的声部正悄然苏醒",
	"narrow_lane": "✦ 曲巷初成 · 错落的街屋织出一条幽静窄巷",
	"waterfront": "✦ 亲水岸线 · 临水步阶与水岸风物已自然生发",
	"artisan": "✦ 百工前庭 · 工坊门前长出一方热闹的匠作小广场",
	"civic": "✦ 礼乐前场 · 雅集前场落成，静候四方乐声回响",
	"first_district": "✦ 街区初成 · 小路连通了公共空间，河湾的一隅真正活了起来",
}
const ORDER := ["first_district", "first_bridge", "courtyard", "waterfront", "artisan", "civic", "narrow_lane", "first_house"]

var demo: Node3D
var _context: Array = []
var _seen: Dictionary = {}
var _revision := -1
var _last_toast_ms := -10000
var _check_timer := 0.0

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/ui/city_creation_spatial_discovery.gd").new()
	node.name = "SpatialDiscoveryObserver"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("spatial_discovery", node)
	return node

func _collect_present(city: RefCounted) -> Dictionary:
	var found: Dictionary = {}
	if not city.houses.is_empty():
		found["first_house"] = true
	for road: Dictionary in city.roads:
		if bool(road.get("bridge", false)):
			found["first_bridge"] = true
			break
	if city.houses.is_empty() and city.placed_landmarks.is_empty():
		return found
	var report: Dictionary = city.functional_zones()
	for space: Dictionary in report.get("spaces", []):
		var stage := str(space.get("stage", "trait"))
		if stage == "trait":
			continue
		if stage == "district":
			found["first_district"] = true
		var kind := str(space.get("kind", ""))
		var geom := str(space.get("evidence", {}).get("geometry", ""))
		if geom == "narrow_lane":
			found["narrow_lane"] = true
		elif kind in ["courtyard", "waterfront", "artisan", "civic"]:
			found[kind] = true
	return found

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	var city: RefCounted = demo.state
	var ctx := [city.get_instance_id(), city._wish_epoch]
	if ctx != _context:
		_context = ctx
		_revision = city.revision
		_seen = _collect_present(city)
		_check_timer = 0.0
		return
	if not city.CreationPolicy.is_free(city):
		return
	if demo.edit_pending() or (demo.gallery != null and demo.gallery.busy):
		return
	_check_timer += delta
	if city.revision == _revision or _check_timer < 0.35:
		return
	_check_timer = 0.0
	_revision = city.revision
	var now_present := _collect_present(city)
	var newly_discovered: Array[String] = []
	for key: String in ORDER:
		if now_present.has(key) and not _seen.has(key):
			newly_discovered.append(key)
	for key: String in now_present:
		_seen[key] = true
	if newly_discovered.is_empty():
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_toast_ms < 2200:
		return
	_last_toast_ms = now_ms
	var highlight: String = newly_discovered[0]
	if demo.ui_layer != null and demo.ui_layer.visible and not demo.camera_rig.strolling:
		demo._message(str(MILESTONES[highlight]))
		if demo.score_ribbon != null and demo.score_ribbon.has_method("receive_juice"):
			demo.score_ribbon.receive_juice("discovery")
		if demo.music != null:
			var fb_kind := "bridge_built" if highlight == "first_bridge" else "discovery"
			preload("res://scripts/audio/city_creation_musical_feedback.gd").play(demo.music, fb_kind, Vector2(demo.focus.x, demo.focus.z))
