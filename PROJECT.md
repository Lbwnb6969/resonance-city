# 《共鸣之城》当前工程状态

**产品基线：** 自由造城、温润手作质感、可选渐进引导与轻经营为明线；空间与机制驱动的温润室内乐及清晰确认乐句为暗线（旧尖薄合成曲不作正式默认或自动回退）。施工原则见 [AGENTS](AGENTS.md)，分块文档路由见 [文档导航](文档/README.md)，美术与界面标准见 [建模美术与界面约束](文档/建模美术与界面约束.md)。

## 最新进展（2026-12-03 · 第二轮全面精修：天光水色远林、300 屋性能深优、28 曲实采曲库、21 座示范城与全链路 UX 收口）

- **美术与天光水色跃升（四态 + 四图实窗 OpenGL 复检全过，0 报错）**：
  - 升级 `city_creation_vista_layers.gd`、`creation_valley.gdshader` 与 `city_creation_valley.gd`：以双合批平滑法线远林（10 边 4 层垂枝云杉 `VistaDistantForest` + 6 瓣秋红阔叶林 `VistaDistantBroadleaf`）自然丛植于谷坡，平滑峡湾山口过渡并加入岩层纹理、有机雪沟与月夜银蓝山脊轮廓光。
  - 升级 `city_creation_painterly_clouds.gd`、`creation_water.gdshader` 与 `city_creation_floating_leaves.gd`：体积化暖阳积云（瑞士晴岚云冠提亮）与明月层级修正；重塑日间翡翠碧蓝溪水（暖砾浅滩、顺流波纹、柔和光泽）；缩小花瓣体量并压暗夜景花瓣亮度，彻底消除暗夜菱形亮斑。
- **300 屋大城冷加载与编辑性能深优（300 屋冷开 `4.03s → 2.69s` -33.2%，跨河增桥 `524.5ms` / 单帧峰值 `7.38ms`）**：
  - 优化 `entry_corridor` / `entry_height` / `entry_surface` / `lane_contract` / `waterfront_contract` 标量快路径与水岸干区早退；`city_creation_contact_field.gd` 冷加载仅栅格化有建筑区块并用一维整型网格替代字典；`building_context` / `prototype_resonance` / `neoclassical_civic_plan` 消除循环 `preload` 与冗余拷贝；优化 `city_load.gd` 与 `budget_rebuild.gd` 冷开分片，帧数从 `190 → 102` 且不损实操帧率。
- **音乐和谐度、和声反射反馈与 28 曲实采曲库（221/221 + 17/17 + 582/582 PCM 交叉淡化全过，严守 12/4/6/2 预算）**：
  - 修复 `city_creation_musical_feedback.gd` 实局缓存漏命中，新增双抽头室内早期反射尾音（峰值严格 `<= 0.13`）及切图 `"map_arrive"` / 切氛围 `"atmosphere_shift"` 乐句；通过 `compose_resonance_suites.py` + `sfizz_render` 实采新增 4 首四声部组曲（`24 碧湾海风`、`25 雪岭牧歌`、`26 枫谷秋语`、`27 星澜夜咏`），全曲库扩至 **28 首** 并完整接入总谱与乐房浮窗（注：新增 4 曲主观听感待人工实耳终评）。
- **内容扩充与全链路 UX/UI 收口（375/375 旧档兼容、`FINAL_UI_VERIFY` 0 错、`800×540` 窄窗全过）**：
  - 新增 3 座 Schema-47 特色示范城镇（`晴岚雪岭木屋镇`、`枫谷暖秋诗画村`、`星夜碧湾灯火城`）及实窗封面画，置于 `Examples.SCENIC_CATALOG` 合并输出（示范城镇共 **21 座**，保持 `Examples.CATALOG` Schema 1～18 契约不动），入城自动还原氛围预设。
  - `city_creation_spatial_codex.gd` 扩充至 **14 项可点击定位风物**；手记 `J` 新增可折叠诗意「河湾小志」`city_creation_city_chronicle.gd`；`T` 巡礼降低俯角取景远山云月并新增一键「留影」明信片按钮；清零残余 UI 工程黑话并同步 `F1` 手札与 `28 曲` 乐房文案。

## 历史进展（2026-12-03 第一轮 · 多地图世界、层峦远景重构与连续混音）

- **正常好看 360° 层峦远景与天空光影（实窗 OpenGL 四态 + 四图复检通过）**：
  - 启用真实 `BG_SKY` 天穹渐变、`camera.far = 560m`，将云层改作高空天穹轨道环绕（彻底消除云片穿镜导致的俯视发白）、星空与明月置入远山之后的天幕层。
  - 新建 `scripts/visual/city_creation_vista_layers.gd` 并升级 `creation_valley.gdshader` / `city_creation_valley.gd`：以连续 360° 中景林岭 + 远景雪峰山脉 + 单次合批远林（`MultiMeshInstance3D`）+ 海岛/峡湾开阔水面取代旧孤立绿色圆锥包块，随地图切换呈现瑞士雪峰、金秋枫岭、碧湾海天、森谷林海与月夜峡湾五类远景。
