extends PanelContainer
## Player-facing river-valley soundtrack control inside L (City Score).
## Prioritizes our 3 crafted spatial suites (初檐微风 / 星河桥影 / 河湾牧笛) plus verified sparse catalog.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Player = preload("res://scripts/audio/city_creation_game_music_player.gd")
const Sparse = preload("res://scripts/audio/city_creation_sparse_music_bundle.gd")
const Local = preload("res://scripts/audio/city_creation_local_music_candidate.gd")
const Affinity = preload("res://scripts/audio/city_creation_music_affinity.gd")
const Fit = preload("res://scripts/audio/city_creation_music_era_fit.gd")
const Scene = preload("res://scripts/audio/city_creation_music_scene.gd")
const Background = preload("res://scripts/audio/city_creation_background_candidate.gd")
const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
const CityStages = preload("res://scripts/world/city_creation_city_stages.gd")

const CRAFTED_CATALOG := "res://数据/音乐资产/游戏音乐包/20261121_crafted_suites/catalog.json"
const VOICE_ORDER := ["background", "body", "motion", "detail"]
const VOICE_LABELS := {"background": "底音", "body": "庭院暖声", "motion": "水岸流动", "detail": "百工点缀"}
const SUITE_META := [
	{"idx": 0, "label": "✦ 初檐微风", "cat": "pastoral", "featured": true, "tip": "古典田园 · 轻大提琴底音与稀疏竖琴拨弦（原创实采）"},
	{"idx": 16, "label": "❖ 暖炉面包", "cat": "pastoral", "featured": true, "tip": "午后烘焙 · 拨弦大提琴、毡琴与暖巷单簧管小圆舞曲（原创实采）"},
	{"idx": 20, "label": "✦ 雪霁暖窗", "cat": "pastoral", "featured": false, "tip": "晴雪暖居 · 暖窗毡琴、炉边大提琴与雪霁钟琴（原创实采）"},
	{"idx": 25, "label": "⛰ 雪岭牧歌", "cat": "pastoral", "featured": true, "tip": "阿尔卑斯双岸 · 开阔五度弦乐、木屋毡琴与晴岚牧笛（原创实采）"},
	{"idx": 26, "label": "❖ 枫谷秋语", "cat": "pastoral", "featured": true, "tip": "红叶溪谷 · 暖毡琴、红叶中提琴、落叶竖琴与秋巷单簧管（原创实采）"},
	{"idx": 13, "label": "◐ 暮檐金晖", "cat": "dusk", "featured": true, "tip": "黄昏小夜曲 · 大提琴、中提琴、独奏小提琴与竖琴（原创实采）"},
	{"idx": 17, "label": "☾ 月影水榭", "cat": "dusk", "featured": true, "tip": "五声水榭夜曲 · 竖琴、廊桥轻弦、清笛与波光幽磬（原创实采）"},
	{"idx": 27, "label": "✧ 星澜夜咏", "cat": "dusk", "featured": true, "tip": "星夜峡湾 · 丝绒大提琴、月色毡琴、水波竖琴与星澜钟琴（原创实采）"},
	{"idx": 21, "label": "♪ 古院丝竹", "cat": "dusk", "featured": false, "tip": "古院闲情 · 拨弦竖琴、廊下丝弦与庭院竹笛（原创实采）"},
	{"idx": 1, "label": "☾ 星河桥影", "cat": "dusk", "featured": true, "tip": "文艺暮夜 · 毡琴与暖弦大提琴小圆舞曲（原创实采）"},
	{"idx": 12, "label": "⚙ 铜钟工坊", "cat": "clockwork", "featured": true, "tip": "蒸汽日间 · 齿轮拨弦、中提琴、木琴与单簧铜铃（原创实采）"},
	{"idx": 22, "label": "⚙ 钟表集市", "cat": "clockwork", "featured": false, "tip": "蒸汽集市 · 轻快木琴、齿轮拨弦与街巷单簧管小步舞（原创实采）"},
	{"idx": 14, "label": "☾ 星港钟楼", "cat": "clockwork", "featured": false, "tip": "蒸汽星夜 · 弓拉颤音琴、大提琴与 6/8 夜港摇篮曲（原创实采）"},
	{"idx": 19, "label": "⚙ 星象穹顶", "cat": "clockwork", "featured": true, "tip": "蒸汽天文台 · 星穹毡琴、浑仪低弦与 6/8 静谧赋格（原创实采）"},
	{"idx": 15, "label": "✿ 夏至花苑", "cat": "eco", "featured": true, "tip": "现代生态 · 音乐会竖琴、中提琴、独奏小提琴与夏笛（原创实采）"},
	{"idx": 24, "label": "≈ 碧湾海风", "cat": "eco", "featured": true, "tip": "碧湾海岬 · 6/8 港湾竖琴、海风中提琴、晴波柔钟与晴海长笛（原创实采）"},
	{"idx": 23, "label": "◐ 晚风草坡", "cat": "eco", "featured": false, "tip": "夕照草坡 · 大提琴、中提琴、竖琴与余晖毡琴黄昏诗（原创实采）"},
	{"idx": 18, "label": "✿ 风铃小院", "cat": "eco", "featured": false, "tip": "晴空庭院 · 马林巴、花架拨弦、小提琴与檐角风铃（原创实采）"},
	{"idx": 2, "label": "⚙ 发条花房", "cat": "clockwork", "featured": false, "tip": "蒸汽花房 · 轻木琴与大提琴拨弦圆舞（原创实采）"},
	{"idx": 3, "label": "❀ 晴窗绿荫", "cat": "eco", "featured": false, "tip": "现代生态 · 绿荫竖琴、晴窗毡琴与柔笛（原创实采）"},
	{"idx": 6, "label": "☂ 雨巷茶烟", "cat": "dusk", "featured": false, "tip": "细雨暮巷 · 暖毡琴、茶馆竖琴与雨夜单簧管（原创实采）"},
	{"idx": 7, "label": "☀ 晨钟广场", "cat": "pastoral", "featured": false, "tip": "礼乐晨光 · 晨光竖琴、广场毡琴与钟楼柔钟（原创实采）"},
	{"idx": 8, "label": "❖ 秋林晚钟", "cat": "pastoral", "featured": false, "tip": "秋暮金风 · 金风竖琴、暖窗毡琴与秋叶木琴（原创实采）"},
	{"idx": 9, "label": "≈ 河畔船歌", "cat": "eco", "featured": false, "tip": "水畔扁舟 · 6/8 摇曳船歌竖琴与波光柔钟（原创实采）"},
	{"idx": 10, "label": "✿ 烟柳听溪", "cat": "pastoral", "featured": false, "tip": "晨雾莲池 · 烟柳竖琴、莲池拨弦与晨雾清笛（原创实采）"},
	{"idx": 11, "label": "✦ 灯市圆舞", "cat": "dusk", "featured": false, "tip": "放灯雅集 · 3/4 暖灯毡琴、木琴与夜街单簧管（原创实采）"},
	{"idx": 4, "label": "♪ 河湾牧笛", "cat": "eco", "featured": false, "tip": "原野清风 · 清风吉他与庭院钢琴（拆轨重编）"},
	{"idx": 5, "label": "♪ 林泉弦语", "cat": "eco", "featured": false, "tip": "亲水林泉 · 清泉拨弦与室内弦乐三重奏（拆轨重编）"},
]
const FILTER_TABS := [
	{"id": "featured", "label": "精选"},
	{"id": "pastoral", "label": "田园"},
	{"id": "dusk", "label": "暮夜"},
	{"id": "clockwork", "label": "蒸汽"},
	{"id": "eco", "label": "生态"},
]
const GAIN_PRESETS := [
	{"label": "轻柔", "scale": 0.62},
	{"label": "适中", "scale": 1.0},
	{"label": "饱满", "scale": 1.28},
]
const AMBIENCE_PRESETS := [
	{"label": "适中", "scale": 1.0},
	{"label": "充沛", "scale": 1.35},
	{"label": "轻柔", "scale": 0.52},
	{"label": "静音", "scale": 0.0},
]

