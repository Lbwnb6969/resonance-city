extends "res://tools/check_creation_festival_scenery_live.gd"
const WorkMeta=preload("res://scripts/world/city_creation_work_metadata.gd")
const Plaza=preload("res://scripts/world/city_creation_plaza_loops.gd")
func author_form():return demo.gallery.authorship.ui
func type_line(control:LineEdit,text:String)->void:
	await ui_click(control);control.select_all()
	for i in range(text.length()):
		for down:bool in [true,false]:
			var event:=InputEventKey.new();event.device=92;event.unicode=text.unicode_at(i);event.pressed=down;root.push_input(event);await process_frame
func gallery_reveal(control:Control)->void:
	var parent:Node=control.get_parent()
	while parent!=null:
		if parent is ScrollContainer:parent.ensure_control_visible(control);await process_frame
		parent=parent.get_parent()
	await settle()
func open_gallery()->void:
	demo.gallery.open_panel();await settle();quiet()
func native_save(title:String,note:String)->String:
	await open_gallery();await type_line(demo.gallery.panel.title_input,title);await type_line(author_form().note,note);check(demo.gallery.panel.title_input.text==title and author_form().note.text==note,"real native title and Unicode author-note inputs accept the intended text")
	var old:String=demo.gallery.last_saved_id;await ui_click(demo.gallery.panel.save_button);check(await wait_for(func():return not demo.gallery.busy and demo.gallery.last_saved_id!=old,8000),"real original save button publishes a distinct immutable version");return demo.gallery.last_saved_id
func has_memory(kind:String)->bool:return demo.gallery.authorship.chronicle.rows().any(func(row):return row.kind==kind)
func lineage_focus()->void:
	demo.focus=Vector3(-28,.8,-20);demo.zoom=12.;demo.pitch=.7;demo.yaw=.45;demo._update_camera()
