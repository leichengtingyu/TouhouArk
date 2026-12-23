# TouhouArk 架构导航

Godot 4.7.2 stable · Wave 2 内容合入与 Wave 2d 家具协议修正 · 开发基线 acf91c8（m4-step3b-clean）。工程红线见 [AGENT.md](AGENT.md)，进度与实机验收见 [STATUS.md](STATUS.md)。路径相对项目根目录。

## 入口与时序

`project.godot` 启动 `scenes/m2_sandbox.tscn`。从 [m2_sandbox.gd](scenes/m2_sandbox.gd) 的 `_ready()` 查找依赖装配。各系统通过 `setup()` 接收协作对象，跨层通知走 Autoload `EventBus`（`core/event_bus.gd` 禁止声明 `class_name`）。禁止跨层硬编码节点路径。

- **阶段**　`core/game_cycle.gd` 管理 DAY → NIGHT → SUMMARY。白天操作见 `scenes/hud_day_actions.gd` 和 `scenes/build_controller.gd`，夜间危机与战报见 `entities/hazards/hazard_manager.gd`，修复契约见同目录 `interactable.gd`。
- **模拟**　主场景 `_process()` 取 `get_effective_sim_dt(delta)`。正步长依次推进船员和积水，仅在 NIGHT 调用天气系统的 `tick()`。
- **暂停**　事件弹窗打开时模拟步长归零。`_sync_modal_pause_state()` 同时控制周期、危机、玩家、建造输入和相机。新增独立处理帧的节点也要检查暂停与恢复。输入优先级为模态弹窗 → HUD 按钮 → 镜头 → 世界交互。

## v0.2 第 22 棒：名作×船舱空间联动与展厅受淹暂失

- **外部规则与纯逻辑校验**：`data/artworks/artwork_spatial_rules.json` 声明 `version: 1`、`enabled: true`、`wet_policy`（60 提醒 / 70 暂失 / 50 恢复）以及 3 条 `environment_rules`（`upper_gallery` 高层雅室、`light_gallery` 灯影展厅、`machine_gallery` 机关展厅，`scope: compartment`，`stat_key` 为 `crew.repair_speed` / `crew.move_speed` / `crew.bail_speed`，`MULT` `+0.05`）与 2 条 `resonance_rules`（`paired_exhibition` 双画联展 `+0.03` / `three_arts` 三艺同展 `+0.05`，`scope: deck`）。`core/artwork_spatial_rules.gd`（`RefCounted`，无 `class_name`，调用方显式 `preload`）负责严格 Schema 校验（`validate_schema` / `load_from_data`，禁止画作 ID 选择器，非法配置返回 false 并安全降级关闭）与纯函数匹配（`match_environment_rule`、`pick_resonance_rule`、`occupant_has_capability`、`compartment_capabilities`）。能力标识统一用 `power_source`（`def.is_power_source or has_trait("main_breaker")`）与 `powered_pump`（`traits`），按 `occ.origin` 所在分舱判定且实例去重，存在即满足，不随断电/跳闸/冗余待机抖动，源码零具体画作/设施 ID 分支。
- **专用步进信号**：`FloodSystem.flood_step_completed` 在 `advance(delta)` 末尾、`if changed: _publish_flood()` 之后且在 `if changed` 之外发射一次；`voyage_frozen` / `_grid == null` / `delta <= 0` 走既有早退不发射；`set_stat_modifier`、`_publish_flood`、拓扑广播均不发射；`step(delta)` 仅委托 `advance` 不重复发射。
- **词条桥与局部键**：`ArtworkModifierBridge` 来源命名隔离为基础 `art_frame:<occupant_id>`、环境 `art_space:<comp_id>:<rule_id>`、共鸣 `art_resonance:<deck_index>`；`apply_spatial_modifier` 直接写入 `FloodSystem.get_stat_modifier_stack()` 的真实局部消费键 `crew.<kind>_speed:<comp_id>`（分舱）与 `crew.repair_speed@deck:<deck_index>`（楼层，由 `FloodSystem.floor_stat_key` 生成），不广播中间 `flood_updated`。全清走按来源 `remove_source` / `clear_frame`，从不调用 `ModifierStack.clear()`。`FloodSystem._build_compartments()` 清空泵栈后由 `ArtworkSystem.on_topology_changed` 仅为有效（非湿）画框恢复基础 `pump_efficiency`。
- **湿态状态机与最小差分**：`ArtworkSystem` 以 `occ.origin` 经 `get_compartment_id_for_cell` / `get_cell_deck_index` 取唯一分舱与楼层（`comp_id == 0` 合法，`-1` 保留基础词条、不置湿、不授空间/共鸣），缓存 `_frame_bindings`、`_wet_frames`、`_spatial_effects`、`_resonance_effects`、`_warning_latches` 并以 `_syncing_effects` 防重入。DAY 全部基础词条生效、湿态清零、空间/共鸣仅预览不落栈；DAY→NIGHT 在天气与拓扑同步后首次评价（≥70 暂失、<70 生效）；NIGHT 由 `flood_step_completed` 驱动迟滞（生效 ≥70 暂失、暂失 ≤50 恢复、50<level<70 保持），普通稳态步进仅查缓存引用且零栈增删，变化时先全采样再一次批量提交差分。`m2_sandbox._on_pre_phase_changed` 调 `ArtworkSystem.on_pre_phase_changed`：NIGHT→SUMMARY 在 `apply_dawn_settlement` 前做末次采样并锁定湿态（SUMMARY 内排水至 50% 以下不重挂，空间/共鸣退出 ModifierStack），SUMMARY→DAY 在天气预报与自动存档前清湿态与夜间空间并恢复基础词条。非正式 NIGHT/SUMMARY 内存快照 `import_state` 冷启动按当前水位 ≥70 初始化并即时锁定，正式 `export_state` 严格保持原 5 键、`version=1`。
- **代表去重与共鸣**：同一基础组（`ArtworkCardRegistry.get_group_base_id()`）全船去重，按 `occupant_id` 升序取首个有效生效实例为代表（代表暂失由剩余代表接替，绝不删除挂载）；环境适配同舱同类只取 1 份，共鸣按楼层有效组数与类别数取最高达成档（每层最多 1 条），跨层不共鸣。
- **视觉、面板与 HUD**：`ArtworkFrameOverlay.build_wet_draw_ops()` 在原 `build_draw_ops()` 与 `_draw()` 基础循环之后做纯矢量叠加（60–69.9% 暖金细线、≥70% 灰蓝雾层+两道水纹+水滴轮廓折线，空框不画），Z=11、纹理缓存与原 op 条数/顺序不变。`ArtworkDetailView` 新增独立 `spatial_status_label`（不改 `modifier_lines` 与 `FrameLockLabel.text`）；`ArtworkModal` 支持 `select_frame_candidate` 在未点挂入前按画框分舱/楼层实时预览夜间适配（`power_source` 显示「电源设施」）与同层联展并标「夜间生效」，夜间显示当前水位、已激活空间/联展或统一人话「展厅进水，画作效果暂时失效，排水后自动恢复，不会损毁」；图鉴与奇观不显示局内湿态。`HudLedger` 保持 7 组 28 行与第 25 行 `value`，`detail` 展示生效/进水暂停与当前联展，`_display_source_name` 映射中文名并以「展厅效果」兜底未知画作来源。60% 提醒走 `ArtworkSystem.gallery_alert` 信号与 `SandboxHud.show_gallery_alert` 纯 HUD Toast（同舱一条、单步跨 60/70 只发暂失提示、≤50 解锁、指挥耗尽无误导字样），绝不进入 `WeatherSystem` 或 `EmergencyCommandSystem` 公开预警。原因码中文兜底接 `FurnitureSpace.MESSAGES`，生产 UI 11 个缺字已替换为四套子集字体全覆盖字符。

## v0.2 方案 1 终调：泵分流收紧、欠支进水、怒海终局复合与展厅软提示

