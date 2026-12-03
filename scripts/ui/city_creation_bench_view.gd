extends RefCounted
## One temporary view of a published seat; the original camera is restored exactly.
const Targets=preload("res://scripts/ui/city_creation_sitting_targets.gd")
var seat_id:=""
var saved:Dictionary={}
func handle(demo,event:InputEvent)->bool:
	if not event is InputEventKey or not event.pressed or event.echo:return false
	if demo.get_viewport().gui_get_focus_owner() is LineEdit or demo.get_viewport().gui_get_focus_owner() is TextEdit:return false
	if not seat_id.is_empty() and event.keycode in [KEY_ESCAPE,KEY_V,KEY_B]:leave(demo);return true
	if event.keycode!=KEY_B or event.ctrl_pressed or event.alt_pressed:return false
	var seats:=Targets.plans(demo);var best:=42.;var chosen:=""
	var fallback_dist:=18.;var fallback:="";var saw_occupied:=false
	var viewport:=Rect2(Vector2.ZERO,demo.get_viewport().get_visible_rect().size)
	for id:String in seats:
		var seat:Dictionary=seats[id];var point:=Vector3(seat.at.x,seat.y+.6,seat.at.y)
		if demo.camera.is_position_behind(point):continue
		if Targets.occupied(demo,id):saw_occupied=true;continue
		var screen:Vector2=demo.camera.unproject_position(point)
		var distance:float=screen.distance_to(demo.pointer)
		var ray:=PhysicsRayQueryParameters3D.create(demo.camera.global_position,point,1)
		if distance<best and demo.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			best=distance;chosen=id
		elif chosen.is_empty() and viewport.has_point(screen):
			var focus_d:float=Vector2(seat.at.x,seat.at.y).distance_to(Vector2(demo.focus.x,demo.focus.z))
			if focus_d<fallback_dist and demo.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				fallback_dist=focus_d;fallback=id
	if chosen.is_empty():chosen=fallback
	if chosen.is_empty():
		demo._message("视野内座位均有居民歇脚，稍候或换一处再按 B" if saw_occupied else "附近尚无空闲长椅、阳台或亲水石阶，移近后再按 B")
		return true
	enter(demo,chosen);return true
func enter(demo,id:String)->bool:
	var seat:Dictionary=Targets.plans(demo).get(id,{})
	if seat.is_empty() or Targets.occupied(demo,id):return false
	if not seat_id.is_empty():leave(demo)
	var rig=demo.camera_rig
	saved={"city":demo.state.get_instance_id(),"signature":seat.signature,"focus":demo.focus,"yaw":demo.yaw,"pitch":demo.pitch,"zoom":demo.zoom,"projection":demo.camera.projection,"fov":demo.camera.fov,"strolling":rig.strolling,"rig_saved":rig.saved.duplicate(true),"selected":demo.selected_house,"orbiting":demo.orbiting,"panning":demo.panning}
	demo._cancel_draft();seat_id=id;demo.life.set_meta("player_bench",id)
	if not rig.strolling:rig.saved={"focus":demo.focus,"yaw":demo.yaw,"pitch":demo.pitch,"zoom":demo.zoom}
	rig.strolling=true;demo.orbiting=false;demo.panning=false
	demo.focus=Vector3(seat.at.x,seat.y+float(seat.get("eye_height",1.02)),seat.at.y);demo.yaw=atan2(-seat.face.x,-seat.face.y);demo.pitch=.04
	demo.camera.projection=Camera3D.PROJECTION_PERSPECTIVE;demo.camera.fov=48.;demo._update_camera()
	if demo.tactile_dock!=null:demo.tactile_dock.refresh()
	demo._message("坐下听城 · 右键转头 · Esc / V 起身");return true
func update(demo)->bool:
	if seat_id.is_empty():return false
	var seat:Dictionary=Targets.plans(demo).get(seat_id,{})
	if saved.city!=demo.state.get_instance_id() or seat.is_empty() or seat.signature!=saved.signature:leave(demo);return false
	return true
func next_seat(demo)->bool:
	if seat_id.is_empty():return false
	var seats:Dictionary=Targets.plans(demo)
	var ids:Array=[]
	for id:String in seats:
		if id!=seat_id and not Targets.occupied(demo,id):ids.append(id)
	if ids.is_empty():
		demo._message("当前城镇暂无其他空闲座位。")
		return false
	ids.sort()
	var next_id:String=str(ids[0])
	for id:String in ids:
		if id>seat_id:next_id=id;break
	var keep_saved:Dictionary=saved.duplicate(true)
	var seat:Dictionary=seats[next_id]
	seat_id=next_id;demo.life.set_meta("player_bench",next_id)
	keep_saved.signature=seat.signature;saved=keep_saved
	demo.focus=Vector3(seat.at.x,seat.y+float(seat.get("eye_height",1.02)),seat.at.y)
	demo.yaw=atan2(-seat.face.x,-seat.face.y);demo.pitch=.04;demo._update_camera()
	demo._message("已换至另一处长椅静坐听城。")
	return true

func leave(demo)->void:
	if seat_id.is_empty():return
	demo.life.remove_meta("player_bench");seat_id=""
	demo.focus=saved.focus;demo.yaw=saved.yaw;demo.pitch=saved.pitch;demo.zoom=saved.zoom
	demo.camera.projection=saved.projection;demo.camera.fov=saved.fov
	demo.camera_rig.strolling=saved.strolling;demo.camera_rig.saved=saved.rig_saved
	demo.selected_house=saved.selected;demo.orbiting=saved.orbiting;demo.panning=saved.panning;demo._update_camera();saved={}
	if demo.tactile_dock!=null:demo.tactile_dock.refresh()
