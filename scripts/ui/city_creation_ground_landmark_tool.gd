extends Node
const Plan=preload("res://scripts/world/city_creation_placed_landmarks.gd")
const Legacy=preload("res://scripts/world/city_creation_legendary_wonder_plan.gd")
const UI=preload("res://scripts/ui/valley_ui_theme.gd")
var demo
var buttons:Dictionary={}
var status:Label
var selection:PanelContainer
var selection_title:Label
var selection_space:Label
var selected:=""
var placing:=""
var moving:=""
var yaw:=0.
var candidate:Dictionary={}
var preview:Node3D
var epoch:Array=[]
var preview_key:Array=[]
var impact_label:Label
static func setup(owner:Node3D,column:Control)->void:
	var node=load("res://scripts/ui/city_creation_ground_landmark_tool.gd").new();node.demo=owner;node.name="GroundLandmarkTool";owner.add_child(node);owner.set_meta("ground_landmark_tool",node);node.build(column)
func build(column:Control)->void:
	impact_label=demo._label("",13);impact_label.name="LandmarkPlantImpact";impact_label.mouse_filter=Control.MOUSE_FILTER_IGNORE;demo.ui_layer.add_child(impact_label);impact_label.hide()
	column.add_child(demo._label("传世蓝图 · 自由选址",18))
	status=demo._label("",13);status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(status)
	for id:String in Plan.SIZES:
		var button=preload("res://scripts/ui/city_creation_shape_button.gd").new();button.configure("landmark/"+id,Legacy.TITLES[id]);button.pressed.connect(begin.bind(id,""));button.name="PlaceGround_"+id;column.add_child(button);buttons[id]=button
	column.add_child(demo._button("显示／隐藏自动微景",toggle_automatic))
	column.add_child(demo._button("收起旧屋顶冠冕",retire_crowns))
	selection=PanelContainer.new();selection.name="GroundLandmarkActions";demo.ui_layer.get_child(0).add_child(selection)
	selection.theme=UI.make_theme();selection.add_theme_stylebox_override("panel",UI.floating_tray(14.0,12.0,16))
	selection.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT);selection.offset_left=-292;selection.offset_right=-16;selection.offset_top=84
	var actions:=VBoxContainer.new();actions.add_theme_constant_override("separation",6);selection.add_child(actions)
	selection_title=demo._label("",16);selection_title.add_theme_font_override("font",UI.title_font());selection_title.add_theme_color_override("font_color",UI.INK);actions.add_child(selection_title)
	var move_btn:Button=demo._button("移动传世地标",move_selected);actions.add_child(move_btn)
	var rotate_btn:Button=demo._button("旋转90°",rotate_selected);actions.add_child(rotate_btn)
	var focus_btn:Button=demo._button("✦ 居中细赏",focus_selected);UI.subtle(focus_btn);actions.add_child(focus_btn)
	var remove_btn:Button=demo._button("暂收地标（随时可再选址）",remove_selected);UI.subtle(remove_btn);remove_btn.add_theme_color_override("font_color",Color("#8f3f32"));actions.add_child(remove_btn)
	var back_btn:Button=demo._button("回到街巷",func():selected="";refresh());UI.subtle(back_btn);actions.add_child(back_btn)
	selection_space=demo._label("",12);selection_space.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;selection_space.add_theme_color_override("font_color",UI.MUTED);actions.add_child(selection_space)
	var ledger_btn:Button=demo._button("看城市总谱",func():selected="";refresh();demo.ledger.open_panel());UI.subtle(ledger_btn);actions.add_child(ledger_btn)
	selection.hide();refresh()
func _process(_delta:float)->void:
	var key:Array=[demo.state.get_instance_id(),demo.state.revision,Legacy.progress_key(demo.state)]
	if not selected.is_empty() and not demo.selected_house.is_empty():selected="";refresh()
	if key==epoch:return
	if not epoch.is_empty() and epoch[0]!=key[0]:selected="";cancel()
	epoch=key
	if not selected.is_empty() and Plan.row(demo.state,selected).is_empty():selected=""
	refresh()
