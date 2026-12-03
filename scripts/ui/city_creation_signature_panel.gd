extends RefCounted
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Copy = preload("res://scripts/ui/city_creation_copy.gd")
var demo: Node3D
var scrollbook
var panel: PanelContainer
var button: Button
var buttons: Dictionary = {}
var _button_primary: Dictionary = {}
var labels: Dictionary = {}
var actions: HBoxContainer
var placing: String = ""
var moving_id: String = ""
var preview_key: Array = []
var intro:Label

func setup(owner: Node3D, parent: Control) -> void:
	demo = owner
	_button_primary.clear()
	button = demo._button("地标名胜 · 免费营建", open_panel)
	button.name = "SignatureBuildings"
	button.tooltip_text = "达成城市与音乐里程碑后，可免费营建六座独占地标名胜（每座限一处，可随时移位或回收）"
	demo.gallery_button.get_parent().add_child(button)
	var column:VBoxContainer=preload("res://scripts/ui/city_creation_scroll_pages.gd").landmarks(self,parent)
	column.add_child(demo._label("地标名胜 · 每座限一处", 18))
	intro = demo._label("", 13)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.x = 0
	intro.add_theme_color_override("font_color", UI.MUTED)
	column.add_child(intro)
	for id: String in demo.state.Signatures.IDS:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.card(10))
		column.add_child(card)
		var card_col := VBoxContainer.new()
		card_col.add_theme_constant_override("separation", 6)
		card.add_child(card_col)
		preload("res://scripts/ui/city_creation_scroll_pages.gd").label(demo,card_col,demo.state.Signatures.NAMES[id],16)
		var sub_text: String = str(Copy.SIGNATURE_SUBTITLES.get(id, ""))
		if not sub_text.is_empty():
			var sub: Label = demo._label(sub_text, 12)
			sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub.custom_minimum_size.x = 0
			sub.add_theme_color_override("font_color", UI.MUTED)
			card_col.add_child(sub)
		var label: Label = demo._label("", 13)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 0
		card_col.add_child(label)
		labels[id] = label
		var place=preload("res://scripts/ui/city_creation_shape_button.gd").new();place.configure("landmark/"+id,"免费选址");place.custom_minimum_size=Vector2(220,88);place.pressed.connect(begin.bind(id,""))
		place.name = "PlaceSignature_" + id
		card_col.add_child(place)
		buttons[id] = place
	preload("res://scripts/ui/city_creation_ground_landmark_tool.gd").setup(demo,column)
	column.add_child(demo._button("回到街巷", func() -> void: panel.hide()))
	panel.hide()
	actions = HBoxContainer.new()
	actions.name = "SignatureActions"
	demo.place_name.get_parent().add_child(actions)
	actions.add_child(demo._button("移动地标", _move_selected))
	actions.add_child(demo._button("整体回收", func() -> void: demo._after_edit(demo.state.remove_house(demo.selected_house), "erase")))
	actions.hide()
	refresh()

func open_panel() -> void:
	if demo.edit_pending(): return
	demo._cancel_draft()
	scrollbook.show_page("landmarks")
	refresh()

