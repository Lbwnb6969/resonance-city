extends Node
## Three authoring modes share the exact State preview/commit pipeline.
const Geometry=preload("res://scripts/world/city_creation_road_curve_geometry.gd")
const Guide=preload("res://scripts/visual/city_creation_road_anchor_guide.gd")
const Ruler=preload("res://scripts/world/city_creation_road_ruler.gd")
const CenterArc=preload("res://scripts/world/city_creation_road_center_arc.gd")
const Endpoints=preload("res://scripts/world/city_creation_road_endpoint_plan.gd")
var demo
var guide:=Guide.new()
var mode:=0
var effective:=0
var phase:=""
var pressed:=false
var dragged:=false
var start:=Vector2.ZERO
var control:=Vector2.INF
var tail:=Vector2.ZERO
var raw:Array[Vector2]=[]
var locks:Array[Vector2]=[]
var alt:=false
var signature:Array=[]
var valid:Dictionary={}
var reference:Dictionary={}
var ruler:Dictionary={}
var arc_turn:=0.
var reference_revision:=-1
var _last_preview_msec:=0
var closure:Dictionary={}
var closure_audio=preload("res://scripts/audio/city_creation_road_closure_audio.gd").new()
var trim=preload("res://scripts/ui/city_creation_road_trim_tool.gd").new()
var pending_roads=preload("res://scripts/visual/city_creation_pending_roads.gd").new()
func setup(owner)->void:
	demo=owner;closure_audio.demo=owner;name="RoadTool";demo.add_child(self);demo.set_meta("road_tool",self);guide.setup(demo)
	preload("res://scripts/ui/city_creation_shallow_stair_control.gd").new().setup(demo)
	preload("res://scripts/ui/city_creation_water_ghat_control.gd").new().setup(demo)
	preload("res://scripts/ui/city_creation_roundabout_width.gd").new().setup(demo)
	preload("res://scripts/ui/city_creation_plaza_control.gd").new().setup(demo)
	trim.setup(owner)
func active()->bool:return not phase.is_empty()
func blocked()->bool:
	return demo.camera_rig.strolling or demo.gallery.busy or demo.gallery.panel.visible or demo.guide.visible() or demo.ledger.visible() or demo.journal.panel.visible or demo.strum_hold.active()
func set_mode(value:int)->void:
	demo._cancel_draft();mode=value;demo.road_straight=mode==1
	if demo.tool_options!=null:demo.tool_options.select("RoadMode",mode,false)
	demo.tactile_dock.refresh()
func reset()->void:
	trim.cancel()
	phase="";pressed=false;dragged=false;raw.clear();locks.clear();control=Vector2.INF;arc_turn=0.;signature.clear();valid.clear();reference.clear();ruler.clear();guide.clear()
	closure.clear();closure_audio.mark="";show_mode()
func show_mode()->void:
	if demo.tool_options!=null:demo.tool_options.select("RoadMode",effective if active() else mode,false)
	demo.tactile_dock._sync()
func input(event:InputEvent)->bool:
	if trim.input(event):return true
	if active() and (demo.tool!=2 or blocked()):demo._cancel_draft()
	if demo.tool!=2 or blocked():return false
	if event is InputEventWithModifiers:alt=event.alt_pressed
	if event is InputEventKey and event.pressed and not event.echo:
		if event.ctrl_pressed or event.meta_pressed:return false
		var focus:Control=demo.get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:return false
		if event.keycode in [KEY_BRACKETLEFT,KEY_BRACKETRIGHT] and demo.tactile_dock.road_palette!=null and demo.tactile_dock.road_palette.opened.is_empty():
			demo.tactile_dock.road_palette.step(1 if event.keycode==KEY_BRACKETRIGHT else -1);return true
		if event.keycode==KEY_R:set_mode((mode + 1) % 3);return true
		if event.keycode==KEY_TAB and active() and not pressed:
			effective=1 if effective==2 else 2;phase="end" if effective==1 or control.is_finite() else "control";signature.clear();show_mode();update(true);return true
		if event.keycode==KEY_ESCAPE and active():demo._cancel_draft();return true
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and active():
		demo.pointer=event.position;release();return true
	return false
