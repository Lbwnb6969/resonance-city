extends RefCounted
## Architectural specimen illustrations for all 26 era prototypes:
## Warm painterly tinted elevations with shaded roofs, golden trim & dark-slate apertures
## matching the tactile Warm Illuminated Atelier style of basic house cards.
const Choice = preload("res://scripts/world/city_creation_architecture_choice.gd")

const PROFILES = {
	"timber_acoustic_shell": [[-.94, .65], [-.94, .38], [-.88, .05], [-.68, -.38], [-.30, -.70], [.25, -.84], [.88, -.85], [.88, .65], [-.94, .65]],
	"creek_boathouse": [[-.88, .60], [-.88, -.20], [-.42, -.70], [.03, -.20], [.03, .28], [.90, .28], [.90, .60], [-.88, .60]],
	"corner_loggia_tower": [[-.92, .65], [-.92, .14], [-.48, .14], [-.48, -.58], [0, -.94], [.48, -.58], [.48, .14], [.92, .14], [.92, .65], [-.92, .65]],
	"cantilever_tea_deck": [[-.85, .55], [-.85, -.2], [-.20, -.65], [.45, -.3], [.45, .15], [.95, .15], [.95, .45], [.45, .45], [.45, .65], [-.85, .65]],
	"ionic_stoa": [[-.98, .65], [-.98, -.42], [.98, -.42], [.98, .65]],
	"roman_basilica": [[-.95, .65], [-.95, -.05], [-.42, -.05], [-.42, -.55], [0, -.85], [.42, -.55], [.42, -.05], [.95, -.05], [.95, .65]],
	"portico": [[-.85, .6], [-.85, -.15], [0, -.75], [.85, -.15], [.85, .6]],
	"townhouse": [[-.65, .65], [-.65, -.7], [.65, -.7], [.65, .65]],
	"recessed_townhouse": [[-.65, .65], [-.65, -.7], [.65, -.7], [.65, .65]],
	"oriel": [[-.75, .65], [-.75, -.55], [.2, -.55], [.75, -.25], [.75, .65]],
	"peristyle": [[-.9, .65], [-.9, -.4], [-.3, -.4], [-.3, .25], [.3, .25], [.3, -.4], [.9, -.4], [.9, .65]],
	"rotunda": [[-.8, .65], [-.8, -.15], [-.55, -.6], [0, -.8], [.55, -.6], [.8, -.15], [.8, .65]],
	"guildhall": [[-.9, .65], [-.9, -.25], [-.65, -.25], [0, -.85], [.65, -.25], [.9, -.25], [.9, .65]],
	"chalet": [[-.8, .65], [-.8, -.1], [-.15, -.85], [.8, -.2], [.8, .65]],
	"pavilion": [[-.85, .65], [-.85, -.75], [.85, -.2], [.85, .65]],
	"terrace": [[-.9, .65], [-.9, .15], [-.3, .15], [-.3, -.3], [.3, -.3], [.3, -.75], [.9, -.75], [.9, .65]],
	"panorama": [[-.9, .65], [-.9, -.1], [0, -.8], [.9, -.1], [.9, .65]],
	"twin_gable": [[-.95, .65], [-.95, -.1], [-.5, -.75], [-.05, -.1], [.05, -.1], [.5, -.75], [.95, -.1], [.95, .65]],
	"green_lodge": [[-.85, .65], [-.85, -.45], [-.3, -.65], [.2, -.42], [.6, -.6], [.85, -.42], [.85, .65]],
	"sawtooth_atrium": [[-.95, .65], [-.95, -.25], [-.35, -.8], [-.35, -.25], [.3, -.8], [.3, -.25], [.95, -.8], [.95, .65]],
	"clock_turret": [[-.85, .65], [-.85, -.1], [.25, -.1], [.25, -.6], [.55, -.95], [.85, -.6], [.85, .65]],
	"iron_conservatory": [[-.9, .65], [-.9, -.05], [-.55, -.55], [0, -.8], [.55, -.55], [.9, -.05], [.9, .65]],
	"guild_arcade": [[-.95, .65], [-.95, -.5], [.95, -.5], [.95, .65]],
	"venetian_loggia": [[-.95, .65], [-.95, -.55], [-.3, -.55], [0, -.85], [.3, -.55], [.95, -.55], [.95, .65]],
	"stepped_guildhouse": [[-.9, .65], [-.9, -.12], [-.65, -.12], [-.65, -.38], [-.4, -.38], [-.4, -.64], [-.17, -.64], [-.17, -.90], [.17, -.90], [.17, -.64], [.4, -.64], [.4, -.38], [.65, -.38], [.65, -.12], [.9, -.12], [.9, .65]],
	"belvedere_villa": [[-.95, .65], [-.95, -.1], [-.5, -.1], [-.5, -.55], [0, -.9], [.5, -.55], [.5, -.1], [.95, -.1], [.95, .65]]
}

