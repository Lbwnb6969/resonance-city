extends RefCounted
## Slope-adaptive porch foundations and multi-cell continuous frontage anti-crowding.
## - Extends porch masonry steps and a weathered stone plinth down to `foundation_bottom`
##   so both flanks and outer treads ground naturally on sloped streets without floating.
## - For un-authored 3+ cell continuous street-facing longhouses, keeps the full canopy
##   porch on the primary entrance and uses a clean, slope-grounded stone threshold on
##   secondary entrances to prevent awning crowding.

static func is_crowded_secondary(house: Dictionary, doors: Dictionary, entrance: Dictionary, principal: bool) -> bool:
	if principal or entrance.is_empty():
		return false
	if house.has("custom_doors") and house.custom_doors is Array and not house.custom_doors.is_empty():
		return false
	if bool(entrance.get("authored", false)) or bool(entrance.get("passage", false)) or bool(entrance.get("upper_stoop", false)):
		return false
	var side: Vector2i = entrance.get("side", Vector2i.ZERO)
	if side == Vector2i.ZERO:
		return false
	var same_side := {}
	for row: Variant in doors.values():
		if not row is Dictionary:
			continue
		if row.get("side", Vector2i.ZERO) != side:
			continue
		if not bool(row.get("active", false)) or bool(row.get("passage", false)) or bool(row.get("upper_stoop", false)):
			continue
		same_side[Vector2i(int(row.get("cell_x", 0)), int(row.get("cell_z", 0)))] = true
	var start := Vector2i(int(entrance.get("cell_x", 0)), int(entrance.get("cell_z", 0)))
	if not same_side.has(start):
		return false
	var step_axis := Vector2i(1, 0) if side.x == 0 else Vector2i(0, 1)
	var run_len := 1
	var cur := start - step_axis
	while same_side.has(cur):
		run_len += 1
		cur -= step_axis
	cur = start + step_axis
	while same_side.has(cur):
		run_len += 1
		cur += step_axis
	return run_len >= 3

static func build_full_porch(renderer, wall: Node3D, covered_by_shop: bool, plan: Dictionary = {}) -> void:
	# Shared height-derived plan; the flat legacy porch retains three treads.
	var stone: Material = renderer._material(Color("d7c8a5"))
	var plinth_stone: Material = renderer._material(Color("beb08f"))
	var count := int(plan.get("count", 3))
	var bottom := float(plan.get("bottom", 0.0))
	var foundation_bottom := minf(bottom, float(plan.get("foundation_bottom", bottom)))
	var slope_drop := float(plan.get("slope_drop", 0.0))
	var cross_slope := float(plan.get("cross_slope", 0.0))
	var rise := 0.15 - bottom
	var grounded := slope_drop > 0.025 or absf(cross_slope) > 0.035 or foundation_bottom < bottom - 0.035

	for step in range(count):
		var top := 0.15 - float(step) * rise / float(count)
		var step_base := foundation_bottom if grounded else bottom
		var height := maxf(0.03, top - step_base)
		var width := 0.94 + float(step) * 0.09
		var z_at := 0.18 + float(step) * 0.23
		renderer._box(wall, Vector3(width, height, 0.29), Vector3(0.0, step_base + height * 0.5, z_at), stone)

	if grounded:
		# Continuous stepped-in stone plinth apron + flank cheek curbs so sloped edges never float.
		var max_w := 0.94 + float(maxi(0, count - 1)) * 0.09 + 0.08
		var far_z := 0.18 + float(maxi(0, count - 1)) * 0.23 + 0.16
		var depth := far_z - 0.03
		var plinth_top := minf(0.11, bottom + 0.035)
		var plinth_h := maxf(0.05, plinth_top - foundation_bottom)
		renderer._box(wall, Vector3(max_w, plinth_h, depth), Vector3(0.0, foundation_bottom + plinth_h * 0.5, 0.03 + depth * 0.5), plinth_stone)
		for side_sign: float in [-1.0, 1.0]:
			var cheek_x := side_sign * (max_w * 0.5 - 0.035)
			var cheek_h := maxf(0.06, 0.165 - foundation_bottom)
			renderer._box(wall, Vector3(0.075, cheek_h, depth * 0.86), Vector3(cheek_x, foundation_bottom + cheek_h * 0.5, 0.04 + depth * 0.43), plinth_stone)

	wall.set_meta("porch_steps", count)
	wall.set_meta("porch_plan", plan)
	wall.set_meta("porch_style", "full_porch")
	wall.set_meta("porch_canopy", not covered_by_shop)
	wall.set_meta("porch_grounded", grounded)

	if not covered_by_shop:
		var timber: Material = renderer._material(Color("8e7052"))
		renderer._quad(wall, Vector3(-0.60, 1.59, 0.05), Vector3(0.60, 1.59, 0.05), Vector3(0.60, 1.43, 0.76), Vector3(-0.60, 1.43, 0.76), Color("ad8660"))
		renderer._box(wall, Vector3(1.24, 0.09, 0.07), Vector3(0.0, 1.42, 0.74), timber)
		for x: float in [-0.50, 0.50]:
			renderer._box(wall, Vector3(0.045, 0.19, 0.38), Vector3(x, 1.40, 0.24), timber)
	var lamp: Material = preload("res://scripts/visual/city_creation_phase_lamp.gd").material(renderer, Color("e8c47b"), Color("e8b565"), 0.35)
	renderer._box(wall, Vector3(0.13, 0.19, 0.13), Vector3(0.56, 1.01, 0.20), lamp)
	var frame: Material = renderer._material(Color("657267"))
	renderer._box(wall, Vector3(0.16, 0.035, 0.16), Vector3(0.56, 0.90, 0.20), frame)
	renderer._box(wall, Vector3(0.16, 0.045, 0.16), Vector3(0.56, 1.13, 0.20), frame)
	wall.set_meta("door_lamp", true)

static func build_compact_threshold(renderer, wall: Node3D, plan: Dictionary = {}) -> void:
	# Clean, uncluttered stone threshold for secondary doors on 3+ cell un-authored longhouses.
	var stone: Material = renderer._material(Color("d7c8a5"))
	var plinth_stone: Material = renderer._material(Color("beb08f"))
	var bottom := float(plan.get("bottom", 0.0))
	var foundation_bottom := minf(bottom, float(plan.get("foundation_bottom", bottom)))
	var slope_drop := float(plan.get("slope_drop", 0.0))
	var cross_slope := float(plan.get("cross_slope", 0.0))
	var grounded := slope_drop > 0.025 or absf(cross_slope) > 0.035 or foundation_bottom < bottom - 0.035

	var sill_base := foundation_bottom if grounded else minf(0.0, bottom)
	var sill_top := 0.115
	var sill_h := maxf(0.06, sill_top - sill_base)
	renderer._box(wall, Vector3(0.94, sill_h, 0.42), Vector3(0.0, sill_base + sill_h * 0.5, 0.23), stone)

	var apron_top := clampf(bottom + 0.055, sill_base + 0.035, 0.055)
	var apron_h := maxf(0.04, apron_top - sill_base)
	renderer._box(wall, Vector3(1.04, apron_h, 0.62), Vector3(0.0, sill_base + apron_h * 0.5, 0.34), plinth_stone)

	wall.set_meta("porch_steps", 1)
	wall.set_meta("porch_plan", plan)
	wall.set_meta("porch_style", "compact_threshold")
	wall.set_meta("porch_canopy", false)
	wall.set_meta("porch_grounded", grounded)
