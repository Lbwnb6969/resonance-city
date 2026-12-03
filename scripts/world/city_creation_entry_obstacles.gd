extends RefCounted
## One synchronous lane derivation owns these immutable obstacle envelopes.
## The original narrow checks and source order still decide the first blocker.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const BIN := 4.0
var rows:Array=[]
var envelopes:Array[Rect2]=[]
var bins: Dictionary = {}
static func create(obstacles:Array)->RefCounted:
	var prepared=load("res://scripts/world/city_creation_entry_obstacles.gd").new()
	for row:Dictionary in obstacles:prepared.add(row)
	return prepared

func add(row: Dictionary) -> void:
	var bounds := Frame.bounds(row.shape)
	var index := rows.size()
	rows.append(row)
	envelopes.append(bounds)
	var low := Vector2i((bounds.position / BIN).floor())
	var high := Vector2i((bounds.end / BIN).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var indices: Array = bins.get_or_add(Vector2i(x,z), [])
			indices.append(index)

func candidates(bounds: Rect2) -> Dictionary:
	var found: Dictionary = {}
	var low := Vector2i((bounds.position / BIN).floor())
	var high := Vector2i((bounds.end / BIN).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for index: int in bins.get(Vector2i(x,z), []):
				if bounds.intersects(envelopes[index], true): found[index] = true
	return found

func overlaps(shape: Variant, excluded_attachment_owner := "") -> bool:
	for index: int in candidates(Frame.bounds(shape)):
		var row: Dictionary = rows[index]
		if row.get("attachment",false) and row.get("owner","") == excluded_attachment_owner:
			continue
		if Frame.boxes_overlap(shape,row.shape): return true
	return false

func along(path:Array[Vector2],half_width:float)->Array:
	var bounds:=Rect2(path[0],Vector2.ZERO)
	for at:Vector2 in path:bounds=bounds.expand(at)
	# Includes both segment strips and the entry's distance-to-shape circle.
	# The existing geometric tolerance also covers float boundary rounding.
	bounds=bounds.grow(half_width+.002)
	var result:Array=[]
	var indices := candidates(bounds).keys()
	indices.sort()
	for i: int in indices: result.append(rows[i])
	return result