- **船舷排水分流**：`data/ship_physics_config.json → pump_group_load` 为 `free_power_draw: 4`、`excess_draw_factor: 0.125`（`difficulty_ids: ["lunatic"]`、`apply_on_climax/endless: true`、`exempt_difficulty_ids: ["easy"]` 不变），公式仍为 `G = 1 / (1 + k·A·max(0, D − F))`（`FloodSystem.get_pump_diversion_multiplier_for_load`）。怒海锚点 `D≤4 → 1.00`、`D=5 → 0.88889`、`D=6 → 0.80`、`D=8 → 0.66667`、`D=16 → 0.40`（与旧值精确相等）；安澜全豁免、常世/巨涛普通夜 `G=1.00` 不变。`HudLedger` 第 8 行与 `BuildController._pump_free_draw_limit` 均从配置读取免分流线，不写死阈值数字。
- **结构欠支进水代价（非阻断软约束）**：`structural_support` 新增 `undersupported_leak_inflow_mult: 0.25`（既有 `exempt_floor_count: 2`、破洞权重 `2.0 / 0.85` 不变）。`ShipPhysics._sync_support_shortfall_leak_modifiers` 在 `update_water` 入口对 `support_shortfall_floors` 各欠支楼层 `deck_index` 注册唯一来源 `ship_physics:support_shortfall:<deck_index>` 到楼层键 `FloodSystem.floor_stat_key(leak_inflow_rate, deck_index)`（即 `leak_inflow_rate@deck:<idx>`，`ModifierStack.Op.MULT` 相对增量 `+0.25`），由 `FloodSystem.get_compartment_effective_leak_inflow_rate` 在真实漏点格路径消费；补龙骨柱达标、拆层或读档/拓扑重建时按来源与既有栈条目彻底清理，幂等不叠加，绝不阻断 3F+ 无柱建造。`HudLedger` 第 17 行与 `_display_source_name` 显示「结构欠支」与「破洞权重 ×2.0 · 破洞进水 +25%（补建龙骨柱可解除）」及楼层修饰明细（保持 7 组 28 行）；`structural_support.warning / preview_shortfall / removed_warning` 同步标注 `+25%`，`StructuralSupportOverlay.get_support_detail_text()` 提供欠支详情文案。
- **展厅 UX 与建造软提示（不动画作数值）**：`ArtworkModal` 行内在标题下文案列新增 `SpatialTagLabel`（`ArtworkSystem.get_mount_short_tag_text` 复用 `get_mount_preview` 输出 `[展厅名 +5%]` 与 `[双画联展]`/`[三艺同展]`，`status` 仍保持 `[当前挂载]/[可挂载]` 纯文案），`open_frame` 在画框为空、白昼可编辑且存在未挂载可挂名作时自动预选 `get_first_mountable_owned_id()` 并展示详情与空间预览（卸下刷新不自动预选，无候选时显示 `_frame_info_empty`）。`BuildController` 新增独立 `gallery_warning` 预览字段与 `get_gallery_preview_warning`（`FURNITURE`/`MOVE` 的 `MOVE_PLACE`/`REMOVE` 合法预览，经 `_controller.bind_artwork_system(_artworks)` 绑定），调用 `ArtworkSystem.get_facility_gallery_hint_for_comp` / `get_frame_move_gallery_hint` 给出放入电源/水泵失去「高层雅室」、移走/拆走电源失去「灯影展厅 / 机关展厅」及正向激活提示；HUD 警告拼接时与 `access_warning` / `power_warning` / `stability_warning` 并列保留、不覆盖且不阻断。
- **标准怒海 D9 复合**：见下节「复合海况」更新后的资格与导入清洗规则；`WeatherSystem` 与 `WeatherCardRegistry` 继续零具体天气 ID 硬编码与零裸随机调用。

## v0.2 第 21b 棒：区域应急指挥与海况空间协议

- **指挥核心**：`core/emergency_command_system.gd` 由 `CrewSystem` 持有，全部参数在 `data/m2_config.json → emergency_command` 声明（普通夜 2 次、复合夜 +1、12s 持续 / 18s 共享冷却均从生效起算、`max_active_commands=1`、最短承诺 1.5s、切换迟滞 25pt、零资源消耗、零属性倍率加成）。`CrewSystem` 只保留薄封装、一次性 `_command_retarget_pending` 与三档职责/个人四态覆写回退；无生效指挥时严格走原 `_assign_tasks()`。
- **任务与保护（21b-fix）**：重点抢险以 `FloodSystem.Compartment` 为唯一分舱单位，突破普通抢修前 3 曼哈顿截断；`_compute_plan` 先预填受保护成员占用的任务使用计数/容量池并排除其目标，再保留仍有效的 1.5s 承诺与 +25 迟滞，其余合法「成员 × 任务」组合按统一评分（含真实跨层 `path_cost`、职责偏置、连续性）全局排序择优，第一轮不同任务优先、第二轮按阈值允许协同。保护 ≥75% 抢修、推进中的合法合闸、打滑硬直，以及外部临近决堤（T≤6s）现有同伴处理者并经 `_validate_imminent_external_handlers` 做最终剩余处理者校验；船长仅 `_interact_held` 实际长按维修时才计入处理者与接管让位（`_player_hazard_intent_cell` / `_is_captain_actively_repairing`）。提前赴位仅对有倒计时的周期预警最多 1 人（`persistent` 持续风险区只提升真实任务优先级不空等）；低收益残水（L<20% 且被动净速率<0）不占舀水，满舱高压允许第 2 人舀水；应急计划内的抢修承诺键用稳定 `"repair:x,y:kind"` 跨快照延续。
- **应急保电与合闸执行（21b-fix）**：`FloodSystem.get_power_fault_impact()` 区分真实新增通电排水泵与仅切换供电归属的泵，仅当恢复带来正排水增量时置 `has_affected_drain`（+35 分）。`advance_crew_breaker_reset(cell, delta, reset_duration_sec, target_cell, actor_id, avoid_cell, owner_key, step_id)` 扩展后 4 参默认值保持旧签名兼容；每个模拟步最多 1 次同伴成功推进（`begin_crew_breaker_step` 帧锁），原所有者失效只按原所有者自身站位 `_crew_breaker_owner_cell` 与状态判定，不抢船长锁格；跨快照所有者用稳定 `card_id`（`crew_owner_key`/`crew_owner_cell`）持久化并由 `_rebind_breaker_owner_after_import()` 重绑。
- **暂停与交互（21b-fix）**：夜间暂停只保存草案（高亮与预计人数；保电草案同时存解析后的电源分舱 `compartment_id` 供 `sea_command_overlay` 高亮），恢复瞬间正式提交扣次；未暂停立即提交。武装选舱态通过 `_is_artwork_interaction_blocked()` 隔离装饰框，并在捕获左键前经 `is_screen_point_over_gui` 排除可见 HUD/GUI 命中（`_input` 亦直接放行 GUI 点击），保证点击指挥/暂停/倍速/账本按钮不被选舱吞掉；右键或 `cancel_active_tool()`（含 Esc）退出。夜间现场内存快照保存次数/冷却/生效/承诺/草案，正式存档仍只允许白昼。`SUMMARY` / `DAY` / 跳夜 / `game_over` 立即清场。
- **结构化 5s 预警**：`WeatherSystem.get_structured_warnings()` 只读返回预警 ID、类型、`sim_dt` 剩余秒数、目标格、关联分舱、楼层/舷侧、确定程度与推荐指挥类型；周期冲击在 5s 前用克隆 RNG 状态预测（复用真实候选过滤与权重），不消耗 `weather` / `weather_night` / `hazards_night` 流、不占并发槽，候选失效动态重算或撤销。旧 3s `EventBus.weather_warning` 与 HUD `_tick_weather_warning(delta)` 原样保留；HUD 空间预警面板只由 `sim_dt` 推进，最多 2 项且全控件鼠标穿透。
- **复合海况**：`data/weather_cards.json → compound_policy` 与各卡 `compound` 声明驱动，未声明 `compound` 的卡默认单卡。复合资格分两条互斥路径：① 既有无尽路径 `endless && day > target() && climax(day)`（及策略 `peak_only`/`min_day`/冷却）完全不变；② 方案 1 新增标准终局路径 `standard && day == target() && difficulty_id ∈ compound_policy.standard_finale_difficulty_ids`（配置为 `["lunatic"]`，`standard_finale_chance: 1.0`，`WeatherCardRegistry` 缺省回退 `[]` / `0.0` 向后兼容），`WeatherSystem.set_voyage_context` 第 4 参传入当前 `difficulty_id`（`m2_sandbox` 在初始化/读档/`_sync_voyage`/`_sync_pump_group_context` 同步注入，`set_difficulty_id`/`get_difficulty_id` 可单设）。其余 `easy/normal/hard` 标准 D1–D9 与 `lunatic` 标准 D1–D8 严格 0 副卡。白昼 `draw_forecast` 主副一次确定且同日幂等，概率读 `standard_finale_chance`（终局路径）或无尽曲线（无尽路径），副卡用独立 `weather_compound_*` 随机域。入夜生成有效副本，不改原卡：雷暴 `-20`（裸值 45%，上限 60%）、脉冲 ≤1 且间隔 ≥22s、雨源去重一份；巨浪每次 1 处、间隔 ≥18s、`strict_prefer_kind` 无窗不回退漏水；暗礁漏率 +15%（MULT 0.15）、底层权重 ×2；跨类冲击最小间隔 ≥6s，复合爆发严格按 `max(0, max_active - active)`，复合当夜自动叠加应急指挥 `compound_bonus_uses: 1`（2+1=3 次）。`override_forecast` 清副卡，主卡 ID API 保持兼容；快照保存副卡、复合历史、排程、字符串化副卡 RNG 状态与 `difficulty_id`；`import_state` 按当前航程模式 + 难度 + 天数 `_is_compound_day_basic` 校验副卡合法性，非法副卡字段连同其周期运行器由 `_reconcile_runtimes_after_import` 强制清洗（标准怒海 D9 合法复合快照可幂等往返）。
- **HUD 与纯矢量层**：`GridView.ensure_sea_command_overlay()` 懒加载 `scenes/sea_command_overlay.gd`，复用 GridView 虚线/线段方法画舷窗框+朝内箭头、电源闪电折线、底舱短划线与选舱/执行分舱边界标注（无贴图资产）。`SandboxHud` 双卡标题用 4 份不可变子集字库均覆盖的 `+` 连接（全角 U+FF0B 不在子集内，故不写入字体），账本第 1 行去公式残渣、第 18 行读完整活跃集合及雷暴主/副卡雨量。

