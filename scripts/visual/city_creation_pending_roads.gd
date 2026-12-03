extends RefCounted
## Committed road surfaces stay visible until the atomic renderer catches up.
## These nodes have no collision and never enter State or authored history.
const Changes=preload("res://scripts/world/city_creation_change_set.gd")
var renderer:Node3D
var root:Node3D
var rows:Array[Dictionary]=[]
var redo_surfaces:Array[Dictionary]=[]
var context:Array=[]
func clear()->void:
	if is_instance_valid(renderer):renderer.set_meta("pending_road_masks",[])
	if is_instance_valid(root):root.get_parent().remove_child(root);root.queue_free()
	_clear_redo()
	rows.clear();renderer=null;root=null;context.clear()
func _clear_redo()->void:
	for row:Dictionary in redo_surfaces:row.node.queue_free()
	redo_surfaces.clear()
func _context(demo:Node)->Array:
	return [demo.town,demo.state.get_instance_id(),demo.state._wish_epoch]
func _surface_root()->Node3D:
	if not is_instance_valid(root):
		root=Node3D.new();root.name="PendingRoadSurfaces";renderer.add_child(root)
	return root
func keep(demo:Node,road:Dictionary)->void:
	var current:=_context(demo)
	if context!=current:clear();renderer=demo.town;context=current
	var node:=Node3D.new();node.name=str(road.id);_surface_root().add_child(node)
	# Freeze the mask/material before another pen stroke updates its texture.
	var frozen:ShaderMaterial=renderer.road_draft_field.material.duplicate()
	frozen.set_shader_parameter("draft_field",ImageTexture.create_from_image(renderer.road_draft_field.image))
	for child:Node in renderer.preview.get_children():
		if str(child.name)=="ChemistryGhost":continue
		renderer.preview.remove_child(child);node.add_child(child);_freeze(child,frozen)
	rows.append({"road":road.duplicate(true),"node":node,"ground":Changes.planting_ground(demo.state).duplicate(true),"generation":renderer.budget_rebuild.committed_generation})
	_masks()
func _freeze(node:Node,material:ShaderMaterial)->void:
	if node is MeshInstance3D and node.material_override==renderer.road_draft_field.material:node.material_override=material
	for child:Node in node.get_children():_freeze(child,material)
func _masks()->void:
	var masks:Array=[]
	for row:Dictionary in rows:
		var points:Array[Vector2]=[]
		for p:Array in row.road.points:points.append(Vector2(p[0],p[1]))
		masks.append({"points":points,"width":row.road.width})
	renderer.set_meta("pending_road_masks",masks)
func tick(demo:Node,history:bool=false)->void:
	if rows.is_empty() and redo_surfaces.is_empty():return
	if context!=_context(demo):clear();return
	var published:Array=renderer.budget_rebuild._published_snapshot.get("roads",[])
	var generation:int=renderer.budget_rebuild.committed_generation
	var changed:=false
	for i:int in range(rows.size()-1,-1,-1):
		var row:Dictionary=rows[i]
		var exists:bool=demo.state.roads.has(row.road)
		var committed:=published.has(row.road)
		if exists and not committed:continue
		row.node.get_parent().remove_child(row.node)
		if history and not exists and not committed and row.generation==generation:redo_surfaces.append(row)
		else:row.node.queue_free()
		rows.remove_at(i);changed=true
	if history and not redo_surfaces.is_empty():
		var ground:=Changes.planting_ground(demo.state)
		for i:int in range(redo_surfaces.size()-1,-1,-1):
			var row:Dictionary=redo_surfaces[i]
			if not demo.state.roads.has(row.road):continue
			if row.generation==generation and not published.has(row.road) and row.ground==ground:
				_surface_root().add_child(row.node);rows.append(row);changed=true
			else:row.node.queue_free()
			redo_surfaces.remove_at(i)
	if not redo_surfaces.is_empty() and (demo.state._redo.is_empty() or redo_surfaces[0].generation!=generation):_clear_redo()
	if changed:
		if rows.is_empty() and is_instance_valid(root):
			root.get_parent().remove_child(root);root.queue_free();root=null
		_masks()
		if not demo.road_drawing:renderer.road_draft_field.clear(renderer)
