extends RefCounted
## Genuine citizen-to-citizen social simulation with bidirectional city impact:
## - Tracks per-citizen lightweight runtime mood, inspiration, and neighborhood acquaintances
## - Street corner conversations when citizens meet on connected streets (boosts mood/inspiration)
## - Spontaneous 3+ citizen plaza/courtyard musical ensembles that play harmonic feedback
##   and grant real temporary vitality production/growth boosts to nearby buildings.

const Feedback = preload("res://scripts/audio/city_creation_musical_feedback.gd")

const MEET_BIN := 1.4
const MEET_DIST_SQ := 1.32 # ~1.15m
const MEET_COOLDOWN := 12.0
const ENSEMBLE_BIN := 6.5
const ENSEMBLE_RADIUS_SQ := 42.25 # 6.5m radius across 3x3 bins
const ENSEMBLE_COOLDOWN := 18.0
const BOOST_DURATION := 28.0
const BOOST_RADIUS := 16.0
const COMPANION_DURATION := 45.0
const COMPANION_MIN_INSPIRATION := 0.44
const HOTSPOT_DURATION := 90.0
const SUMMARY_TTL := 0.25

var profiles: Dictionary = {} # home_id -> {mood, inspiration, conversations, acquaintances}
var vitality_zones: Array[Dictionary] = [] # [{center: Vector2, until: float, strength: float}]
var companions: Dictionary = {} # home_id -> {partner, until, target_kind, target_id, origin}
var visual_events: Array[Dictionary] = [] # [{id, kind, center, started_at, duration, participants}]
var hotspots: Array[Dictionary] = [] # [{center, kind, time, count}]
var conversations_total := 0
var ensembles_total := 0
var companions_formed := 0
var _next_event_id := 1
var _last_meet_at: Dictionary = {}
var _last_ensemble_at := -100.0
var _tick_accum := 0.0
var _summary_cache: Dictionary = {}
var _summary_dirty := true
var _summary_time := -100.0
var summary_version := 0

func reset() -> void:
	profiles.clear()
	vitality_zones.clear()
	companions.clear()
	visual_events.clear()
	hotspots.clear()
	conversations_total = 0
	ensembles_total = 0
	companions_formed = 0
	_next_event_id = 1
	_last_meet_at.clear()
	_last_ensemble_at = -100.0
	_tick_accum = 0.0
	_summary_cache.clear()
	_summary_dirty = true
	_summary_time = -100.0

func profile_for(home_id: String) -> Dictionary:
	if not profiles.has(home_id):
		profiles[home_id] = {
			"mood": 0.56,
			"inspiration": 0.34,
			"conversations": 0,
			"acquaintances": {},
		}
		_summary_dirty = true
	return profiles[home_id]

func tick(life: Node3D, delta: float, music: Node = null) -> void:
	if life == null or life.residents.is_empty():
		return
	_tick_accum += delta
	if _tick_accum < 0.45:
		return
	var step := _tick_accum
	_tick_accum = 0.0
	var now := float(life.time)
	# Decay expired vitality zones, companions, visual events & hotspots
	var kept: Array[Dictionary] = []
	for z: Dictionary in vitality_zones:
		if float(z.until) > now:
			kept.append(z)
	vitality_zones = kept
	for hid: String in companions.keys():
		if float(companions[hid].get("until", -1.0)) <= now:
			companions.erase(hid)
	var kept_fx: Array[Dictionary] = []
	for fx: Dictionary in visual_events:
		if float(fx.started_at) + float(fx.duration) > now:
			kept_fx.append(fx)
	visual_events = kept_fx
	var kept_hot: Array[Dictionary] = []
	for hs: Dictionary in hotspots:
		if now - float(hs.time) <= HOTSPOT_DURATION:
			kept_hot.append(hs)
	hotspots = kept_hot
	for p: Dictionary in profiles.values():
		p.mood = lerpf(float(p.mood), 0.56, clampf(step * 0.015, 0.0, 0.1))
		p.inspiration = lerpf(float(p.inspiration), 0.34, clampf(step * 0.012, 0.0, 0.1))

	_detect_conversations(life, now)
	_detect_ensembles(life, now, music)
	_summary_dirty = true

