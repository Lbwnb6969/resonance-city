extends RefCounted
## Ordinary ground-floor houses depend on the roads and waters that can reach their
## walls, entries and foundation contact. Keep the complete input for forms
## that inspect elevated approaches or a bespoke street and water layout.

static func global_key(city: RefCounted) -> int:
	return hash([city.districts,city.era_unlocks,preload("res://scripts/world/city_creation_tradition_rules.gd").geometry_key(city)])

static func waters(renderer, influence: Rect2) -> int:
	var city: RefCounted = renderer.state
	var key := [city.get_instance_id(), city.revision]
	var layout: Dictionary = renderer.get_meta("house_water_dependencies", {})
	if layout.get("key") != key:
		var rows: Array = []
		for water: Dictionary in city.waters:
			var pts: Array = water.points
			var wb := Rect2(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2.ZERO)
			for pt: Array in pts: wb = wb.expand(Vector2(float(pt[0]), float(pt[1])))
			rows.append([wb.grow(float(water.width) * 0.5 + 3.8), hash(water)])
		layout = {"key": key, "rows": rows}
		renderer.set_meta("house_water_dependencies", layout)
	var rows: Array = layout.rows
	if rows.is_empty():
		return 0
	var nearby: Array[int] = []
	for row: Array in rows:
		if influence.intersects(row[0], true):
			nearby.append(row[1])
	return hash(nearby)

static func prime(renderer) -> void:
	waters(renderer, Rect2())
	var city: RefCounted = renderer.state
	var key := [city.get_instance_id(),city.revision]
	var layout: Dictionary = renderer.get_meta("house_road_dependencies",{})
	if layout.get("key") != key:
		var rows: Array = []
		var junctions: RefCounted = renderer.road_junctions()
		for road: Dictionary in city.roads:
			var bounds: Rect2 = renderer._road_geometry(road).bounds.grow(float(road.width)*.5)
			rows.append([bounds,hash(road)])
			for outline: PackedVector2Array in junctions.additions(str(road.id)):
				var patch := Rect2(outline[0],Vector2.ZERO)
				for point: Vector2 in outline: patch=patch.expand(point)
				rows.append([patch,hash([road.id,outline])])
		layout={"key":key,"rows":rows,"full":hash(city.roads)}
		renderer.set_meta("house_road_dependencies",layout)


static func roads(renderer, house: Dictionary, era: String, influence: Rect2) -> int:
	var city: RefCounted = renderer.state
	var key := [city.get_instance_id(),city.revision]
	var layout: Dictionary = renderer.get_meta("house_road_dependencies",{})
	if layout.get("key") != key:
		prime(renderer)
		layout = renderer.get_meta("house_road_dependencies",{})
	var water_sig := waters(renderer, influence)
	# Signatures (watermill/amphitheater) may inspect global street/water layouts.
	# Ordinary multi-story, terraced, and role houses only read roads within the
	# 10m influence halo (frontages, upper stoops <= 1.65m, passages, tower plans).
	if house.has("signature") or era not in ["pastoral","renaissance","clockwork","modern_eco"]:
		return hash([layout.full, water_sig])
	var nearby: Array[int] = []
	for row: Array in layout.rows:
		if influence.intersects(row[0],true): nearby.append(row[1])
	return hash([nearby, water_sig])