func unhandled(event:InputEvent)->bool:
	if demo.get_meta("roundabout_width_control").unhandled(event):return true
	if trim.unhandled(event):return true
	if demo.tool!=2 or blocked():return false
	if event is InputEventMouseMotion:
		if active():
			demo.pointer=event.position;alt=event.alt_pressed
			# Keep every accepted stroke sample; rebuild its surface once per frame.
			# Release/locks still force the final exact preview before committing.
			if pressed:
				var point:Vector2=demo._road_pointer_at()
				if point.distance_to(start)>=.8:dragged=true
				if effective==0 and raw[-1].distance_to(point)>=.15:raw.append(point)
			return true
		return false
	if not event is InputEventMouseButton or not event.pressed:return false
	demo.pointer=event.position;alt=event.alt_pressed
	if event.button_index==MOUSE_BUTTON_RIGHT and active():
		if pressed and dragged and effective==1:lock()
		else:demo._cancel_draft()
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT:return false
	if event.shift_pressed or demo.road_roundabout:
		if active():demo._cancel_draft()
		return false
	var point:Vector2=demo._road_pointer_at()
	if not active():
		reference=Ruler.road_reference(demo.state,point);reference_revision=demo.state.revision
		point=Endpoints.start(demo.state,point,not alt,demo._selected_road_width())
		reference=Ruler.road_reference(demo.state,point)
		start=point;tail=point;control=Vector2.INF;raw.assign([point]);locks.assign([point]);pressed=true;dragged=false
		effective=1 if mode==0 and alt else mode;phase="control" if effective==2 else "pressed";demo.road_drawing=true;demo.road_draft_straight=effective==1;demo.road_locked_segments=0
		update(true)
	elif phase=="control":
		if point.distance_to(start)<.25:demo._message("圆心与起点至少相隔0.25米");return true
		control=point;arc_turn=0.;phase="end";signature.clear();update(true)
	elif phase=="end":update(true);finish()
	return true
func release()->void:
	update();pressed=false
	if effective!=2 and dragged:finish();return
	if phase=="pressed":
		effective=1;phase="end";signature.clear();show_mode();update(true)
func update(_force:bool=false)->void:
	if not active():return
	if blocked() or demo.tool!=2:demo._cancel_draft();return
	var now_ms := Time.get_ticks_msec()
	if not _force and now_ms - _last_preview_msec < 28:
		return
	var point:Vector2=demo._road_pointer_at();tail=point
	if pressed and point.distance_to(start)>=.8:dragged=true
	var precise:=effective==2 or effective==1 and not pressed and not dragged
	var sig_pt: Vector2 = point if _force else point.snapped(Vector2.ONE * 0.06)
	var key:=[sig_pt,phase,effective,alt,demo.state.revision,demo.zoom,demo._selected_road_width(),demo.road_style,preload("res://scripts/world/city_creation_road_decoration.gd").selected(demo),precise,locks.size(),control,raw.size()]
	if signature==key and not _force:return
	_last_preview_msec = now_ms
	signature=key
	if reference_revision!=demo.state.revision:reference=Ruler.road_reference(demo.state,start);reference_revision=demo.state.revision
	ruler=Ruler.plan(start,Vector2.INF,point,reference,not alt) if precise and effective!=2 else {}
	var path:Array[Vector2]=[]
	if effective==0:
		if raw[-1].distance_to(point)>=.15:raw.append(point)
		var points:Array[Vector2]=raw.duplicate()
		if points[-1]!=point:points.append(point)
		path=Geometry.freehand(points);demo.road_points=points
	elif effective==1:
		path=locks.duplicate();path.append(point)
		if not pressed and not dragged:path=Geometry.straight(start,point)
		path=Geometry.Stroke.polyline_points(path);demo.road_points=locks.duplicate();demo.road_points.append(point)
	else:
		ruler=CenterArc.plan(demo.state,start,control,point,arc_turn,not alt,demo._selected_road_width(),demo.road_style,preload("res://scripts/world/city_creation_road_decoration.gd").selected(demo));arc_turn=float(ruler.turn)
		path.assign(ruler.points)
		demo.road_points=path.duplicate()
	# Motion can append many raw points before the next preview, including a
	# return to the same pointer. Cache the final count after our own append.
	signature[-1]=raw.size()
	if precise:path.assign(ruler.points)
	var planned:Dictionary=ruler if effective==2 else Endpoints.plan(demo.state,path,point,control,effective,locks if effective==1 and dragged else [],not alt,demo._selected_road_width(),demo.road_style,preload("res://scripts/world/city_creation_road_decoration.gd").selected(demo))
	closure=planned.closure;valid=planned.valid
	if not closure.is_empty() and effective!=2:
		ruler=Ruler.plan(start,planned.control if effective==2 else Vector2.INF,planned.points[-1],reference,false)
		ruler.closure=closure;ruler.label=str(planned.label)+("\n"+str(ruler.label) if not str(ruler.label).is_empty() else "")
		if planned.has("shape"):
			for field:String in ["circle","radius","center","points","turn"]:
				if planned.shape.has(field):ruler[field]=planned.shape[field]
			var intersection:="θ %.1f°\n"%ruler.intersection.degrees if ruler.has("intersection") else ""
			ruler.label=str(planned.label)+"\n"+intersection+str(planned.shape.label)
	demo.road_draft_straight=effective==1
	if effective==2 and phase=="control" and not control.is_finite() and ruler.has("preview_line") and (ruler.preview_line as Array).size()>=2:
		demo.road_preview.assign(ruler.preview_line)
		demo.town.preview_road(demo.road_preview,true,float(valid.width),false,str(valid.style))
	else:
		demo.road_preview.assign(valid.points)
		demo.town.preview_road(demo.road_preview,bool(valid.ok),float(valid.width),bool(valid.get("bridge",false)),str(valid.style))
	if effective==1:demo.town.preview_road_measure(demo.road_preview,demo.road_locked_segments)
	demo.chemistry_brush.road(demo.road_preview,float(valid.width),str(valid.style),bool(valid.ok))
	var anchors:Array[Vector2]=[demo.road_preview[0] if not demo.road_preview.is_empty() else start]
	if effective==1 and dragged:anchors=locks.duplicate()
	if effective==2 and control.is_finite():anchors.append(ruler.get("control",control))
	var tip:Vector2=demo.road_preview[-1] if not demo.road_preview.is_empty() else point
	var span_m:=0.
	for i in range(demo.road_preview.size()-1):span_m+=demo.road_preview[i].distance_to(demo.road_preview[i+1])
	var len_tag:="%.1f米 · "%span_m if span_m>=1.0 else ""
	var text:=len_tag+(hint() if valid.ok or path.size()<2 else str(valid.message))
	if valid.ok and bool(valid.get("bridge",false)):text="✦ 跨水成桥 · "+text
	if valid.get("upgraded",false) or valid.get("no_op",false):text=str(valid.message)
	guide.compass=ruler
	if valid.ok:closure_audio.tick(ruler,tip)
	guide.draw(anchors,tip,text)
	if demo.tool_options!=null:demo.tool_options.set_status("road",hint())