func refresh()->void:
	var free:bool=demo.state.CreationPolicy.is_free(demo.state);var rights:=Plan.available_blueprints(demo.state.creative_settings,demo.state.harmony_journey)
	for id:String in buttons:
		var placed:bool=demo.state.placed_landmarks.any(func(row):return row.blueprint==id)
		buttons[id].disabled=not free or not rights.has(id) or placed
		buttons[id].caption=Legacy.TITLES[id]+(" · 已落位" if placed else " · 免费选址" if rights.has(id) else " · 尚未获得蓝图");buttons[id].tooltip_text=buttons[id].caption;buttons[id].queue_redraw()
	status.text="四类地标均可自由选址，每类限一处。Q/E旋转，点击空地放置，Esc取消；暂收后随时可再选址。" if free else "经典旧城保留屋顶原貌；在 F1 备份转为自由创作后即可自由选址，原有手札与收藏都会保留。"
	selection.visible=not selected.is_empty()
	if selection.visible:
		selection_title.text=Legacy.TITLES[Plan.row(demo.state,selected).blueprint]
		var sp_text:="独立地标 · 前阶接路即可纳入礼乐前场"
		if demo.state.CreationPolicy.is_free(demo.state):
			var report:Dictionary=demo.state.functional_zones()
			for sp:Dictionary in report.get("spaces",[]):
				if selected in sp.get("members",[]):
					sp_text=preload("res://scripts/ui/city_creation_space_description.gd").STAGES.get(str(sp.get("stage","")),"地标")+" · "+preload("res://scripts/ui/city_creation_space_description.gd").detail(sp,bool(report.get("network_ready",false)))
					break
		selection_space.text=sp_text
func toggle_automatic()->void:
	if demo.edit_pending():return
	var settings:Dictionary=demo.state.creative_settings
	if settings.is_empty():demo._message("经典旧城请先在F1备份转换");return
	var target:Dictionary=settings.presentation.duplicate();target.automatic_decoration=not target.automatic_decoration
	demo._after_edit(demo.state.CreationPolicy.set_preferences(demo.state,{"presentation":target}),"history")
func retire_crowns()->void:
	if demo.edit_pending() or not demo.state.CreationPolicy.is_free(demo.state):return
	var target:Dictionary=demo.state.creative_settings.presentation.duplicate();target.legacy_crowns=false
	demo._after_edit(demo.state.CreationPolicy.set_preferences(demo.state,{"presentation":target}),"history");refresh()
func begin(id:String,move:String="")->void:
	if demo.edit_pending():return
	demo.signatures.cancel();demo.select_tool(4);demo.selected_house="";demo.place_panel.hide();demo.signatures.panel.hide()
	placing=id;moving=move;selected="";yaw=float(Plan.row(demo.state,move).get("yaw",0.));preview_key.clear();refresh()
	demo._message(Legacy.TITLES[id]+" · 点击空地落位 · Q/E旋转 · Esc取消")
func cancel()->void:
	impact_label.hide()
	placing="";moving="";candidate.clear();preview_key.clear();demo.town.clear_preview()
	if is_instance_valid(preview):preview.queue_free()
	preview=null
func _position_impact_label()->void:
	var vp:Vector2=demo.get_viewport().get_visible_rect().size
	if vp.x<=0. or vp.y<=0.:impact_label.position=Vector2(24.,84.);return
	var sz:Vector2=impact_label.get_combined_minimum_size()
	var w:float=maxf(sz.x,220.);var h:float=maxf(sz.y,26.)
	var target:Vector2=demo.pointer+Vector2(18.,-h-14.)
	impact_label.position=Vector2(clampf(target.x,16.,maxf(16.,vp.x-w-16.)),clampf(target.y,76.,maxf(76.,vp.y-h-16.)))
