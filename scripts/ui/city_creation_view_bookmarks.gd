extends Node
## Camera Viewpoint Bookmarks (Alt+1/2/3 save, Shift+1/2/3 glide smoothly; also clickable pills in J).
## Pure session view convenience; never mutates State or save schemas.

var demo: Node3D
var slots: Array[Dictionary] = [{}, {}, {}]
var _context: Array = []
var _gliding := false
var _glide_target: Dictionary = {}
var _glide_elapsed := 0.0
var _glide_start: Dictionary = {}

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/ui/city_creation_view_bookmarks.gd").new()
	node.name = "CameraViewBookmarks"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("view_bookmarks", node)
	return node

func _sync_context() -> void:
	if demo == null or demo.state == null:
		return
	var ctx := [demo.state.get_instance_id(), demo.state._wish_epoch]
	if ctx != _context:
		_context = ctx
		slots = [{}, {}, {}]
		_gliding = false

func save_slot(index: int) -> bool:
	_sync_context()
	if index < 0 or index >= slots.size():
		return false
	slots[index] = {
		"focus": demo.focus,
		"yaw": demo.yaw,
		"pitch": demo.pitch,
		"zoom": demo.zoom,
		"light_phase": demo.light_phase,
	}
	demo._message("已记住机位 %d · 按 Shift+%d 或在手记中随时回到这里" % [index + 1, index + 1])
	return true

func recall_slot(index: int) -> bool:
	_sync_context()
	if index < 0 or index >= slots.size() or slots[index].is_empty():
		demo._message("机位 %d 尚未记录 · 按 Alt+%d 记下当前视角" % [index + 1, index + 1])
		return false
	if demo.camera_rig.strolling:
		demo.camera_rig.toggle(demo)
	if demo.has_meta("scenic_city_tour") and bool(demo.get_meta("scenic_city_tour").active):
		demo.get_meta("scenic_city_tour").stop()
	_glide_start = {"focus": demo.focus, "yaw": demo.yaw, "pitch": demo.pitch, "zoom": demo.zoom}
	_glide_target = slots[index].duplicate()
	_glide_elapsed = 0.0
	_gliding = true
	demo._message("回到机位 %d" % (index + 1))
	return true

func has_slot(index: int) -> bool:
	_sync_context()
	return index >= 0 and index < slots.size() and not slots[index].is_empty()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if demo.get_viewport().gui_get_focus_owner() is LineEdit or demo.get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if demo.gallery.panel.visible or demo.guide.visible():
		return
	var slot_keys := [KEY_1, KEY_2, KEY_3]
	var idx := slot_keys.find(event.keycode)
	if idx < 0:
		return
	if event.alt_pressed and not event.ctrl_pressed and not event.shift_pressed:
		save_slot(idx)
		get_viewport().set_input_as_handled()
	elif event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
		recall_slot(idx)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_sync_context()
	if not _gliding:
		return
	if demo.orbiting or demo.panning or demo.camera_rig.strolling:
		_gliding = false
		return
	_glide_elapsed += delta
	var t := clampf(_glide_elapsed / 0.65, 0.0, 1.0)
	var ease_t := 1.0 - pow(1.0 - t, 3.0)
	demo.focus = _glide_start.focus.lerp(_glide_target.focus, ease_t)
	demo.yaw = lerp_angle(float(_glide_start.yaw), float(_glide_target.yaw), ease_t)
	demo.pitch = lerpf(float(_glide_start.pitch), float(_glide_target.pitch), ease_t)
	demo.zoom = lerpf(float(_glide_start.zoom), float(_glide_target.zoom), ease_t)
	demo._update_camera()
	if t >= 1.0:
		_gliding = false