func _detect_conversations(life: Node3D, now: float) -> void:
	var bins: Dictionary = {}
	for r: Dictionary in life.residents:
		if bool(r.get("paused", false)) or float(r.get("wait", 0.0)) > 0.0:
			continue
		var hid := str(r.home_id)
		if now - float(_last_meet_at.get(hid, -100.0)) < MEET_COOLDOWN:
			continue
		var pos: Vector3 = life.citizen_position(r)
		var p2 := Vector2(pos.x, pos.z)
		var bin := Vector2i(floori(p2.x / MEET_BIN), floori(p2.y / MEET_BIN))
		var matched: Dictionary = {}
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for cand: Dictionary in bins.get(bin + Vector2i(dx, dz), []):
					var cpos: Vector2 = cand.pos
					if cpos.distance_squared_to(p2) <= MEET_DIST_SQ:
						matched = cand
						break
				if not matched.is_empty():
					break
			if not matched.is_empty():
				break
		if not matched.is_empty():
			_record_conversation(life, r, matched.resident, p2, now)
		else:
			if not bins.has(bin):
				bins[bin] = []
			bins[bin].append({"resident": r, "pos": p2})

func _record_conversation(life: Node3D, a: Dictionary, b: Dictionary, mid: Vector2, now: float) -> void:
	var id_a := str(a.home_id)
	var id_b := str(b.home_id)
	_last_meet_at[id_a] = now
	_last_meet_at[id_b] = now
	var pa := profile_for(id_a)
	var pb := profile_for(id_b)
	var first_time: bool = not Dictionary(pa.acquaintances).has(id_b)
	pa.acquaintances[id_b] = true
	pb.acquaintances[id_a] = true
	pa.conversations = int(pa.conversations) + 1
	pb.conversations = int(pb.conversations) + 1
	# Emotional contagion & inspiration exchange
	var shared_mood := clampf((float(pa.mood) + float(pb.mood)) * 0.5 + (0.14 if first_time else 0.09), 0.0, 1.0)
	pa.mood = shared_mood
	pb.mood = shared_mood
	pa.inspiration = clampf(float(pa.inspiration) + (0.18 if first_time else 0.12), 0.0, 1.0)
	pb.inspiration = clampf(float(pb.inspiration) + (0.18 if first_time else 0.12), 0.0, 1.0)
	conversations_total += 1
	_push_visual_event("conversation", mid, now, 2.6, 2)
	_push_hotspot(mid, "conversation", now, 2)
	if float(pa.inspiration) >= COMPANION_MIN_INSPIRATION and float(pb.inspiration) >= COMPANION_MIN_INSPIRATION:
		_form_companions(life, a, b, mid, now)
	# Brief natural nod/wave reaction only if onscreen, without altering walking position (preserves strict LOD determinism)
	if life.greetings != null and not a.has("offscreen_motion") and not b.has("offscreen_motion") and a.node != null and b.node != null and a.node.visible and b.node.visible and a.node.get_child_count() > 0 and a.node.get_child(0).visible and b.node.get_child_count() > 0 and b.node.get_child(0).visible:
		life.greetings._respond(life, a, mid, false)
		life.greetings._respond(life, b, mid, false)

func _push_visual_event(kind: String, center: Vector2, now: float, duration: float, participants: int) -> void:
	visual_events.append({
		"id": _next_event_id,
		"kind": kind,
		"center": center,
		"started_at": now,
		"duration": duration,
		"participants": participants,
	})
	_next_event_id += 1
	if visual_events.size() > 24:
		visual_events.pop_front()

func _push_hotspot(center: Vector2, kind: String, now: float, count: int) -> void:
	for hs: Dictionary in hotspots:
		if Vector2(hs.center).distance_to(center) <= 4.5:
			hs.center = Vector2(hs.center).lerp(center, 0.35)
			hs.time = now
			hs.count = int(hs.count) + count
			if kind == "ensemble":
				hs.kind = "ensemble"
			return
	hotspots.append({"center": center, "kind": kind, "time": now, "count": count})
	if hotspots.size() > 12:
		hotspots.pop_front()

func _form_companions(life: Node3D, a: Dictionary, b: Dictionary, mid: Vector2, now: float) -> void:
	var id_a := str(a.home_id)
	var id_b := str(b.home_id)
	var target := _pick_shared_gathering_target(life, a, b, mid)
	var until := now + COMPANION_DURATION
	var prev_a := str(companions.get(id_a, {}).get("partner", ""))
	if prev_a != id_b:
		companions_formed += 1
	companions[id_a] = {"partner": id_b, "until": until, "target_kind": str(target.kind), "target_id": str(target.id), "origin": mid}
	companions[id_b] = {"partner": id_a, "until": until, "target_kind": str(target.kind), "target_id": str(target.id), "origin": mid}

