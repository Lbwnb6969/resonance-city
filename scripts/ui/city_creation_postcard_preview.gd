extends PanelContainer
## Warm Atelier miniature keepsake preview that slides into the bottom-right corner
## right after F12 saves a postcard, turning file saving into a tactile keepsake moment.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var thumb: TextureRect
var caption: Label
var _timer := 0.0
var _tween: Tween

static func install(owner: Node3D, ui_root: Control) -> Node:
	var card = load("res://scripts/ui/city_creation_postcard_preview.gd").new()
	card.name = "PostcardKeepsakePreview"
	card.demo = owner
	ui_root.add_child(card)
	owner.set_meta("postcard_preview", card)
	return card

func _ready() -> void:
	z_index = 160
	add_theme_stylebox_override("panel", UI.panel(10.0))
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -268
	offset_right = -18
	offset_top = -250
	offset_bottom = -58
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	caption = Label.new()
	caption.text = "✦ 河湾明信片已珍藏"
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", UI.GREEN)
	head.add_child(caption)
	var close_btn := Button.new()
	close_btn.name = "DismissPostcardPreview"
	close_btn.text = "×"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(22, 22)
	close_btn.add_theme_font_size_override("font_size", 13)
	UI.subtle(close_btn)
	close_btn.pressed.connect(dismiss)
	head.add_child(close_btn)
	thumb = TextureRect.new()
	thumb.name = "PostcardThumbnail"
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size = Vector2(226, 138)
	col.add_child(thumb)
	hide()

func show_keepsake(img: Image, _path: String = "") -> void:
	if img == null or img.is_empty():
		return
	thumb.texture = ImageTexture.create_from_image(img)
	_timer = 5.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	scale = Vector2(0.92, 0.92)
	pivot_offset = Vector2(125.0, 96.0)
	show()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 1.0, 0.28)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.34)
	if demo != null and demo.music != null and demo.music.has_method("play_edit"):
		demo.music.play_edit("terrace")

func dismiss() -> void:
	_timer = 0.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	hide()

func _process(delta: float) -> void:
	if not visible or _timer <= 0.0:
		return
	_timer -= delta
	if _timer <= 0.0:
		dismiss()
	elif _timer < 0.7:
		modulate.a = clampf(_timer / 0.7, 0.0, 1.0)
