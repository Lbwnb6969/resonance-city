# 《共鸣之城》分块 AI 接力施工提示词包

> 使用方式：按你要继续推进的方向，整段复制对应提示词发给任意施工 AI（GPT / Codex / Claude / Gemini）。每条提示词均限定 **只读对应 1～2 份区块文档**，附精确源码入口、安全红线与验收命令，彻底杜绝上下文膨胀。

---

## 提示词 1 · 瑞士风格深度 3D 木屋建模与四大氛围精雕（区块 01）

```text
你正在参与 Godot 4.7.2 3D 箱庭音乐造城游戏《共鸣之城》的美术与程序化 3D 建模深化。
【按需阅读范围（只读这 3 份，严禁通读历史归档）】
1. AGENTS.md
2. 文档/区块/01_美术与材质.md
3. 文档/区块/05_工程与验收.md

【当前基础】
已落地四大统一氛围预设（`alpine_swiss` 瑞士晴岚 / `autumn_harvest` 秋季暖枫 / `deep_midnight` 暗沉黑夜 / `warm_starlight` 温暖星夜）、三色分簇秋叶（金黄/枫红/常绿松柏）及城外远山 `OuterValley` 同步雾色。

【本轮施工目标（新逻辑拆为 <250 行独立子脚本，严守 renderer <=3009 行红线）】
1. **瑞士风格专属建筑细部与高山风物**：强化 `city_creation_chalet_frontage.gd` 与 `city_creation_alpine_lodge.gd` 的阿尔卑斯木屋细节（深挑檐雕花木托架 corbels、窗台天竺葵花箱、外置石砌壁炉烟囱、木质二层阳台护栏），并允许在全时代建筑涂装里一键套用瑞士暖木石基配色。
2. **拱桥与水岸手作细部**：精修跨河石桥的雕花石栏柱帽、桥拱锁石（keystone）与临水石埠系船木桩/铁环（复用 `ArtisanTextures` 10 张手作肌理）。
3. **四态光影细部打磨**：微调低视角云层、星夜高空明月与秋日水面倒影层次，保证白天/瑞士零过曝、暗沉黑夜与温暖星夜差异鲜明。

【验证要求】
- 运行 `python tools/check_ai_harness.py`、`python -B tests/test_ai_harness.py`。
- 运行真实 OpenGL 实窗测试 `tools/verify_four_atmospheres.gd`（`--rendering-method gl_compatibility --isolated-session`），输出四态与近景特写至 `验证记录/round_art_swiss/` 并肉眼逐图核对无穿插、无浮空。
```

---

## 提示词 2 · 音乐深度机制耦合与五阶段动态编排深化（区块 03）

```text
你正在负责 Godot 4.7.2 项目《共鸣之城》的音乐系统深化与玩法深度耦合。
【按需阅读范围（只读这 3 份）】
1. AGENTS.md
2. 文档/区块/03_音乐与声景.md
3. 文档/区块/05_工程与验收.md

【当前基础】
已建立和声对齐确认乐句层 `scripts/audio/city_creation_musical_feedback.gd`（复用 4 短槽与 `authored_bar_chords_v1`，0 新增播放器/总线），并修复道路闭环静音、World Toys 静音、进入庭院 `cues.play` 崩溃等 4 项问题。

【本轮施工目标（严守 12 长轨 / 4 短槽 / 6 总线 / 2 自然声预算）】
1. **城市五阶段与分轨动态编排深度联动**：在 `city_creation_sparse_music_bundle.gd` / `city_creation_game_music_player.gd` 中读取 `CityStages.evaluate_city()` 与 `citizen_social_summary`，让长轨 4 声部（`background/body/motion/detail`）不仅随空间几何呼吸，也平滑反映城市阶段（I→V）与市民社交活跃度（高灵感聚落柔和抬升 `detail` 暖度，门户受阻/夜深静谧时轻柔收敛）。
2. **四大氛围随境选曲校准**：在 `city_creation_soundtrack_bar.gd` 的 `_ideal_suite_index()` 中，为 `alpine_swiss` / `autumn_harvest` / `deep_midnight` / `warm_starlight` 匹配最契合的 24 套实采乐章。
3. **长尾操作与建筑体量音色层次**：细化大型建筑成型（大宅/大府）、多门通街与跨河成桥的动机变化，保持所有短乐句峰值 <= 0.13、零削波。

【验证要求】
- 跑通 `tests/test_city_creation_musical_feedback.gd`、`tests/test_city_creation_chamber_routing.gd` 与 `python tools/check_ai_harness.py`（全带 `--isolated-session`）。
- 用 `--audio-driver WASAPI` 跑实窗播音校验并如实标注主观听评状态。
```