func _pick_shared_gathering_target(life: Node3D, a: Dictionary, b: Dictionary, mid: Vector2) -> Dictionary:
	# Deterministic nearest connected cafe first, then shared connected plaza/venue
	var best_cafe := ""
	var best_cafe_d := INF
	if life.cafe != null and life.cafe.layouts is Dictionary:
		var ids: Array = life.cafe.layouts.keys()
		ids.sort()
		for cid: String in ids:
			if life.cafe.layouts[cid].is_empty() or not life.connected_houses.has(cid):
				continue
			var idx: int = life.state._house_index(cid)
			if idx < 0:
				continue
			var orig: Array = life.state.houses[idx].origin
			var d := mid.distance_to(Vector2(float(orig[0]), float(orig[1])))
			if d < best_cafe_d - 0.001:
				best_cafe_d = d
				best_cafe = cid
	if not best_cafe.is_empty():
		return {"kind": "cafe", "id": best_cafe}
	var best_venue := ""
	var best_venue_d := INF
	var stops_a: Array = a.get("stops", [])
	var stops_b: Array = b.get("stops", [])
	for sid in stops_a:
		var s := str(sid)
		if str(life._roles.get(s, "")) != "venue" or not stops_b.has(s) or not life.connected_houses.has(s):
			continue
		var idx: int = life.state._house_index(s)
		if idx < 0:
			continue
		var orig: Array = life.state.houses[idx].origin
		var d := mid.distance_to(Vector2(float(orig[0]), float(orig[1])))
		if d < best_venue_d - 0.001:
			best_venue_d = d
			best_venue = s
	if not best_venue.is_empty():
		return {"kind": "venue", "id": best_venue}
	return {"kind": "", "id": ""}

func companion_for(home_id: String, now: float = -1.0) -> Dictionary:
	if not companions.has(home_id):
		return {}
	var rec: Dictionary = companions[home_id]
	if now >= 0.0 and float(rec.get("until", -1.0)) <= now:
		return {}
	return rec

func note_cafe_choice(home_id: String, cafe_id: String, now: float) -> void:
	if cafe_id.is_empty() or not companions.has(home_id):
		return
	var rec: Dictionary = companions[home_id]
	if float(rec.get("until", -1.0)) <= now:
		return
	rec.target_kind = "cafe"
	rec.target_id = cafe_id
	var partner := str(rec.get("partner", ""))
	if companions.has(partner):
		companions[partner].target_kind = "cafe"
		companions[partner].target_id = cafe_id

func preferred_cafe_for(home_id: String, life: Node3D) -> String:
	var now := float(life.time) if life != null else -1.0
	var rec := companion_for(home_id, now)
	if rec.is_empty():
		return ""
	var partner := str(rec.get("partner", ""))
	if life != null and life.cafe != null and not partner.is_empty():
		var p_res: Dictionary = life.cafe._resident(partner)
		if not p_res.is_empty() and p_res.has("cafe_visit"):
			var cid := str(p_res.cafe_visit.get("cafe_id", ""))
			var grp: Dictionary = life.cafe.groups.get(cid, {})
			if not cid.is_empty() and str(grp.get("phase", "")) == "waiting":
				return cid
	if str(rec.get("target_kind", "")) == "cafe":
		return str(rec.get("target_id", ""))
	return ""

func preferred_venue_for(home_id: String, life: Node3D) -> String:
	var now := float(life.time) if life != null else -1.0
	var rec := companion_for(home_id, now)
	if rec.is_empty():
		return ""
	var partner := str(rec.get("partner", ""))
	if life != null and life.cafe != null and not partner.is_empty():
		var p_res: Dictionary = life.cafe._resident(partner)
		if not p_res.is_empty():
			var dest := str(p_res.get("destination_id", ""))
			if str(life._roles.get(dest, "")) == "venue" and life.connected_houses.has(dest):
				return dest
	if str(rec.get("target_kind", "")) == "venue":
		return str(rec.get("target_id", ""))
	return ""

func active_companion_pairs(now: float = -1.0) -> int:
	var count := 0
	for rec: Dictionary in companions.values():
		if now < 0.0 or float(rec.get("until", -1.0)) > now:
			count += 1
	return count / 2