func run()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):OUT=arg.trim_prefix("--out-dir=")
	if not OS.get_cmdline_user_args().has("--isolated-session") or not OUT.begins_with("res://验证记录/") or DirAccess.dir_exists_absolute(OUT):quit(1);return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT));root.size=Vector2i(1440,900);Engine.max_fps=60;var began:=Time.get_ticks_msec();var personal:=FileAccess.get_file_as_bytes(State.DEFAULT_PATH)
	demo=Scene.instantiate();demo.persistence=false;demo.start_empty=true;demo.collection_directory=OUT+"/works";root.add_child(demo);await settle();isolate_input();var city:=State.new();city.initialize_free();city.begin_progression_epoch(OUT+"/source_epoch.json");city.add_house(Vector2(-28,-20));await show(city,Vector2(-28,-20),"河湾原作");quiet();demo.life.set_process(false);lineage_focus()
	await open_gallery();check(author_form().note.is_visible_in_tree() and author_form().seal.disabled,"ordinary author note is available before the independent earned Lv5 seal");var before:Dictionary=demo.state.snapshot();await type_line(author_form().note,"原作题跋");check(demo.state.snapshot()==before,"typing author intent changes no city fields or growth ledger")
	var original:String=await native_save("河湾原作","把河岸留给晚归的人。");var source:Dictionary=demo.gallery.library.read(original);check(source.ok and source.parent_work_id.is_empty() and source.author_note=="把河岸留给晚归的人。" and not source.gilded_seal,"actual original work stores signed note beside an unmodified root city")
	var json_bytes:=FileAccess.get_file_as_bytes(source.path);var cover_path:String=source.path.trim_suffix(".json")+".png";var png_bytes:=FileAccess.get_file_as_bytes(cover_path);var library_count:int=demo.gallery.library.entries().items.size()
	if "--continue-only" in OS.get_cmdline_user_args():
		await verify_continue(original,source,library_count)
		check(FileAccess.get_file_as_bytes(source.path)==json_bytes and FileAccess.get_file_as_bytes(cover_path)==png_bytes,"ordinary opening and later saving keep the original JSON and cover byte-identical")
		await finish_lineage(original,"",personal,began,source)
		return
	var before_preview:Dictionary=demo.state.snapshot();var listen:Button=demo.gallery.panel.preview_buttons[original];await gallery_reveal(listen);await ui_click(listen);await settle();check(demo.gallery.preview_id==original and demo.state.snapshot()==before_preview,"actual original replay accepts v2 work metadata without modifying the city");await ui_click(demo.gallery.panel.stop_button);await settle();check(demo.gallery.preview_id.is_empty() and demo.state.snapshot()==before_preview,"native playback stop keeps the original author city and working lineage intact")
	var branch:Button=demo.gallery.panel.get_meta("work_branch_buttons")[original];await gallery_reveal(branch);check(branch.is_visible_in_tree() and not branch.disabled,"real historical card exposes the native branch action");await ui_click(branch);check(await wait_for(func():return not demo.gallery.busy and demo.gallery.last_opened_id==original and demo.gallery.current_title.ends_with(" · 衍生版"),10000),"real branch action backs up current city then opens a complete editable source copy")
	await settle();quiet();demo.life.set_process(false);check(demo.gallery.library.entries().items.size()==library_count+1 and demo.gallery.authorship.parent_id==original and demo.state.houses==source.world.houses,"native branch creates exactly one before-open backup and preserves source house identities")
	check(FileAccess.get_file_as_bytes(source.path)==json_bytes and FileAccess.get_file_as_bytes(cover_path)==png_bytes,"branching preserves original source JSON and PNG byte for byte")
	var added:Dictionary=demo.state.add_cell("h1",1,0,0);demo._after_edit(added,"room");await settle();quiet();demo.life.set_process(false);check(added.ok and demo.state.houses[0].cells.size()==source.world.houses[0].cells.size()+1,"derived current city can genuinely extend its original authored house")
	var road:Dictionary=demo.state.add_road([Vector2(-32,-24),Vector2(-24,-24),Vector2(-24,-16),Vector2(-32,-16),Vector2(-32,-24)] as Array[Vector2],"path","none");demo._after_edit(road,"road");await settle();quiet();check(road.ok,"actual branch authoring makes a real closed road ring");var loop:Dictionary=Plaza.faces(demo.state)[0];demo._after_edit(Plaza.choose(demo.state,loop.loop_key,"fan_stone"),"history");await settle();quiet();demo.life.set_process(false)
	check(await wait_for(func():return has_memory("first_plaza")),"actual published paving creates a pending readonly milestone");var page:Node=await journal();var chronicle:Node=demo.get_meta("city_chronicle_page");await reveal_all(chronicle.toggle);await ui_click(chronicle.toggle);await reveal_all(chronicle.entries);var reading:Dictionary=demo.state.snapshot();check(chronicle.entries.find_child("Chronicle_first_plaza",true,false)!=null,"real J chronicle shows the actual published plaza memory");await capture("chronicle_pending");await key(KEY_ESCAPE);check(demo.state.snapshot()==reading,"readonly J memory browsing never authors or settles the city")
	await key(KEY_Z,true);await settle();quiet();check(await wait_for(func():return not has_memory("first_plaza")),"native immediate Undo retracts the unpersisted milestone with paving");await key(KEY_Y,true);await settle();quiet();check(await wait_for(func():return has_memory("first_plaza")),"native Redo restores one actual pending memory")
	var derived:String=await native_save("河湾原作 · 衍生版","把岸边留成一片广场。");var version:Dictionary=demo.gallery.library.read(derived);check(version.ok and version.parent_work_id==original and version.author_note=="把岸边留成一片广场。" and version.chronicle.any(func(row):return row.kind=="first_plaza"),"native derived save records correct source note and real persisted memory");check(version.world.houses[0].cells.size()==source.world.houses[0].cells.size()+1 and not version.world.has("chronicle"),"derived geometry remains independently editable with zero city-schema metadata leakage")
	var card:Control=demo.gallery.panel.cards[derived];check(card.find_child("WorkParent",true,false).get_meta("parent_work_id")==original and card.find_child("SavedAuthorNote",true,false).text.contains(version.author_note),"real new card shows its exact source relationship and author note")
	await key(KEY_ESCAPE);var chosen:Dictionary=demo.gallery.library.read(derived);await demo.gallery._open_chosen(chosen);await settle();quiet();demo.life.set_process(false);check(has_memory("first_plaza") and author_form().note.text==version.author_note,"actual cold work opening restores signed note and persisted chronology")
	demo._after_edit(Plaza.choose(demo.state,loop.loop_key,""),"history");await settle();quiet();check(has_memory("first_plaza"),"removing saved paving retains the genuine memory already stored in its immutable work")
	var earned:=State.new();earned.restore(version.world);earned.cozy_progression.level=5;check(earned.CreationPolicy.set_progression_enabled(earned,false,OUT+"/earned_paused.json").ok,"explicit isolated Lv5 earned fixture pauses through the real account API");await show(earned,Vector2(-28,-20),"鎏金题跋资格夹具");await settle();quiet();demo.life.set_process(false);await journal();var entry:Button=demo.get_meta("scenery_foldout").gilded_button;await reveal_all(entry);await ui_click(entry);await settle();check(demo.gallery.panel.is_visible_in_tree() and not demo.journal.panel.is_visible_in_tree(),"native J earned-reward entry opens the original collection while closing the journal");check(not author_form().seal.disabled and not author_form().seal.button_pressed,"paused earned fixture enables the independent per-work gilded choice without automatically selecting it")
	await ui_click(author_form().seal);check(author_form().seal.button_pressed,"real checkbox explicitly selects the earned work-frame ornament");var gilded:String=await native_save("有金色题跋的河湾","记住曾在这里造过的风景。");check(demo.gallery.library.read(gilded).gilded_seal and demo.gallery.panel.cards[gilded].get_meta("gilded_seal",false),"actual saved work and displayed card both retain the earned gilded frame")
	for size:Vector2i in [Vector2i(1024,768),Vector2i(1440,900)]:
		root.size=size;await settle();await gallery_reveal(demo.gallery.panel.cards[gilded]);var bounds:=Rect2(Vector2.ZERO,Vector2(size));check(bounds.encloses(author_form().note.get_global_rect()) and bounds.encloses(author_form().seal.get_global_rect()),"original collection form keeps real note and gilded choice inside "+str(size.x));await capture("authorship_gallery_"+str(size.x))
	await key(KEY_ESCAPE);var fresh:=State.new();fresh.initialize_free();await show(fresh,Vector2(-28,-20),"新河湾");await settle();quiet();check(demo.gallery.authorship.parent_id.is_empty() and author_form().note.text.is_empty() and not author_form().seal.button_pressed and demo.gallery.authorship.chronicle.rows().is_empty(),"opening a new bay clears old lineage note seal and memories rather than leaking source state")
	check(FileAccess.get_file_as_bytes(source.path)==json_bytes and FileAccess.get_file_as_bytes(cover_path)==png_bytes,"all branch edits saves reloads and new-city switches preserve the original files");check(not demo.persistence and personal==FileAccess.get_file_as_bytes(State.DEFAULT_PATH),"all native authorship works remain isolated and personal saves stay untouched")
	facts.gilded=gilded
	await finish_lineage(original,derived,personal,began,source)

