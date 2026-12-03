extends RefCounted
## Author-selected inspiration, independent of progression and derived geometry.
const VERSION:=1
const IDS:=["quiet_corner","roof_walk","waterfront_steps","river_bridge","bell_lane","starlit_hill"]
const CARDS:={
	"quiet_corner":{"title":"给一角留白","text":"找一处你愿意停看的角落，让建筑、树或小路围出一点空处。山坡、平地、无水的小院都可以。\n试着从两个方向看它；保留你喜欢的留白，不必凑固定布局。"},
	"roof_walk":{"title":"沿街看屋顶","text":"选一段你喜欢的小路，沿路看看屋顶的高低与转折。可以改一座房，也可以保留原样，换个角度欣赏。\n不要求店铺、数量或风格；想留下这一刻时，用收藏保存一个新版本。"},
	"waterfront_steps":{"title":"临水筑石埠","text":"靠近河湾或池塘落下一两座屋舍，再沿水畔轻绘一段小路，让亲水步阶与垂柳倒影自然生发。\n切到黄昏看看水面光影，按 B 坐到河边长椅听风声与水声。"},
	"river_bridge":{"title":"跨河造石桥","text":"把小路从这一岸缓缓牵到对岸，看石拱桥从水波上拱起，连起两岸不同时代风格的街巷。\n切到星夜，看桥头暖灯在水波里漾开碎金般的倒影。"},
	"bell_lane":{"title":"巷弄寻钟声","text":"用两三栋高低错落的街屋围出一条微曲的窄巷，巷口摆一座钟楼或工坊，按 V 步入街巷漫游。\n在低视角里抬头看屋檐、天窗与彩旗怎样把天空裁成一幅画。"},
	"starlit_hill":{"title":"星夜点灯山坡","text":"用地形画具揉起一处柔和草丘，在坡顶与坡脚错落落屋，再种几株柏树或金叶树。\n按下日晷切到星夜，让高低错落的温暖窗灯沿着山势亮起来。"}
}
static func valid(value:Variant)->bool:
	if not value is Dictionary or value.size()!=2:return false
	var version:Variant=value.get("version")
	return (version is int or version is float) and version==VERSION and value.get("selected") is String and (value.selected.is_empty() or value.selected in IDS)
static func selected(city:RefCounted)->String:
	return str(city.creative_settings.get("inspiration",{}).get("selected",""))
static func choose(city:RefCounted,id:String)->Dictionary:
	if not city.CreationPolicy.is_free(city):return city._fail("创作题签用于自由营造城市")
	if not id.is_empty() and id not in IDS:return city._fail("创作题签不存在")
	if selected(city)==id:return {"ok":true,"no_op":true}
	var before:Dictionary=city.snapshot()
	var target:Dictionary=city.creative_settings.duplicate(true)
	target.version=2;target.inspiration={"version":VERSION,"selected":id}
	if not city.CreationPolicy.Save.settings_valid(city,target):return city._fail("创作题签字段无效")
	city.creative_settings=target;city._commit(before,"选择创作题签" if not id.is_empty() else "暂不选创作题签")
	var result:={"ok":true,"message":"已选定本城题签，随时可换" if not id.is_empty() else "已放下题签，随心营造"}
	if int(before.creative_settings.version)==1:result.before_upgrade=before
	return result
