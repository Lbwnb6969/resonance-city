extends HBoxContainer
## Explicit legacy conversion and optional teaching live in the existing handbook.
const Policy=preload("res://scripts/world/city_creation_creation_policy.gd")
var demo
var description:Label
var convert_button:Button
var guidance:CheckBox
var _key:Array=[]
var last_conversion:Dictionary={}

static func guide_text(owner:Node3D,index:int,original:String)->String:
	if not Policy.is_free(owner.state):return original
	var result:=original
	if index==0:
		result="【五大画具 · 自由营造】\n\n从喜欢的位置落下第一座房屋，也可先画路、种树或塑造地形。底部的筑屋、修路、水岸、林木、地形开局即可选择，没有固定建造顺序。\n\n• 筑屋\n空地点击或拖拽建屋，靠屋自动吸附加建；点侧墙扩房、点屋顶加层，二层以上悬空邻格自动露台。Alt暂离地面吸附，Esc退空手。筑屋面板直接点屋式与时代原型剪影；用「烟火」点已有房屋打开卡片，调整屋式、风貌、配色与细部。地标沿原名胜页选形落位，仍需合适房形、地形与入口。\n\n• 修路\n随手画拖动松开即铺；直路点起终点，曲路按起点→圆心→终点三次点按，每次可松手；圆心固定后显示半径/扫角，靠同圆交点接路。定点后Tab切直路/曲路，右键或Esc取消。道路跨水派生桥或汀步，沿坡形成真实门阶与石阶。按Shift选裁路段，Enter确认；Alt+Shift可自选两切点。\n\n• 水岸与林木\n水岸画具开池塘、引支渠；林木画具单株摆放或成片种植，Shift临时擦除。圆章选择样式和尺寸。生活用途在选屋「详情」内查看与调整。\n\n• 地形\n塑造草丘、洼地、露岩与平顶台地，也可按定高修整。台地建屋保留实际海拔，修路按实际坡面接合。\n\nCtrl+Z撤销，Ctrl+Y或Ctrl+Shift+Z重做。下方「教学提示」可随时关闭；接路等真实失败原因仍在选中卡片显示。"
	elif index==1:
		result="【自由营造 · 空间涌现与轻量经营】\n\n普通房屋可选八种生活用途，也可随形选择四时代风貌。建筑、邻接、道路、水岸和高程会自然形成庭院、窄巷、亲水岸线、百工前庭与礼乐前场，让城市和音乐一起生长。\n\n自由造城与基础音乐完全无压，不要求先买面包、茶聚或攒库存；街坊生活、屋顶心愿与建筑成长都会温柔陪伴。\n\n轻量经营可在 J 河湾手记里随时开启、暂停或继续。开启后会按街坊日常积累营造等级，逐步解锁更多精致街景装饰；暂停时不会打断在途街坊，已获得的装饰与资格都会安心保留。\n\n如果你从旧版本存档转入自由营造，原有的成长纪念、已得手札与未读来信都会完整保留在 J 手记里，随时可以翻阅。\n\n栈桥小灯与爱奥尼长馆细藤会随真实建筑自然出现；随着轻经营成长，还可在 J 手记里自选开花紫藤、双排桥灯、屋脊彩幡、广场花架涌泉与庆典彩旗。"
	elif index==2:
		result="四时代普通风貌开局即可选择，河湾伴奏也已内置 12 套分轨乐章与「随境换曲」模式，可在 L 城市总谱中一键试听与切换。\n\n"+result
		result=result.replace("一两座孤屋平时只有溪流、鸟鸣和落笔轻音。邻近三四屋唤醒根音与轻拨伴奏，五屋起流淌同一条旋律，十五屋的大聚落加入更丰富的室内乐层。","从一座房屋开始聆听；建筑、道路、水岸与高程组织声部，居民活动点缀其间。基础音乐不以生活库存或指定顾客为前置。")
		result=result.replace("14 屋、茶聚与跨区问答后开启；","")
		result=result.replace("28 屋与两种时代街坊；","")
		result=result.replace("50 屋、贯通三时代共鸣；","")
		result=result.replace("新时代开启后，老街坊保留原风貌","选择风貌时，其他老街坊保留原风貌")
		result=result.replace("在烟火画具中仍可直接浏览","在选屋详情里查看用途")
	elif index==3:
		result=result.replace("筑屋 / 修路 / 烟火 / 林水 / 地形","筑屋 / 修路 / 水岸 / 林木 / 地形")
		result=result.replace("L 生活账本","L 城市总谱（含12套伴奏与随境换曲）")
		result+="\n\n• 快捷营造与沉浸赏景\n  I 指向任意房屋一键取样其风貌与配色；Alt+1~3 记录常用机位、Shift+1~3 平滑回到机位；T 开启河湾巡礼（P 暂停驻足、空格下一站）；G 放灯开启河湾雅集；B 坐到附近长椅或亲水石阶听城；V 进入街头漫步；U 切换纯净赏景（隐藏全部界面）；F12 留下河湾明信片。"
	return result

