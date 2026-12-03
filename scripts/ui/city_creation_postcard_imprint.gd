extends Control
const PAPER = Color("f3ebd9")
const GOLD = Color("b18c49")
const INK = Color("46382a")
const MUTED = Color("7b6c58")
const Icons = preload("res://scripts/ui/city_creation_vector_icons.gd")
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")

var source: Texture2D
var info: Dictionary
var margin: int

func text(value: String, at: Vector2, width: float, points: int, color: Color = INK, serif: bool = false) -> void:
	var font: Font = UI.title_font() if serif else UI.body_font()
	if font == null:
		font = ThemeDB.fallback_font
	while font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > width and value.length() > 1:
		value = value.left(-2) + "…"
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, points, color)

func _draw_corner(p: Vector2, dx: float, dy: float) -> void:
	var len_c := 14.0
	draw_line(p, p + Vector2(dx * len_c, 0.0), GOLD, 1.8, true)
	draw_line(p, p + Vector2(0.0, dy * len_c), GOLD, 1.8, true)
	draw_circle(p + Vector2(dx * 4.5, dy * 4.5), 1.6, GOLD)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var parchment: Texture2D = ArtisanTextures.get_texture("parchment")
	if parchment != null:
		draw_texture_rect(parchment, Rect2(Vector2.ZERO, size), true, Color(1.0, 0.99, 0.96, 0.82))
	else:
		for i in range(int(size.x * size.y / 900.0)):
			var at := Vector2(fmod(i * 173.23, size.x), fmod(i * 97.31, size.y))
			draw_line(at, at + Vector2(2.4, 0.3), Color("d8c9a9", 0.22), 1.0)
	var raw := Rect2(Vector2.ONE * margin, Vector2(source.get_size()))
	draw_texture_rect(source, raw, false)
	draw_rect(raw.grow(5.0), Color("fff9e9"), false, 2.0)
	draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), Color(GOLD, 0.72), false, 1.0)
	var frame := raw.grow(8.0)
	_draw_corner(frame.position, 1.0, 1.0)
	_draw_corner(Vector2(frame.end.x, frame.position.y), -1.0, 1.0)
	_draw_corner(Vector2(frame.position.x, frame.end.y), 1.0, -1.0)
	_draw_corner(frame.end, -1.0, -1.0)

	var y := raw.end.y + 34.0
	var max_w := size.x - margin * 2.0 - 340.0
	text("共鸣之城 · " + str(info.get("title", "河湾留影")), Vector2(margin, y), max_w, 20, INK, true)
	var sub_parts := [str(info.get("date", "")), str(info.get("mood", "河湾留声"))]
	var suite := str(info.get("suite", ""))
	if not suite.is_empty():
		sub_parts.append("♪ " + suite)
	text(" · ".join(sub_parts), Vector2(margin, y + 27.0), max_w, 12, GOLD)
	var stats := str(info.get("stats", ""))
	if not stats.is_empty():
		text(stats, Vector2(margin, y + 50.0), max_w, 11, MUTED)

	var built_eras: Array = info.get("built_eras", [])
	var start: float = size.x - margin - maxf(64.0, float(built_eras.size()) * 62.0)
	for i in range(built_eras.size()):
		var era: String = str(built_eras[i])
		var c := Vector2(start + i * 62.0, y - 2.0)
		Icons.draw_icon(self, {"pastoral": "prototype/portico", "renaissance": "prototype/venetian_loggia", "clockwork": "clockmaker", "modern_eco": "vegetation"}.get(era, "prototype/portico"), c, 12.0, GOLD, GOLD)
		text({"pastoral": "田园", "renaissance": "连拱", "clockwork": "钟表", "modern_eco": "生态"}.get(era, "河湾"), c + Vector2(-14, 28), 42, 10, GOLD)
	var wonders: Array = info.get("wonders", [])
	for i in range(wonders.size()):
		var family: String = str(wonders[i])
		var c := Vector2(size.x - margin - 24.0 - i * 48.0, y + 56.0)
		draw_circle(c, 16.0, Color("8f4d35"))
		draw_arc(c, 13.0, 0, TAU, 32, Color("d9b975"), 1.0, true)
		Icons.draw_icon(self, {"riverbank": "water", "highland": "terrain", "courtyard": "district", "artisan": "workshop"}.get(family, "water"), c, 8.0, Color("f5dfab"), GOLD)
