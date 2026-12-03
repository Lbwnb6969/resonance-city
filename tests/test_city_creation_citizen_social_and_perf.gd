extends SceneTree
## Headless CPU verification for citizen performance optimizations & genuine social loop:
## 1) Admissible A* RouteSolver finds identical shortest-path lengths to zero-heuristic Dijkstra on dense grids
## 2) CitizenFarBatchLayer switches distant crowds (>= 28m) into 1 MultiMesh draw call while preserving near avatars
## 3) CitizenSocial detects street conversations (raising mood, inspiration & acquaintance links)
## 4) 3+ high-inspiration citizens trigger spontaneous ensemble vitality zones boosting nearby building speed (+18%)
const State = preload("res://scripts/world/city_creation_state.gd")
const Life = preload("res://scripts/world/city_creation_life.gd")
const RouteSolver = preload("res://scripts/world/city_creation_route_solver.gd")
const CitizenSocial = preload("res://scripts/world/city_creation_citizen_social.gd")
const CitizenBatch = preload("res://scripts/visual/city_creation_citizen_batch.gd")
const SocialVfx = preload("res://scripts/visual/city_creation_social_vfx.gd")

var checks := 0
var failures: Array = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _run() -> void:
	# 1. RouteSolver admissible A* equivalence & speed on a 25x25 (625-node) city street grid
	var graph: Dictionary = {}
	var positions: Dictionary = {}
	for gx in range(25):
		for gz in range(25):
			var k := "%d,%d" % [gx, gz]
			positions[k] = Vector3(float(gx) * 2.0, 0.0, float(gz) * 2.0)
			graph[k] = {}
	for gx in range(25):
		for gz in range(25):
			var k := "%d,%d" % [gx, gz]
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nx := gx + d.x
				var nz := gz + d.y
				if nx < 25 and nz < 25:
					var nk := "%d,%d" % [nx, nz]
					var w := 2.0 + (0.4 if (gx + gz) % 3 == 0 else 0.0)
					graph[k][nk] = w
					graph[nk][k] = w
	var solver := RouteSolver.new()
	solver.build(graph, positions)
	var t0 := Time.get_ticks_usec()
	var total_astar_len := 0.0
	for _r in range(40):
		var path := solver.get_id_path(solver.ids["0,0"], solver.ids["24,24"])
		check(path.size() == 49, "A* finds optimal 49-node grid path")
		var plen := 0.0
		for i in range(1, path.size()):
			plen += solver.costs[path[i - 1]][path[i]]
		total_astar_len = plen
	var astar_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	# Compare with exact Dijkstra (heuristic_scale = 0.0)
	solver._heuristic_scale = 0.0
	var dijk_path := solver.get_id_path(solver.ids["0,0"], solver.ids["24,24"])
	var dijk_len := 0.0
	for i in range(1, dijk_path.size()):
		dijk_len += solver.costs[dijk_path[i - 1]][dijk_path[i]]
	check(absf(total_astar_len - dijk_len) < 0.001, "A* path length equals exact Dijkstra (%.3f vs %.3f)" % [total_astar_len, dijk_len])
	check(astar_ms < 200.0, "40 dense-grid A* queries complete swiftly (%.2fms)" % astar_ms)

	# 2. CitizenSocial conversations, inspiration exchange & 3+ ensemble vitality zone boost
	var city := State.new()
	city.initialize_free()
	var h1 := city.add_house(Vector2(-24.0, -18.0))
	var h2 := city.add_house(Vector2(-20.0, -18.0))
	var h3 := city.add_house(Vector2(-16.0, -18.0))
	var hb := city.add_house(Vector2(-12.0, -18.0))
	city.set_house_role(str(hb.house_id), "bakery")
	city.add_road([Vector2(-26.0, -16.4), Vector2(-10.0, -16.4)], "cobble")
	var life := Life.new()
	root.add_child(life)
	life.set_process(false)
	life.setup(city)
	check(life.residents.size() == 3, "3 residential houses spawn 3 citizens")

	# Position two citizens within conversation range (0.7m apart)
	life.residents[0].paused = false; life.residents[0].wait = 0.0
	life.residents[1].paused = false; life.residents[1].wait = 0.0
	life.residents[2].paused = false; life.residents[2].wait = 0.0
	life.residents[0].node.position = Vector3(-20.0, 0.1, -16.4)
	life.residents[1].node.position = Vector3(-19.4, 0.1, -16.4)
	life.residents[2].node.position = Vector3(-12.0, 0.1, -16.4)
	life.time = 15.0
	var social := life.social
	var mood_before := float(social.profile_for(str(h1.house_id)).mood)
	social.tick(life, 0.5, null)
	var sum1: Dictionary = social.summary()
	check(int(sum1.conversations) >= 1, "two nearby citizens trigger a genuine street conversation")
	check(int(sum1.acquaintance_links) >= 1, "conversation forms mutual neighborhood acquaintance link")
	check(float(social.profile_for(str(h1.house_id)).mood) > mood_before, "conversation elevates citizen mood")
	check(int(sum1.companions_formed) >= 1 and str(social.companion_for(str(h1.house_id), life.time).get("partner", "")) == str(h2.house_id), "inspired street conversation forms duo companion bond")

	# Verify 3D social VFX activates conversation golden ripple & notes without moving citizens
	var vfx: Node3D = SocialVfx.new()
	root.add_child(vfx)
	var pos_before_vfx: Vector3 = life.residents[0].node.position
	vfx.sync_from_life(life)
	var vfx_conv: Dictionary = vfx.stats()
	check(int(vfx_conv.active_conversation_fx) >= 1, "conversation spawns warm golden ripple & note 3D visual FX")
	check(int(vfx_conv.active_companion_fx) >= 1, "nearby companion duo spawns floating warm duo-note sparkle VFX")
	check(life.residents[0].node.position == pos_before_vfx, "social VFX never mutates resident logical transform")

	# Boost inspiration of 3 citizens straddling the 6.5m bin boundary (x=-13.2 vs -12.7) -> 3x3 bin search still triggers ensemble!
	var b_positions := [Vector3(-13.2, 0.1, -16.4), Vector3(-12.8, 0.1, -16.4), Vector3(-12.7, 0.1, -16.4)]
	for ri in range(life.residents.size()):
		var r: Dictionary = life.residents[ri]
		var prof: Dictionary = social.profile_for(str(r.home_id))
		prof.inspiration = 0.72
		r.node.position = b_positions[ri]
	life.time = 35.0
	social.tick(life, 0.5, null)
	var ver_before := int(social.summary_version)
	var sum2: Dictionary = social.summary(life.time)
	var sum2_cached: Dictionary = social.summary(life.time + 0.05)
	check(int(social.summary_version) == ver_before + 1 and sum2 == sum2_cached, "summary() caches result within 0.25s TTL without rebuilding")
	check(int(sum2.ensembles) >= 1 and int(sum2.active_vitality_zones) >= 1, "3+ inspired citizens across 6.5m bin boundary form spontaneous ensemble & vitality zone")
	var mult: float = social.building_vitality_multiplier(Vector2(-12.0, -18.0), life.time)
	check(mult > 1.15, "nearby bakery receives +18%% social vitality production boost (%.2fx)" % mult)
	var far_mult: float = social.building_vitality_multiplier(Vector2(20.0, 20.0), life.time)
	check(is_equal_approx(far_mult, 1.0), "distant building unaffected by local vitality zone")
	vfx.sync_from_life(life)
	var vfx_ens: Dictionary = vfx.stats()
	check(int(vfx_ens.active_ensemble_fx) >= 1 and int(vfx_ens.active_vitality_rings) >= 1, "3+ ensemble triggers concentric ripple/note FX & vitality aura ring")

	# 2b. Companion cafe convergence: paired companions prefer heading to the same cafe
	var ccity := State.new()
	ccity.initialize_free()
	var ch1 := ccity.add_house(Vector2(-24.0, -18.0))
	var ch2 := ccity.add_house(Vector2(-20.0, -18.0))
	var ccafe1 := ccity.add_house(Vector2(-14.0, -18.0))
	var ccafe2 := ccity.add_house(Vector2(-6.0, -18.0))
	ccity.set_house_role(str(ccafe1.house_id), "garden_cafe")
	ccity.set_house_role(str(ccafe2.house_id), "garden_cafe")
	ccity.add_road([Vector2(-26.0, -16.4), Vector2(-4.0, -16.4)], "cobble")
	ccity.cafe_credits[str(ch1.house_id)] = {"earned": 1, "spent": 0}
	ccity.cafe_credits[str(ch2.house_id)] = {"earned": 1, "spent": 0}
	var clife := Life.new()
	root.add_child(clife)
	clife.set_process(false)
	clife.setup(ccity)
	# Pair ch1 and ch2 and have ch1 choose ccafe2 (farther cafe); ch2 should follow to ccafe2!
	clife.residents[0].paused = false; clife.residents[0].wait = 0.0
	clife.residents[1].paused = false; clife.residents[1].wait = 0.0
	clife.residents[0].node.position = Vector3(-20.2, 0.1, -16.4)
	clife.residents[1].node.position = Vector3(-19.6, 0.1, -16.4)
	clife.time = 15.0
	clife.social.tick(clife, 0.5, null)
	clife.social.note_cafe_choice(str(ch1.house_id), str(ccafe2.house_id), clife.time)
	check(clife.social.preferred_cafe_for(str(ch2.house_id), clife) == str(ccafe2.house_id), "companion inherits partner's chosen garden cafe")
	var ch2_visited: bool = clife.cafe.try_visit(clife.residents[1])
	check(ch2_visited and str(clife.residents[1].cafe_visit.cafe_id) == str(ccafe2.house_id), "high-inspiration companion converges onto partner's cafe even over nearer alternative")
	clife.free()
	vfx.free()

	# 3. Distance-based MultiMesh batching layer for mid/far crowds
	var batch: Node3D = CitizenBatch.new()
	root.add_child(batch)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(40.0, 25.0, 40.0) # > 60m away from residents at (-14, 0, -16)
	for r: Dictionary in life.residents:
		r.erase("greeting_until")
		r.erase("offscreen_motion")
		r.node.get_child(0).visible = true
	batch.sync_from_life(life, cam)
	var st_far: Dictionary = batch.stats()
	check(int(st_far.batched_count) == 3 and int(st_far.detailed_count) == 0, "far camera batches all 3 citizens into 1 MultiMesh draw call")
	cam.global_position = Vector3(-14.0, 6.0, -10.0) # ~8.5m close camera
	batch.sync_from_life(life, cam)
	var st_near: Dictionary = batch.stats()
	check(int(st_near.batched_count) == 0 and int(st_near.detailed_count) == 3, "near camera restores all 3 full BlendShape Node3D citizens")

	cam.free(); batch.free(); life.free()
	print("CITIZEN_SOCIAL_PERF ", JSON.stringify({"ok": failures.is_empty(), "checks": checks, "failures": failures, "astar_40_ms": snappedf(astar_ms, 0.01)}))
	quit(0 if failures.is_empty() else 1)