## M4-3b 传送门卡带与船员寻路

`data/blocks/general/` 的方块卡可声明 `portal_link`。缺省为禁用。启用的卡须有非空分组和可通行的方块定义。

| 字段 | 类型与含义 |
| --- | --- |
| `enabled` | 布尔，默认为 false。 |
| `group` | 字符串。去除首尾空白后，同组恰好两座且两端均可站立时配对。 |
| `cooldown_sec` | 有限正数，默认 1.2。穿越后从入口卡取值，按角色分别计时。 |
| `path_cost_cells` | 有限正数，默认 1.0。入口到出口的有向寻路边权重，每个普通寻路步长计 1。 |

- 首张卡位于 `data/blocks/general/gap_portal_1x1.json`。蓝图与进阶抽屉提供墙挂 1×1 门，每船两座，每座 22 废料、0 奉纳玉、重量 1。墙挂能力所在格可同时放吸水垫或抽水泵。与原本阻挡通行的泵同格时，GridModel 允许角色接近和落脚，墙挂移除后恢复该泵原有碰撞。
- `core/portal_network.gd` 从 GridModel 占格及 BlockCatalog 读取能力。建造、拆除、结构变化、家具被毁、撤销与读档重算双向边。正式存档与 F1 都用既有占格保存卡片 ID 和坐标，读档时立即从卡片重建配对。角色快照允许缺省冷却字段，旧档由零冷却开始。闪光随读档清除。
- CrewNavigator 保留普通路径的 BFS。有配对时按等效步数做带权最短路。CrewSystem 在抢修、复电、舀水及集结时使用此路径，并在入口格复核出口与冷却后更新格位及舱内特质。边变化后重算，失效边不会进入移动插值。冷却结束后可在后续调度中再次使用传送门。
- 船长停在入口时沿用 E 键提示。现有合闸、修补与舀水意图优先，传送需新一轮按下。夜间共享模拟步长推进角色冷却及紫金微光。独立 PortalOverlay 挂在既有 PowerOverlay 下，画出合法建造预览和已配对门的淡紫虚线，单门悬停显示配对要求。占位随开合换色，可从 `art_manifest.json → general_furniture` 读取可选 PNG。穿越复用 `event_open` 音效。
- 专项场景为 `tests/test_m4_step3b_portal_selfcheck.tscn`，覆盖虚构卡、30 列船、跨三层作业、交互优先级、冷却、失效路径与两种存档。

## M4-3 羁绊与作业

### 名单与羁绊卡

- `data/crew/<id>.json` 的 `tags` 是去重的羁绊标签，独立于招募用的 `role_tags`。CrewSystem 持有 `core/synergy_system.gd`，由 CardLoader 扫描 `data/synergies/*.json`。跨轨镜像为 `wave2_pool/data/synergies/`，运行时只加载主工程。
- 单卡含 id、name、match_type 和 tiers。tag 模式提供 tag，按船长和同伴的唯一 ID 计数。crew_pair 模式提供 required_crew_ids，必须全部注册且在船，缺卡时整张休眠。tiers 按正整数 count 严格递增，双人彩蛋仅一档且人数等于名单长度。只取已达成的最高档。summary 供悬停显示，调整 modifiers 后须同步改写。
- 每条修饰指定 stat_key、op、value。全船默认 scope 为 ship，支持 crew.move_speed、crew.repair_speed、crew.bail_speed、crew.reset_seconds、pump_efficiency、power_trip_threshold_pct、leak_inflow_rate 和 dawn_drain_ratio。跳闸线 ADD 用百分点，排水比 ADD 用小数。scope 为 outer 或 bottom 时，inflow 投射到对应分舱破口与舷窗进水键。night_only 仅在夜间写入。
- 开局、增减成员、换阶段、拓扑重建和读档时，先按 `synergy:<id>` 撤销旧来源，再写入 FloodSystem 的 ModifierStack。存档保留名单，不缓存羁绊效果。选角与招募弹窗使用 tag 卡的 name。HudCrewStrip 上方的 SynergyBadges 优先显示已达成组合，再显示差一人的预告。
- 共 13 张羁绊卡（7 张标签、6 张双人）。Wave 2 增加妖铃组、秩序与颠覆、古明地姐妹、红魔姐妹，并可用蕾米、芙兰、觉、恋激活 `mansion_sisters` 四人档。旧羁绊读取器的门控支持昼夜和名单，按单卡选择作用域。秩序与颠覆采用夜间加成，舱水门槛由正邪的 `crisis_surge` 单独判定。觉与恋同船时，双人卡减少底舱进水，`mansion_sisters` 同时提供全船跳闸线加成。
- `tests/test_m4_step3_synergy_roster_selfcheck.tscn` 用临时卡包验证虚构标签、未来角色休眠、满编布局、正式槽读写和联锁。Wave 2 专项覆盖新增双人卡的生效及注销、四人档和三张正式动态特质。

### 通用特质

船长和同伴共用 CrewTraits.RuntimeState。参数可平铺或放在 params 内，倍率 1.2 表示提速 20%。个人作业速度先经个人 ModifierStack，再按分舱和全船修饰求值。

| type | 参数与行为 |
| --- | --- |
| repair_streak_haste | 修补、清障、合闸成功时每次增加 bonus_per_stack，最多 max_stacks 层。每次成功重置 decay_sec 模拟秒，暂停冻结、倍速同步，黎明清零。快照中 streaks 按芯片顺序保存层数与剩余秒，缺省空。 |
| crisis_surge | 角色所在舱水位比例达到 flood_ratio_threshold（0～1），或 trigger_on_capsize_crisis 为真且全船触发倾覆预警时，抢修和舀水分别应用 repair_speed_mult、bail_speed_mult。每次作业复核。 |
| power_guardian | 复电耗时除以 reset_speed_mult。local_trip_threshold_bonus 以百分点加入所在分舱，沿用分舱光环的迁移和清理。 |

### 联锁复电

- 通用家具 `remote_power_interlock_1x1.json` 使用 wall_mounted 独立槽，造价 18、重 1、max_count 2。art_key 对应 art_manifest.general_furniture 可选 PNG，缺图由 FurnitureOrnament 的 copper_switch 图案绘制。
- `interlock_reset_scope: "ship"` 在拓扑重建时登记设备原点。盘无需额外电源容量，按所在格电路状态判定可用，同格电路故障时暂停联锁。故障期间可用盘进入船长和 AI 的合闸目标集。任一可用盘或故障电源合闸时，所有故障电源和短路泵同时进入保护期，只派发一次 breaker_reset，音效与战报均计一次。独立修泵、无可用盘时仍单点复位。拆除、撤销、读档由网格与原 circuits 重建。
- 同伴合闸避让按目标格粒度判定：仅当船长按住交互键且 `Player.get_active_breaker_cell()` 锁定某故障电源/联锁盘格时，同伴才跳过该格；船长仅靠近或站桩不构成阻塞。同伴合闸任务按 `claimed_breakers` 每格最多一名认领，其余故障电源、灾害与积水照常调度；船长开始/停止/切换合闸目标会立即触发重评。

## 船舱、接缝与积水