- **9 张特色河湾世界地图与手绘水彩选图界面（`BIOME_SEEDS` 84/84、`CREATION_POLICY` 113/113 全过）**：
  - 新建 `city_creation_map_blueprints.gd` 与 `city_creation_map_previews.gd`，扩充至 **9 张可玩地图**（晴翠双岸、叠翠千阶、烟水群岛、红叶溪谷、林间秘境、碧湾海岬、星夜流光、双桥山谷、每日随机共鸣），每张绑定专属地形/水系、远景样式与天色氛围；在顶栏新增「地图」一键入口与 9 张水彩缩略图选图页签，并修复低仰角切图时存档视角校验中止的问题。
- **音乐连续播放、平滑交叉淡化与立体声声景（209/209 + 17/17 + 375/375 全过，严守 12/4/6/2 预算）**：
  - 修复 24 套乐章曲终停播死锁，新建 `city_creation_music_mastering.gd` 实现全曲库响度均衡、复用闲置长轨的 2.6s 等功率双槽平滑交叉淡化与 4/5 号曲目真实和声时间线；24/24 套乐章全部接入五阶段、多地图、四氛围、黄昏/双夜色与镜头局部社交活力混音；短轨增加轻柔空间混响、拍速对齐与和声进行记忆；升级双路立体声生态自然声，正常游玩启动自动唤醒瑞士晴岚与轻柔背景乐。
- **3D 桥梁建筑细部、门路交互、市民社交与 300 屋性能精修（实测 300 屋冷开 `4.02s`、跨河增桥 `534ms`、`Life._process 0.922ms`）**：
  - 修复圆塔斜坡门廊悬空，新建田园原木桥 `city_creation_pastoral_bridge.gd` 并精修现代单拱桥/钟表桁架桥与瑞士雕花托架/天竺葵花簇；门前引道按路型匹配材质、屋顶卡直开「设门」、右键设主门、`R` 重置自动朝路、多门通街预演与 3×3 合鸣检测修复、工坊/茶座/面包坊活力与体量打通；全部 `800×540` 窄窗 UI 零重叠并通过实窗核对。

## 历史里程碑（2026-11-28 · Phase 4 音频主控收口与旧面板减法）

- **唯一音频主控 `city_audio_conductor.gd` 落地**：扶正 24 套实采 4 声部乐章 + 和声对齐确认乐句（4 短槽）+ 2 路自然声为默认唯一音频引擎，彻底关闭旧 12 轨合成曲开机加载/烘焙与自动回退；显式 `TransportLease` 替代隐式 `has_meta()` 互斥链，空 `APPDATA` 冷启动迅速就绪，严格守住 12 长轨 / 4 短槽 / 6 总线 / 2 自然声预算与峰值红线（四轨 `< 0.68`，短乐句 `<= 0.14`，零削波）。
- **彻底移除 6 个隐藏 `LegacyToolOptions` 面板**：新建纯数据强类型 `city_tool_options_store.gd` 直接驱动画具栏与地形/道路/水岸/街坊/植物工具，回收 `city_creation_tool_option_adapter.gd` 与 `city_creation_road_decoration_ui.gd` 及过时早期设计稿。
- **核心玩法、窄窗与画质实测收尾**：修复 `800×540` 窄窗展开 `天色与四时` / `河湾乐房` 与顶部引导条的轻压盖，收敛手记/选房文案零工程黑话；收敛 2 格联排自动门并避让门前路灯与花箱；校准「瑞士晴岚」俯视雾距并与远山色温无缝衔接；根治 `functional_zones` 并发派生未预热高度场/水岸计划的数据竞争。

## 阶段里程碑（2026-11-25 · 七大核心专题系统性升级）

- **分块文档体系扩展至 7 大高内聚权威单块**：保留精炼入口并新增 [区块 06 · 道路与建筑出入口](文档/区块/06_道路与建筑出入口.md) 与 [区块 07 · 市民与核心循环设计](文档/区块/07_市民与核心循环设计.md)，校对全站过时计数，同步升级 [AI 接力提示词包](文档/区块/GPT接力提示词包.md)（6 份按块解耦施工单）。
- **四大美术风格与全谷视觉统一（实窗 OpenGL 四态验收通过）**：
  - 新建 `city_creation_atmosphere_presets.gd`，落地 **瑞士晴岚 / 秋季暖枫 / 暗沉黑夜 / 温暖星夜** 四大一键氛围预设并接入「天色与四时」弹窗（同时修复弹窗右缘裁切与切季绕过 `set_microclimate()` 撤销栈的 Bug）。
  - 根治城内外远山断层：`OuterValley`（`creation_valley.gdshader` + `weather_visual`）实时同步 `season_gold`、`alpine_tint` 与氛围远雾色；升级 `creation_foliage.gdshader` 实现金黄/枫红/常绿松柏三色分簇秋叶，升级 `creation_water.gdshader` 区分暗沉黑夜冷银月影与温暖星夜琥珀金波。
