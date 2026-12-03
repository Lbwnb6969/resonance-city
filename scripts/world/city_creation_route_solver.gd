extends AStar2D
## Each published Network owns its solver; worker preparation never shares it
## with the currently live town. Keep exact authored edge costs, including
## sub-millimetre intersections which share a rounded position key.
var keys: Array[String] = []
var ids: Dictionary = {}
var costs: Array[Dictionary] = []
var points_2d: PackedVector2Array = PackedVector2Array()
var _heuristic_scale := 0.98
var service_index: Dictionary = {}
var service_trees: Array = []

func build(graph: Dictionary, positions: Dictionary) -> void:
	service_index.clear()
	service_trees.clear()
	clear();keys.clear();ids.clear();costs.clear();points_2d.clear()
	_heuristic_scale = 0.98
	if graph.is_empty(): return
	reserve_space(graph.size())
	points_2d.resize(graph.size())
	for key: String in graph:
		var id := keys.size()
		keys.append(key);ids[key]=id;costs.append({})
		var at: Vector3=positions[key]
		var p2 := Vector2(at.x,at.z)
		points_2d[id] = p2
		add_point(id,p2)
	for key: String in graph:
		var id: int=ids[key]
		var pa := points_2d[id]
		for neighbor: String in graph[key]:
			var target: int=ids[neighbor]
			if id==target: continue
			var edge_cost := float(graph[key][neighbor])
			costs[id][target]=edge_cost
			var euclid := pa.distance_to(points_2d[target])
			if euclid > 0.0 and edge_cost < euclid * _heuristic_scale:
				_heuristic_scale = maxf(0.0, (edge_cost / euclid) * 0.98)
			connect_points(id,target,false)

func prepare_services(ports: Dictionary, positions: Dictionary) -> bool:
	service_index.clear()
	service_trees.clear()
	if ports.is_empty() or not ClassDB.class_exists("CityServiceRoutes"):
		return false
	# Two directions, each with a 32-bit parent and a 64-bit walking length.
	if ports.size() * keys.size() * 24 > 32 * 1024 * 1024:
		return false
	var offsets := PackedInt32Array([0])
	var targets := PackedInt32Array()
	var weights := PackedFloat64Array()
	var lengths := PackedFloat64Array()
	var roots := PackedInt32Array()
	for port: String in ports:
		roots.append(ids[port])
	for at in range(keys.size()):
		var origin: Vector3 = positions[keys[at]] + Vector3.UP * 0.1
		for neighbor: int in costs[at]:
			targets.append(neighbor)
			weights.append(costs[at][neighbor])
			var end: Vector3 = positions[keys[neighbor]] + Vector3.UP * 0.1
			lengths.append(origin.distance_to(end))
		offsets.append(targets.size())
	var kernel: RefCounted = ClassDB.instantiate("CityServiceRoutes")
	service_trees = kernel.call("prepare", offsets, targets, weights, lengths, roots)
	if service_trees.size() != 4 * roots.size():
		service_trees.clear()
		return false
	for i in range(roots.size()):
		service_index[keys[roots[i]]] = i * 4
	return true

func tree_slot(start: String, finish: String) -> int:
	if service_index.has(finish):
		return int(service_index[finish]) + 2
	return service_index.get(start, -1)

func walking_length(slot: int, start: String, finish: String) -> float:
	var lengths: PackedFloat64Array = service_trees[slot + 1]
	return lengths[ids[start if slot % 4 == 2 else finish]]

func service_path(slot: int, start: String, finish: String) -> PackedInt32Array:
	var incoming := slot % 4 == 2
	var node: int = ids[start if incoming else finish]
	var parent: PackedInt32Array = service_trees[slot]
	var path := PackedInt32Array()
	if parent[node] < 0:
		return path
	while parent[node] != node:
		path.append(node)
		node = parent[node]
	path.append(node)
	if not incoming:
		path.reverse()
	return path

func _compute_cost(from_id: int, to_id: int) -> float:
	return costs[from_id][to_id]

func _estimate_cost(from_id: int, to_id: int) -> float:
	# Strictly admissible Euclidean lower bound calibrated against minimum edge ratio.
	if _heuristic_scale <= 0.0:
		return 0.0
	return points_2d[from_id].distance_to(points_2d[to_id]) * _heuristic_scale