# Warm architectural family tinting: [wall_color, roof_accent_color, roof_split_y]
const PALETTES = {
	"sawtooth_atrium": ["e3d7c3", "4d6c75", -0.25],
	"clock_turret": ["e6dac6", "4d6c75", -0.10],
	"iron_conservatory": ["dfeae4", "6fa89c", -0.05],
	"guild_arcade": ["efe0c6", "c46f4e", -0.48],
	"venetian_loggia": ["f3e4cc", "c97654", -0.52],
	"stepped_guildhouse": ["eddac0", "b96448", -0.12],
	"belvedere_villa": ["f2e4cc", "c77250", -0.10],
	"corner_loggia_tower": ["f1e3cb", "b96649", 0.10],
	"chalet": ["ecdcb9", "7c5c43", -0.12],
	"pavilion": ["e7ede6", "55786c", -0.20],
	"terrace": ["eaf0e8", "60846f", -0.10],
	"panorama": ["edf0ea", "53747c", -0.10],
	"twin_gable": ["efe5d2", "5a7866", -0.10],
	"green_lodge": ["e7efe5", "5e865c", -0.42],
	"timber_acoustic_shell": ["ebd8b4", "a67346", -0.10],
	"cantilever_tea_deck": ["ece2cc", "5d7d6e", -0.15],
	"creek_boathouse": ["ede1c8", "53737c", -0.20],
	"ionic_stoa": ["f4ead4", "c7855c", -0.40],
	"roman_basilica": ["f2e5ce", "c2704e", -0.06],
	"portico": ["f4e8d1", "c67552", -0.15],
	"rotunda": ["f2e5cf", "557e76", -0.15],
	"peristyle": ["f2e6cf", "c57653", -0.38],
	"guildhall": ["efe1c8", "b8694a", -0.25],
	"townhouse": ["f1e3c7", "bd6c4c", -0.45],
	"recessed_townhouse": ["eee0c6", "b5694c", -0.45],
	"oriel": ["f0e2c8", "62757e", -0.25],
}

static func key(pop, house: Dictionary) -> String:
	var caption: String = preload("res://scripts/ui/city_creation_prototype_caption.gd").caption(pop, house)
	for id: String in Choice.NEO + Choice.ALPINE + Choice.MODERN_EXTRAS + Choice.CLOCKWORK + Choice.RENAISSANCE + Choice.ANCIENT.IDS + Choice.PASTORAL_EXTRAS:
		if Choice.label(id) == caption:
			return id
	return str(house.get("architecture", ""))

static func _pack(points: Array, at: Vector2, r: float) -> PackedVector2Array:
	var packed := PackedVector2Array()
	for p: Array in points:
		packed.append(at + Vector2(p[0], p[1]) * r)
	return packed

static func line(canvas: CanvasItem, points: Array, at: Vector2, r: float, color: Color, width: float = 1.5) -> void:
	canvas.draw_polyline(_pack(points, at, r), color, width, true)

static func _clip_above(points: Array, max_y: float) -> Array:
	var out: Array = []
	var n := points.size()
	if n < 3:
		return out
	for i in range(n):
		var a: Array = points[i]
		var b: Array = points[(i + 1) % n]
		var ay := float(a[1])
		var by := float(b[1])
		var a_in := ay <= max_y
		var b_in := by <= max_y
		if a_in:
			out.append(a)
		if a_in != b_in:
			var t := (max_y - ay) / (by - ay)
			out.append([lerpf(float(a[0]), float(b[0]), t), max_y])
	return out