- `GridModel` 用 `logical_row(y)` 从船底向上编号，`cell_y(row)` 转回 Godot 画布。M1 静态布局与 M2 扩建共用 `ROWS_PER_DECK = 2`。M2 的 Row 0、1、2、3 分别对应 y 8、7、6、5。相机、拾取和绘制都使用同一个格矩形。
- 白昼 Q 横向扩底舱，E 建上层，W 在下层接梯。梯子覆盖下层头格，必须有同列上舱。屋顶只有外壳封边。玩家和同伴共用 `CrewNavigator` 判断落脚与跨层通行。
- 水平接缝键为上层脚格。上下同列均有舱时默认有楼板，`open_floors` 只记录开口。R 从接缝上下两侧均可拆装。承托普通家具时不能开洞，贯通家具跨过接缝时不能补板。梯子通行口保持水密。
- 垂直接缝键为右侧脚格。Y 按鼠标所在格的左右半格就近吸附，X 在四分之一格内优先拆墙，右键轻点取消。每段隔墙跨一整层，独立于家具槽。`CabinEdgesView` 按船员中心距 0.48 格触发 0.15 秒收放，水路只查询 `bulkheads`。在 `assets/sprites/hull/thin_bulkhead_v.png` 放入透明 PNG，重新加载场景后自动取代 8 像素占位柱。路径由 `data/art_manifest.json` 的 `structure.thin_bulkhead_v` 指定。
- `FloodSystem` 按四邻域 BFS 分舱。每格满水体积为 1，按逻辑行升序填满低行，剩余水量在同一行平分。重建前保留每格水量，合舱和分舱后重新分配。积水与水面均逐格绘制。单次结构操作通知 `compartments_changed`，建造、撤销和读档批量修改完成后统一广播 `grid_changed`。
- `core/legacy_cabin_layout.gd` 只在恢复缺少 `edges` 的旧船时转换三行坐标和旧格型，重建船舱、梯口与开口，校正危机、船员和家具位置。新版快照包含楼板开口、薄墙、梯子三组键。
- `core/z_layer.gd` 定义场景绘制顺序。舱壁 4、结构和梯梁 6、家具 10、隔墙 12、船员 15、积水 18、外壳及底龙骨 20、建造预览 30。龙骨从 Row 0 底边向下延伸 21 像素。交互与几何回归见 `tests/test_cabin_edges_selfcheck.tscn`。

## M4-UX4 家具与空间协议

- M2 沙盒、HUD、建造和积水系统共用 `BlockCatalog.furniture_data()`。它保留内置卡和里程碑卡，再通过 CardLoader 按稳定顺序扫描 `res://data/blocks/general/` 与 `res://data/blocks/signature/` 的 JSON。单卡用 `id`，卡包用 `cards`。ID 不得与内置卡、blocks_extra 或其他目录重复。专属目录仍要求归属船员。M1 的 `load_all()` 无参调用仍只返回原三张基础卡。
- 新通用卡随场景加载进入左侧「蓝图与进阶」滚动抽屉，显示尺寸、造价与效果。只需新增 JSON 并重新进入场景。可选 `art_key` 对应 `data/art_manifest.json → general_furniture` 的 PNG 路径。导入后由 `entities/blocks/furniture_ornament.gd` 绘制，缺图用 `color` 和 `motif`（turbine、pillar、vane、float 或默认木牌）。F3 切换白盒。贴图和占位图均不写入 GridView。
- `size` 支持 [宽,高]、{x,y} 或独立的 width、height，缺省为 1×1。`span_decks` 是可选布尔值，默认为 false。单层家具以该层左上格为原点，`size` 指本层的列数和网格行数。芙兰水晶柜在初始层的 y=7、y=8 各占连续两格，四格共用一个实例 ID。64 像素网格下放置、绘制、拆除均使用 128×128 外框，256×256 贴图等比缩放，上方可继续加盖甲板。
- 高于两格的家具从左下脚格向上连续占格，默认启用 `clears_internal_h_edges`，放置时移除占地内部的楼板。拆除后保留开口，可用 R 手动恢复。`span_decks` 保留旧卡兼容。
- 家具默认归入 `Z_LAYER.FURNITURE`。结构柱通过 `structure_back` 进入结构层，1×2 精确顶满单层。墙挂卡的 `full_cell_art` 使用完整格矩形，`outline_glow` 可设置轮廓颜色、宽度和呼吸开关。贴图轮廓在初始化时从透明通道提取。
- `core/furniture_space.gd` 共用预览和点击判定。`wall_mounted` 强制使用 wall_mount 槽、无阻挡和减速，允许与地面物件共存，拆除先摘挂件。`bottom_deck_only` 限第 0 层。`outer_edge_only` 按放置时全船各层的最左、最右已建列判定，不含外推舷窗。`open_sky_only` 排除上方甲板、平台与承重结构，M2DeckOps 在后续加盖前反查下方设施。拒绝原因经原有 EventBus 传入鼠标提示。
- `GridModel.Occupant.row_step` 为有符号行距，旧档缺省 +1，贯通卡为 -1。多格实例按 ID 计费、计重、分配供电、撤销与退款。任一占用格可拆除整件。正式槽、F1 和 Ctrl+Z 共用网格序列化与槽位重建。支撑多格设备的楼板不能先拆。
- `weight` 覆盖旧重量表，`buoyancy_bonus` 直接加到总浮力，`span_stress_reduction` 从超宽外缘浪压倍率中扣减，最低 1.0。ShipPhysics 按实例汇总，原 WAVE 来源同步修正漏水及撞窗进水，拆除与恢复时重算。带电设备的 `power_draw` 默认为 1，每台电源按原优先级整份分配，不能跨电源拼接。`pump_rate_mult` 是生效泵相对标准排量的倍率，默认 1，另受原泵效修饰。全船跳闸阈值沿用 passive_modifiers 的 ship 作用域。
- 新专项 `tests/test_ux4_furniture_atmosphere_selfcheck.tscn` 使用独立的临时卡片与正式槽文件，不覆盖玩家存档。

## M4-UX3 / UX4 动态海面与船体外饰

- `scenes/ukiyoe_sea_backdrop.gd` 以视口逆变换定位两个忽略鼠标的 ColorRect。`scenes/ukiyoe_sea.gdshader` 在 `Z_LAYER.SEA_BACK` 绘制和纸天色、流云、远岬和三层浪带，半透明前浪位于 `Z_LAYER.SEA_FRONT`，低于交互提示。旧背景精灵自身透明，保留 GridView 的边界查询和 F3 显隐信号。
- `data/sea_visual_config.json` v1 经 ConfigLoader 读取，`valid_rules()` 校验。四个 layers 从远至近，above_keel、amplitude、wavelength 用世界像素，speed 用像素／模拟秒，可为负，parallax 为镜头平移系数。天气优先生效卡，其次预报卡。按 chip_motion 中的顺序取首个匹配芯片，未匹配用 default_motion。两者给出波幅和速度倍率。夜间默认 night，可由 night_palette 替换，航程终局夜优先用 finale。白昼和结算用 day。
- `draft_lift_px` 按 ShipPhysics.tier.id 只抬升前浪，正常、重载、深吃水分别为 0、15、32 世界像素。天色、吃水、倍率按 transition_seconds 指数平滑。相位用 `get_effective_sim_dt()` 积分，暂停仍跟随镜头。读档时 `sync_state()` 直接对齐现场，视觉状态不写入存档。
- `scenes/ship_hull_ornament.gd` 在 GridView 下以 `Z_LAYER.HULL_BACK` 绘制。复用 CameraRig 对 GridModel 的包围盒查询，左右下角含舷窗，右为船首，左为船尾。`grid_changed` 同步扩建、拆除、撤销及读档。上层悬挑时横梁接回底层。总览的 overview_padding_x 仅为外饰预留空间，不改变有效网格或碰撞边界。
- `data/art_manifest.json → hull_ornaments` 的 `hull_bow_ornament`、`hull_stern_ornament` 分别指向可选 PNG。各自缺图时用 wood 配色程序化绘制。按屏幕朝向制作，建议透明画布 152×160 或等比倍图，船首锚点 (64,140)，船尾 (88,140)。登记并导入后重新进入场景生效。
- `sea_ecology.gd` 复用海面着色器的相位和波形。ecology.landmarks 与 debris 在船后随远浪、近浪运动，fish 与 ruins 在前浪上叠加深水剪影。每组 shapes 决定轮换图案，spacing 为世界像素间距，speed 为像素/模拟秒，parallax 为镜头系数，offset 为初始相位，配色和透明度见 colors。storm 按天气 chips 或高潮夜启用，streaks_per_mpx 控制雨丝密度，interval 和 duration 控制远景闪电周期与持续秒数。全层使用 get_effective_sim_dt，暂停只更新镜头。船体外挂另在窗前、浪后补绘窗台、斜撑与铆钉。
- `night_feedback.gd` 在结算条下沿留出 10px，按 F1 左缘或逻辑视口右缘居中摆放 `dawn_report.gd`。结算条保留水电与同伴明细，卡片汇总修补、复电、无伤奖励、当夜奉纳玉总额和 MVP 头像与贡献。关闭按钮或「下一天」均可收起，事件模态仍优先。

## M4-UX2 交互与视听反馈

### 夜间时钟与输入

- 沙盒持有 `night_paused` 和 `night_speed_mult`。夜间 Space 暂停或恢复，F 在 1.0 与 2.0 间切换。顶栏与键盘共用 `night_feedback.gd` 的 toggle。离开夜间、打开模态或系统菜单、终局时复位。菜单本身仍按原有规则冻结模拟。
- `get_effective_sim_dt(delta)` 为船员、积水、倾覆、天气提供步长。GameCycle、HazardManager 和 Player 在独立的 _process 中经 simulation_clock 获取同样的步长。直接调用 advance 的参数始终是模拟秒，独立场景无需提供回调。战术暂停时禁用玩家移动输入，保留 C、镜头与 HUD。引擎时钟和场景树时间保持原值。
- 快照 v1 增加可选 night_speed 和 night_stats（repairs、resets、bailed），与原 paused、crew.contributions 一起恢复。旧快照默认为 1 倍速。气泡和提示条只在当前画面存活。

