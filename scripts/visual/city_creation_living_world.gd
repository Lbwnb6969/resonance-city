extends Node
## Centralized Living World Ecosystem Registry & Quality Tier Controller.
## Decouples all read-only 3D atmosphere/ecosystem layers from PaperHUD, providing
## clean lifecycle management, save-switch hygiene, and 3 player-selectable density tiers:
##   - "rich"     (丰富): all 16 living visual layers active
##   - "balanced" (轻盈): core + medium layers (pauses high-particle canopy/petal/butterfly layers)
##   - "minimal"  (极简): core iconic ambience only (best for 300+ house mega-cities on integrated GPUs)

const TIER_ORDER := ["rich", "balanced", "minimal"]
const TIER_LABELS := {"rich": "丰富", "balanced": "轻盈", "minimal": "极简"}

const LAYER_SPECS := [
	{"id": "festival_lanterns", "path": "res://scripts/visual/city_creation_festival_lanterns.gd", "tier": "core"},
	{"id": "river_boats", "path": "res://scripts/visual/city_creation_river_boats.gd", "tier": "core"},
	{"id": "water_ripple_toy", "path": "res://scripts/visual/city_creation_water_ripple_toy.gd", "tier": "core"},
	{"id": "alley_garlands", "path": "res://scripts/visual/city_creation_alley_garlands.gd", "tier": "core"},
	{"id": "lantern_halos", "path": "res://scripts/visual/city_creation_lantern_halos.gd", "tier": "core"},
	{"id": "hearth_smoke", "path": "res://scripts/visual/city_creation_hearth_smoke.gd", "tier": "medium"},
	{"id": "sky_birds", "path": "res://scripts/visual/city_creation_sky_birds.gd", "tier": "medium"},
	{"id": "sky_atmosphere", "path": "res://scripts/visual/city_creation_sky_atmosphere.gd", "tier": "medium"},
	{"id": "painterly_clouds", "path": "res://scripts/visual/city_creation_painterly_clouds.gd", "tier": "medium"},
	{"id": "valley_phenomena", "path": "res://scripts/visual/city_creation_valley_phenomena.gd", "tier": "medium"},
	{"id": "waterfront_reeds", "path": "res://scripts/visual/city_creation_waterfront_reeds.gd", "tier": "medium"},
	{"id": "meadow_wildflowers", "path": "res://scripts/visual/city_creation_meadow_wildflowers.gd", "tier": "medium"},
	{"id": "roof_craft", "path": "res://scripts/visual/city_creation_roof_craft.gd", "tier": "medium"},
	{"id": "rain_umbrellas", "path": "res://scripts/visual/city_creation_rain_umbrellas.gd", "tier": "medium"},
	{"id": "river_currents", "path": "res://scripts/visual/city_creation_river_currents.gd", "tier": "medium"},
	{"id": "pond_lotus", "path": "res://scripts/visual/city_creation_pond_lotus.gd", "tier": "medium"},
	{"id": "pond_koi", "path": "res://scripts/visual/city_creation_pond_koi.gd", "tier": "medium"},
	{"id": "courtyard_petals", "path": "res://scripts/visual/city_creation_courtyard_petals.gd", "tier": "rich"},
	{"id": "floating_leaves", "path": "res://scripts/visual/city_creation_floating_leaves.gd", "tier": "rich"},
	{"id": "garden_butterflies", "path": "res://scripts/visual/city_creation_garden_butterflies.gd", "tier": "rich"},
	{"id": "canopy_drift", "path": "res://scripts/visual/city_creation_canopy_drift.gd", "tier": "rich"},
]

var demo: Node3D
var tier := "rich"
var _layers: Dictionary = {}

static func install(owner: Node3D) -> Node:
	var reg = load("res://scripts/visual/city_creation_living_world.gd").new()
	reg.name = "LivingWorldRegistry"
	reg.demo = owner
	owner.add_child(reg)
	owner.set_meta("living_world", reg)
	reg._install_layers()
	return reg

func _install_layers() -> void:
	for spec: Dictionary in LAYER_SPECS:
		var script: Script = load(str(spec.path))
		if script == null:
			continue
		var node: Node = script.install(demo)
		if node != null:
			_layers[str(spec.id)] = {"node": node, "tier": str(spec.tier)}
	set_tier(tier)

func _layer_enabled_for_tier(layer_tier: String, active_tier: String) -> bool:
	if active_tier == "rich":
		return true
	if active_tier == "balanced":
		return layer_tier in ["core", "medium"]
	return layer_tier == "core"

func set_tier(next_tier: String) -> void:
	tier = next_tier if next_tier in TIER_ORDER else "rich"
	for id: String in _layers:
		var row: Dictionary = _layers[id]
		var node: Node = row.node
		if not is_instance_valid(node):
			continue
		var on := _layer_enabled_for_tier(str(row.tier), tier)
		node.set_process(on)
		if node is Node3D:
			node.visible = on

func cycle_tier() -> String:
	var idx := TIER_ORDER.find(tier)
	var next_tier: String = TIER_ORDER[(idx + 1) % TIER_ORDER.size()]
	set_tier(next_tier)
	return next_tier

func report() -> Dictionary:
	var active_ids: Array[String] = []
	var paused_ids: Array[String] = []
	for id: String in _layers:
		var node: Node = _layers[id].node
		if is_instance_valid(node) and node.is_processing():
			active_ids.append(id)
		else:
			paused_ids.append(id)
	return {
		"tier": tier,
		"label": str(TIER_LABELS.get(tier, tier)),
		"active_count": active_ids.size(),
		"total_count": _layers.size(),
		"active": active_ids,
		"paused": paused_ids,
	}
