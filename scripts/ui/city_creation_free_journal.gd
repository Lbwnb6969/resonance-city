extends RefCounted
## Free journals show authoring and earned history, without polling classic goals.
const Growth=preload("res://scripts/world/city_creation_growth.gd")
static func refresh(widget:RefCounted)->bool:
	var free:bool=widget.demo.state.CreationPolicy.is_free(widget.demo.state)
	var summary:Label=widget.cards.get_node_or_null("FreeJournalSummary")
	if free and summary==null:
		summary=widget.demo._label("",13);summary.name="FreeJournalSummary";summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;widget.cards.add_child(summary)
	for child:Control in widget.cards.get_children():
		if child==summary or child.name in ["HistoricalTasks","ProgressionPage"]:continue
		if free:
			if not child.has_meta("before_free_journal"):child.set_meta("before_free_journal",child.visible)
			child.hide()
		elif child.has_meta("before_free_journal"):
			child.visible=child.get_meta("before_free_journal");child.remove_meta("before_free_journal")
	if summary!=null:summary.visible=free
	if not free:return false
	var memories:Array=[]
	for id:String in widget.demo.state.growth_memories:memories.append(str(Growth.FINISHES[id].name))
	summary.text="从房屋、道路、水岸或林木任意落笔，让河湾自然生长。\n按 L 打开城市总谱，查看街区空间与河湾伴奏。"
	if not memories.is_empty():
		summary.text+="\n已收录的河湾纪念："+"、".join(memories)
	var progression:Node=widget.demo.get_meta("progression_page");progression.refresh()
	widget.cards.move_child(progression,0);widget.cards.move_child(widget.demo.get_meta("historical_tasks"),1);widget.cards.move_child(summary,2)
	widget.era_label.text=""
	widget.era_label.hide()
	widget.button.tooltip_text="河湾手记 · J";widget.next_label.hide();widget.next_button.hide()
	return true