static func install(owner:Node3D,parent:Control)->void:
	var row=load("res://scripts/ui/city_creation_creation_options.gd").new()
	row.demo=owner;parent.add_child(row);owner.set_meta("creation_options",row)

func _ready()->void:
	name="CreationOptions";add_theme_constant_override("separation",12)
	description=Label.new();description.name="CreationPolicyDescription";description.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	description.add_theme_font_size_override("font_size",13);add_child(description)
	guidance=CheckBox.new();guidance.name="OptionalCreationGuidance";guidance.text="教学提示";guidance.toggled.connect(_guidance_changed);add_child(guidance)
	convert_button=Button.new();convert_button.name="EnableFreeCreation";convert_button.text="开启自由创作"
	convert_button.tooltip_text="先为当前城市留存一份备份，再开放四时代全部风貌、用途与画具；原有手札、来信与收藏都会完整保留，之后可在 J 手记里自由开关轻经营。"
	convert_button.pressed.connect(_convert);add_child(convert_button);refresh()

func refresh()->void:
	var free:=Policy.is_free(demo.state)
	description.text="自由创作 · 四时代与画具已开放" if free else "经典成长 · 风貌随城市逐步开启"
	if free:
		var account:Dictionary=demo.state.cozy_progression
		var journey:Dictionary=demo.state.harmony_journey
		var has_old_rights:bool=not journey.get("cards",[]).is_empty() or int(journey.get("draft_credits",0))>0 or int(journey.get("harmony_level",1))>1 or int(journey.get("harmony_xp",0))>0
		description.text="自由创作 · "+("轻经营未开启" if account.is_empty() else ("轻经营开启" if account.enabled else "轻经营暂停"))+(" · 原有收藏与手札已保留" if has_old_rights else "")
	guidance.disabled=not free
	guidance.set_pressed_no_signal(bool(demo.state.creative_settings.get("guidance",true)))
	guidance.tooltip_text="可随时打开或收起建造建议；所有基础画具始终可用。" if free else "经典成长保留原引导；开启自由创作后可单独选择教学提示。"
	convert_button.visible=not free
	convert_button.disabled=demo.save_blocked or demo.edit_pending() or demo.gallery.busy

func _guidance_changed(enabled:bool)->void:
	var result:=Policy.set_preferences(demo.state,{"guidance":enabled})
	if result.ok:demo._refresh_ui()
	else:demo._message(str(result.get("message","偏好未保存")))
	refresh()

func _convert()->void:
	if demo.edit_pending() or demo.gallery.busy or demo.save_blocked:return
	demo._capture_journeys()
	var path:String=demo.SAVE_PATH
	if not demo.persistence:
		var folder:String=demo.collection_directory.path_join("转换存档")
		if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK:
			demo._message("无法保存转换副本，当前城市保留。");return
		path=folder.path_join("自由创作_%d.json"%Time.get_ticks_usec())
	last_conversion=Policy.convert(demo.state,path)
	if last_conversion.ok:
		demo._refresh_ui()
		demo.guide._select_tab(demo.guide.tabs.current_tab)
		# A normal collection item makes a non-persistent demo's converted copy
		# reopenable through the existing gallery, without touching continue-save.
		if not demo.persistence:
			last_conversion.collection=await demo.gallery._capture("自由创作河湾","manual")
			if not last_conversion.collection.ok:last_conversion.message+="；存档列表写入暂未成功，转换副本已独立保存。"
	demo._message(str(last_conversion.get("message","转换未完成")));refresh()

func _process(_delta:float)->void:
	if not is_visible_in_tree():return
	var key:=[demo.state.get_instance_id(),demo.state.revision,demo.save_blocked,demo.edit_pending(),demo.gallery.busy]
	if key!=_key:_key=key;refresh()
