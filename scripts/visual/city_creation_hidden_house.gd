extends RefCounted
## Keep one house's four stages together during modal loading. Each stage
## resumes independently; published interactive edits use the original tasks.
const Assembly=preload("res://scripts/visual/city_creation_house_assembly.gd")
static func advance(town:Node3D,house:Dictionary)->bool:
	var progress:Dictionary=town.get_meta("hidden_house_progress",{})
	var id:=str(house.id)
	var stage:int=int(progress.get(id,0))
	var began:=Time.get_ticks_usec()
	var timings:Dictionary=town.get_meta("hidden_house_timings",{})
	while true:
		var elapsed := float(Time.get_ticks_usec() - began) / 1000.0
		if elapsed >= 2.5: break
		var slice := 1.0 if stage == 0 else maxf(0.5, 2.5 - elapsed)
		var step_started:=Time.get_ticks_usec()
		var done:=false
		match stage:
			0:done=town._house_budgeted(house,slice)
			1:done=Assembly.merge_prepared(town,town.house_roots[id],house,slice)
			2:done=Assembly.prepare_colors(town,town.house_roots[id],house,slice)
			3:
				town.resonance.build(town,house,town.house_roots[id]);done=true
		timings[stage]=float(timings.get(stage,0.))+(Time.get_ticks_usec()-step_started)/1000.
		town.set_meta("hidden_house_timings",timings)
		if not done:break
		stage+=1
		if stage==4:
			progress.erase(id);town.set_meta("hidden_house_progress",progress)
			return true
		if stage == 1 or float(Time.get_ticks_usec() - began) / 1000.0 >= 1.5: break
	progress[id]=stage;town.set_meta("hidden_house_progress",progress)
	return false