static func _poly(canvas: CanvasItem, points: Array, at: Vector2, r: float, fill: Color) -> void:
	var packed := _pack(points, at, r)
	if packed.size() >= 3:
		canvas.draw_colored_polygon(packed, fill)

static func draw(canvas: CanvasItem, proto_key: String, at: Vector2, r: float, color: Color, gold: Color) -> void:
	var outline: Array = PROFILES.get(proto_key, PROFILES.portico)
	var pal: Array = PALETTES.get(proto_key, ["f2e5cb", "c47350", -0.20])
	var selected := color.get_luminance() > 0.72
	var wall_col := Color(str(pal[0])).lerp(Color("dbe7df"), 0.20 if selected else 0.0)
	var roof_col := Color(str(pal[1])).lightened(0.14 if selected else 0.0)
	var ink := Color("20352e") if selected else color
	var window_col := Color("3e5a62") if not selected else Color("2a454d")
	var split_y := float(pal[2])

	# Soft warm ground shadow strip beneath elevation
	_poly(canvas, [[-.96, .66], [.96, .66], [1.04, .78], [-.88, .78]], at, r, Color("162620", 0.24 if selected else 0.14))

	# Full painted architectural silhouette body + exact half-plane clipped roof tint
	var closed := outline.duplicate()
	if closed.size() >= 3:
		if closed[0] == closed[-1]:
			closed.pop_back()
		_poly(canvas, closed, at, r, wall_col)
		var roof_pts := _clip_above(closed, split_y)
		if roof_pts.size() >= 3:
			_poly(canvas, roof_pts, at, r, roof_col)

	# Crisp architectural ink outline + warm gold ground plinth
	line(canvas, outline, at, r, ink, 1.45)
	line(canvas, [[-.98, .70], [.98, .70]], at, r, gold, 1.8)
	if proto_key == "portico":
		line(canvas, [[-.88, -.12], [.88, -.12]], at, r, ink, 2.0)
	if proto_key == "rotunda":
		canvas.draw_arc(at + Vector2(0, -.1) * r, r * .67, PI, TAU, 20, ink, 1.5, true)

	match proto_key:
		"timber_acoustic_shell":
			line(canvas, [[-.72, .38], [-.63, -.04], [-.36, -.37], [.06, -.54], [.63, -.58]], at, r, gold, 1.3)
			line(canvas, [[-.78, .45], [.80, .45]], at, r, gold, 1.8)
		"creek_boathouse":
			_poly(canvas, [[.06, .28], [.35, -.20], [.64, .28]], at, r, Color("f6eedb"))
			line(canvas, [[.06, .28], [.35, -.20], [.64, .28]], at, r, ink, 1.1)
			line(canvas, [[.12, .48], [.36, .55], [.62, .48]], at, r, Color("4b8f94"), 1.8)
		"corner_loggia_tower":
			for x: float in [-.30, 0., .30]:
				canvas.draw_arc(at + Vector2(x, -.25) * r, r * .11, PI, TAU, 10, window_col, 1.4, true)
				line(canvas, [[x - .11, -.25], [x - .11, .06]], at, r, ink, 1.1)
			line(canvas, [[-.40, .06], [.40, .06]], at, r, gold, 1.3)
		"recessed_townhouse":
			for x: float in [-.32, .32]:
				for y: float in [-.42, .17]:
					_poly(canvas, [[x - .14, y], [x + .14, y], [x + .14, y + .31], [x - .14, y + .31]], at, r, window_col)
					line(canvas, [[x - .16, y], [x + .16, y], [x + .16, y + .33], [x - .16, y + .33], [x - .16, y]], at, r, gold, 1.3)
		"ionic_stoa":
			for x: float in [-.75, -.25, .25, .75]:
				line(canvas, [[x, -.24], [x, .58]], at, r, ink, 1.5)
				for side: float in [-1., 1.]:
					canvas.draw_arc(at + Vector2(x + side * .07, -.20) * r, .07 * r, 0, TAU * 1.4, 12, gold, 1.1, true)
		"roman_basilica":
			_poly(canvas, [[-.42, -.32], [.42, -.32], [.42, .10], [-.42, .10]], at, r, Color(roof_col, 0.28))
			line(canvas, [[-.8, .4], [-.8, .10], [-.45, .10], [-.45, -.32], [.45, -.32], [.45, .10], [.8, .10], [.8, .4]], at, r, ink, 1.2)
			canvas.draw_arc(at + Vector2(0, .55) * r, r * .20, PI, TAU, 12, window_col, 1.6, true)
		"portico", "guildhall", "peristyle", "rotunda", "belvedere_villa":
			for x: float in [-.55, 0., .55]:
				line(canvas, [[x, -.05], [x, .58]], at, r, ink, 1.4)
			line(canvas, [[-.75, -.15], [.75, -.15]], at, r, gold, 1.4)
		"guild_arcade", "venetian_loggia":
			for x: float in [-.6, 0., .6]:
				if proto_key == "venetian_loggia":
					_poly(canvas, [[x - .18, .58], [x - .18, .12], [x, -.22], [x + .18, .12], [x + .18, .58]], at, r, window_col)
					line(canvas, [[x - .2, .55], [x - .2, .1], [x, -.25], [x + .2, .1], [x + .2, .55]], at, r, gold, 1.2)
				else:
					_poly(canvas, [[x - .18, .58], [x - .18, .16], [x + .18, .16], [x + .18, .58]], at, r, window_col)
					canvas.draw_arc(at + Vector2(x, .15) * r, r * .2, PI, TAU, 12, gold, 1.3, true)
		"clock_turret":
			canvas.draw_circle(at + Vector2(.55, -.42) * r, .17 * r, Color("fbf3da"))
			canvas.draw_arc(at + Vector2(.55, -.42) * r, .17 * r, 0, TAU, 18, gold, 1.5, true)
			line(canvas, [[.55, -.42], [.55, -.53]], at, r, ink, 1.1)
			line(canvas, [[.55, -.42], [.64, -.42]], at, r, ink, 1.1)
			_poly(canvas, [[-.60, .14], [-.18, .14], [-.18, .48], [-.60, .48]], at, r, window_col)
		"sawtooth_atrium":
			for x: float in [-.62, 0.0, .62]:
				_poly(canvas, [[x - .16, .04], [x + .16, .04], [x + .16, .48], [x - .16, .48]], at, r, window_col)
			line(canvas, [[-.92, -.24], [.92, -.24]], at, r, gold, 1.3)
		"iron_conservatory", "pavilion", "panorama":
			for x: float in ([-.55, .55] if proto_key == "panorama" else [-.55, 0., .55]):
				line(canvas, [[x, -.3], [x, .58]], at, r, ink, 1.2)
			line(canvas, [[-.8, .12], [.8, .12]], at, r, gold, 1.3)
			if proto_key == "panorama":
				line(canvas, [[-.55, .55], [.55, -.25]], at, r, gold, 1.2)
		"twin_gable":
			_poly(canvas, [[-.64, .14], [-.34, .14], [-.34, .48], [-.64, .48]], at, r, window_col)
			_poly(canvas, [[.34, .14], [.64, .14], [.64, .48], [.34, .48]], at, r, window_col)
			line(canvas, [[-.1, .15], [.1, .15], [.1, .4], [-.1, .4]], at, r, gold, 1.8)
		"townhouse":
			for y: float in [-.35, .05, .45]:
				line(canvas, [[-.5, y], [.5, y]], at, r, gold, 1.2)
			for x: float in [-.30, .30]:
				_poly(canvas, [[x - .12, -.24], [x + .12, -.24], [x + .12, -.02], [x - .12, -.02]], at, r, window_col)
		"oriel":
			_poly(canvas, [[.15, -.3], [.6, -.1], [.6, .45], [.15, .45]], at, r, window_col)
			line(canvas, [[.15, -.3], [.6, -.1], [.6, .45], [.15, .45], [.15, -.3]], at, r, gold, 1.3)
		_:
			_poly(canvas, [[-.36, .0], [.36, .0], [.36, .48], [-.36, .48]], at, r, window_col)
			line(canvas, [[-.4, -.1], [-.4, .45], [.4, .45], [.4, -.1]], at, r, gold, 1.2)