---

## 提示词 3 · 建筑 3D 外墙直点增门、建前门向指示与斜坡门阶升级（区块 06）

```text
你正在负责 Godot 4.7.2 项目《共鸣之城》的道路与建筑多出入口体验打磨。
【按需阅读范围（只读这 4 份）】
1. AGENTS.md
2. 文档/区块/06_道路与建筑出入口.md
3. 文档/区块/02_界面与交互.md
4. 文档/区块/05_工程与验收.md

【当前基础】
已实现 `city_creation_door_authoring.gd`（建前 Q/E 预设门向与临路推荐、建后多门增删/设主门、Schema 1~47 兼容）、`Network.route_between_houses`（多门最短路）、`city_creation_door_apron.gd`（0.5~1.85m 柔性石板引道）、沿路中段预览高亮及房屋检查器「出入口」按钮面板。

【本轮施工目标（新逻辑拆为 <250 行独立子脚本）】
1. **建前 3D 大门朝向指示与旋转预览**：在 `city_creation_renderer.gd` 的筑屋预览层（通过独立子脚本）绘制清晰的暖金色门垫/箭头标示当前 `prebuild_door_yaw` 朝向，且靠路时高亮显示预期接驳引道。
2. **建后 3D 外墙直接点选增删门模式**：在房屋检查器「出入口」区增加「点墙设门」小按钮，开启后鼠标悬停建筑任意裸露一楼外墙时高亮门框虚影，左键直接开门/封门。
3. **斜坡道路自适应门阶底座 & 多格连门防拥挤**：改进 `Frontage.porch_plan` 与门阶底座使其在斜坡路面两侧均自然接地无悬空；对 3 格以上未手动改门的连续临街长屋仅在主门生成完整雨棚、副门用简洁石槛。

【验证要求】
- 跑通 `tests/test_city_creation_doors_and_roads.gd`、`tests/test_city_creation_road_connection_feedback.gd`、`tests/test_city_creation_legacy_roundtrip.gd` 与 `check_ai_harness.py`。
- 实窗截图（`验证记录/round_doors_3d/`）核对斜坡门阶、门前石板引道与建前门向标示。
```

---

## 提示词 4 · 市民深度行为演出、结伴同行与双向经营可视化（区块 07）

```text
你正在负责 Godot 4.7.2 项目《共鸣之城》的市民真实互动与核心循环可视化打磨。
【按需阅读范围（只读这 3 份）】
1. AGENTS.md
2. 文档/区块/07_市民与核心循环设计.md
3. 文档/区块/05_工程与验收.md

【当前基础】
已实现 `city_creation_route_solver.gd` 可采纳 A* 加速、`city_creation_citizen_batch.gd` 远中景 MultiMesh 合批、`city_creation_citizen_social.gd`（街角攀谈、心情/灵感传递、3+ 市民即兴合鸣活力圈反哺面包坊 +18% 产能）及 `city_creation_city_stages.gd`（五阶段演进与大屋门户承载模型）。

【本轮施工目标】
1. **双人结伴同行与合奏视觉演出**：在严格保证 `test_city_creation_citizen_lod.gd` 屏内/屏外确定性一致前提下，为触发攀谈和 3+ 市民即兴合鸣的场景增加温润的 3D 音符/暖金涟漪环演出，并让高灵感结伴居民提高前往同一茶座/广场的概率。
2. **大屋产能/工位与工坊活力圈打通**：将 `CityStages.evaluate_building_scale()` 的效率系数（多门/宽街满载 `1.12x` vs 单窄门 `0.84x`）与 `CitizenSocial.building_vitality_multiplier()` 同步接入 `city_creation_workshop.gd` 与 `city_creation_cafe.gd`，形成完整的“多门/好路 → 市民高频相遇 → 工坊/面包坊/茶座全线提效”双向正循环。
3. **核心循环清晰看板**：在手记 `J` 或独立轻量折叠卡中用玩家直觉语言展示全城 5 阶段进度、大屋承载健康度与街坊互动热点（零工程黑话）。

【验证要求】
- 必须全部通过：`tests/test_city_creation_citizen_social_and_perf.gd`、`tests/test_city_creation_citizen_lod.gd`、`tests/test_city_creation_stages_and_guidance.gd`、`tests/test_city_creation_bakery_life.gd`、`tests/test_city_creation_cafe_life.gd` 与 `check_ai_harness.py`。
```

