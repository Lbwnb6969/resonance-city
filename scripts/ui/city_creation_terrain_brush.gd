extends RefCounted
## One terrain gesture stays a preview until its actual mouse release.
## Driven directly by ToolOptionsStore (zero hidden TerrainOptions panel).
const MODES := ["raise", "lower", "reset", "plateau", "smooth"]
const RADII := [2.0, 3.5, 5.0]
const POINT_SPACING := 0.35
const STRENGTH := 0.65
var demo: Node3D
var mode := "raise"
var radius := 3.5
var drawing := false
var points: Array[Vector2] = []
var draft_mode := "raise"
var draft_radius := 3.5
var draft_strength := STRENGTH
var draft_passes := 1
var draft_natural := false
var height_controls: VBoxContainer
var target_picker: SpinBox
var sample_picker: CheckBox
var status: Label
var draft_target := 1.2
var target_plan: Dictionary = {}


func setup(owner: Node3D, _parent: Control = null) -> void:
	demo = owner
	height_controls = VBoxContainer.new()
	height_controls.name = "TargetHeightOptions"
	height_controls.add_child(demo._label("台地绝对高度（米）", 14))
	target_picker = SpinBox.new()
	target_picker.name = "TerrainTargetHeight"
	target_picker.min_value = -0.5
	target_picker.max_value = 3.5
	target_picker.step = 0.05
	target_picker.value = 1.2
	target_picker.tooltip_text = "固定世界高度，0米为河湾坐标基准；不是每次增加这个高度"
	target_picker.get_line_edit().text_submitted.connect(func(_text): target_picker.get_line_edit().release_focus())
	target_picker.value_changed.connect(func(_v): demo._cancel_draft())
	height_controls.add_child(target_picker)
	sample_picker = CheckBox.new()
	sample_picker.name = "SampleTerrainHeight"
	sample_picker.text = "改用起笔处地面高度"
	sample_picker.focus_mode = Control.FOCUS_NONE
	sample_picker.toggled.connect(func(enabled): target_picker.editable = not enabled; demo._cancel_draft())
	height_controls.add_child(sample_picker)
	status = demo._label("", 13)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 250
	height_controls.add_child(status)
	height_controls.hide()


func apply_mode_index(index: int) -> void:
	demo._cancel_draft()
	mode = MODES[clampi(index, 0, MODES.size() - 1)]
	if demo.tool_options != null:
		demo.tool_options.set_disabled("NaturalContour", mode in ["reset", "smooth"])
	if height_controls != null:
		height_controls.visible = mode == "plateau"
	if mode == "plateau":
		radius = 3.5
		if demo.tool_options != null:
			demo.tool_options.select("TerrainRadius", 1, false)


func apply_radius_index(index: int) -> void:
	demo._cancel_draft()
	radius = RADII[clampi(index, 0, RADII.size() - 1)]


func select(_active: bool) -> void:
	pass


func _natural_enabled() -> bool:
	return demo.tool_options.is_pressed("NaturalContour") if demo.tool_options != null else true


func _can_target() -> bool:
	if demo.get_meta("terrain_policy_preview", false): return false
	if not preload("res://scripts/ui/city_creation_pending_guard.gd").can_use_terrain_brush(demo): return false
	if demo.gallery != null and (demo.gallery.busy or demo.gallery.panel.visible): return false
	var viewport := demo.get_viewport()
	var focus: Control = viewport.gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return false
	return viewport.gui_get_hovered_control() == null


func begin(shift_pressed: bool) -> void:
	if not _can_target(): return
	drawing = true
	draft_mode = "lower" if shift_pressed else mode
	draft_strength = STRENGTH
	draft_passes = 1
	draft_radius = radius
	draft_natural = _natural_enabled() and draft_mode in ["raise", "lower", "plateau"]
	draft_target = demo.state.ground_height(demo._ground_at(demo.pointer)) if sample_picker.button_pressed else target_picker.value
	points.clear()
	append_point()


func append_point() -> void:
	if not drawing: return
	if not _can_target():
		demo.town.clear_preview()
		demo.preview_key = ""
		return
	var at: Vector2 = demo._ground_at(demo.pointer)
	if points.is_empty() or points[-1].distance_to(at) >= POINT_SPACING: points.append(at)
	_preview(points, draft_radius, draft_mode, draft_natural)


func hover() -> void:
	if demo.get_meta("terrain_policy_preview", false): return
	if not _can_target():
		demo.town.clear_preview()
		demo.preview_key = ""
		return
	var at: Vector2 = demo._ground_at(demo.pointer).snapped(Vector2.ONE * 0.15)
	var single: Array[Vector2] = [at]
	var hover_mode := "lower" if demo.removal_shift or Input.is_key_pressed(KEY_SHIFT) else mode
	_preview(single, radius, hover_mode, _natural_enabled() and hover_mode in ["raise", "lower", "plateau"])


func _preview(stroke: Array[Vector2], brush_radius: float, brush_mode: String, natural: bool = false) -> void:
	var target: float = draft_target if drawing else demo.state.ground_height(stroke[0]) if sample_picker.button_pressed else target_picker.value
	var key := str(["terrain", stroke, brush_radius, brush_mode, natural, target, demo.state.revision])
	if demo.preview_key == key: return
	demo.preview_key = key
	target_plan = demo.state.plan_terrain_target(stroke, brush_radius, target, natural) if brush_mode == "plateau" else demo.state.plan_terrain_smooth(stroke, brush_radius) if brush_mode == "smooth" else {}
	status.text = str(target_plan.get("message", ""))
	demo.town.show_terrain_brush(stroke, brush_radius, brush_mode, natural, target_plan)


func finish() -> void:
	if not drawing: return
	if not _can_target():
		demo._cancel_draft()
		return
	append_point()
	var stroke: Array[Vector2] = points.duplicate()
	var stroke_mode := draft_mode
	var stroke_radius := draft_radius
	var stroke_strength := draft_strength
	var stroke_passes := draft_passes
	var stroke_natural := draft_natural
	var planned := target_plan
	cancel()
	demo.preview_key = ""
	demo.town.clear_preview()
	if not stroke.is_empty():
		var result: Dictionary = await preload("res://scripts/ui/city_creation_terrain_target_commit.gd").apply(demo, planned) if stroke_mode in ["plateau", "smooth"] else demo.state.add_terrain_stroke(stroke, stroke_mode, stroke_radius, stroke_strength, stroke_passes, stroke_natural)
		demo._after_edit(result, "terrain")


func cancel() -> void:
	if demo.has_meta("terrain_policy_ui"): demo.get_meta("terrain_policy_ui").cancel()
	drawing = false
	points.clear()
	target_plan = {}
	if status != null: status.text = ""
