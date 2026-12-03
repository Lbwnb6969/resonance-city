extends RefCounted
## Warm, player-friendly spatial descriptions derived from published spatial contracts (read-only).
const STAGES={"trait":"风貌","cluster":"渐成一景","district":"已成街区"}
static func detail(space:Dictionary,network_ready:bool)->String:
	var reason:String=str(space.eligibility.reason)
	var detail:String="静谧院落 · 门前已通小路" if space.eligibility.district else "静谧院落 · 道路更新中" if reason=="network_waiting" else "静谧院落 · 铺路至院口即可成区" if reason=="portal_disconnected" else "静谧院落 · 留一处通向院内的入口" if space.stage=="cluster" else "临街民居 · 邻屋围合可成小院"
	if space.evidence.geometry=="half_enclosure":detail="半围小院 · "+("留有舒朗入口" if space.evidence.open_access else "院口略有遮挡")+(" · 道路更新中" if not network_ready else "")
	if space.evidence.geometry=="narrow_lane":detail="曲折窄巷 · "+("两侧已通公共小路" if space.eligibility.district else "道路更新中" if reason=="network_waiting" else "将小路接至巷口即可成区")
	if reason=="height_access_missing":detail="曲折窄巷 · 门前坡差略陡，稍缓地形可通"
	if space.kind=="waterfront":detail="亲水岸线 · "+("沿路可步至水畔" if space.eligibility.district else "道路更新中" if reason=="network_waiting" else "临水落屋可生水岸风物" if reason=="water_missing" else "调整朝向面向水域更佳" if reason=="shore_face_missing" else "整理临水岸坡后即可通行" if reason=="entry_support_unverified" else "临水坡面略陡，稍平地面可通" if reason=="ground_access_missing" else "门前坡差略陡，稍缓地形可通" if reason=="height_access_missing" else "铺一条临水小路即可成区")
	if space.kind=="waterfront" and space.eligibility.district and space.evidence.public_entries.any(func(row):return row.get("surface","")=="public_stone_steps"):
		detail="亲水石埠 · 沿路可步至水畔歇脚"
	elif space.kind=="waterfront" and space.eligibility.district and space.evidence.public_entries.any(func(row):return row.height_access.kind=="modern_terrace_deck"):
		detail="亲水退台 · 沿路可步上临水露台"
	if space.kind=="artisan":detail="工坊前庭 · "+("已通小路，百工齐鸣" if space.eligibility.district else "道路更新中" if reason=="network_waiting" else "添建工坊主屋即可成庭" if reason=="work_body_missing" else "门前留一处平地可成前庭" if reason=="forecourt_missing" else "门前坡差略陡，稍缓地形可通" if reason=="height_access_missing" else "将小路接至门前即可成区")
	if space.kind=="civic":detail="礼乐前场 · "+("已通小路，乐声远扬" if space.eligibility.district else "道路更新中" if reason=="network_waiting" else "入口柱脚略挡，稍移通路即可" if reason=="column_obstruction" else "门前留一处平地可成前场" if reason=="forecourt_missing" else "门前坡差略陡，稍缓地形可通" if reason=="height_access_missing" else "将小路接至前场即可成区")
	if space.evidence.geometry=="paved_plaza":detail="街心广场 · 闭合路环自然铺就"
	return detail