---

## 提示词 5 · M85 大城冷加载（23s → <6s）与跨水建桥增量发布（5s → <1.2s）（区块 05）

```text
你正在负责 Godot 4.7.2 项目《共鸣之城》的大城性能冲刺（M85）。
【按需阅读范围（只读这 2 份）】
1. AGENTS.md
2. 文档/区块/05_工程与验收.md

【核心聚焦文件】
- `scripts/visual/city_creation_budget_rebuild.gd`
- `scripts/visual/city_creation_renderer.gd`（只许委托/瘦身，严禁超 3009 行）
- `scripts/world/city_creation_terrain.gd` / `city_creation_water_crossing.gd` / `city_creation_network.gd`
- `tools/profile_creation_ground.gd` / `tools/profile_creation_large_life.gd`

【施工目标】
1. **建桥脏区局部裁剪**：新增/修改跨水道路与桥梁时，仅重建受影响河岸地形块、桥头路肩与相邻 1 跳路口，避免全谷地形全量重建（目标新桥发布 <1.2s）。
2. **300 屋冷加载热点消除**：消除冷加载时的重复 `ground_height` / `water_clearance` 查询，把 `Network.prepare()` 中 O(N×S) 重复寻路升级为按服务端口为源点的单源最短路复用（目标 300 屋冷开 <6s）。
3. **严格等价性**：增量更新与冷加载的几何、高程、阴影、拾取和市民路径结果保持一致；过期后台任务严格丢弃。

【验证要求】
- 输出优化前/后对照基准表至 `验证记录/round_m85_perf/`，跑通 `check_ai_harness.py`、`test_city_creation_legacy_roundtrip.gd`、`test_city_creation_citizen_lod.gd` 与 `profile_creation_ground.gd`。
```

---

## 提示词 6 · M86 全旅程 Play Test、窄窗验收与双库发布收口（区块 02 + 05）

```text
你正在负责 Godot 4.7.2 项目《共鸣之城》的整体验收收口（M86）。
【按需阅读范围（只读这 3 份）】
1. AGENTS.md
2. 文档/区块/02_界面与交互.md
3. 文档/区块/05_工程与验收.md

【施工目标】
1. 编写并运行端到端隔离验收脚本，完整走通：空谷起手（含「村落起步」与「完全自由」切换）→ 建前预设门向筑屋 → 建后增删多门与修路引道衔接 → 跨河成桥 → 四大视觉氛围（瑞士/金秋/暗沉黑夜/温暖星夜）切换 → 24 套互动伴奏 + 确认乐句 → 市民社交与阶段跃迁 → `1440×900` 与 `800×540` 窄窗 UI 核查 → 存档切城无污染。
2. 逐张核查截图无文字裁切、无面板碰撞、无工程黑话；按 `文档/37_双库同步与云端施工.md` 核验发布边界（严禁纳入 `废弃/`、`验证记录/` 与本地大音频）。
3. 将最终结果登记到 `验证记录/round_m86_final/` 并更新 `PROJECT.md`（严守 <=120 行 <15KB）。
```