### 建造与世界叠加层

- BuildController 按 normal_toolbar 顺序选取首个可见常规块。楼板、薄墙和拆除工具按单击处理。其余结构工具和 passive_sponge 卡由 `build_stroke.gd` 对跨格运动插值并按一次按下去重。逐格复用放置检查、消费与撤销。右键从按下点移出 6 个逻辑像素后进入镜头拖动，否则释放时取消工具。
- `night_feedback.gd` 将 build_preview_changed、placement_rejected 的原因交给 HUD 译为鼠标旁提示。提示忽略鼠标，限制在视口内。`influence_overlay.gd` 作为 PowerOverlay 子节点读取 GridView 坐标。在已建功能块或合法预览处，电源取 FloodSystem.power_bounds，powered_pump 与有效的 compartment 被动取所在分舱 cells，按集合外缘描边。
- 访客事件显式填写 speaker_card_id。插图优先按清单及事件目录索引解析，雾灯小舟使用 generic 下的 evt_bg_salvage_fog_lantern。

### 战报、气泡与音频

- 夜间按 hazard_resolved 的 repaired 结果、breaker_reset 计数，排除黎明自动复电。结算直接使用航程的受伤标记和实际无伤奖励。MVP 每次修补或复电计 1 分，手动舀水每降低 1 个百分点计 0.01 分。总数扣除同伴动作得到船长次数。同分按同伴在船顺序、再船长，无贡献显示横线。正常结算显示 6 秒，末 0.6 秒淡出，可点按关闭，位于事件下层。
- `data/crew_barks.json` v1 的 generic[触发类别] 是 2～8 字字符串数组，crew[角色 ID][触发类别] 可覆盖，缺失或空数组回落通用句。类别为 repair、bail、power_trip、heavy_flood。`crew_barks.gd` 在 GridView 下跟随角色，使用航行种子派生的独立 RNG。显示 1.5 秒，全局冷却 2.5 秒、个人 7 秒。
- `data/sfx_manifest.json` v1 按 sounds[音效 ID] 登记 path、volume_db、min_interval_ms。Autoload AudioManager 按音效独立节流。无头环境只处理节流，跳过播放器创建。Esc 菜单在关闭和 25%、50%、75%、100% 间循环，默认 75%，进程内保留。替换 assets/audio/sfx 下同名 WAV 并重新导入即可。
- 落锤由 structure_built 或 block_placed 触发 build_place，拆除由 block_removed 触发 build_demolish。破口、跳闸、复电、倾覆预警首次亮起、事件打开和夜间结束分别触发 hazard_leak、power_trip、power_reset、capsize_alarm、event_open、dawn_bell。
- 专项回归见 `tests/test_ux2_feedback_selfcheck.tscn`。旧 M1 与 M2 的逐格箱体、退款和阻挡测试显式选择测试方块。

## M4-UX1 宽屏与交互

- **逻辑坐标**　`project.godot` 采用 1280×720、`canvas_items`、`expand`。布局与鼠标拾取均使用逻辑视口，缩小窗口时用 `get_visible_rect()` 判界。CameraRig 总览按船体包围盒缩放，上下各留 80px，左右各留 16px，平移保留原船体外扩限制。标题、航程结算、事件与蓝图使用全屏遮罩和 CenterContainer。
- **HUD**　顶部 56px 容纳状态行、选中提示与居中吃水读数。常规工具贴底占 40px，船员条、镜头胶囊与白昼行动区上移。F1 默认收起，展开宽 344px、距右 12px、距底 188px，只纵向滚动。左侧 `special_build_drawer.gd` 独立开合，角标按当前解锁数统计。点击卡片发出 `block_selection_requested`，达到每船上限后仍可悬停查看说明。
- **方块卡**　`hide_from_build_bar` 为可选布尔值，默认 false。控制建造按钮和开局默认选择，不改变注册、快捷键索引、放置或存档。`unlock_quote` 为可选字符串，默认为空。两者由 BlockCatalog 读入 BlockDefinition。费用取 build.furniture 或卡片 cost 和 spirit_jade_cost。家具按归属船员与 required_flag 判定，进化联动读取 CrewForms 对应的 required_block_id、evolution_name、evolution_summary、min_stats 和 required_flag。
- **招募**　`blueprint_unlock_modal.gd` 只接收新同伴登船通知。事件内先记录登船顺序，等 `event_modal_closed` 后按最终解锁状态依次展示，事件外招募直接检查。开局船长仅亮角标。弹窗沿用沙盒模拟与输入冻结，点击确认或按 Enter、空格、Esc 继续。无头默认不启用展示，专项场景挂树前显式设置 `blueprints.enabled`。
- **选项**　事件级条件仍过滤抽卡池。选项快照含 `unlocked`、`visible`、`lock_reason`。未通过的公开条件按芯片顺序列出原因，角色与设施名称来自注册表。选项指定 `hide_if_locked: true` 或有未通过的内部标记条件时隐藏。置灰按钮禁用，`resolve_option()` 同时检查快照解锁状态和实时条件。已保存的待选事件继续使用原快照。
- **验收**　`tests/test_ux1_layout_selfcheck.tscn` 覆盖宽屏、缩窗、F1、卡带注入、抽屉、招募队列、事件锁定原因与全部正式事件弹窗边界。

## M3-4a 航程协议

`data/voyage_config.json` 由 `core/voyage.gd` 通过 ConfigLoader 加载。主场景拥有 voyage，负责阶段、事件、灾害与独立弹窗 `scenes/voyage_overlay.gd` 的协调。运行时只读规则，测试可注入另一份 Dictionary。

| 配置 | 执行时机与语义 |
| --- | --- |
| modes | standard 以 target_victory_day 为终局日，默认第 9 日。两模式各自提供 climax_interval_days，默认每 3 日一次。终局即使不整除间隔也按高潮夜结算。endless 关闭 enable_victory。 |
| sinking | hull_zero_enabled 使破口、事件与黎明伤害都能致死。按各舱 cells.size() 加权求 level 的均值，再除以 100，空船为 0。白昼与夜间达到 75% 时累积模拟秒数，满 10 秒倾覆。低于阈值立即隐藏预警，每秒回退 1 秒，最低为 0。事件、系统菜单、夜间暂停与结算期间计时停止。 |
| endgame_night | forecast_title 和 night_title 进入海况栏。spawn_rate_mult 默认 1.4，沿用天气卡和灾害调度，不绑定具体卡。 |
| endless_scaling | 超过标准目标日后，周期序号为 ceil((日数 − 目标日) / 无尽间隔)。倍率为 (1 + 序号 × step_mult)，强化高潮夜再乘 climax_mult，最终取 max_mult 上限。默认第 10 日 ×1.08，第 12 日 ×1.296，上限 ×1.8。 |
| climax_rewards | 正常渡过高潮夜发 survive_spirit_jade，期间未掉耐久且黎明未受泡水伤害再发 no_damage_bonus_spirit_jade。默认各 1 玉。自动回血不抹除受损记录。F1 跳过不发奖、不计存活、不触发胜利。 |

- **压力**　`_sync_voyage()` 用来源 voyage 向 HazardManager 的 spawn_rate_multiplier 注册 MULT，写入倍率减 1。与同键增量相加，仍受原最小生成间隔和并发上限约束。退出黑夜移除，导入现场按模式与阶段重建。F1 展示航程贡献倍率。
- **终态**　hull_changed 同帧判定 hull_destroyed，倾覆记 capsized。致命事件中止剩余效果，黎明先判沉船再发奖励。终态停止 GameCycle 并禁用沙盒处理，独立 CanvasLayer 保持交互。胜利停在 SUMMARY，继续时设置 has_won_standard、切换 endless 并通过原换日逻辑进入下一天。沉船保留正式槽，只有存档日数和种子均与本局吻合时提供「重试本日白昼」。
- **现场**　保留沙盒快照版本 1，增加 voyage 字典，字段为 voyage_mode、has_won_standard、run_state、end_reason、capsize_timer、survived_days、jade_earned（高潮夜累计）、night_damaged。旧现场回落 standard / running，按日序估算已过夜晚，按入夜耐久推断当夜受损。旧版无历史奖励明细，累计从 0 起算。导入不重播阶段信号。
- **F1**　保留航程模式切换。跳至终局日后可一键入夜，等待正常黎明。调试跳日跳过自动存档和历史奖励。测试场景 `tests/test_voyage_selfcheck.tscn` 覆盖虚构参数、死亡、重开、续航和经济样例。

### 九日奉纳玉样例

以固定种子 `20261211`、初始船和编制为准，每日用 1 AP 祈愿或打捞。自动事件和打捞都选合法选项中净玉最高者，同分取首项。测试直接推进阶段，普通路线每个高潮夜人为扣 1 点耐久，无伤路线不扣。表中为未购买或付费招募时的奉纳玉余额。