func hint()->String:
	if not active():return "R 切换随手画、直路、曲路 · 拖画或点击定点"
	if effective==0:return "拖动即铺路 · 松开完成整笔 · Esc 取消"
	if phase=="control":return "移动预览第1→2点直线 · 点第二下定圆心再扫圆弧 · Tab直路 · Esc取消"
	if pressed and dragged and effective==1:return "松开铺好 · 空格/右键锁段 · Esc 取消"
	return "点终点铺好 · Tab %s · 右键取消"%("直路" if effective==2 else "曲路")
func lock()->void:
	if not active() or effective!=1 or not pressed:return
	update(true)
	if demo.road_preview.size()<2 or demo.road_preview[-1].distance_to(locks[-1])<.2:return
	locks.assign(demo.road_preview);demo.road_locked_segments=locks.size()-1
	demo.road_points=locks.duplicate();demo.road_points.append(locks[-1])
	guide.draw(locks,locks[-1],hint())
func finish()->void:
	if not active():return
	var began:=Time.get_ticks_usec();var phases:Dictionary={}
	update()
	phases.final_preview_ms=(Time.get_ticks_usec()-began)/1000.;var tick:=Time.get_ticks_usec()
	if demo.road_preview.size()<2:demo._cancel_draft();return
	var points:Array[Vector2]=demo.road_preview.duplicate();var result:Dictionary=demo.state.add_road(points,demo.road_style,"none",demo._selected_road_width(),preload("res://scripts/world/city_creation_road_decoration.gd").selected(demo))
	phases.state_commit_ms=(Time.get_ticks_usec()-tick)/1000.;tick=Time.get_ticks_usec()
	if result.ok and not result.get("no_op",false):
		var authored:Array=demo.state.roads.filter(func(r):return r.id==result.road_id)
		if not authored.is_empty():pending_roads.keep(demo,authored[0])
	if result.ok and not result.get("no_op",false) and not closure.is_empty():closure_audio.close(points[-1])
	phases.pending_surface_ms=(Time.get_ticks_usec()-tick)/1000.;tick=Time.get_ticks_usec()
	demo._cancel_draft()
	phases.cancel_draft_ms=(Time.get_ticks_usec()-tick)/1000.;tick=Time.get_ticks_usec()
	if result.ok:demo.completed["road"]=true
	if result.get("no_op",false):demo._message(result.message)
	else:demo._after_edit(result,"road")
	phases.notify_ms=(Time.get_ticks_usec()-tick)/1000.;phases.total_ms=(Time.get_ticks_usec()-began)/1000.
	set_meta("commit_stats",phases)
func _process(_delta:float)->void:
	pending_roads.tick(demo)
	if active() and (demo.tool!=2 or blocked()):demo._cancel_draft()
func _exit_tree()->void:pending_roads.clear()