func refresh() -> void:
	var free:bool=demo.state.CreationPolicy.is_free(demo.state)
	intro.text="六座地标名胜皆可自由选址（每座限一处），临水地标靠近河岸更佳。" if free else "里程碑达成即可免费选址落位，赋予全城持久声学与生活增益。"
	button.tooltip_text="六座地标可自由选址；每座限一处，可随时移位或回收。" if free else "达成城市与音乐里程碑后，可免费营建六座独占地标名胜（每座限一处，可随时移位或回收）"
	var placed := {}
	for house: Dictionary in demo.state.houses:
		if house.has("signature"): placed[str(house.signature)] = str(house.id)
	for id: String in buttons:
		var earned: bool = demo.state.Signatures.available(demo.state,id)
		var is_placed: bool = placed.has(id)
		buttons[id].disabled = not earned or is_placed
		buttons[id].caption = "已在河湾 · 可选中移动" if is_placed else "免费选址" if earned else "里程碑尚未达成";buttons[id].tooltip_text=demo.state.Signatures.NAMES[id]+" · "+buttons[id].caption;buttons[id].queue_redraw()
		var primary:bool=earned and not is_placed
		if _button_primary.get(id)!=primary:
			_button_primary[id]=primary
			if primary:
				UI.primary(buttons[id])
			else:
				for state_name: String in ["normal", "hover", "pressed", "disabled", "focus"]:
					buttons[id].add_theme_stylebox_override(state_name, UI.button(state_name, false))
				for color_key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
					buttons[id].add_theme_color_override(color_key, UI.INK)
				buttons[id].add_theme_color_override("font_disabled_color", Color("9b9f8c"))
		var goal:String=demo.state.Signatures.GOALS[id]
		if demo.state.Biomes.grants(demo.state.biome_seed,id):goal="地貌赠礼 · 可免费营建" if id==str(demo.state.Biomes.profile(demo.state.biome_seed).gift) else "林间秘境 · 已提前解锁"
		if free:goal="✦ 随时可自由选址（已留存纪念）" if id in demo.state.signature_unlocks else "✦ 随时可自由选址"
		labels[id].text = goal+("\n"+str(demo.state.Signatures.LOCAL_EFFECTS[id]) if demo.state.Signatures.LOCAL_EFFECTS.has(id) else "")
	var selected: Dictionary = demo.town._house_record(demo.selected_house)
	actions.visible = selected.has("signature")

func _move_selected() -> void:
	var house: Dictionary = demo.town._house_record(demo.selected_house)
	if house.has("signature"): begin(str(house.signature), str(house.id))

func begin(kind: String, moving: String = "") -> void:
	if demo.edit_pending() or not demo.state.Signatures.available(demo.state,kind): return
	demo.select_tool(4)
	panel.hide()
	demo.selected_house = ""
	demo.place_panel.hide()
	placing = kind
	moving_id = moving
	preview_key = []
	demo._message("点击空地" + ("移动" if not moving.is_empty() else "免费放置") + demo.state.Signatures.NAMES[kind] + " · Esc取消")
	demo.preview_key = ""

func cancel() -> void:
	panel.hide()
	placing = ""
	moving_id = ""
	preview_key = []

func hover(at: Vector2) -> void:
	var key: Array = [placing, moving_id, at, demo.state.revision]
	if key == preview_key: return
	preview_key = key
	var result: Dictionary = demo.state.preview_signature(placing, at, moving_id)
	demo.candidate = {"signature": placing, "position": at, "moving_id": moving_id, "valid": result.ok}
	demo.town.clear_preview()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.43, 0.72, 0.51, 0.28) if result.ok else Color(0.82, 0.33, 0.25, 0.35)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var y: float = demo.state.sample_house_base_y(at)
	for cell: Dictionary in demo.state.Signatures.cells(placing):
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.78, 1.68, 1.78)
		mesh.mesh = box
		mesh.material_override = material
		mesh.position = Vector3(at.x + int(cell.x) * 1.8, y + int(cell.level) * 1.7 + 0.84, at.y + int(cell.z) * 1.8)
		demo.town.preview.add_child(mesh)
	demo.hint.text = result.message + "\n点击确认 · Esc取消 · 每座地标可随时移动或回收。"

func commit() -> void:
	var candidate: Dictionary = demo.candidate.duplicate()
	if not candidate.get("valid", false): return
	var result: Dictionary = demo.state.place_signature(str(candidate.signature), candidate.position, str(candidate.moving_id))
	if result.ok:
		cancel()
		demo.selected_house = str(result.house_id)
		demo.place_panel.show()
	demo._after_edit(result, "terrace")
	refresh()
