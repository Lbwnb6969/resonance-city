extends RefCounted
## Four thin aprons follow the real tiles at roof penetrations.
const Sites = preload("res://scripts/visual/city_creation_dormer_sites.gd")

static func install(r, root: Node3D, surface: Array[Vector3], at: Vector2, half: Vector2, width: float, name_value: String) -> bool:
	var inside := Rect2(at-half,half*2.)
	var outside := inside.grow(width)
	var inner := corners(inside)
	var outer := corners(outside)
	var faces: Array[Vector3] = []
	for side in range(4):
		var next := (side+1)%4
		for index in range(2):
			var left := float(index)*.5
			var right := left+.5
			var a := land(surface,outer[side].lerp(outer[next],left))
			var b := land(surface,outer[side].lerp(outer[next],right))
			var c := land(surface,inner[side].lerp(inner[next],right))
			var d := land(surface,inner[side].lerp(inner[next],left))
			if not a.is_finite() or not b.is_finite() or not c.is_finite() or not d.is_finite(): return false
			faces.append_array([a,c,b,a,d,c])
	var mesh: MeshInstance3D = r._roof_surface(root,faces,Color("777268"))
	mesh.name = name_value
	mesh.set_meta("creation_roof_flashing",true)
	return true

static func corners(rect: Rect2) -> Array[Vector2]:
	return [rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]

static func land(surface: Array[Vector3], at: Vector2) -> Vector3:
	return Vector3(at.x,Sites.height(surface,at)+.010,at.y)