func active_visual_events(now: float = -1.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fx: Dictionary in visual_events:
		if now < 0.0 or float(fx.started_at) + float(fx.duration) > now:
			out.append(fx)
	return out

func recent_hotspots(now: float = -1.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for hs: Dictionary in hotspots:
		if now < 0.0 or now - float(hs.time) <= HOTSPOT_DURATION:
			out.append(hs)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.count) > int(b.count))
	return out

func _detect_ensembles(life: Node3D, now: float, music: Node) -> void:
	if now - _last_ensemble_at < ENSEMBLE_COOLDOWN:
		return
	var bins: Dictionary = {}
	var inspired: Array[Dictionary] = []
	for r: Dictionary in life.residents:
		var hid := str(r.home_id)
		var p := profile_for(hid)
		if float(p.inspiration) < 0.52:
			continue
		var pos: Vector3 = life.citizen_position(r)
		var p2 := Vector2(pos.x, pos.z)
		var bin := Vector2i(floori(p2.x / ENSEMBLE_BIN), floori(p2.y / ENSEMBLE_BIN))
		var item := {"id": hid, "pos": p2, "bin": bin}
		inspired.append(item)
		if not bins.has(bin):
			bins[bin] = []
		bins[bin].append(item)
	for seed_item: Dictionary in inspired:
		var sbin: Vector2i = seed_item.bin
		var spos: Vector2 = seed_item.pos
		var group: Array[Dictionary] = []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for cand: Dictionary in bins.get(sbin + Vector2i(dx, dz), []):
					if Vector2(cand.pos).distance_squared_to(spos) <= ENSEMBLE_RADIUS_SQ:
						group.append(cand)
		if group.size() < 3:
			continue
		var center := Vector2.ZERO
		for item: Dictionary in group:
			center += Vector2(item.pos)
			var prof := profile_for(str(item.id))
			prof.mood = clampf(float(prof.mood) + 0.12, 0.0, 1.0)
			prof.inspiration = maxf(0.38, float(prof.inspiration) - 0.16)
		center /= float(group.size())
		_last_ensemble_at = now
		ensembles_total += 1
		vitality_zones.append({"center": center, "until": now + BOOST_DURATION, "strength": 0.18})
		if vitality_zones.size() > 16:
			vitality_zones.pop_front()
		_push_visual_event("ensemble", center, now, 4.6, group.size())
		_push_hotspot(center, "ensemble", now, group.size() * 2)
		_summary_dirty = true
		if music != null:
			Feedback.play(music, "social_ensemble", center)
		break

func building_vitality_multiplier(pos: Vector2, now: float = -1.0) -> float:
	var best := 1.0
	for z: Dictionary in vitality_zones:
		if now >= 0.0 and float(z.until) <= now:
			continue
		if pos.distance_to(Vector2(z.center)) <= BOOST_RADIUS:
			best = maxf(best, 1.0 + float(z.strength))
	return best

func summary(now: float = -1.0) -> Dictionary:
	if not _summary_dirty and not _summary_cache.is_empty() \
		and int(_summary_cache.get("tracked_citizens", -1)) == profiles.size() \
		and int(_summary_cache.get("active_vitality_zones", -1)) == vitality_zones.size() \
		and int(_summary_cache.get("hotspot_count", -1)) == hotspots.size() \
		and int(_summary_cache.get("conversations", -1)) == conversations_total \
		and int(_summary_cache.get("ensembles", -1)) == ensembles_total \
		and int(_summary_cache.get("companions_formed", -1)) == companions_formed \
		and (now < 0.0 or absf(now - _summary_time) < SUMMARY_TTL):
		return _summary_cache
	var n := profiles.size()
	var sum_mood := 0.0
	var sum_insp := 0.0
	var pairs := 0
	for p: Dictionary in profiles.values():
		sum_mood += float(p.mood)
		sum_insp += float(p.inspiration)
		pairs += p.acquaintances.size()
	_summary_cache = {
		"tracked_citizens": n,
		"avg_mood": snappedf(sum_mood / maxf(1.0, float(n)), 0.01) if n > 0 else 0.56,
		"avg_inspiration": snappedf(sum_insp / maxf(1.0, float(n)), 0.01) if n > 0 else 0.34,
		"acquaintance_links": pairs / 2,
		"conversations": conversations_total,
		"companions_formed": companions_formed,
		"active_companions": active_companion_pairs(now),
		"ensembles": ensembles_total,
		"active_vitality_zones": vitality_zones.size(),
		"hotspot_count": hotspots.size(),
	}
	_summary_dirty = false
	summary_version += 1
	if now >= 0.0:
		_summary_time = now
	return _summary_cache
