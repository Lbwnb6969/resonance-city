extends RefCounted
## Crafted duotone vector iconography: solid silhouettes, clean negative space, antique brass accents.
const TOOL_KINDS := ["house", "terrace", "road", "erase", "audition", "vegetation", "water", "district", "terrain"]
const ROLE_KINDS := ["residential", "bakery", "venue", "workshop", "garden_cafe", "atelier", "clockmaker", "symphony_hall"]

static func stroke(canvas: CanvasItem, points: Array, center: Vector2, radius: float, color: Color, width: float = 1.8) -> void:
	var line := PackedVector2Array()
	for p: Vector2 in points:
		line.append(center + p * radius)
	canvas.draw_polyline(line, color, width, true)

static func fill(canvas: CanvasItem, points: Array, center: Vector2, radius: float, color: Color) -> void:
	var poly := PackedVector2Array()
	for p: Vector2 in points:
		poly.append(center + p * radius)
	canvas.draw_colored_polygon(poly, color)

static func draw_icon(canvas: CanvasItem, kind: String, center: Vector2, radius: float, color: Color, accent: Color = Color("c49b52")) -> void:
	if kind.begins_with("prototype/"):
		preload("res://scripts/ui/city_creation_prototype_stamp.gd").draw(canvas, kind.trim_prefix("prototype/"), center, radius, color, accent)
		return
	var soft := Color(color.r, color.g, color.b, 0.22)
	var accent_soft := Color(accent.r, accent.g, accent.b, 0.34)
	match kind:
		"house", "residential":
			# Warm cottage silhouette: pitched roof + chimney + solid walls + brass arch door
			fill(canvas, [Vector2(0.32, -0.68), Vector2(0.54, -0.68), Vector2(0.54, -0.20), Vector2(0.32, -0.34)], center, radius, accent)
			fill(canvas, [Vector2(-0.56, -0.06), Vector2(-0.56, 0.68), Vector2(0.56, 0.68), Vector2(0.56, -0.06)], center, radius, soft)
			stroke(canvas, [Vector2(-0.56, -0.02), Vector2(-0.56, 0.68), Vector2(0.56, 0.68), Vector2(0.56, -0.02)], center, radius, color, 1.9)
			fill(canvas, [Vector2(-0.82, 0.04), Vector2(0.0, -0.74), Vector2(0.82, 0.04), Vector2(0.62, 0.04), Vector2(0.0, -0.52), Vector2(-0.62, 0.04)], center, radius, color)
			canvas.draw_rect(Rect2(center + Vector2(-0.16, 0.20) * radius, Vector2(0.32, 0.48) * radius), accent)
			canvas.draw_circle(center + Vector2(0.0, 0.20) * radius, 0.16 * radius, accent)
		"road":
			# Tapered perspective lane with brass stepping dashes
			fill(canvas, [Vector2(-0.68, 0.70), Vector2(-0.22, -0.68), Vector2(0.22, -0.68), Vector2(0.68, 0.70)], center, radius, soft)
			stroke(canvas, [Vector2(-0.68, 0.70), Vector2(-0.22, -0.68)], center, radius, color, 2.0)
			stroke(canvas, [Vector2(0.68, 0.70), Vector2(0.22, -0.68)], center, radius, color, 2.0)
			stroke(canvas, [Vector2(0.0, -0.46), Vector2(0.0, -0.24)], center, radius, accent, 1.8)
			stroke(canvas, [Vector2(0.0, -0.04), Vector2(0.0, 0.20)], center, radius, accent, 2.0)
			stroke(canvas, [Vector2(0.0, 0.40), Vector2(0.0, 0.64)], center, radius, accent, 2.2)
		"water":
			# Sculpted rippling water bands + lotus accent
			fill(canvas, [Vector2(-0.78, 0.24), Vector2(-0.36, 0.12), Vector2(0.0, 0.26), Vector2(0.38, 0.12), Vector2(0.78, 0.24), Vector2(0.72, 0.60), Vector2(-0.72, 0.60)], center, radius, soft)
			for y: float in [-0.14, 0.30]:
				stroke(canvas, [Vector2(-0.76, y), Vector2(-0.38, y - 0.13), Vector2(0.0, y + 0.10), Vector2(0.38, y - 0.13), Vector2(0.76, y)], center, radius, color, 2.0)
			fill(canvas, [Vector2(0.24, -0.58), Vector2(0.42, -0.34), Vector2(0.24, -0.26), Vector2(0.06, -0.34)], center, radius, accent)
			canvas.draw_circle(center + Vector2(-0.32, -0.46) * radius, 0.10 * radius, accent)
		"vegetation":
			# Layered Mediterranean canopy + sturdy trunk
			stroke(canvas, [Vector2(0.0, 0.74), Vector2(0.0, 0.08)], center, radius, color, 2.3)
			stroke(canvas, [Vector2(-0.26, 0.74), Vector2(0.26, 0.74)], center, radius, accent, 1.6)
			canvas.draw_circle(center + Vector2(-0.30, 0.02) * radius, 0.34 * radius, color)
			canvas.draw_circle(center + Vector2(0.30, 0.04) * radius, 0.32 * radius, color)
			canvas.draw_circle(center + Vector2(0.0, -0.34) * radius, 0.42 * radius, color)
			canvas.draw_circle(center + Vector2(0.14, -0.38) * radius, 0.16 * radius, accent)
		"terrain":
			# Rolling hills with warm golden ridge highlight
			fill(canvas, [Vector2(-0.82, 0.62), Vector2(-0.36, -0.36), Vector2(0.04, 0.16), Vector2(0.42, -0.18), Vector2(0.82, 0.62)], center, radius, soft)
			stroke(canvas, [Vector2(-0.82, 0.62), Vector2(-0.36, -0.36), Vector2(0.10, 0.24)], center, radius, color, 2.0)
			stroke(canvas, [Vector2(-0.04, 0.08), Vector2(0.40, -0.22), Vector2(0.82, 0.62)], center, radius, color, 2.0)
			stroke(canvas, [Vector2(-0.82, 0.62), Vector2(0.82, 0.62)], center, radius, color, 1.8)
			stroke(canvas, [Vector2(-0.36, -0.36), Vector2(-0.18, -0.10)], center, radius, accent, 2.1)
		"erase":
			fill(canvas, [Vector2(-0.62, 0.16), Vector2(0.14, -0.60), Vector2(0.68, -0.06), Vector2(-0.08, 0.70)], center, radius, soft)
			stroke(canvas, [Vector2(-0.62, 0.16), Vector2(0.14, -0.60), Vector2(0.68, -0.06), Vector2(-0.08, 0.70), Vector2(-0.62, 0.16)], center, radius, color, 1.9)
			stroke(canvas, [Vector2(-0.26, -0.18), Vector2(0.28, 0.36)], center, radius, accent, 2.0)
			stroke(canvas, [Vector2(-0.56, 0.70), Vector2(0.56, 0.70)], center, radius, color, 1.7)
		"terrace":
			fill(canvas, [Vector2(-0.68, 0.08), Vector2(0.68, 0.08), Vector2(0.68, 0.58), Vector2(-0.68, 0.58)], center, radius, soft)
			stroke(canvas, [Vector2(-0.74, 0.58), Vector2(0.74, 0.58)], center, radius, color, 2.0)
			stroke(canvas, [Vector2(-0.70, 0.08), Vector2(0.70, 0.08)], center, radius, color, 1.8)
			for x: float in [-0.52, -0.18, 0.18, 0.52]:
				stroke(canvas, [Vector2(x, 0.08), Vector2(x, 0.58)], center, radius, color, 1.5)
			canvas.draw_arc(center + Vector2(0.0, 0.08) * radius, 0.66 * radius, PI, TAU, 24, accent, 2.1, true)
		"audition", "music":
			# Sculpted tuning fork with brass resonance arcs
			stroke(canvas, [Vector2(-0.32, -0.68), Vector2(-0.32, -0.06), Vector2(0.0, 0.22), Vector2(0.32, -0.06), Vector2(0.32, -0.68)], center, radius, color, 2.1)
			stroke(canvas, [Vector2(0.0, 0.22), Vector2(0.0, 0.74)], center, radius, color, 2.2)
			canvas.draw_circle(center + Vector2(0.0, 0.70) * radius, 0.12 * radius, accent)
			canvas.draw_arc(center + Vector2(-0.32, -0.44) * radius, 0.30 * radius, PI * 0.78, PI * 1.22, 12, accent, 1.5, true)
			canvas.draw_arc(center + Vector2(0.32, -0.44) * radius, 0.30 * radius, -PI * 0.22, PI * 0.22, 12, accent, 1.5, true)
		"district":
			canvas.draw_circle(center + Vector2(-0.44, 0.24) * radius, 0.30 * radius, soft)
			canvas.draw_circle(center + Vector2(0.44, -0.24) * radius, 0.30 * radius, soft)
			canvas.draw_arc(center + Vector2(-0.44, 0.24) * radius, 0.30 * radius, 0.0, TAU, 24, color, 1.9, true)
			canvas.draw_arc(center + Vector2(0.44, -0.24) * radius, 0.30 * radius, 0.0, TAU, 24, color, 1.9, true)
			stroke(canvas, [Vector2(-0.18, 0.12), Vector2(0.18, -0.12)], center, radius, accent, 2.0)
		"undo", "redo":
			var s: float = -1.0 if kind == "undo" else 1.0
			var a0: float = -PI * 0.80 if kind == "undo" else -PI * 0.20
			var a1: float = PI * 0.46 if kind == "undo" else PI * 0.54
			if kind == "undo":
				canvas.draw_arc(center + Vector2(0.04, 0.08) * radius, 0.54 * radius, -PI * 0.78, PI * 0.48, 28, color, 2.0, true)
				fill(canvas, [Vector2(-0.62, -0.36), Vector2(-0.18, -0.58), Vector2(-0.22, -0.10)], center, radius, color)
			else:
				canvas.draw_arc(center + Vector2(-0.04, 0.08) * radius, 0.54 * radius, PI * 0.52, TAU - PI * 0.22, 28, color, 2.0, true)
				fill(canvas, [Vector2(0.62, -0.36), Vector2(0.18, -0.58), Vector2(0.22, -0.10)], center, radius, color)
			var _unused := a0 + a1 + s
		"sundial_day":
			canvas.draw_circle(center, 0.34 * radius, accent)
			canvas.draw_arc(center, 0.34 * radius, 0.0, TAU, 24, color, 1.4, true)
			for i in range(8):
				var d := Vector2.from_angle(i * TAU / 8.0)
				canvas.draw_line(center + d * radius * 0.50, center + d * radius * 0.74, color, 1.8, true)
		"sundial_dusk":
			fill(canvas, [Vector2(-0.46, 0.18), Vector2(-0.34, -0.16), Vector2(0.0, -0.30), Vector2(0.34, -0.16), Vector2(0.46, 0.18)], center, radius, accent_soft)
			canvas.draw_arc(center + Vector2(0.0, 0.18) * radius, 0.46 * radius, PI, TAU, 24, accent, 2.2, true)
			stroke(canvas, [Vector2(-0.76, 0.18), Vector2(0.76, 0.18)], center, radius, color, 2.0)
			stroke(canvas, [Vector2(-0.44, 0.46), Vector2(0.44, 0.46)], center, radius, color, 1.6)
		"sundial_night":
			canvas.draw_arc(center + Vector2(-0.06, 0.04) * radius, 0.50 * radius, 0.45, PI * 1.55, 28, accent, 2.3, true)
			canvas.draw_arc(center + Vector2(0.12, -0.06) * radius, 0.36 * radius, 0.55, PI * 1.45, 24, color, 1.6, true)
			fill(canvas, [Vector2(0.36, -0.58), Vector2(0.42, -0.40), Vector2(0.60, -0.34), Vector2(0.42, -0.28), Vector2(0.36, -0.10), Vector2(0.30, -0.28), Vector2(0.12, -0.34), Vector2(0.30, -0.40)], center, radius, accent)
		"walk":
			canvas.draw_circle(center + Vector2(0.10, -0.58) * radius, 0.17 * radius, color)
			stroke(canvas, [Vector2(0.08, -0.34), Vector2(-0.08, 0.14), Vector2(-0.44, 0.68)], center, radius, color, 2.1)
			stroke(canvas, [Vector2(-0.06, 0.12), Vector2(0.34, 0.68)], center, radius, color, 2.1)
			stroke(canvas, [Vector2(-0.44, -0.12), Vector2(0.04, -0.26), Vector2(0.48, 0.02)], center, radius, accent, 2.0)
		"postcard":
			fill(canvas, [Vector2(-0.74, -0.50), Vector2(0.74, -0.50), Vector2(0.74, 0.50), Vector2(-0.74, 0.50)], center, radius, soft)
			canvas.draw_rect(Rect2(center - Vector2(0.74, 0.50) * radius, Vector2(1.48, 1.00) * radius), color, false, 1.8)
			fill(canvas, [Vector2(-0.62, 0.38), Vector2(-0.18, -0.06), Vector2(0.12, 0.22), Vector2(0.38, -0.18), Vector2(0.62, 0.38)], center, radius, accent)
			canvas.draw_circle(center + Vector2(-0.36, -0.22) * radius, 0.12 * radius, color)
		"guide":
			canvas.draw_arc(center + Vector2(0.0, -0.24) * radius, 0.33 * radius, PI * 1.02, TAU + 0.55, 28, color, 2.2, true)
			stroke(canvas, [Vector2(0.28, -0.06), Vector2(0.0, 0.18), Vector2(0.0, 0.32)], center, radius, color, 2.1)
			canvas.draw_circle(center + Vector2(0.0, 0.62) * radius, 0.11 * radius, accent)
		"journal", "atelier":
			fill(canvas, [Vector2(0.0, -0.44), Vector2(-0.66, -0.62), Vector2(-0.66, 0.50), Vector2(0.0, 0.66), Vector2(0.66, 0.50), Vector2(0.66, -0.62)], center, radius, soft)
			stroke(canvas, [Vector2(0.0, -0.44), Vector2(-0.66, -0.62), Vector2(-0.66, 0.50), Vector2(0.0, 0.66), Vector2(0.66, 0.50), Vector2(0.66, -0.62), Vector2(0.0, -0.44), Vector2(0.0, 0.66)], center, radius, color, 1.8)
			stroke(canvas, [Vector2(-0.46, -0.26), Vector2(-0.16, -0.18)], center, radius, accent, 1.6)
			stroke(canvas, [Vector2(-0.46, 0.02), Vector2(-0.16, 0.10)], center, radius, accent, 1.4)
			stroke(canvas, [Vector2(0.16, -0.18), Vector2(0.46, -0.26)], center, radius, accent, 1.6)
		"landmark":
			fill(canvas, [Vector2(-0.74, -0.26), Vector2(0.0, -0.78), Vector2(0.74, -0.26)], center, radius, color)
			for x: float in [-0.46, 0.0, 0.46]:
				stroke(canvas, [Vector2(x, -0.16), Vector2(x, 0.50)], center, radius, color, 2.1)
			stroke(canvas, [Vector2(-0.68, 0.54), Vector2(0.68, 0.54)], center, radius, accent, 2.0)
			stroke(canvas, [Vector2(-0.78, 0.74), Vector2(0.78, 0.74)], center, radius, color, 2.0)
		"gallery":
			fill(canvas, [Vector2(-0.62, -0.58), Vector2(0.62, -0.58), Vector2(0.62, 0.58), Vector2(-0.62, 0.58)], center, radius, soft)
			canvas.draw_rect(Rect2(center - Vector2(0.62, 0.58) * radius, Vector2(1.24, 1.16) * radius), color, false, 1.9)
			fill(canvas, [Vector2(-0.44, 0.42), Vector2(-0.04, -0.06), Vector2(0.44, 0.42)], center, radius, accent)
			canvas.draw_circle(center + Vector2(0.24, -0.26) * radius, 0.13 * radius, color)
		"leaf":
			fill(canvas, [Vector2(-0.34, 0.40), Vector2(-0.66, -0.08), Vector2(-0.26, -0.58), Vector2(0.64, -0.66), Vector2(0.56, 0.16), Vector2(0.06, 0.48)], center, radius, accent_soft)
			stroke(canvas, [Vector2(-0.34, 0.40), Vector2(-0.66, -0.08), Vector2(-0.26, -0.58), Vector2(0.64, -0.66), Vector2(0.56, 0.16), Vector2(0.06, 0.48), Vector2(-0.34, 0.40)], center, radius, accent, 1.8)
			stroke(canvas, [Vector2(-0.56, 0.66), Vector2(0.04, 0.06), Vector2(0.58, -0.60)], center, radius, color, 1.9)
		"palette":
			canvas.draw_circle(center, 0.66 * radius, soft)
			canvas.draw_arc(center, 0.66 * radius, 0.35, TAU - 0.25, 28, color, 1.9, true)
			for i: int in range(4):
				var phase: float = -0.6 + float(i) * 1.1
				canvas.draw_circle(center + Vector2.from_angle(phase) * radius * 0.38, radius * 0.14, accent if i % 2 == 0 else color)
		"road_curve":
			var start := center + Vector2(-0.62, 0.54) * radius
			canvas.draw_arc(start + Vector2.UP * radius, radius, 0.0, PI * 0.5, 18, color, 2.2, true)
			for endpoint: Vector2 in [start, start + Vector2(1.0, -1.0) * radius]:
				canvas.draw_circle(endpoint, 0.17 * radius, accent)
		"straight", "rails":
			for x: float in [-0.36, 0.36]:
				stroke(canvas, [Vector2(x, -0.72), Vector2(x, 0.72)], center, radius, color, 2.0)
			for y: float in [-0.46, 0.0, 0.46]:
				stroke(canvas, [Vector2(-0.58 if kind == "rails" else -0.10, y), Vector2(0.58 if kind == "rails" else 0.10, y)], center, radius, accent, 1.7)
		"lamp":
			fill(canvas, [Vector2(-0.32, -0.18), Vector2(-0.24, -0.66), Vector2(0.24, -0.66), Vector2(0.32, -0.18)], center, radius, accent_soft)
			stroke(canvas, [Vector2(0.0, 0.72), Vector2(0.0, -0.18), Vector2(-0.34, -0.18), Vector2(-0.24, -0.66), Vector2(0.24, -0.66), Vector2(0.34, -0.18), Vector2(0.0, -0.18)], center, radius, color, 1.9)
			canvas.draw_circle(center + Vector2(0.0, -0.42) * radius, 0.14 * radius, accent)
			stroke(canvas, [Vector2(-0.30, 0.72), Vector2(0.30, 0.72)], center, radius, color, 2.0)
		"cypress":
			stroke(canvas, [Vector2(0.0, 0.76), Vector2(0.0, 0.34)], center, radius, color, 2.2)
			fill(canvas, [Vector2(0.0, -0.82), Vector2(-0.34, 0.42), Vector2(0.34, 0.42)], center, radius, color)
			stroke(canvas, [Vector2(0.0, -0.64), Vector2(0.14, 0.30)], center, radius, accent, 1.5)
		"shrub":
			for p: Vector2 in [Vector2(-0.38, 0.12), Vector2(0.0, -0.18), Vector2(0.38, 0.12)]:
				canvas.draw_circle(center + p * radius, 0.33 * radius, color)
			canvas.draw_circle(center + Vector2(-0.14, -0.14) * radius, 0.11 * radius, accent)
			stroke(canvas, [Vector2(-0.56, 0.52), Vector2(0.56, 0.52)], center, radius, accent, 1.8)
		"brush_small", "brush_medium", "brush_large", "pond":
			var fraction: float = 0.28 if kind == "brush_small" else 0.48 if kind == "brush_medium" else 0.68
			canvas.draw_circle(center, fraction * radius, soft)
			canvas.draw_arc(center, fraction * radius, 0.0, TAU, 32, color, 1.9, true)
			if kind == "pond":
				stroke(canvas, [Vector2(-0.32, 0.02), Vector2(0.0, 0.14), Vector2(0.32, 0.02)], center, radius, accent, 1.8)
				canvas.draw_circle(center + Vector2(0.20, -0.22) * radius, 0.10 * radius, accent)
			else:
				canvas.draw_circle(center, 0.11 * radius, accent)
		"raise", "lower":
			var d: float = -1.0 if kind == "raise" else 1.0
			stroke(canvas, [Vector2(-0.68, 0.70), Vector2(0.68, 0.70)], center, radius, color, 1.9)
			stroke(canvas, [Vector2(0.0, -0.60 * d), Vector2(0.0, 0.44 * d)], center, radius, color, 2.2)
			fill(canvas, [Vector2(-0.34, 0.14 * d), Vector2(0.0, 0.58 * d), Vector2(0.34, 0.14 * d)], center, radius, accent)
		"plateau":
			fill(canvas, [Vector2(-0.80, 0.62), Vector2(-0.40, -0.28), Vector2(0.40, -0.28), Vector2(0.80, 0.62)], center, radius, soft)
			stroke(canvas, [Vector2(-0.80, 0.62), Vector2(-0.40, -0.28), Vector2(0.40, -0.28), Vector2(0.80, 0.62)], center, radius, color, 2.0)
			stroke(canvas, [Vector2(-0.42, -0.28), Vector2(0.42, -0.28)], center, radius, accent, 2.6)
		"bakery":
			fill(canvas, [Vector2(-0.64, 0.02), Vector2(-0.52, -0.44), Vector2(0.0, -0.62), Vector2(0.52, -0.44), Vector2(0.64, 0.02), Vector2(0.54, 0.46), Vector2(-0.54, 0.46)], center, radius, soft)
			canvas.draw_arc(center, 0.64 * radius, PI, TAU, 24, color, 2.0, true)
			stroke(canvas, [Vector2(-0.64, 0.0), Vector2(-0.54, 0.46), Vector2(0.54, 0.46), Vector2(0.64, 0.0)], center, radius, color, 1.9)
			for x: float in [-0.28, 0.0, 0.28]:
				stroke(canvas, [Vector2(x - 0.06, -0.28), Vector2(x + 0.06, -0.02)], center, radius, accent, 1.7)
		"venue", "symphony_hall":
			canvas.draw_circle(center + Vector2(-0.34, 0.36) * radius, 0.22 * radius, color)
			stroke(canvas, [Vector2(-0.14, 0.36), Vector2(-0.14, -0.56), Vector2(0.50, -0.36), Vector2(0.50, 0.14)], center, radius, color, 2.2)
			canvas.draw_circle(center + Vector2(0.32, 0.16) * radius, 0.20 * radius, accent)
		"workshop":
			canvas.draw_circle(center + Vector2(0.0, 0.30) * radius, 0.36 * radius, soft)
			canvas.draw_arc(center + Vector2(0.0, 0.30) * radius, 0.36 * radius, 0.0, TAU, 24, color, 1.9, true)
			stroke(canvas, [Vector2(0.0, 0.60), Vector2(0.0, -0.72)], center, radius, accent, 2.0)
			stroke(canvas, [Vector2(-0.18, -0.60), Vector2(0.18, -0.60)], center, radius, color, 1.8)
		"garden_cafe":
			fill(canvas, [Vector2(-0.54, -0.24), Vector2(-0.44, 0.38), Vector2(0.34, 0.38), Vector2(0.44, -0.24)], center, radius, soft)
			stroke(canvas, [Vector2(-0.54, -0.24), Vector2(-0.44, 0.38), Vector2(0.34, 0.38), Vector2(0.44, -0.24), Vector2(-0.54, -0.24)], center, radius, color, 1.9)
			canvas.draw_arc(center + Vector2(0.44, 0.02) * radius, 0.24 * radius, -PI * 0.5, PI * 0.5, 16, accent, 1.9, true)
			stroke(canvas, [Vector2(-0.64, 0.62), Vector2(0.60, 0.62)], center, radius, accent, 2.0)
		"clockmaker":
			canvas.draw_circle(center, 0.64 * radius, soft)
			canvas.draw_arc(center, 0.64 * radius, 0.0, TAU, 32, color, 2.0, true)
			stroke(canvas, [Vector2(0.0, -0.40), Vector2(0.0, 0.0), Vector2(0.30, 0.18)], center, radius, accent, 2.0)
			canvas.draw_circle(center, 0.08 * radius, color)
		"chord":
			for i in range(3):
				var p := center + Vector2(-0.44 + i * 0.42, 0.36 - i * 0.26) * radius
				canvas.draw_circle(p, 0.17 * radius, color)
				canvas.draw_line(p + Vector2(0.13, 0.0) * radius, p + Vector2(0.13, -0.68) * radius, accent, 1.7, true)