func verify_continue(original:String,source:Dictionary,library_count:int)->void:
	await key(KEY_ESCAPE)
	demo.select_tool(0)
	await click_world(Vector2(-25,-20))
	await settle()
	check(demo.state.houses.size()==2,"native build makes the outgoing bay distinct from the saved original")
	var outgoing:Dictionary=demo.state.snapshot()
	await open_gallery()
	var open:Button=demo.gallery.panel.open_buttons[original]
	await gallery_reveal(open)
	await ui_click(open)
	check(await wait_for(func():return not demo.gallery.busy and demo.gallery.last_opened_id==original,10000),"native ordinary card opens the signed original")
	await settle()
	quiet()
	demo.life.set_process(false)
	var recovery:Dictionary=demo.gallery.library.read(demo.gallery.last_auto_id)
	check(recovery.ok and recovery.reason=="before_open" and recovery.world.houses==outgoing.houses and demo.gallery.library.entries().items.size()==library_count+1,"ordinary opening saves one recoverable outgoing city")
	check(demo.gallery.current_title==source.title and demo.gallery.authorship.parent_id==original and demo.state.houses==source.world.houses and author_form().note.text==source.author_note,"ordinary opening keeps the original title and starts the correct lineage")
	lineage_focus()
	await click_world(Vector2(-31,-20))
	await settle()
	var edited:Dictionary=demo.state.snapshot()
	check(edited.houses.size()==2 and edited.houses[1].origin!=outgoing.houses[1].origin,"native building continues the reopened original")
	await key(KEY_Z,true)
	await settle()
	check(demo.state.houses==source.world.houses,"Undo restores the original geometry in the editable copy")
	await key(KEY_Y,true)
	await settle()
	check(demo.state.houses==edited.houses,"Redo restores the actual addition in the editable copy")
	root.size=Vector2i(1024,768)
	var saved:String=await native_save("河湾再建","给北侧留下一户新屋。")
	facts.continued=saved
	var new_work:Dictionary=demo.gallery.library.read(saved)
	check(new_work.ok and saved!=original and new_work.parent_work_id==original and new_work.world.houses==edited.houses and new_work.author_note=="给北侧留下一户新屋。","new ordinary continuation is signed under a distinct ID with its original parent")
	var status:Label=demo.gallery.panel.status_label
	facts.feedback=status.text
	check(status.is_visible_in_tree() and status.text.contains("河湾再建") and status.text.contains("原作品「河湾原作」"),"new save visibly names the new version and the preserved source")
	var next_source:Label=author_form().source
	check(next_source.is_visible_in_tree() and next_source.text=="下一版的起点：河湾再建" and demo.gallery.authorship.parent_id==saved,"editor identifies the new version as the next save's parent")
	var card:Control=demo.gallery.panel.cards[saved]
	await gallery_reveal(card)
	check(card.find_child("WorkParent",true,false).get_meta("parent_work_id")==original,"actual continuation card points to the original ID")
	check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(status.get_global_rect()),"continuation feedback stays inside a 1024x768 window")
	await capture("continued_save")

func finish_lineage(original:String,derived:String,personal:PackedByteArray,began:int,source:Dictionary)->void:
	check(not demo.persistence and personal==FileAccess.get_file_as_bytes(State.DEFAULT_PATH),"personal continue file stays byte-identical")
	facts.merge({"original":original,"derived":derived,"original_json_sha256":FileAccess.get_sha256(source.path),"original_cover_sha256":FileAccess.get_sha256(source.cover_path),"works":demo.collection_directory})
	var report:={"ok":failures.is_empty(),"checks":checks,"failures":failures,"seconds":(Time.get_ticks_msec()-began)/1000.,"facts":facts}
	FileAccess.open(OUT+"/report.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("WORK_LINEAGE_LIVE ",JSON.stringify({"ok":report.ok,"checks":checks,"failures":failures,"seconds":report.seconds}))
	demo.queue_free()
	await process_frame
	quit(0 if report.ok else 1)