| 路线 | 白昼自动事件 | 祈愿 | 打捞 | 第 9 夜前普通 / 无伤 | 结算后普通 / 无伤 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 每日祈愿 | 3 | 9 | 0 | 14 / 16 | 15 / 18 |
| 每日打捞 | 3 | 0 | 4 | 9 / 11 | 10 / 13 |

第 2、5、9 日的里程碑各发 1 玉。打捞另得第 3 日「雾礁卡壳的旧货箱」、第 5 和 8 日「避雷漂流箱」以及第 9 日深海鸟居各 1 玉。祈愿每次消耗 1 AP，按 `m2_config.json → day_actions.prayer_spirit_jade` 发放玉（默认 1），并按同段 `prayer_buffs` 施加当夜增益（跳闸阈值 +8 个百分点，泵效 +5%），次日黎明移除。卡池受天气、冷却、在船名单与选择影响。终局黎明到账的玉可带入无尽。

专武成本按 14 张进化卡的 `required_block_id` 反查。另计招募每人 1～2 玉以及废料。以标准局 4 人为例，默认船长专武 2 玉，加上 3 名各花 1 玉登船和 1 玉进化的同伴，最低需 8 玉和 3 个同伴槽。

样例达到最低 8 玉配装费用后，祈愿路线结余 6 / 9 玉，打捞路线结余 0 / 3 玉。祈愿提高了稳定筹玉的能力。打捞的取舍还包括卡片提供的废料、招募机会与临时效果。

## M3-4b 正式存档与开局

- `scenes/voyage_session.gd` 协调主场景的新航行与正式槽位。`core/save_manager.gd` 处理独立的 `user://save_slot_1.json`，外层含 `schema_version: 1`、`meta`、JSON 文本 `payload` 和校验值 `sha256`。摘要含 day、voyage_mode、crew_count（含船长）、run_seed 和 saved_at_unix（秒）。M4-1 起另存 captain_id。同目录下按进程命名的临时文件写完后替换正式文件。缺失、损坏或版本不兼容时提供错误态，继续按钮置灰。
- `payload` 复用沙盒 `export_state()/import_state()`。第 1 天开局和每日换日完成后自动保存，含胜利续航后的第 10 天。黎明快照保留本次晨间弹窗的待决选项，读档后原样继续。手动存读限可操作白昼。沉船可从同日槽恢复，退出终态冻结。回标题可继续正式槽。
- 正常开局由场景入口生成有符号 64 位种子，统一注入天气和事件系统，夜间灾害继续由天气系统派生独立流。快照以十进制字符串保留种子、天气和灾害 RNG 状态，事件保留抽选序号。旧 F1 现场缺少顶层 run_seed 时沿用其事件种子。F1 可以输入指定种子并重开当前航程模式。
- `scenes/navigation_overlay.gd` 提供标题、系统菜单和覆盖确认。14 位船长用多列网格显示头像、姓名和标签，1280×720 为 7 列 2 行，空间缩小时纵向滚动并跟随键盘焦点。正常启动显示标题，无头直载沿用原沙盒流程。Esc 遇到事件模态时交给事件层，有 F1 点选或建造工具时优先取消工具，随后才能开关菜单。菜单和标题暂停底层模拟及世界输入。
- 无头自检通过挂树前设置 `formal_save_path` 注入临时路径，默认直载沙盒跳过正式槽。`launch_seed` 可显式锁定种子，`show_navigation` 可显式启用覆盖层以测试真实按钮。F1 现场槽继续使用自己的独立协议和路径。

## M4-2 画布、造价与分舱物理

- 主场景合并基础配置后调用 `ShipPhysics.configure(world, rules)`。默认由 ConfigLoader 读取 `data/ship_physics_config.json`，自检可传入完整规则字典。标准和无尽共用画布，以便通关后原船继续航行。独立 M2 历史场景仍可只加载旧配置。
- `canvas.max_width` 是可建列数。GridModel 宽度另含两侧各一列舷窗，保留初始坐标。`max_height` 是甲板层数，M2DeckOps 从底层行与层距推导负行。CameraRig 按实际网格内非空船体、平台及占位包围盒与平移留白限位。
- `core/ship_physics.gd` 由 M2DeckOps 持有。报价按目标层已建列的左右端点计算，向外新增时收取基础价加建成后超宽格数乘 `extra_scrap_per_cell`，内部补洞不加价。BuildController 预览和扣款共用报价，DeckRegistry 记录实付，拆除按原甲板退费率向下取整。
- 全船跨度取各层最左至最右的闭区间。超宽第一格采用 `first_outer_wave_mult`，此后每格增加 `wave_step`，封顶于 `max_outer_wave_mult`。触达全船任一端点的水密舱均为外缘，同一舱只计一次。
- `buoyancy_draft` 按底层已建列（每列一格底板）计算浮力。总重为各层已建列自重、每个占位实例的重量和各舱积水重量之和。卡片未指定 weight 时，`block_weights` 按方块 ID 覆盖默认重量。浮力另加各实例的 buoyancy_bonus。积水按舱内格数乘水位比例再乘满格水重。总重除以不低于 1 的浮力得到吃水比。`tiers` 从 0 起按 `min_ratio` 升序排列，等于阈值即进入新档。
- FloodSystem 在拓扑变化和快照恢复后重算结构，发布水位前重算水重。只有换档或重建时才替换 ModifierStack 的 `ship.wave` 和 `ship.draft` 来源。破口、舷窗涌水按分舱生效，外缘和底舱的 MULT 增量相加。触及底层地板的分舱（含打通的中庭）另修正 `hazard.repair_seconds` 与 `crew.move_speed`，船长和同伴共享。独立上舱免底舱惩罚。
- 正式存档、F1 和撤销共用原快照，不写入派生读数。恢复旧网格时向右扩容，已有第五层仍参与分舱及计重，禁止再加盖第五层。`scenes/ship_readout.gd` 在顶部居中显示档位、四舍五入的吃水百分比、跨度和建造预览实价。悬停读取总重、总浮力和各档阈值。默认每底列浮力 7，初始 11/28 约 39%，70% 起重载，95% 起深吃水。F1 显示分项倍率，物理自检见 `tests/test_ship_physics_selfcheck.tscn`。

## M4-1 船长与招募协议

| 字段 | 位置 | 行为 |
| --- | --- | --- |
| playable_captain | data/crew/<card_id>.json | 可选布尔，缺省为 true。标题按角色目录加载顺序显示可选船长。false 只影响新开局资格。 |
| captain_start_bonus | data/crew/<card_id>.json | 可选对象，支持 scrap 和 spirit_jade 的非负整数增量。缺省为 0。开局时发放一次，读档恢复账本。正式角色使用统一物资和甲板。 |
| default_captain_id | data/voyage_config.json | 标题初选和旧档缺失船长时的回落。缺省、未注册或不可选时，取按加载顺序排列的首个可选角色。 |

- 标题横向滚动栏展示卡名、待机图与特质摘要。标准航行和无尽漂流共用选角结果。F1 显示当前船长 ID，指定种子重开沿用该局船长。
- CrewSystem 将船长计入在船名单。Player 应用船长卡属性及现有特质芯片，专武与形态继续由 CrewForms 对在船身份和设施条件求值。船长表现由 CaptainFormView 使用现有姿态贴图，缺图回落到白盒。
- 正式存档和 F1 快照共用 payload 的 `crew.captain_id`。读档先还原船长和编制，再应用玩家位置及可选打滑计时。旧版快照即使省略船长 ID 也可载入。正式存档摘要重复船长 ID 供标题显示。
- 招募池仍使用 `crew_not_onboard` 检查当前名单。既有 `milestone_recruit_reimu` 使用第 5 天、20 格甲板门槛，支付 1 奉纳玉和 10 废料可招募灵梦。美术清单的 `event_illustrations` 显式将插图键指向 v3 文件，以该路径覆盖同键的自动扫描结果。其余插图沿用目录扫描。

## 状态归属与协作

下表脚本均位于 `core/`。

| 问题 | 首查脚本 | 边界 |
| --- | --- | --- |
| 格子是否合法、舷窗在哪里 | `grid_model.gd`、`m2_deck_ops.gd` | GridModel 是唯一空间真源，逻辑行从船底向上递增，画布 y 向下递增。保留默认 `set_cell_type()` 对内圈 WINDOW 的拒绝逻辑。动态船体独立查询舷窗和漏水行，供危机系统初始化。 |
| 建造与撤销 | `scrap_economy.gd`、`build_undo_stack.gd` | 建造控制器接入网格、视图和方块目录。撤销时核对船体、废料、积水与视图刷新。 |
| 水位、跳闸与设备被动 | `flood_system.gd` | 依赖网格、船体操作和 flood 配置。统一按实体积结算：`V_max = N = cells.size()` 格、`K = VOL_PER_PCT = 0.08` vol/百分点（4 列 8 格标准舱标定），移除旧容量钳制（`capacity_factor` 兼容属性恒为 `N/8`）与 6 列封顶及破窗宽舱稀释；配置键 `max_effective_dilution_cols` 已删除并在外部覆盖时静默忽略。 |