func hover()->bool:
	if placing.is_empty():return false
	if demo.edit_pending():return true
	var at:Vector2=demo._ground_at(demo.pointer).snapped(Vector2.ONE*.1)
	var key:Array=[at,yaw,demo.state.revision]
	if key==preview_key:return true
	preview_key=key;candidate=Plan.preview(demo.state,placing,at,yaw,moving);demo.town.clear_preview()
	impact_label.text=str(candidate.message);impact_label.visible=not candidate.get("affected_plants",[]).is_empty()
	if impact_label.visible:_position_impact_label()
	if is_instance_valid(preview):preview.free()
	preview=Node3D.new();demo.add_child(preview);preview.position=Vector3(at.x,float(candidate.get("base_y",demo.state.ground_height(at))),at.y);preview.rotation.y=yaw
	var size:Vector2=Plan.SIZES[placing];var material:=StandardMaterial3D.new();material.albedo_color=Color(.48,.82,.62,.28) if candidate.ok else Color(.88,.32,.26,.36);material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var frame_mat:=StandardMaterial3D.new();frame_mat.albedo_color=Color("f5df9c") if candidate.ok else Color("f27362");frame_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;frame_mat.cull_mode=BaseMaterial3D.CULL_DISABLED;frame_mat.emission_enabled=true;frame_mat.emission=frame_mat.albedo_color;frame_mat.emission_energy_multiplier=.32
	var plinth:=MeshInstance3D.new();preview.add_child(plinth);var pbox:=BoxMesh.new();pbox.size=Vector3(size.x,.14,size.y+.54);plinth.mesh=pbox;plinth.material_override=material;plinth.position=Vector3(0,.07,.27);plinth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Illuminated golden plinth border + front-staircase directional chevron (+Z)
	var hx:=size.x*.5+.04;var hz:=(size.y+.54)*.5+.04;var cz:=.27
	for sx:float in [-1.,1.]:
		var bar:=MeshInstance3D.new();preview.add_child(bar);var b:=BoxMesh.new();b.size=Vector3(.05,.045,size.y+.62);bar.mesh=b;bar.material_override=frame_mat;bar.position=Vector3(sx*hx,.15,cz);bar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sz:float in [-1.,1.]:
		var bar2:=MeshInstance3D.new();preview.add_child(bar2);var b2:=BoxMesh.new();b2.size=Vector3(size.x+.08,.045,.05);bar2.mesh=b2;bar2.material_override=frame_mat;bar2.position=Vector3(0,.15,cz+sz*hz);bar2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var front_z:=cz+hz+.22
	var chev_st:=SurfaceTool.new();chev_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v:Vector3 in [Vector3(-.52,.10,front_z-.08),Vector3(0.,.10,front_z+.56),Vector3(.52,.10,front_z-.08)]:chev_st.add_vertex(v)
	var chev:=MeshInstance3D.new();preview.add_child(chev);chev.mesh=chev_st.commit();chev.material_override=frame_mat;chev.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for plant:Dictionary in demo.state.plants:
		if plant.id not in candidate.get("affected_plants",[]):continue
		var marker:=MeshInstance3D.new();preview.add_child(marker);var ring:=TorusMesh.new();ring.inner_radius=.27;ring.outer_radius=.34;ring.rings=16;ring.ring_segments=8;marker.mesh=ring;marker.material_override=material
		var p:=Vector2(plant.position[0],plant.position[1]);marker.global_position=Vector3(p.x,demo.state.ground_height(p)+.05,p.y)
	demo.hint.text=str(candidate.message)+"\nQ/E每次90° · 点击确认 · 右键/Esc取消";return true
func handle(event:InputEvent)->bool:
	if placing.is_empty() and not selected.is_empty() and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:selected="";refresh();return true
	if not placing.is_empty():
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_ESCAPE:cancel();return true
			if event.keycode in [KEY_Q,KEY_E]:yaw=wrapf(yaw+(-PI*.5 if event.keycode==KEY_Q else PI*.5),-PI,PI);preview_key.clear();hover();return true
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_RIGHT:cancel();return true
			if event.button_index==MOUSE_BUTTON_LEFT:
				if demo.get_viewport().gui_get_hovered_control()!=null:return false
				demo.pointer=event.position;preview_key.clear();hover()
				if candidate.get("ok",false):
					var result:=Plan.place(demo.state,placing,Plan.position(candidate.entity),yaw,moving)
					if result.ok:selected=str(result.landmark_id);cancel();demo._after_edit(result,"terrace");refresh()
				return true
		return false
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT or demo.edit_pending() or demo.get_viewport().gui_get_hovered_control()!=null:return false
	var hit:Dictionary=demo._ray_hit(event.position);var body:Object=hit.get("collider")
	if body==null or not body.has_meta("landmark_id"):return false
	demo.spatial_popover.close()
	selected=str(body.get_meta("landmark_id"));demo.selected_house="";demo.place_panel.hide();refresh()
	if demo.music!=null and demo.music.has_method("play_edit"):demo.music.play_edit("terrace")
	if demo.score_ribbon!=null and demo.score_ribbon.has_method("receive_juice"):demo.score_ribbon.receive_juice("landmark")
	return true
func focus_selected()->void:
	var item:=Plan.row(demo.state,selected)
	if item.is_empty():return
	var at:=Plan.position(item)
	var target:=Vector3(at.x,float(item.get("base_y",0.))+1.6,at.y)
	var tw:=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(demo,"focus",target,.65)
	tw.tween_property(demo,"zoom",11.5,.65)
	tw.tween_property(demo,"pitch",.44,.65)
	tw.tween_method(func(_v:float)->void: demo._update_camera(),0.,1.,.65)
	if demo.music!=null and demo.music.has_method("play_edit"):demo.music.play_edit("terrace")
func move_selected()->void:
	var item:=Plan.row(demo.state,selected)
	if not item.is_empty():begin(str(item.blueprint),selected)
func rotate_selected()->void:
	if demo.edit_pending():return
	var item:=Plan.row(demo.state,selected)
	if item.is_empty():return
	demo._after_edit(Plan.place(demo.state,item.blueprint,Plan.position(item),float(item.yaw)+PI*.5,selected),"terrace")
func remove_selected()->void:
	if demo.edit_pending():return
	var result:=Plan.remove(demo.state,selected)
	if result.ok:selected="";demo.place_panel.hide()
	demo._after_edit(result,"erase");refresh()
