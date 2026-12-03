extends RefCounted
## A single published road edit's two sets of installed visuals. The real
## roots, picking and network still belong to the budgeted publication.
var _sides: Array[Dictionary] = []
var _city: Array = []
var _ids: Array = []
var _hidden: Array[Node3D] = []
var _contact_materials: Array[ShaderMaterial] = []
var _live_contact: Texture2DArray
var overlay: Node3D

func _identity(owner: Node3D) -> Array:
	return [owner.state.get_instance_id(), owner.state._wish_epoch]

func _key(snapshot: Dictionary) -> Array:
	return [snapshot.get("planting_ground", []), snapshot.get("plants", []), snapshot.get("music_mode", "")]

func _side(snapshot: Dictionary) -> int:
	var key := _key(snapshot)
	for i in range(_sides.size()):
		if _sides[i].key == key: return i
	return -1

func _clone_visuals(src: Node, dst: Node) -> void:
	for child: Node in src.get_children():
		if child is CollisionObject3D or child is CollisionShape3D or child.name == "PathPebbles": continue
		if child is MeshInstance3D or child is MultiMeshInstance3D:
			var c: Node = child.duplicate(0)
			dst.add_child(c)
		elif child is Node3D:
			var n := Node3D.new()
			n.name = child.name
			n.transform = (child as Node3D).transform
			n.visible = (child as Node3D).visible
			_clone_visuals(child, n)
			if n.get_child_count() > 0: dst.add_child(n)
			else: n.free()

func _capture(owner: Node3D, snapshot: Dictionary, contact_images: Array[Image]) -> void:
	var roots := {}
	for id: String in _ids:
		var original: Node3D = owner.road_roots.get(id)
		if original == null: continue
		var copy := Node3D.new()
		copy.name = original.name
		copy.transform = original.transform
		_clone_visuals(original, copy)
		roots[id] = copy
	_sides.append({"key": _key(snapshot), "roots": roots, "contact": null, "contact_images": contact_images.duplicate()})

func before_publish(owner: Node3D, before: Dictionary, after: Dictionary, staged: Node3D, live: Dictionary) -> bool:
	end_preview()
	var changes: Dictionary = staged.get_meta("changes", {})
	if _city == _identity(owner) and _sides.size() == 2 and _side(before) >= 0 and _side(after) >= 0:
		return false
	clear()
	if before.is_empty() or changes.get("labels", []) != ["roads"] or owner.get_meta("hidden_load", false):
		return false
	_city = _identity(owner)
	_ids = staged.road_roots.keys()
	for id: String in owner.road_roots:
		if not live.has(id) and not _ids.has(id): _ids.append(id)
	for root: Node3D in staged.roads_layer.get_children():
		if root.has_meta("replacement_id") and not _ids.has(root.get_meta("replacement_id")):
			_ids.append(root.get_meta("replacement_id"))
	if _ids.is_empty(): return false
	_capture(owner, before, owner.ground_contact_field.tiled.images)
	return true

func after_publish(owner: Node3D, snapshot: Dictionary, contact_images: Array[Image]) -> void:
	_capture(owner, snapshot, contact_images)

func preview(owner: Node3D, published: Dictionary, current: Dictionary) -> void:
	end_preview()
	if _sides.size() != 2 or _city != _identity(owner): return
	var source := _side(published)
	var target := _side(current)
	if source < 0 or target < 0 or target == source: return
	overlay = Node3D.new()
	overlay.name = "RoadHistoryView"
	owner.roads_layer.add_child(overlay)
	for id: String in _ids:
		var original: Node3D = owner.road_roots.get(id)
		if original != null and original.visible:
			original.hide()
			_hidden.append(original)
	for root: Node3D in _sides[target].roots.values():
		overlay.add_child(root)
	_live_contact = owner.ground_contact_field.texture
	_contact_materials.assign([owner.ground_material, owner.water_material])
	for part: String in ["lawn", "grass"]:
		if owner.meadow.materials.has(part): _contact_materials.append(owner.meadow.materials[part])
	if _sides[target].contact == null:
		var contact := Texture2DArray.new()
		var loaded := contact.create_from_images(_sides[target].contact_images)
		assert(loaded == OK)
		_sides[target].contact = contact
	for material: ShaderMaterial in _contact_materials:
		material.set_shader_parameter("ground_contact_field", _sides[target].contact)

func end_preview() -> void:
	if overlay == null: return
	# Retain the templates themselves for the inverse edit.
	for root: Node in overlay.get_children(): overlay.remove_child(root)
	overlay.get_parent().remove_child(overlay)
	overlay.queue_free()
	overlay = null
	for original: Node3D in _hidden:
		if is_instance_valid(original): original.show()
	_hidden.clear()
	for material: ShaderMaterial in _contact_materials:
		material.set_shader_parameter("ground_contact_field", _live_contact)
	_contact_materials.clear()
	_live_contact = null

func clear() -> void:
	end_preview()
	for side: Dictionary in _sides:
		for root: Node3D in side.roots.values(): root.free()
	_sides.clear()
	_city.clear()
	_ids.clear()