21a-1 水路契约：七条水路只在进入实体积结算边界乘 `VOL_PER_PCT`（单洞 `K*L_j`、生成瞬涌 `K*4*m_s`、破窗 `K*S_j`、露天雨水 `K*sum(r)`、泵 `K*pump_drain`、舀水 `K*manual_bail*mult` 且 `rate_mult` 只传不预乘 delta），排水返回 `_remove_settled_volume` 的实测体积差。`get_water_ledger()` / `get_compartment_water_ledger(id)` 提供 `in_requested / in_accepted / in_rejected / pump_drained / captain_drained / crew_drained / dawn_drained`（vol），固定拓扑满足 `ΔV = accepted - 各类排水`（容差 0.0005）。 `get_ship_water_flows_vol_per_sec()` 按各舱干湿/满舱边界返回有效 `in_vol`/`out_vol`/`net_vol` 与 `rejected_vol`（干舱泵不抵消他舱进水），`rated_pump_vol` 仅供账本泵盘点详情参考。全船累计舀水由 `night_feedback.get_ship_total_bailed_vol()` 汇总（船长持久累计 + `CrewSystem.total_bail_vol_run` 同伴持久累计，存读档按值恢复不重算）。快照恢复 `level` 一律经 `refresh_level_from_fills()` 由 `cell_fills` 派生（不用外部 level 覆写），`get_ship_water_volume()` 与 `voyage.weighted` 同以 `comp.volume()` 求和。净速率拆分为界面实时 `get_compartment_net_rate`（%/s，含船长+同伴实时舀水）与 AI 底盘 `get_compartment_passive_net_rate`（%/s，仅进水+雨水-生效泵，供 `CrewSystem._try_assign_bail`）。面向玩家 UI 与 JSON 描述一律用「格」「格/秒」，禁用 `vol` 字样。
| 招募、行动与寻路 | `crew_system.gd`、`crew_navigator.gd`、`crew_traits.gd` | 船员系统接入网格、船体、积水、危机和玩家。梯顶须有同列已建船舱，待命优先选地板，避免在梯井反复改道。 |
| 打捞与选项结算 | `event_system.gd` | 主场景用 `build_event_context()` 构造上下文，调用 `trigger_pool()` 抽卡。选项结算查 `resolve_option()`，通过注入的经济、积水、危机、船员、天气和船体接口执行效果。弹窗见 `scenes/event_modal.gd`。 |

## 内容扩展入口

**跨轨只读备忘**　第二批暂存镜像 `E:\TouhouArk_ArtStaging\wave2_pool\` 对应主工程 `data/` 和 `assets/`。暂存区 `milestone_recruit_<id>.json` 合入为 `data/events/milestone/crew_unlock/<id>.json`。通用家具目录 `data/blocks/general/` 已由 `entities/blocks/block_catalog.gd` 接入自动扫描。主工程不读取暂存区。

参数见 `data/m1_config.json`、`data/m2_config.json` 与 `core/config_loader.gd`。目录型卡包由 `core/card_loader.gd` 的 `load_card_entries()` 按相对路径字典序读取，检查跨文件重复 ID。

| 内容 | 当前数据源 | 读取与执行 |
| --- | --- | --- |
| 船员 | `data/crew/<card_id>.json` 与 `data/crew_evolutions/<card_id>.json` 各 14 张 | CrewCardRegistry、CrewForms、CrewSystem。选船长池 14 人，船长加同伴的实船满编仍为 8 人。 |
| 事件 | `data/events/<pool>/` 共 71 份 JSON、92 张卡、70 张插图 | EventCardRegistry → EventSystem。池名为 salvage、day_start、milestone。主题包格式为 `{"version":1,"cards":[...]}`。 |
| 天气 | `data/weather_cards.json` | `core/weather_card_registry.gd` → `core/weather_system.gd`。天气和事件分别注入种子。 |
| 家具 | `data/blocks_data.json`、`data/blocks/{general,signature}/`，专属目录共 11 张 | BlockCatalog、BlockDefinition 提供定义，BlockVisual 按 `art_key` 绘制。其余 3 位既有船员的专属进化依然引用里程碑家具。 |
| 羁绊 | `data/synergies/` 共 13 张 | SynergySystem 按在船名单写入 ModifierStack。 |

新增内容优先组合已有参数、条件和原子效果。禁止按具体内容 ID 写业务分支。单包不超过 500 行。新增数据驱动系统用虚构卡验证从读取到执行与显示的完整路径。

## M3 Step 3c 供电与分舱

- 方块卡由 `BlockCatalog` 解析。可选布尔字段 `is_power_source`、`consumes_power` 默认 false。非负整数 `power_range_x`、`power_range_y`、`power_capacity` 默认 0。非负数 `power_trip_threshold_bonus_pct` 默认 0.0。抽水能力仍由 powered_pump 词条声明，供电资格独立计算。
- `m2_config.json` 的 build.normal_toolbar 决定数字键顺序。6 号基础配电箱用原塞钱箱贴图，12 废料、左右 3 格、上下 1 层、带 2 台。开局 (7,8) 即普通占格。白昼 X 经 BuildController 单独处理电源占格，绕开旧固定箱保护，原价退款并压入撤销栈。拆空及无电源入夜只提醒。特殊页应急蓄电柜 10 废料、左右 2 格、上下 1 层、带 3 台、每船 2 座，原舱级被动改成本机 +20 个百分点。
- 方案 B 在 FloodSystem 内按电源原点 (y,x) 升序分配。以方块原点和 DeckInfo.index 计算包含边界的离散矩形。每台在运电源按 (绝对层差, 绝对水平距, y, x) 领取尚未供电的负载，最多分配 power_capacity 份容量。覆盖内满额，框外、超载、短路均停机。保留单舱一泵和合舱冗余规则。拓扑或故障变化重算，备用电源有空位就接管。
- 路线 2 先查电源所在舱有效阈值加本机加成，再查仍通电的泵所在舱阈值。默认 65%，全船与舱级修饰仍由 ModifierStack 求值。天气周期冲击从按坐标排序的在运且无保护电源中用 weather_night 流抽一台，空集不抽。玩家在故障设备旁按住 E 1.2 秒，电源和局部电路分别保护 15 秒。同伴按卡片时长协助。
- FloodSystem v2 由 export_state/import_state 与撤销快照共用。circuits 只存 [x,y,状态]，-1 为进水故障，-2 为雷击停机，正值为保护剩余秒。局部电路锚定该舱生效泵，合舱迁移并优先保留故障。旧版全局跳闸或保护迁移给已有电源，负载归属重算。is_power_tripped 汇总任一故障，get_sources 查询全部电源，get_fault_cells 供交互查找。
- `scenes/power_overlay_view.gd` 是 GridView 的 Node2D 子节点，继承世界变换，不注册 GUI 输入。白昼悬停电源或选择电源、负载时绘制覆盖框，设备角标和读条独立显示。CrewNavigator 的常规路线通过梯井跨层。编制标签使用自身 StyleBoxFlat 底板，距卡片 8px 并忽略鼠标。

## 3c-fix 与 F1 测试现场 v1

- **供电边界**　FloodSystem.power_bounds() 以原点所属 DeckInfo.index ± power_range_y 截取甲板。返回左上闭、右下开的 Rect2i，供分配与 PowerOverlay.coverage_bounds() 共用。层间过渡行不接受负载原点。基础配电箱在 (7,8) 时为 x=[4,11)、y=[4,9)，64px 格对应局部 y=[256,576)。已放置电源用青框，合法候选用浅蓝框，描边内收 1px。角标和框都继承 GridView 变换。
- **交互与断电**　power_status() 仅返回状态文字，唯一按键胶囊由冻结视图读取 Player.resolve_interact_intent()。任一故障仍可报警。全船暗幕按 !has_running_source() 同步，保护期电源计为在运，空集视为无电。外挂在视图更新后避让水位框，依赖冻结视图的 _breaker_buffer_label、_water_labels 与 _power_tripped。海况徽章与预警条实际下缘相隔 12px。
- **入口与输入**　scenes/debug_panel.gd 只在 editor 或 debug build 装配到 Hud 的事件弹窗下方。F1 开关，默认隐藏。面板消费 GUI 鼠标，场景内点选在 _unhandled_input 中先于建造处理左键，经 viewport_point_to_grid() 换算。点选时屏蔽玩家 E，Esc、同按钮、收起均退出点选。模态优先，镜头走原有输入。夜停冻结周期、危机及共享模拟步长，玩家与镜头可操作，离夜复位。
- **业务入口**　展开时从三类 Registry 重新取卡。天气覆盖只消费一次，EMP 与周期芯片共用 WeatherSystem.trigger_power_surge()。事件用 trigger_card() 直接选卡，选项沿用正式条件与结算。同伴沿用 recruit_companion()，dismiss_companion() 清理光环与名单。跳夜仍走 GameCycle.force_next_phase()，不发过夜废料与玉。
- **现场协议**　user://debug_snapshot_1.json 与 user://debug_snapshot_2.json 各存 JSON 文本及 SHA-256 校验值。m2_sandbox.export_state()/import_state() v1 汇合 BuildUndoStack.capture_snapshot()/restore_snapshot()、GameCycle、玩家、危机、船员、天气、事件、AP 与战报，64 位 RNG 状态按字符串存放。恢复不广播换日和夜报，清空撤销栈，重建同伴并刷新视图、HUD、镜头。槽位不保存镜头位置、点选模式或菜单选择。自检仅写自动清理的临时文件。

## 表现与持久化

- `core/grid_view.gd` 冻结，只读渲染。结构查询见 `core/deck_layout.gd`。新功能拆为独立类或子节点，避免向千行脚本追加子系统。
- `entities/crew/crew_art_library.gd` 读取 `data/art_manifest.json` 的 122 条 `sprites` 登记，并递归扫描 blocks 与 crew 目录。14 名船员的 70 个基础姿势均显式登记，旧资源沿用原文件名。70 张事件插图由 `event_illustrations` 显式登记，事件弹窗仍支持按文件名扫描扩展图。常规登船图位于 special。batch1～3 只读冻结。
- 属性修正统一走 `core/modifier_stack.gd`，登记来源、ADD/MULT/OVERRIDE 和生命周期，保留卡片基础值。随机选择使用分域、可播种的 RandomNumberGenerator。
- `core/` 下的 crew_system、event_system、weather_system、scrap_economy 和 modifier_stack 提供 `export_state()` / `import_state()`。F1 现场和正式槽共用沙盒状态快照，各有独立文件协议。实体和卡片依 ID 恢复，待选弹窗保留当时的选项快照，持久状态归逻辑层。

## 回归检查

用 AGENT.md 指定的 Godot 控制台执行 `--headless --path E:\TouhouArk --import`。退出码为 0 后，将导入参数依次换为每个 `res://tests/*.tscn` 的实际场景路径，确保加载 EventBus。禁止脚本直跑。逐场检查 stdout 与 stderr，要求退出码 0、0 failed、0 条 `SCRIPT ERROR` 与 0 条运行时 `ERROR:`。