- **音乐确认感反馈层与 4 项硬伤修复（81/81 自动化验收通过）**：
  - 新建 `city_creation_musical_feedback.gd`（严格复用 4 短槽与 `authored_bar_chords_v1`，零新增播放器/总线，峰值 `<= 0.13`），为筑屋/扩房/旋转/增门/通街/铺路/道路闭环/跨河建桥/空间涌现/品质升级/城市阶段跃迁/市民合鸣/点水点地标/放灯雅集提供辨识度极高的和声对齐确认乐句。
  - 彻底修复 `Shorts.play("terrace")` 缺失崩溃、`RoadClosureAudio` 空和声表越界与自由城闭环静音、`WaterRippleToy` 点水/点地标静音及门户通街退化木击 4 项缺陷。
- **建筑多出入口与道路自然衔接（27/27 + 17/17 + 375/375 旧档兼容全通过）**：
  - 新建 `city_creation_door_authoring.gd`、`city_creation_door_apron.gd` 与房屋检查器 `city_creation_door_controls.gd`：支持建前 `Q/E` 预设大门朝向与临路自动推荐、建后任意裸露外墙增删多门与设主门（全 Undo/Redo 与 Schema 1～47 兼容）。
  - 升级 `city_creation_network.gd` 实现**真正的一屋多门最短路径寻路**（`route_between_houses`）与 `0.50~1.85m` 柔性门前石板引道接驳；升级 `road_connection_feedback.gd` 支持沿路中段实时通门高亮。
- **大规模市民性能优化与真实社交循环（51/51 + 12/12 严格 LOD 等价全通过）**：
  - 恢复 `RouteSolver` 严格可采纳 A* 欧氏启发式（40 次 625 节点稠密寻路 `9.87ms`）、为 `Cafe._resident` 建立 O(1) 哈希索引、优化 `TraditionRules.bridge_walk` 空间分桶，新增 `city_creation_citizen_batch.gd` 将中远景人群（`>= 28m`）自动合批为单次 `MultiMeshInstance3D` Draw Call。
  - 新建 `city_creation_citizen_social.gd`：市民在通达街巷偶遇真实攀谈、互传心情与灵感并结识邻里；3+ 高灵感市民自发聚集触发街头和声微合鸣并生成 16m 活力圈，实打实反哺周边面包坊产能 `+18%`。
- **核心设计闭环（大屋意义负担 + 五阶段演进 + 可选渐进引导，17/17 全通过）**：
  - 新建 `city_creation_city_stages.gd` 与 `city_creation_guided_progression.gd`：建立 `I 河湾初舍 → V 共鸣之都` 五阶段结构演进与大屋体量模型（大宅/大府提供更高人气权重与服务辐射，需双面通街多门或宽街承载方可满载 `112%`，单窄门温和提示并降为 `84%`）；在手记 `J` 提供**「村落渐进步调」⇄「完全自由创作」**一键切换与阶段跃迁音乐礼赞。

## 模块状态边界

| 范围 | 已有真实成果 | 后续接力方向 |
| --- | --- | --- |
| 美术与氛围 | 四大氛围预设、360° 雪峰远林、积云明月、翡翠河水、9 图五类远景 | 玩家实机持续微调细节与更多季节微景 |
| 音乐与反馈 | 28 套实采四声部互动乐章 + 2.6s 平滑交叉淡化 + 室内反射确认乐句 | 玩家人工实耳主观听评定版与曲目偏好细调 |
| 道路与出入口 | 建前预设门向、建后多门/主门、多门最短路、门前石板引道与跨河桥型 | 持续打磨极端陡坡与多岔口细节 |
| 市民与内容 | A* / MultiMesh 合批、真实社交活力圈、五阶段、21 示范城、14 风物与小志 | 扩充更多示范城镇、风物与街坊互动故事 |
| 性能与终验 | Schema 1～47 兼容、300 屋冷开 `2.69s` / 增桥 `524ms`、窄窗与 Harness 全绿 | 按需回归与双库隔离发布 |

## 数据与工程红线

- 保留 Schema 1～47、旧 `growth_cutoff`、legacy、M80 外部谱、Undo/Redo 与个人 `user://` 原件。
- 音频维持 12 长轨 / 4 短槽 / 6 总线 / 2 自然声；测试一律带 `--isolated-session`、`persistence=false`。

[施工入口](AI_START_HERE.md) · [分块文档导航](文档/README.md) · [工程维护](文档/工程维护.md) · [美术与界面规范](文档/建模美术与界面约束.md)