var demo: Node3D
var title_label: Label
var status_label: Label
var play_btn: Button
var pause_btn: Button
var next_btn: Button
var stop_btn: Button
var gain_btn: Button
var auto_btn: Button
var ambience_btn: Button
var _gain_index := 1
var _ambience_index := 0
var auto_mood := false
var _mood_key: Array = []
var _mood_change_ms := 0
var crafted_row: GridContainer
var crafted_buttons: Array[Button] = []
var filter_buttons: Dictionary = {}
var _active_filter := "featured"
var meters_box: VBoxContainer
var meter_rows: Dictionary = {}
var _crafted_packs: Array = []
var _sparse_pool: Array = []
var _catalog_loaded := false
var _current_index := -1
var _request_serial := 0
var _pending := false
var _conductor: Node

static func ensure(demo_owner: Node3D, entries_parent: Node) -> Node:
	var existing: Node = entries_parent.get_node_or_null("PlayerSoundtrackBar")
	if existing != null:
		return existing
	var bar = load("res://scripts/ui/city_creation_soundtrack_bar.gd").new()
	bar.demo = demo_owner
	entries_parent.add_child(bar)
	entries_parent.move_child(bar, 0)
	demo_owner.set_meta("player_soundtrack_bar", bar)
	return bar

func _ready() -> void:
	name = "PlayerSoundtrackBar"
	add_theme_stylebox_override("panel", UI.card(10.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	title_label = Label.new()
	title_label.text = "♪ 河湾伴奏"
	UI.apply_title_font(title_label, 14)
	title_label.add_theme_color_override("font_color", UI.GREEN)
	col.add_child(title_label)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", UI.MUTED)
	status_label.text = "当前为自然风声与水声，点下方随时开启轻柔伴奏。"
	col.add_child(status_label)
	var filter_row := HBoxContainer.new()
	filter_row.name = "SuiteFilterTabs"
	filter_row.add_theme_constant_override("separation", 3)
	col.add_child(filter_row)
	for tab: Dictionary in FILTER_TABS:
		var fid := str(tab.id)
		var fbtn: Button = demo._button(str(tab.label), func() -> void: set_filter(fid))
		fbtn.name = "SuiteFilter_" + fid
		fbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fbtn.custom_minimum_size.y = 24
		fbtn.add_theme_font_size_override("font_size", 10)
		filter_row.add_child(fbtn)
		filter_buttons[fid] = fbtn
	crafted_row = GridContainer.new()
	crafted_row.name = "CraftedSuiteButtons"
	crafted_row.columns = 2
	crafted_row.add_theme_constant_override("h_separation", 5)
	crafted_row.add_theme_constant_override("v_separation", 4)
	col.add_child(crafted_row)
	for meta: Dictionary in SUITE_META:
		var cat_idx: int = int(meta.idx)
		var sbtn: Button = demo._button(str(meta.label), play_crafted.bind(cat_idx))
		sbtn.name = "CraftedSuite_" + str(cat_idx)
		sbtn.set_meta("suite_index", cat_idx)
		sbtn.set_meta("suite_cat", str(meta.cat))
		sbtn.set_meta("suite_featured", bool(meta.featured))
		sbtn.tooltip_text = str(meta.tip)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.add_theme_font_size_override("font_size", 11)
		UI.subtle(sbtn)
		crafted_row.add_child(sbtn)
		crafted_buttons.append(sbtn)
	_apply_filter_visibility()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	col.add_child(row)
	play_btn = demo._button("随城开启伴奏", start_era_music)
	play_btn.name = "SoundtrackPlay"
	play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_btn.add_theme_font_size_override("font_size", 12)
	UI.primary(play_btn)
	row.add_child(play_btn)
	pause_btn = demo._button("暂停", toggle_pause)
	pause_btn.name = "SoundtrackPause"
	pause_btn.add_theme_font_size_override("font_size", 12)
	UI.subtle(pause_btn)
	row.add_child(pause_btn)
	next_btn = demo._button("换一曲", next_track)
	next_btn.name = "SoundtrackNext"
	next_btn.add_theme_font_size_override("font_size", 12)
	UI.subtle(next_btn)
	row.add_child(next_btn)
	stop_btn = demo._button("留白", stop_music)
	stop_btn.name = "SoundtrackStop"
	stop_btn.add_theme_font_size_override("font_size", 12)
	UI.subtle(stop_btn)
	row.add_child(stop_btn)
	gain_btn = demo._button("音量·适中", cycle_gain)
	gain_btn.name = "SoundtrackGain"
	gain_btn.tooltip_text = "切换伴奏与自然风声的响度比例（轻柔 / 适中 / 饱满）"
	gain_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(gain_btn)
	row.add_child(gain_btn)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 5)
	col.add_child(row2)
	auto_btn = demo._button("随境换曲 · 关", toggle_auto_mood)
	auto_btn.name = "SoundtrackAutoMood"
	auto_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	auto_btn.tooltip_text = "开启后，切换晴雨秋冬或昼夕夜时自动为您轻换最合景的河湾乐章"
	auto_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(auto_btn)
	row2.add_child(auto_btn)
	ambience_btn = demo._button("自然声·适中", cycle_ambience_gain)
	ambience_btn.name = "SoundtrackAmbienceGain"
	ambience_btn.tooltip_text = "独立调节溪流、林风、鸟鸣与夜虫的自然声响度（适中 / 充沛 / 轻柔 / 静音）"
	ambience_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(ambience_btn)
	row2.add_child(ambience_btn)
	meters_box = VBoxContainer.new()
	meters_box.name = "SpatialVoiceMeters"
	meters_box.add_theme_constant_override("separation", 4)
	meters_box.hide()
	col.add_child(meters_box)
	var voice_hints := {
		"background": "基础伴奏 · 打开乐章即轻轻响起，随时陪伴营造",
		"body": "庭院暖声 · 让 3 座以上房屋彼此邻接围合出小院或窄巷即可渐次唤醒",
		"motion": "水岸流动 · 临河筑屋、跨水修桥或开凿池塘与台地即可渐次唤醒",
		"detail": "百工点缀 · 营造工坊/面包房前庭或放置传世地标即可渐次唤醒",
	}
	for id: String in VOICE_ORDER:
		var mrow := HBoxContainer.new()
		mrow.add_theme_constant_override("separation", 5)
		mrow.tooltip_text = str(voice_hints.get(id, ""))
		var lbl := Label.new()
		lbl.text = VOICE_LABELS[id]
		lbl.custom_minimum_size.x = 62
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", UI.MUTED)
		mrow.add_child(lbl)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.custom_minimum_size.y = 6
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.tooltip_text = str(voice_hints.get(id, ""))
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(UI.GREEN, 0.12)
		bg.set_corner_radius_all(3)
		var fill := StyleBoxFlat.new()
		fill.bg_color = UI.GREEN if id == "background" else UI.GOLD
		fill.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		mrow.add_child(bar)
		var tag := Label.new()
		tag.text = "轻奏" if id == "background" else "待唤醒"
		tag.custom_minimum_size.x = 38
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.add_theme_font_size_override("font_size", 10)
		tag.add_theme_color_override("font_color", UI.MUTED)
		mrow.add_child(tag)
		meters_box.add_child(mrow)
		meter_rows[id] = {"row": mrow, "label": lbl, "bar": bar, "tag": tag}

func _ensure_catalog() -> void:
	if _catalog_loaded:
		return
	_catalog_loaded = true
	if FileAccess.file_exists(CRAFTED_CATALOG):
		var cdata: Variant = JSON.parse_string(FileAccess.get_file_as_string(CRAFTED_CATALOG))
		if cdata is Dictionary and cdata.get("packs") is Array:
			for row: Variant in cdata.packs:
				if not row is Dictionary or row.get("kind") != "music":
					continue
				var mp := str(row.get("manifest", ""))
				if FileAccess.file_exists(mp) and FileAccess.get_sha256(mp) == str(row.get("manifest_sha256", "")):
					_crafted_packs.append(row)
					_sparse_pool.append(row)
	var pointer: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://数据/音乐资产/active_game_music.json"))
	if pointer is Dictionary:
		for row: Variant in Local.catalog(pointer.get("sparse_trial", {})):
			if not row is Dictionary or row.get("kind") != "music" or not row.get("automatic_candidate", true):
				continue
			if FileAccess.file_exists(str(row.get("manifest", ""))) and FileAccess.get_sha256(str(row.manifest)) == str(row.get("manifest_sha256", "")):
				_sparse_pool.append(row)

func play_crafted(suite_index: int) -> void:
	if demo.edit_pending() or demo.gallery.busy or demo.music._loading:
		return
	_ensure_catalog()
	if suite_index >= 0 and suite_index < _crafted_packs.size():
		auto_mood = false
		_sync_auto_btn()
		_play_index(suite_index)

func toggle_auto_mood() -> void:
	auto_mood = not auto_mood
	_sync_auto_btn()
	var fl: Node = demo.get_meta("festival_lanterns") if demo.has_meta("festival_lanterns") else null
	var cur_biome := str(demo.state.biome_seed.get("id", "")) if demo.state.biome_seed is Dictionary else ""
	_mood_key = [demo.state.get_instance_id(), str(demo.state.microclimate), int(demo.light_phase), fl != null and bool(fl.get("active")), AtmospherePresets.active_id(demo), cur_biome]
	_mood_change_ms = 0
	if auto_mood:
		var idx := _ideal_suite_index()
		if idx >= 0 and idx != _current_index:
			_play_index(idx)

func _sync_auto_btn() -> void:
	if auto_btn == null:
		return
	auto_btn.text = "随境换曲 · 开" if auto_mood else "随境换曲 · 关"
	if auto_mood:
		UI.primary(auto_btn)
	else:
		UI.subtle(auto_btn)

func set_filter(filter_id: String) -> void:
	_active_filter = filter_id
	_apply_filter_visibility()

func _apply_filter_visibility() -> void:
	for fid: String in filter_buttons:
		var fb: Button = filter_buttons[fid]
		if fid == _active_filter:
			UI.primary(fb)
		else:
			UI.subtle(fb)
	for btn: Button in crafted_buttons:
		var cat_idx := int(btn.get_meta("suite_index", 0))
		var exists := cat_idx < _crafted_packs.size() or not _catalog_loaded
		var cat := str(btn.get_meta("suite_cat", "pastoral"))
		var feat := bool(btn.get_meta("suite_featured", false))
		btn.visible = exists and (feat if _active_filter == "featured" else cat == _active_filter)

func short_suite_label(cat_idx: int) -> String:
	for meta: Dictionary in SUITE_META:
		if int(meta.idx) == cat_idx:
			return str(meta.label)
	return "河湾轻奏"

func suite_tooltip(cat_idx: int) -> String:
	for meta: Dictionary in SUITE_META:
		if int(meta.idx) == cat_idx:
			return str(meta.tip)
	return ""

static func match_atmosphere_suite(preset: String, era: String, scene: String, light_phase: int, has_water: bool, pack_count: int) -> int:
	match preset:
		"alpine_swiss":
			if era == "clockwork" and pack_count >= 23:
				return 22
			if era == "modern_eco" and pack_count >= 19:
				return 18
			if scene == "river" and has_water and pack_count >= 11:
				return 10
			if pack_count >= 21:
				return 20
			return 0
		"autumn_harvest":
			if era == "clockwork" and pack_count >= 13:
				return 12
			if light_phase == 1 and pack_count >= 24:
				return 23
			if pack_count >= 9:
				return 8
			return 0
		"deep_midnight":
			if era == "clockwork" and pack_count >= 15:
				return 14
			if pack_count >= 18:
				return 17
			return 1 if pack_count >= 2 else 0
		"warm_starlight":
			if era == "clockwork" and pack_count >= 20:
				return 19
			if pack_count >= 2:
				return 1
			return 0
	return -1

static func dominant_district_role(state: RefCounted, focus: Vector2 = Vector2.ZERO) -> String:
	if state == null or state.houses.is_empty():
		return ""
	var scores := {"bakery": 0.0, "clockwork": 0.0, "civic": 0.0, "waterfront": 0.0, "sylvan": 0.0, "courtyard": 0.0}
	var nearby_pos: Array[Vector2] = []
	for h: Dictionary in state.houses:
		var pos := Vector2(float(h.origin[0]), float(h.origin[1]))
		var dist := pos.distance_to(focus)
		var w := 1.0 if dist <= 22.0 else 0.35
		if dist <= 24.0:
			nearby_pos.append(pos)
		var role := str(h.get("role", "residential"))
		if role in ["bakery", "garden_cafe"]:
			scores.bakery += 1.6 * w
		elif role == "clockmaker":
			scores.clockwork += 1.8 * w
		elif role == "symphony_hall":
			scores.civic += 1.8 * w
		if state.water_clearance(pos) < 5.5:
			scores.waterfront += 0.9 * w
		if state.house_acoustic_style(h) == "sylvan":
			scores.sylvan += 1.4 * w
	var close_pairs := 0
	for i in range(nearby_pos.size()):
		for j in range(i + 1, nearby_pos.size()):
			if nearby_pos[i].distance_squared_to(nearby_pos[j]) <= 81.0:
				close_pairs += 1
	if nearby_pos.size() >= 3 and close_pairs >= 3:
		scores.courtyard += 1.1 + minf(2.5, float(close_pairs) * 0.25)
	if state.placed_landmarks.size() >= 2:
		scores.civic += 1.5
	var best_role := ""
	var best_score := 1.35
	for role_name: String in ["bakery", "clockwork", "sylvan", "courtyard", "waterfront", "civic"]:
		if float(scores[role_name]) > best_score:
			best_score = float(scores[role_name])
			best_role = role_name
	return best_role

static func resolve_ideal_suite(ctx: Dictionary) -> int:
	var pack_count := int(ctx.get("pack_count", 24))
	if pack_count <= 0:
		return -1
	if bool(ctx.get("festival_lanterns", false)) and pack_count >= 12:
		return 11
	var preset := str(ctx.get("preset", ""))
	var era := str(ctx.get("era", "pastoral"))
	var scene := str(ctx.get("scene", ""))
	var light_phase := int(ctx.get("light_phase", 0))
	var has_water := bool(ctx.get("has_water", false))
	var weather := str(ctx.get("weather", ""))
	var biome := str(ctx.get("biome", ""))
	var stage := clampi(int(ctx.get("stage", 1)), 1, 5)
	var houses := int(ctx.get("houses", 0))
	var landmarks := int(ctx.get("landmarks", 0))
	var dominant_role := str(ctx.get("dominant_role", ""))
	if not preset.is_empty():
		var matched := match_atmosphere_suite(preset, era, scene, light_phase, has_water, pack_count)
		if matched >= 0:
			return matched
	# Tiny towns (0-3 houses) in default atmosphere & sunny banks start with the gentlest dark-line suite.
	if preset.is_empty() and houses <= 3 and landmarks == 0 and biome in ["", "sunny_banks"] and light_phase == 0 and weather in ["", "spring_breeze"] and dominant_role.is_empty():
		return 0
	if weather == "sun_shower" and pack_count >= 7:
		return 6
	if weather == "autumn_gold" and pack_count >= 9:
		return 8
	if light_phase >= 2:
		if era == "clockwork" and landmarks >= 1 and pack_count >= 20:
			return 19
		if era == "clockwork" and pack_count >= 15:
			return 14
		if (weather == "starlight_fireflies" or biome == "starlight_nocturne") and pack_count >= 2:
			return 1
		if pack_count >= 18:
			return 17
		return 1 if pack_count >= 2 else 0
	if light_phase == 1:
		if (era == "modern_eco" or scene == "meadow" or biome == "autumn_gorge") and pack_count >= 24:
			return 23
		if dominant_role == "courtyard" and pack_count >= 22:
			return 21
		if biome == "starlight_nocturne" and pack_count >= 2:
			return 1
		if pack_count >= 14:
			return 13
		return 1 if pack_count >= 2 else 0
	if dominant_role == "bakery" and pack_count >= 17:
		return 16
	if dominant_role == "courtyard":
		if era == "modern_eco" and pack_count >= 19:
			return 18
		if pack_count >= 22:
			return 21
	if biome == "autumn_gorge":
		if pack_count >= 27:
			return 26
		if pack_count >= 9:
			return 8
	if (biome == "sylvan_sanctuary" or (dominant_role == "sylvan" and has_water and era != "clockwork")) and pack_count >= 6:
		return 5
	if biome == "twin_citadel" and pack_count >= 26:
		return 25
	if biome == "terraced_peaks" and pack_count >= 5:
		return 4
	if biome == "misty_archipelago" and pack_count >= 11:
		return 10
	if biome == "coastal_bay":
		if pack_count >= 25:
			return 24
		if pack_count >= 10:
			return 9
	if biome == "starlight_nocturne":
		if pack_count >= 28:
			return 27
		if pack_count >= 2:
			return 1
	if biome == "daily_resonance" and stage <= 2 and pack_count >= 5:
		return 4
	if era == "clockwork" or dominant_role == "clockwork":
		if stage >= 4 and pack_count >= 23:
			return 22
		if (stage <= 2 or dominant_role == "sylvan") and pack_count >= 3:
			return 2
		if pack_count >= 13:
			return 12
		return 2 if pack_count >= 3 else 0
	if (landmarks >= 2 or dominant_role == "civic" or (era == "pastoral" and stage >= 4)) and pack_count >= 8:
		return 7
	if has_water and weather == "spring_breeze" and pack_count >= 11:
		return 10
	if (scene == "river" or dominant_role == "waterfront") and pack_count >= 10:
		return 9
	if era == "modern_eco":
		if stage >= 3 and pack_count >= 16:
			return 15
		if pack_count >= 4:
			return 3
	if era == "renaissance" and pack_count >= 2:
		return 1
	return 0

func _ideal_suite_index() -> int:
	_ensure_catalog()
	if _crafted_packs.is_empty():
		return -1
	var lanterns: Node = demo.get_meta("festival_lanterns") if demo.has_meta("festival_lanterns") else null
	var aff := Affinity.new()
	aff.refresh(demo.state)
	var weights: Dictionary = aff.sample(demo.music._listener_focus, float(demo.music.acoustic.zoom)).weights
	var era: String = Fit.city_era(demo.state, weights)
	var scene: String = Scene.at(demo.state, demo.music._listener_focus, demo.music.acoustic.zoom)
	var net: RefCounted = demo.music.life_source._network if is_instance_valid(demo.music.life_source) else null
	var social: Dictionary = demo.state.get_meta("citizen_social_summary", {})
	var stage_rep := CityStages.evaluate_city(demo.state, net, social)
	var biome_id := str(demo.state.biome_seed.get("id", "")) if demo.state.biome_seed is Dictionary else ""
	return resolve_ideal_suite({
		"pack_count": _crafted_packs.size(),
		"festival_lanterns": lanterns != null and bool(lanterns.get("active")),
		"preset": AtmospherePresets.active_id(demo),
		"era": era,
		"scene": scene,
		"light_phase": int(demo.light_phase),
		"has_water": not demo.state.waters.is_empty(),
		"weather": str(demo.state.microclimate),
		"biome": biome_id,
		"stage": int(stage_rep.get("stage", 1)),
		"houses": demo.state.houses.size(),
		"landmarks": demo.state.placed_landmarks.size(),
		"dominant_role": dominant_district_role(demo.state, demo.music._listener_focus),
	})

func auto_start_gentle(gain_index: int = 0) -> bool:
	if demo == null or demo.music == null or demo.music.muted or demo.music._loading:
		return false
	if _pending or demo.edit_pending() or (demo.gallery != null and demo.gallery.busy):
		return false
	if is_instance_valid(_conductor) and bool(_conductor.active):
		return false
	_ensure_catalog()
	if _sparse_pool.is_empty():
		return false
	_gain_index = clampi(gain_index, 0, GAIN_PRESETS.size() - 1)
	if gain_btn != null:
		gain_btn.text = "音量·" + str(GAIN_PRESETS[_gain_index].label)
	start_era_music()
	return true

func start_era_music() -> void:
	if demo.edit_pending() or demo.gallery.busy or demo.music._loading:
		return
	_ensure_catalog()
	if _sparse_pool.is_empty():
		status_label.text = "未找到可用的稀疏伴奏包，保持自然风声。"
		return
	var ideal := _ideal_suite_index()
	if ideal >= 0:
		auto_mood = true
		_sync_auto_btn()
		var fl: Node = demo.get_meta("festival_lanterns") if demo.has_meta("festival_lanterns") else null
		_mood_key = [demo.state.get_instance_id(), str(demo.state.microclimate), int(demo.light_phase), fl != null and bool(fl.get("active")), AtmospherePresets.active_id(demo)]
		_mood_change_ms = 0
		_play_index(ideal)
		return
	var aff2 := Affinity.new()
	aff2.refresh(demo.state)
	var weights2: Dictionary = aff2.sample(demo.music._listener_focus, float(demo.music.acoustic.zoom)).weights
	var scene: String = Scene.at(demo.state, demo.music._listener_focus, demo.music.acoustic.zoom)
	var choice: Dictionary = Background.select(_sparse_pool, Fit.read(), Fit.city_era(demo.state, weights2), scene)
	_play_index(int(choice.get("index", 0)))

func next_track() -> void:
	if demo.edit_pending() or demo.gallery.busy or demo.music._loading:
		return
	_ensure_catalog()
	if _sparse_pool.is_empty():
		return
	_play_index((_current_index + 1) % _sparse_pool.size())

func _play_index(idx: int) -> void:
	if idx < 0 or idx >= _sparse_pool.size():
		return
	var row: Dictionary = _sparse_pool[idx]
	_current_index = idx
	if is_instance_valid(_conductor) and bool(_conductor.active) and not bool(_conductor.retired) and not bool(_conductor.cancelled) and bool(_conductor.player_soundtrack) and _conductor.valid_context():
		if _conductor.request_crossfade(str(row.manifest), str(row.manifest_sha256), 2.6):
			status_label.text = "正在轻换河湾乐章…"
			if demo != null and demo.ledger != null:
				demo.ledger._last_refresh = -500
			return
	var city_id: int = demo.state.get_instance_id()
	var epoch: int = demo.state._wish_epoch
	stop_music()
	var serial := _request_serial
	_pending = true
	status_label.text = "正在轻唤河湾乐声…"
	while demo.music.get_node_or_null("GameMusicPlayer") != null:
		await get_tree().process_frame
	if _request_serial != serial:
		return
	_pending = false
	if demo.state.get_instance_id() != city_id or demo.state._wish_epoch != epoch:
		return
	if demo.music.has_meta("game_music_error"):
		demo.music.remove_meta("game_music_error")
	var ticket: Dictionary = Player.request(demo.music, str(row.manifest), str(row.manifest_sha256))
	if not ticket.ok:
		status_label.text = "当前已有乐声播放中。"
		return
	_conductor = ticket.node
	_conductor.player_soundtrack = true
	_conductor.background_intent_trial = true
	_conductor.player_gain_scale = float(GAIN_PRESETS[_gain_index].scale)
	_conductor.set_meta("player_soundtrack", true)
	_conductor.set_meta("background_intent_trial", true)
	_conductor.set_meta("player_gain_scale", float(GAIN_PRESETS[_gain_index].scale))
	_conductor.sequence.configure(_conductor, _sparse_pool)
	demo.ledger._last_refresh = -500

func cycle_gain() -> void:
	_gain_index = (_gain_index + 1) % GAIN_PRESETS.size()
	var preset: Dictionary = GAIN_PRESETS[_gain_index]
	if gain_btn != null:
		gain_btn.text = "音量·" + str(preset.label)
	if is_instance_valid(_conductor):
		_conductor.player_gain_scale = float(preset.scale)
		_conductor.set_meta("player_gain_scale", float(preset.scale))

func cycle_ambience_gain() -> void:
	_ambience_index = (_ambience_index + 1) % AMBIENCE_PRESETS.size()
	var preset: Dictionary = AMBIENCE_PRESETS[_ambience_index]
	if ambience_btn != null:
		ambience_btn.text = "自然声·" + str(preset.label)
	if demo != null and demo.ambience != null and demo.ambience.has_method("set_user_scale"):
		demo.ambience.set_user_scale(float(preset.scale))

func ambience_label() -> String:
	return "自然声·" + str(AMBIENCE_PRESETS[_ambience_index].label)

func toggle_pause() -> void:
	if is_instance_valid(_conductor):
		_conductor.set_paused(not _conductor.paused)

func stop_music() -> void:
	_request_serial += 1
	_pending = false
	if is_instance_valid(_conductor):
		_conductor.stop()
	_conductor = null
	if demo != null and demo.ledger != null:
		demo.ledger._last_refresh = -500

func _display_name(raw: String) -> String:
	var clean := raw.get_basename().replace("背景分层候选", "轻伴奏").replace("分层候选", "伴奏").replace("背景候选", "轻伴奏").replace("候选", "").strip_edges()
	return clean if not clean.is_empty() else "河湾轻奏"

func _layer_label(manifest: Dictionary, id: String) -> String:
	for row: Variant in manifest.get("layers", []):
		if row is Dictionary and str(row.get("id", "")) == id:
			var lbl := str(row.get("label", ""))
			if not lbl.is_empty():
				return lbl
	return str(VOICE_LABELS.get(id, id))

func _process(_delta: float) -> void:
	if demo == null:
		return
	# Auto-mood follow runs even when L drawer is closed: reacts to weather, light phase,
	# Festival Lanterns (G), and seamlessly resumes on a newly loaded save!
	if auto_mood and not _pending and not demo.edit_pending() and (demo.gallery == null or not demo.gallery.busy):
		var fl: Node = demo.get_meta("festival_lanterns") if demo.has_meta("festival_lanterns") else null
		var lanterns_on: bool = fl != null and bool(fl.get("active"))
		var cur_city_id: int = demo.state.get_instance_id()
		var cur_biome := str(demo.state.biome_seed.get("id", "")) if demo.state.biome_seed is Dictionary else ""
		var cur_mood := [cur_city_id, str(demo.state.microclimate), int(demo.light_phase), lanterns_on, AtmospherePresets.active_id(demo), cur_biome]
		var conductor_live := is_instance_valid(_conductor) and bool(_conductor.active)
		if not conductor_live and not _mood_key.is_empty() and int(_mood_key[0]) != cur_city_id:
			_mood_key = cur_mood
			_mood_change_ms = Time.get_ticks_msec()
		elif conductor_live and not bool(_conductor.paused):
			if cur_mood != _mood_key:
				_mood_key = cur_mood
				_mood_change_ms = Time.get_ticks_msec()
		if _mood_change_ms > 0 and Time.get_ticks_msec() - _mood_change_ms >= 850:
			_mood_change_ms = 0
			var ideal := _ideal_suite_index()
			if ideal >= 0 and (not conductor_live or ideal != _current_index):
				_play_index(ideal)
	var free: bool = demo.state.CreationPolicy.is_free(demo.state)
	visible = free and not demo.has_meta("music_trial")
	if not visible or not is_visible_in_tree():
		return
	var active_node: Node = demo.music.get_node_or_null("GameMusicPlayer")
	if active_node != null and is_instance_valid(active_node) and active_node.get_meta("player_soundtrack", false):
		_conductor = active_node
	var alive: bool = is_instance_valid(_conductor)
	var playing: bool = alive and bool(_conductor.active)
	play_btn.visible = not alive and not _pending
	pause_btn.visible = alive
	next_btn.visible = alive
	stop_btn.visible = alive or _pending
	pause_btn.text = "继续" if alive and bool(_conductor.paused) else "暂停"
	var cur_src := str(_conductor.prepared.manifest.get("source_id", "")) if playing else ""
	for i in range(crafted_buttons.size()):
		var cat_idx := int(crafted_buttons[i].get_meta("suite_index", i))
		var exists := cat_idx < _crafted_packs.size() or not _catalog_loaded
		var cat := str(crafted_buttons[i].get_meta("suite_cat", "pastoral"))
		var feat := bool(crafted_buttons[i].get_meta("suite_featured", false))
		var active_suite := cat_idx < _crafted_packs.size() and str(_crafted_packs[cat_idx].get("source_id", "")) == cur_src
		crafted_buttons[i].visible = exists and (active_suite or (feat if _active_filter == "featured" else cat == _active_filter))
		if active_suite:
			UI.primary(crafted_buttons[i])
		else:
			UI.subtle(crafted_buttons[i])
	if _pending:
		status_label.text = "正在轻唤河湾乐声…"
		meters_box.hide()
	elif playing:
		var track_name := _display_name(str(_conductor.prepared.manifest.get("name", "河湾轻奏")))
		if _conductor.sequence.breathing:
			status_label.text = "曲尾留白 · 溪风轻拂（上一曲：%s）" % track_name
			meters_box.hide()
		else:
			var state_tag := "已暂停" if bool(_conductor.paused) else "已静音" if demo.music.muted else "正在轻奏"
			status_label.text = "%s · 《%s》" % [state_tag, track_name]
			var ids: Array = _conductor.prepared.ids
			meters_box.visible = ids.size() > 0
			for id: String in VOICE_ORDER:
				var entry: Dictionary = meter_rows[id]
				var present := id in ids
				entry.row.visible = present
				if present:
					entry.label.text = _layer_label(_conductor.prepared.manifest, id)
					var val := float(_conductor.values.get(id, 0.0))
					var shown := 0.0 if (bool(_conductor.paused) or demo.music.muted) else val
					entry.bar.value = shown
					var tag: Label = entry.get("tag")
					if tag != null:
						if bool(_conductor.paused) or demo.music.muted:
							tag.text = "静音" if demo.music.muted else "暂停"
							tag.add_theme_color_override("font_color", UI.MUTED)
						elif shown >= 0.06:
							tag.text = "共鸣" if id != "background" else "轻奏"
							tag.add_theme_color_override("font_color", UI.GREEN if id == "background" else UI.GOLD)
						else:
							tag.text = "待唤醒"
							tag.add_theme_color_override("font_color", UI.MUTED)
					entry.label.add_theme_color_override("font_color", UI.INK if shown >= 0.06 else UI.MUTED)
	else:
		status_label.text = "当前为自然风声与水声，点上方曲名或下方开启河湾轻伴奏。"
		meters_box.hide()