最新套数与断言总数见 STATUS.md，按实际场景结果行汇总。

## 协议速查表

### EventSystem 芯片
卡片使用 `{"type":"…","params":{…}}`。白名单与校验见 `event_card_registry.gd`，执行见 `event_system.gd`。

| 类别 | type | params 与语义 |
| --- | --- | --- |
| 条件 | `min_day`、`max_day` | `day`，含边界 |
| 条件 | `min_scrap`、`min_spirit_jade` | `amount`，最低余额 |
| 条件 | `min_deck_cells` | `cells`，最低甲板格数 |
| 条件 | `has_free_crew_slot` | 空字典，要求 CrewSystem 有空位 |
| 条件 | `min_block_count` | `block_id` 非空，`count` 为正整数，按 GridModel 已建实例计数，多格只算一次 |
| 条件 | `forecast_has_chip`、`has_crew_trait` | 分别为 `chip_type`、`trait_type`，后者含船长和同伴 |
| 条件 | `crew_onboard`、`crew_not_onboard` | `card_id`（非空字符串），分别要求该成员在船、不在船；船长和已招募同伴均计入 |
| 条件 | `flag_is`、`flag_not_set` | 前者用 `flag`、`value`（默认 true），后者用 `flag`（缺失或假值） |
| 效果 | `add_scrap`、`add_spirit_jade` | `amount`，负数扣减，余额最低 0 |
| 效果 | `recruit_crew` | `card_id`，付费前复核注册、在船状态、出生点与编制，成功派发 `companion_recruited` |
| 效果 | `modify_hull` | `delta`，正修复、负受损 |
| 效果 | `add_temp_modifier` | `target`、`stat_key`、`op`（默认 ADD）、`value`、`duration_days`（默认 1） |
| 效果 | `set_flag`、`emit_toast` | 前者用 `flag`、`value`（默认 true），后者用 `message` |

共 13 个条件、7 个效果。事件级条件过滤抽卡池，选项级条件控制解锁，结算时重新求值。

### 编制、招募与高潮夜
- `data/voyage_config.json → crew_slots.unlock_deck_thresholds` 每项代表一个同伴槽，长度决定上限（当前 7 槽，船长另计），默认 `[6, 9, 15, 24, 32, 42, 54]`，`thresholds_in_columns: true`，`legacy_cell_slots: 3`。列数口径有效门槛依次为 6 / 9 / 15 / 24 / 32 / 42 / 54 列。编制区按下一槽口径显示进度。
- 槽位拆分：`CrewSystem.get_natural_crew_slots(columns)` 只按当前真实船体几何计算，不受历史峰值、调试注入或在船人数托底；`get_unlocked_crew_slots()` 为有效槽（调试全解锁时返回 `_max_slots`）。`unlock_all_slots()` 仅置内存调试标记，不写存档；`export_state().unlocked_slots` 只存自然槽；`configure_slots` 重置调试标记，同会话/F1 快照用可选 `debug_unlock_all` 布尔标记往返调试状态，`SaveManager.write` 写正式盘前深拷贝并剔除该标记，因此正式存档不含调试解锁、正式读档后调试标记恒为 false。CrewSystem v3 按名单恢复同伴（上限 `_max_slots`），旧档超编不删人；在船人数 `get_onboard_crew_count()`（同伴+1，同 `meta.crew_count`）超过自然槽时禁止继续招募。白昼拆除 `REMOVE_DECK` 前用 `M2DeckOps.count_deck_columns_after_removal()` 只读模拟拆除后自然槽，若拆除后含船长位总编制槽（自然同伴槽+1）小于当前在船总人数（等价于自然同伴槽小于当前同伴数），则以 `ERR_CREW_CAPACITY`（`&"crew_capacity"`）拒绝并通过 `placement_rejected`、HUD `_reason_text` 与 `event_toast`（含当前在船人数）提示；不影响其他类型拆除与仅船长的小船拆板。撤销方面，招募成功广播 `companion_recruited` 时 `BuildUndoStack` 清空撤销栈，杜绝“先扩建 → 招人 → Ctrl+Z 缩船”绕过编制底线；读档亦清空撤销栈。
- `data/events/milestone/crew_unlock/` 递归加载八份登船卡，全库 19 包、27 卡、25 个有效插图键。第 2 天航程整备优先级 100，访客 75～85，单日自动弹窗最多一次。船长也受 crew_not_onboard 排除。确认选项检查空槽、玉和废料，暂缓冷却 3 或 4 天，婉拒设置 declined_*。抽水泵来自 m2_config.json 的 blocks_extra。
- `day_actions.hazard_night_jade_reward.min_weather_chips` 只过滤高潮夜候选天气，缺少合格卡时沿用原池。间隔和奖励统一见航程协议，奖励不再依赖天气芯片数。

### ModifierStack
- 事件按 `target` 分发。`flood` 常用 `leak_inflow_rate`、`power_trip_threshold_pct`、`pump_efficiency`。
- `hazard` 使用 `spawn_rate_mult`、`spawn_rate_multiplier`、`max_concurrent_hazards`、`breach_seconds`、`repair_seconds`。
- 普通求值为 `(base + ΣADD) × (1 + ΣMULT)`，MULT 的 0.25 表示增加 25%。OVERRIDE 直接取最高 priority，同级取字典序最大的 source_id。
- 特例为事件泵效。按舱写入 MULT，ADD/MULT 原值作加成，OVERRIDE 先减 1。临时效果按天到期，按 source_id 移除。

### EventBus 高频信号
- 定向 `window_breach` 在 `hazard_spawned` 时向相邻分舱立即灌水。实体仍为 `window_threat`，超时不重复灌水。常规撞窗仅在决堤时灌水。
- 时序与危机　`phase_changed` 先于 `day_started`、`night_started`、`summary_started`。另见 `countdown_tick`、`hazard_spawned`、`hazard_resolved`、`night_report(repairs, survived)`。跳过标记在 GameCycle，存活战报不代表有奖励。
- 建造与经济　`grid_changed`、`block_placed`、`block_removed`、`hull_expanded`、`hull_changed`、`scrap_changed`、`spirit_jade_changed`。
- 水电与天气　`flood_updated`、`compartment_topology_changed`、`breaker_tripped`、`breaker_reset`、`weather_forecast_changed`、`weather_state_changed`、`weather_warning`。
- 船员　`companion_recruited`、`crew_stance_changed`、`crew_member_override_changed`、`crew_slip_triggered`、`dawn_crew_report_ready`。
- 事件　`event_triggered`、`event_modal_opened`、`event_option_resolved`、`event_modal_closed`、`event_toast`。
