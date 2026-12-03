extends RefCounted
## Classify each immutable bin once. Each pass keeps the authored row order.
## Store flat PackedFloat64Array buffers to eliminate RefCounted/Dictionary overhead.
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")
const PAD_TRANSITION := 1.2

# Packed layout per entry (stride = 10 floats):
# [0]=kind (0=aabb_rect, 1=segment, 2=oriented_box, 3=polygon_box),
# [1]=rx0/ax/cx/bidx, [2]=ry0/ay/cy, [3]=rx1/bx/angle, [4]=ry1/by/hx,
# [5]=reserved/hy, [6]=radius, [7]=transition, [8]=target_y, [9]=has_target (1.0 or 0.0)
const STRIDE := 10

var act_f := PackedFloat64Array()
var act_boxes: Array = []
var core_f := PackedFloat64Array()
var core_boxes: Array = []
var leg_f := PackedFloat64Array()
var leg_boxes: Array = []
var nat_f := PackedFloat64Array()
var nat_boxes: Array = []

static func _append_row(buf: PackedFloat64Array, boxes: Array, row: Dictionary) -> void:
	var transition := float(row.get("transition", PAD_TRANSITION))
	var has_target := 1.0 if row.has("target_y") else 0.0
	var target_y := float(row.get("target_y", 0.0))
	if row.has("rect"):
		var box: Variant = row.rect
		if box is Rect2:
			buf.append_array(PackedFloat64Array([0.0, box.position.x, box.position.y, box.end.x, box.end.y, 0.0, 0.0, transition, target_y, has_target]))
		elif box is Dictionary and not box.has("polygon"):
			var c: Vector2 = box.center
			var h: Vector2 = box.half
			buf.append_array(PackedFloat64Array([2.0, c.x, c.y, float(box.angle), h.x, h.y, 0.0, transition, target_y, has_target]))
		else:
			var bidx := float(boxes.size())
			boxes.append(box)
			buf.append_array(PackedFloat64Array([3.0, bidx, 0.0, 0.0, 0.0, 0.0, 0.0, transition, target_y, has_target]))
	else:
		var a: Vector2 = row.a
		var b: Vector2 = row.b
		buf.append_array(PackedFloat64Array([1.0, a.x, a.y, b.x, b.y, 0.0, float(row.radius), transition, target_y, has_target]))

func has_polygons() -> bool:
	return not act_boxes.is_empty() or not core_boxes.is_empty() or not leg_boxes.is_empty() or not nat_boxes.is_empty()

func _init(rows: Array) -> void:
	for row: Dictionary in rows:
		if row.get("cut_only", false):
			if row.get("natural_cut", false):
				_append_row(nat_f, nat_boxes, row)
			else:
				_append_row(leg_f, leg_boxes, row)
		elif float(row.get("priority", 1.0)) >= 3.0:
			_append_row(core_f, core_boxes, row)
		else:
			_append_row(act_f, act_boxes, row)

static func _influence_at(ax: float, ay: float, buf: PackedFloat64Array, boxes: Array, o: int) -> float:
	var at := Vector2(ax, ay)
	var distance: float
	if buf[o] == 1.0:
		var a := Vector2(buf[o + 1], buf[o + 2])
		var b := Vector2(buf[o + 3], buf[o + 4])
		distance = at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) - buf[o + 6]
	elif buf[o] == 0.0:
		var dx := maxf(maxf(buf[o + 1] - ax, ax - buf[o + 3]), 0.0)
		var dy := maxf(maxf(buf[o + 2] - ay, ay - buf[o + 4]), 0.0)
		distance = Vector2(dx, dy).length()
	elif buf[o] == 2.0:
		var p := (at - Vector2(buf[o + 1], buf[o + 2])).rotated(buf[o + 3])
		var hx := buf[o + 4]
		var hy := buf[o + 5]
		distance = Vector2(maxf(maxf(-hx - p.x, p.x - hx), 0.0), maxf(maxf(-hy - p.y, p.y - hy), 0.0)).length()
	else:
		distance = Frame.distance(boxes[int(buf[o + 1])], at)
	return 1.0 - smoothstep(0.0, buf[o + 7], distance)


func height(at: Vector2, raw: float, _influence_cb: Callable, default_y: float) -> float:
	return height_fast(at.x, at.y, raw, default_y)

func height_fast(ax: float, ay: float, raw: float, default_y: float) -> float:
	var h := raw
	var hard := 0.0
	var n := act_f.size()
	if n > 0:
		var weight := 0.0
		var strength := 0.0
		var target := 0.0
		var o := 0
		while o < n:
			var amount := _influence_at(ax, ay, act_f, act_boxes, o)
			if amount > 0.0:
				weight += amount
				target += (act_f[o + 8] if act_f[o + 9] > 0.5 else default_y) * amount
				if amount > strength:
					strength = amount
			o += STRIDE
		if weight > 0.0:
			h = lerpf(h, target / weight, strength)
		hard = strength
	n = core_f.size()
	if n > 0:
		var weight := 0.0
		var strength := 0.0
		var target := 0.0
		var o := 0
		while o < n:
			var amount := _influence_at(ax, ay, core_f, core_boxes, o)
			if amount > 0.0:
				weight += amount
				target += (core_f[o + 8] if core_f[o + 9] > 0.5 else default_y) * amount
				if amount > strength:
					strength = amount
			o += STRIDE
		if weight > 0.0:
			h = lerpf(h, target / weight, strength)
		hard = strength
	else:
		hard = 0.0
	n = leg_f.size()
	if n > 0:
		var o := 0
		while o < n:
			var ty := leg_f[o + 8]
			if ty < h:
				var amount := _influence_at(ax, ay, leg_f, leg_boxes, o)
				if amount > 0.0:
					h = lerpf(h, ty, amount)
			o += STRIDE
	n = nat_f.size()
	if n == 0:
		return h
	var soft_scale := 1.0 - hard
	if soft_scale <= 0.0:
		return h
	var result := h
	var o := 0
	while o < n:
		var ty := nat_f[o + 8]
		if ty < result:
			var amount := _influence_at(ax, ay, nat_f, nat_boxes, o) * soft_scale
			if amount > 0.0:
				var cand := lerpf(h, minf(h, ty), amount)
				if cand < result:
					result = cand
		o += STRIDE
	return result
