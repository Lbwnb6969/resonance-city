extends RefCounted
## Per-suite loudness mastering, equal-power crossfade safety, stage detail headroom,
## and harmonic chord timelines for rearranged suites without embedded bar chords.

const TARGET_BG_RMS := 0.030
const MIN_TRIM := 0.65
const MAX_TRIM := 1.48
const MAX_COMBINED_PEAK := 0.64
const PLAYER_GAIN_CEILING := 0.66
const NOMINAL_BED_GAIN := 0.50

const BREEZY_REPRISE_ID := "7884efd085da2cea5eb11c9867e98620830eba7e19cc0acbf23bd8cedae711e7"
const SYLVAN_STRINGS_ID := "a12d0e8b0c76f17e8713e17fe9eb89ea8a3b6eaa6a04ef7b4b89f8121c7f7a5b"

## Suite 4 (河湾牧笛 / breezy_reprise): D major / A pastoral acoustic guitar & piano (32 bars)
const BREEZY_PROGRESSION := [
	[1, 2, 6, 9], [1, 4, 9, 11], [2, 6, 9, 11], [2, 6, 7, 11],
	[2, 4, 6, 9], [1, 4, 6, 9], [2, 4, 7, 11], [1, 4, 7, 9],
	[1, 2, 6, 9], [2, 4, 6, 9], [2, 6, 7, 11], [1, 4, 9, 11],
	[4, 6, 7, 11], [2, 4, 6, 9], [1, 4, 6, 9], [2, 4, 6, 9],
	[2, 6, 7, 11], [1, 4, 9, 11], [2, 6, 9, 11], [4, 6, 7, 9],
	[1, 2, 6, 9], [1, 4, 6, 9], [2, 4, 7, 9], [1, 4, 9, 11],
	[2, 6, 7, 11], [2, 4, 6, 9], [1, 2, 6, 9], [2, 6, 7, 11],
	[1, 4, 9, 11], [4, 6, 7, 9], [1, 4, 7, 9], [2, 4, 6, 9],
]

## Suite 5 (林泉弦语 / sylvan_strings): F major / D minor chamber strings trio (32 bars)
const SYLVAN_PROGRESSION := [
	[0, 2, 5, 9], [0, 4, 5, 9], [2, 5, 9, 10], [0, 4, 7, 9],
	[0, 2, 5, 7], [2, 5, 7, 10], [0, 2, 4, 7], [0, 4, 5, 9],
	[2, 4, 5, 9], [0, 5, 7, 10], [0, 4, 5, 9], [0, 2, 5, 9],
	[2, 5, 7, 10], [0, 4, 5, 7], [2, 4, 7, 9], [0, 2, 5, 9],
	[0, 4, 5, 7], [2, 5, 7, 10], [0, 2, 4, 7], [0, 4, 7, 9],
	[0, 4, 5, 9], [2, 4, 5, 9], [2, 5, 7, 10], [0, 2, 4, 7],
	[0, 2, 5, 9], [2, 5, 7, 9], [0, 4, 5, 9], [2, 5, 9, 10],
	[0, 4, 5, 7], [0, 2, 5, 7], [2, 4, 5, 9], [0, 4, 5, 9],
]

static func manifest_peak_bound(manifest: Dictionary) -> float:
	var ev: Variant = manifest.get("evidence", {})
	if not ev is Dictionary:
		return 0.0
	var pk := float(ev.get("all_gain_combinations_peak_bound", 0.0))
	return pk if is_finite(pk) and pk > 0.0 else 0.0

static func loudness_trim(manifest: Dictionary) -> float:
	var ev: Variant = manifest.get("evidence", {})
	if not ev is Dictionary:
		return 1.0
	var bg_rms := float(ev.get("background_rms", 0.0))
	var peak_bound := manifest_peak_bound(manifest)
	var trim := 1.0
	if is_finite(bg_rms) and bg_rms > 0.0005:
		trim = clampf(TARGET_BG_RMS / bg_rms, MIN_TRIM, MAX_TRIM)
	if peak_bound > 0.0001:
		var peak_cap := MAX_COMBINED_PEAK / peak_bound
		trim = minf(trim, peak_cap)
	return clampf(trim, 0.25, MAX_TRIM)

static func effective_linear_cap(manifest: Dictionary, player_gain_scale: float, intimacy: float, is_player_soundtrack: bool) -> float:
	var scale := clampf(player_gain_scale, 0.0, 1.5)
	var intm := clampf(intimacy, 0.2, 1.0)
	if not is_player_soundtrack:
		return 0.66 * scale
	var trim := loudness_trim(manifest)
	var cap := NOMINAL_BED_GAIN * trim * scale * intm
	var peak_bound := manifest_peak_bound(manifest)
	if peak_bound > 0.0001:
		cap = minf(cap, MAX_COMBINED_PEAK / peak_bound)
	return clampf(cap, 0.0, PLAYER_GAIN_CEILING)

static func crossfade_gains(progress: float, out_cap: float, out_peak: float, in_cap: float, in_peak: float) -> Vector2:
	var t := clampf(progress, 0.0, 1.0)
	var out_vol := maxf(0.0, out_cap) * cos(t * PI * 0.5)
	var in_vol := maxf(0.0, in_cap) * sin(t * PI * 0.5)
	var eff_out_pk := out_peak if out_peak > 0.01 else 0.55
	var eff_in_pk := in_peak if in_peak > 0.01 else 0.55
	var combined_pk := out_vol * eff_out_pk + in_vol * eff_in_pk
	if combined_pk > MAX_COMBINED_PEAK:
		var guard := MAX_COMBINED_PEAK / combined_pk
		out_vol *= guard
		in_vol *= guard
	return Vector2(clampf(out_vol, 0.0, PLAYER_GAIN_CEILING), clampf(in_vol, 0.0, PLAYER_GAIN_CEILING))

static func detail_headroom_cap(manifest: Dictionary, stage: int) -> float:
	var stage_caps := [0.60, 0.74, 0.88, 0.96, 1.00]
	var base := float(stage_caps[clampi(stage - 1, 0, stage_caps.size() - 1)])
	var peak_bound := manifest_peak_bound(manifest)
	if peak_bound > 0.56:
		var safety := clampf(MAX_COMBINED_PEAK / peak_bound, 0.84, 1.0)
		base = clampf(base * safety, 0.52, 1.0)
	return base

static func fallback_timeline(manifest: Dictionary, frame_count: int) -> Dictionary:
	if frame_count <= 0:
		return {}
	var src := str(manifest.get("source_id", ""))
	var progression: Array = []
	if src == BREEZY_REPRISE_ID:
		progression = BREEZY_PROGRESSION
	elif src == SYLVAN_STRINGS_ID:
		progression = SYLVAN_PROGRESSION
	else:
		var name_str := str(manifest.get("name", ""))
		if "河湾牧笛" in name_str:
			progression = BREEZY_PROGRESSION
		elif "林泉弦语" in name_str:
			progression = SYLVAN_PROGRESSION
	if progression.is_empty():
		return {}
	var bars: Array = []
	var count := progression.size()
	var prev_end := 0
	for i in range(count):
		var end_frame := frame_count if i == count - 1 else int(round(float(frame_count) * float(i + 1) / float(count)))
		end_frame = clampi(maxi(prev_end + 1, end_frame), 1, frame_count)
		prev_end = end_frame
		bars.append({
			"end_frame": end_frame,
			"pitch_classes": progression[i].duplicate(),
		})
	return {"authored_bars": bars}
