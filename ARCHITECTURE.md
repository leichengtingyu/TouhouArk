# TouhouArk 架构导航

Godot 4.7.2 stable · M3 Step 3b-recruit · 接续 3b-gaps 工作区。工程红线见 [AGENT.md](AGENT.md)，进度与实机验收见 [STATUS.md](STATUS.md)。路径相对项目根目录。

## 入口与时序

`project.godot` 启动 `scenes/m2_sandbox.tscn`。从 [m2_sandbox.gd](scenes/m2_sandbox.gd) 的 `_ready()` 查找依赖装配。各系统通过 `setup()` 接收协作对象，跨层通知走 Autoload `EventBus`（`core/event_bus.gd` 禁止声明 `class_name`）。禁止跨层硬编码节点路径。

- **阶段**　`core/game_cycle.gd` 管理 DAY → NIGHT → SUMMARY。白天操作见 `scenes/hud_day_actions.gd` 和 `scenes/build_controller.gd`，夜间危机与战报见 `entities/hazards/hazard_manager.gd`，修复契约见同目录 `interactable.gd`。
- **模拟**　主场景 `_process()` 取 `get_effective_sim_dt(delta)`。正步长依次推进船员和积水，仅在 NIGHT 调用天气系统的 `tick()`。
- **暂停**　事件弹窗打开时模拟步长归零。`_sync_modal_pause_state()` 同时控制周期、危机、玩家、建造输入和相机。新增独立处理帧的节点也要检查暂停与恢复。输入优先级为模态弹窗 → HUD 按钮 → 镜头 → 世界交互。

## 状态归属与协作

下表脚本均位于 `core/`。

| 问题 | 首查脚本 | 边界 |
| --- | --- | --- |
| 格子是否合法、舷窗在哪里 | `grid_model.gd`、`m2_deck_ops.gd` | GridModel 是唯一空间真源，左上为原点，向下为正。保留默认 `set_cell_type()` 对内圈 WINDOW 的拒绝逻辑。动态船体独立查询舷窗和漏水行，供危机系统初始化。 |
| 建造与撤销 | `scrap_economy.gd`、`build_undo_stack.gd` | 建造控制器接入网格、视图和方块目录。撤销时核对船体、废料、积水与视图刷新。 |
| 水位、跳闸与设备被动 | `flood_system.gd` | 依赖网格、船体操作和 flood 配置。`flood.max_effective_dilution_cols` 默认 6，仅限制外部进水稀释，排水和水量守恒按真实舱容计算。 |
| 招募、行动与寻路 | `crew_system.gd`、`crew_navigator.gd`、`crew_traits.gd` | 船员系统接入网格、船体、积水、危机和玩家。梯顶须有已建甲板或平台支撑，待命优先选地板，避免在梯井反复改道。 |
| 打捞与选项结算 | `event_system.gd` | 主场景用 `build_event_context()` 构造上下文，调用 `trigger_pool()` 抽卡。选项结算查 `resolve_option()`，通过注入的经济、积水、危机、船员、天气和船体接口执行效果。弹窗见 `scenes/event_modal.gd`。 |

## 内容扩展入口

参数见 `data/m1_config.json`、`data/m2_config.json` 与 `core/config_loader.gd`。目录型卡包由 `core/card_loader.gd` 的 `load_card_entries()` 按相对路径字典序读取，检查跨文件重复 ID。

| 内容 | 当前数据源 | 读取与执行 |
| --- | --- | --- |
| 船员 | `data/crew/<card_id>.json`，一角一卡 | `core/crew_card_registry.gd` → CrewSystem 与通用词条。旧 `data/crew_cards.json` 已移除。 |
| 事件 | `data/events/<pool>/<theme_pack>.json` | `core/event_card_registry.gd` → EventSystem。池名为 salvage、day_start、milestone。包格式为 `{"version":1,"cards":[...]}`。 |
| 天气 | `data/weather_cards.json` | `core/weather_card_registry.gd` → `core/weather_system.gd`。天气和事件分别注入种子。 |
| 家具 | `data/blocks_data.json` | `entities/blocks/` 下的 BlockCatalog、BlockDefinition 提供定义，BlockVisual 按 art_key 绘制。常规与特殊页签见 `scenes/hud.gd`。分类拆仓是后续扩量方案。 |

新增内容优先组合已有参数、条件和原子效果。禁止按具体内容 ID 写业务分支。单包不超过 500 行。新增数据驱动系统用虚构卡验证从读取到执行与显示的完整路径。

## 表现与持久化

- `core/grid_view.gd` 冻结，只读渲染。结构查询见 `core/deck_layout.gd`。新功能拆为独立类或子节点，避免向千行脚本追加子系统。
- `entities/crew/crew_art_library.gd` 保留 `data/art_manifest.json` 基线并递归索引域级贴图。新图按 `assets/sprites/` 下的 blocks、crew、events 分域。batch1～3 只读冻结，禁止新增批次目录。
- 属性修正统一走 `core/modifier_stack.gd`，登记来源、ADD/MULT/OVERRIDE 和生命周期，保留卡片基础值。随机选择使用分域、可播种的 RandomNumberGenerator。
- `core/` 下的 crew_system、event_system、weather_system、scrap_economy 和 modifier_stack 已提供 `export_state()` / `import_state()`。全船存读档尚待整合。快照应带版本，静态卡仅记录 ID，持久状态归逻辑层。

## 回归检查

用 AGENT.md 指定的 Godot 控制台执行 `--headless --path E:\TouhouArk --import`。退出码为 0 后，将导入参数依次换为每个 `res://tests/*.tscn` 的实际场景路径，确保加载 EventBus。禁止脚本直跑。逐场检查 stdout 与 stderr，要求退出码 0、0 failed、0 条 `SCRIPT ERROR` 与 0 条运行时 `ERROR:`。

Step 3b-recruit 为 M1 四套 291 项、M2 三套 1826 项、M3 四套 570 项，共 11 套 2687 项，预期 0 failed。界面布局、贴图贴底与夜间同伴表现另按 STATUS.md 做 F5 实机复核。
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
- `m2_config.json → crew_slots` 控制编制。初始 1 槽，全船甲板总列数 × 2 达 18、30 格分别升至 2、3 槽。船长另计。扩建、放家具、换日均不自动招募。撤销扩建会重算空槽，保留在船者。CrewSystem v2 保存 unlocked_slots 和名单，旧快照按甲板和名单恢复，超编按存档顺序最多保留 3 名有效同伴。
- `data/events/milestone/crew_unlock/` 递归加载六份登船卡，插图在 `assets/sprites/events/special/`，全库 12 包、19 卡、19 图。第 2 天航程整备优先级 100，访客 75～85，单日自动弹窗最多一次。船长也受 crew_not_onboard 排除。确认选项检查空槽、玉和废料，暂缓冷却 3 或 4 天，婉拒设置 declined_*。抽水泵来自 m2_config.json 的 blocks_extra。
- `day_actions.hazard_night_jade_reward` 默认 day_interval 为 3。第 3、6、9… 天先按 min_day 过滤，再从满足 min_weather_chips 的候选中按天气域种子加权抽取，无合格卡则沿用原池。仅高潮夜正常结算、芯片达标且耐久损失不超过 max_allowed_hull_loss（默认 0）发 1 玉。普通夜仍按原规则发存活废料。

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
