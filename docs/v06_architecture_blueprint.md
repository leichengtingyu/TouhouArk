# v0.6 外挂架构与出图清单 · 31G 定稿

依据 v0.6-foundation，承接 31A 原提案及 31E、31F 外挂底座。已确定十件机关与三只首发海怪；正式卡片、资产接线、平衡参数与视觉层仍待后续授权。源接口以当前源码为准。

## 一｜东方恶搞打捞机关（作者终版十件）

作者于 31F–31G 确定 7 件 1×1、2 件正 L、1 件倒 L 共十件，万宝槌废案不进入投放。十张透明底 RGBA 家具图由作者自备，后续需补的是各自的十张打捞事件插图。下列卡 ID、插图键及价格档为后续资产接线提案，当前没有正式数据卡或玩法开关。

### 卡带目录及空间契约

- 每件机关独立 JSON 放在 `data/blocks/oddity/<id>.json`。31F `BlockCatalog.furniture_data()` 已装配可选目录，并经 `ContraptionChipRuntime.load_oddity_entries()` 递归枚举、剥离 `.remap` / `.import`，按路径排序后交 `CardLoader`。新目录不存在时为空，现役 `data/blocks/` 不需改动。保留现行费用、建造标记、门槛和限额字段，首轮建议 T2、每船同款限一。
- `size` 是贴图外接框。显式 `cell_offsets` 为从外框左上角向右、向下的整数格坐标数组，越界及空数组拒绝，重复坐标去重。正 L `size: [2, 2]`，`cell_offsets: [[0,0],[0,1],[1,1]]`；倒 L `size: [2, 2]`，`cell_offsets: [[1,0],[0,1],[1,1]]`。省略掩码时使用完整矩形，旧跨层卡继续沿用原 `row_step`。
- 实际空间索引、冲突、相邻隔板与楼板检查、拾取、搬移、撤销和保存均以实际格为准。缺角可独立占用和选择。单格实体可以落在异形设施有真实下方实体格作支撑的凹位。贴图维持外框尺寸，缺角透明，预览只叠三格。多层掩码按实际占用格分摊重量。存档可选 `cell_offsets` 缺省为矩形，`SaveManager.SCHEMA_VERSION` 仍为 1。
- 家具图盘面映射拟放在 `assets/sprites/blocks/oddity/<自备基名>.png`，一格 128×128，异形图 256×256。卡带 `sprite` 与美术清单同键。与事件插图独立登记，图文一一对应。

### 十件机关正式命名与美术键

|序|正式名称|设施卡 ID（拟）|占格|作者自备图基名|打捞插图键（拟）|
|---|---|---|---|---|---|
|1|皇带鱼发电机|`iku_oarfish_generator`|1×1|`01_iku_oarfish_generator`|`evt_salvage_oddity_iku_oarfish_generator`|
|2|富士火山熔岩炉|`mokou_fuji_boiler`|1×1|`02_mokou_fuji_boiler`|`evt_salvage_oddity_mokou_fuji_boiler`|
|3|青蛙造氧机|`suwako_frog_bellows`|1×1|`03_suwako_frog_bellows`|`evt_salvage_oddity_suwako_frog_bellows`|
|4|亡灵粉碎机|`yuyuko_agitator_tub`|1×1|`04_yuyuko_agitator_tub`|`evt_salvage_oddity_yuyuko_agitator_tub`|
|5|八云美颜美容仪|`yukari_gap_beauty_machine`|1×1|`05_yukari_gap_beauty_machine`|`evt_salvage_oddity_yukari_gap_beauty_machine`|
|6|大鲶鱼地震发电槽|`taisui_catfish_generator_L`|正 L，右上空，占 3 格|`06_taisui_catfish_generator_L`|`evt_salvage_oddity_taisui_catfish_generator_L`|
|7|厄神搅拌机|`hina_misfortune_spindryer`|1×1|`08_hina_misfortune_spindryer`|`evt_salvage_oddity_hina_misfortune_spindryer`|
|8|八意电饭煲|`eirin_hourai_ricecooker`|1×1|`09_eirin_hourai_ricecooker`|`evt_salvage_oddity_eirin_hourai_ricecooker`|
|9|十耳听漏传声管网|`miko_ten_ear_pipenetwork_L`|正 L，右上空，占 3 格|`10_miko_ten_ear_pipenetwork_L`|`evt_salvage_oddity_miko_ten_ear_pipenetwork_L`|
|10|涡轮佛学高速街机|`byakuren_cyber_arcade_revL`|倒 L，左上空，占 3 格|`11_byakuren_cyber_arcade_revL`|`evt_salvage_oddity_byakuren_cyber_arcade_revL`|

各打捞事件拟独立放 `data/events/salvage/oddity/<id>.json`，卡 ID 为 `salvage_oddity_<id>`，插图为 `assets/sprites/events/oddity/<evt_salvage_oddity_id>.webp`。A 获图纸，写 `bp_<id>`；B 放弃图纸换即时收益，冷却三天可再遇。图纸解锁即退池，读档不重播。图文和卡带未入现役目录，须待资产棒授权。

### 31F 芯片底座与待定效果

`core/contraption_chip_runtime.gd` 已提供卡带配置、日备料账、通用触发求值、反制快照及频道 C 保底选择器。可选 `contraption_chips` 为带 `id`、`type`、`trigger` 和效果参数的数组，`daily_prep` 为 `{tag, scrap_cost, requires_power?}`，`counter_tags` 为能力标签数组。芯片白名单含 `stat_modifier`、`power_side_effect`、`repair_hull`、`status_guard`、`warning_lead`。是否通电、当日实例及触发上下文由适配器注入。临时效果通过 `source_id` 指令派发，使用现有公开 API 转接，未新增氧气或温度模拟。

|机关|常设 / 备料设计方向（参数待白盒）|
|---|---|
|皇带鱼发电机|供电与高容，备料可截放电；保留电源静态字段|
|富士火山熔岩炉|热力与除湿，提升寒潮应对或短时泵效|
|青蛙造氧机|风箱助排水，整备强效泵效，未引入氧气资源|
|亡灵粉碎机|白昼付废料换船体修护或短时整备增益|
|八云美颜美容仪|白昼付废料换临时抢修增益|
|大鲶鱼地震发电槽|大容量供电，微震/过载副作用独立参数并分域抽选|
|厄神搅拌机|吸收或缩短命中的负面状态，按标签和次数处理|
|八意电饭煲|白昼开饭整备，付废料换一段抢修增益|
|十耳听漏传声管网|提前预警、减漏，提供诱灯反制标签|
|涡轮佛学高速街机|实耗电换抢修超频，断电停用|

- 白天在船实例自愿备料，余额足够才调用 `ScrapEconomy.spend_scrap()`，全船每天一份，拆移不可刷新，次日黎明失效。标记随航次可选存档，消费已付标记不再次扣款。通电需求作为独立配置。费用根据 full31 沙盘建议分档试价，详见 `docs/v05_balance_audit_full31.md`。
- `counter_snapshot()` 输出 31E 需要的 `instance_key`、`counter_tags`、`traits`、`side`、`powered`、`prepared_chips`。日备料消费与海怪 `consume_preparation` 指令匹配，常设克制 → 单份备料 → 剩余攻势。
- 频道 C 仍复用 `EventSystem` 资格检查。每第三次成功打开的打捞卡前，`pick_salvage_guarantee()` 只在符合资格、未解锁的机关池中选择，先未见再按分域权重。空池回落原有选择；取消、冲突时不调用 `record_salvage_opened()`，计数与已见集合可选存档。下一棒须在最高 priority 档裁剪前接薄钩子，非第三席时原抽取不受影响。
- 白昼旗标及图纸弹窗仍须后续连接 `EventSystem`、`BuildController` 和 `blueprint_unlock_modal.gd`。31F 的白盒卡带不进正式事件池。

事件画面沿用浮世绘木刻粗细黑墨线、和纸设色、普鲁士蓝浪与暖色焦点，800×450 RGB WebP Q92，左下 20%×20% 深暗低对比，无字无水印无界面。完整双语提示词在 `docs/v06_art_prompts_pack.md`。

## 二｜浮世绘海怪外挂

### 边界与调用方向

tests/baseline_manifest.json 登记的以下十件一律只读，禁止改字节或借重算哈希放行。

- core/flood_system.gd、core/crew_traits.gd、core/scrap_economy.gd、core/art_gallery_store.gd、core/artwork_modifier_bridge.gd、core/artwork_spatial_rules.gd
- entities/hazards/hazard_manager.gd、data/artworks/artwork_cards.json、data/artworks/artwork_spatial_rules.json、data/events/salvage/touhou_satori.json

31E 已新增卡带读卡器与独立状态机，默认关闭。后续场景只负责注入、转发模拟时间和退场清理。

```text
data/sea_monsters/*.json → SeaMonsterCardRegistry → SeaMonsterSystem → 未来 sea_monster_view.gd
                                          ↑ 航路、夜相、布局快照     ↓ 只读阶段与锚点
                                          ↓ 危机偏置、临时泵效       世界画布 + HUD 预警
```

1. 总开关缺省关，配置错误直接旁路，不消耗原随机流。core/route_system.gd:300–331 的 get_offer_route_card()、is_risky_selected() 加新配置白名单，白天预告并主动选“海怪险道”才进入。可另开无尽模式限定入口，core/weather_system.gd:171 的 is_peak_night(day) 只验周期，须另验 get_voyage_mode()，模式枚举待核实。两者命中仍只出一只。复合天气 is_compound_active() 时只演剪影。
2. core/event_bus.gd:40 phase_changed(new_phase, previous_phase) 驱动待机 → 预警 → 出招 → 退场。入夜读取最终布置和供电，模拟时间暂停则冻结，夜短直接截断。每夜最多一轮；对策按配置查在船实例，按攻击侧判断撞角，按实际通电判断望楼。无克制也只承受一次限时压力，不新增连点、血条或追击。
3. 拍舷先查 HazardManager.get_zone_candidate_cells("bottom_deck", "window")，按侧筛选。生产首版用 set_target_bias(独立来源, "bottom_deck", 2.0) 持续 8 秒后 remove_target_biases_by_source，影响区域概率，不能保证指定侧或只出窗。若须严格定点，:746 的 spawn_at 虽公开却注明调试自检，暂不接生产。未来获准后才考虑对有效外窗用 window_threat、可修地板用 leak，满额或无格跳过，禁止绕过上限。现阶段无对应侧就只演浪花。
4. 缠底经 FloodSystem.set_stat_modifier(独立来源, "pump_efficiency", ModifierStack.Op.MULT, -0.15, 10.0)；加成同理传 0.20。core/flood_system.gd:2199、2885、2913 与 core/modifier_stack.gd:7–11 表明 MULT 同区相加，不能传 0.85。禁止写吃水内部量。按轮次区分来源，退场 remove_stat_modifiers_by_source，不清整栈。
5. 缠船时取 get_active_hazards() 已有船底危机作锚，触手只画在船外。沿用现有 repair_target 与 entities/hazards/interactable.gd:55–72 的 repair、is_resolved，修好提前撤压，无锚自动超时。不得伪造登记或强制手修。切场、关开关、黎明均撤自身偏置和修饰、解绑信号并回收节点。
6. core/save_manager.gd:5 SCHEMA_VERSION 保持 1。拟增可选航程子记录，含日号、遭遇种子、阶段、剩时、已结算标志与备料状态。旧档缺省当夜无遭遇、无备料，下次白天再判。恢复时按来源核对已存修饰，禁止重复扣费和重复出招。关闭时也清理自身残留，存档接线位置待白盒核实。

### 31E 已实现接口

默认目录 `res://data/sea_monsters`，每怪一个 JSON，单文件或内存数组也可读。卡必需 `id`、`enabled`、`min_day`、`weight`、`voyage_modes`、`encounter_tags`、`phases`、`actions`、`counter_rules`、`visual_assets`；可选 `attack_side`、`phase_jitter_sec`。阶段键为 `telegraph`、`strike`、`sustained`、`retreat`，单位秒。动作有局部 ID、阶段与通用类型，反制规则按动作 ID、能力标签、安装侧、实际通电和已付备料匹配。目录缺失静默为空，重复 ID 与非法 Schema 记录错误并拒绝。

`SeaMonsterSystem.enabled` 缺省关闭；`on_night_start(context, layout)` 注入航路、日号、种子、航程模式、夜长、候选侧和复合天气，`tick(delta, paused, compound_active, anchor_resolved)` 推进模拟时钟。输出 `emit_warning`、`apply_target_bias`、`apply_flood_modifier`、`consume_preparation`、`clear_source`；关闭后用 `take_cleanup_commands()` 收取清理指令。`export_state()` / `import_state()` 保持可选字典，旧档空态，恢复不重播出招。正式海怪卡、薄转发器和可视节点均尚待资产棒接入。

### 合成顺序

core/z_layer.gd:4–30 与 scenes/ukiyoe_sea_backdrop.gd:7、155–177 实有 mid_wave，未见 sea_mid 常量。拟以 sea_mid 命名新节点，作为背景同级世界节点，绝对 z=1（SCENERY，同层排景物后），位于 SEA_BACK=0 与 HULL_BACK=2 之间。触手和白沫绝对 z=13，落在 BULKHEAD_V=12 与 LEAK_DECAL=14 之间，低于 CREW=15、LEAK=19。HULL_FORE=20 会盖住部分根部，构图把尖端伸向舷外，严禁借 SEA_FRONT=23 跨越危机。所有部件关闭相对 z 累加。

本体与肢体各自 Sprite2D 材质挂边缘羽化 Shader，沿水线与裁切边 6–12 px 平滑衰减 alpha，保留内轮廓，额外按船体轮廓裁去室内部分。禁全屏后处理。scenes/hud.gd:2 为 CanvasLayer，预警徽章只进 HUD 预留位，忽略鼠标，弹窗时收起。验收叠加破窗、停电、水位和弹窗截图，确认实际画布与有效 z，未做实机验证。

### 三只首发与 12 张分件

下表秒数自入夜起算。建议放 assets/sprites/sea_monsters/<代号>/，每行依次为透明 PNG 本体 1536×768、透明 PNG 前件 768×512、透明 PNG 徽章 128×128、预告 WebP 800×450 Q92。新配置直接引用完整路径，不计入事件插图。墨黑剪影、米白浪尖、每只一种专色。本体下缘留 15% 入水，肢体根部居下可镜像，徽章缩至 32 px 仍可辨。

|代号与节奏|昼建夜防|目录内文件|
|---|---|---|
|lantern · 鬼火提灯鮟鱇，0–8 秒橙灯诱航，8–18 秒放电压泵，22 秒沉没|通电探照灯望楼破诱灯，或避雷风向桅截放电。十耳听漏传声管网、皇带鱼发电机的能力标签可配置为替代|body.png、lure.png、badge.png、warning.webp|
|octopus · 注连绳大章鱼，0–10 秒紫绳勒舷，10–20 秒缠底降泵，24 秒松脱|青蛙造氧机、厄神搅拌机的备料可配置为免缠或缩时，常规抢修可提前结束|body.png、arm.png、badge.png、warning.webp|
|whale · 鸟居背鲸，0–12 秒朱门露水，12–20 秒侧拍偏置，25 秒远航|同侧铁甲撞角自动顶开，备料反制按攻击侧与标签判定。无防时沿用既有危机节奏|body.png、fluke.png、badge.png、warning.webp|

## 三｜五张遗留卡

依据 docs/v05_legacy_debt_audit.md §3.2:483–496 及 E:/TouhouArk_ArtStaging/wave2_pool/_pending_images/ 内 cards、milestone 原卡。行号均指同目录 IMAGE_PROMPTS_3B_m4.md。下表 ID 加 evt_ 即 event_illustrations 键，拟交 assets/sprites/events/<键>.webp，800×450 Q92。保留原始 PNG，不回写暂存区。

|卡 ID 与提示词位置|校准建议|美术验收|
|---|---|---|
|weather_abyss_phantom_compass · 85–110，尤其 89、97、110|保留 D6 起 forecast_has_chip / hazard_target_bias 与冷却 3 天。原 priority 0、weight 25 改 5、12，与 salvage_reef_crate 的 5、25 同档。首选 +2 玉兼 8 废料改为只给 2 玉|已有 800×450 PNG，主盘与舷窗小盘都去掉 N/S/W/E，改无字刻点|
|milestone_day12_sunken_torii · 20–35|原先扣 3 玉再返 3，改明确持有 3 玉门槛、无扣返，保留临时收益，免费 18 废料降至 12|补半沉朱鸟居，水面分割清晰|
|milestone_day16_clockwork_maelstrom · 36–51|22 废料降至 16，冒险给玉 3 降至 2，保留风险|补水下齿轮，旋流与齿向一致|
|milestone_day20_blood_moon_tide · 52–67|4 玉降至 3，第三项扣返 8 废料改实付 8，保留 2 玉并更新文案|补红月大潮，朱月与浪尖分离|
|milestone_day25_gensokyo_dawn · 68–84|5 玉降至 3，移除同项 12 废料，临时增益择一，避免终局全拿|补破晓海平线，保留船影|

四张 milestone 原 priority/weight 为 100/100、unique_per_run=true，min_day 是下限。建议同日冲突顺延，优先最早未领，短航程不提前发。白盒检查跨日读档不重领、余额不足不扣款、每个选项文本与净变化一致。

## 四｜后续接线与出图排程

|棒次|代码与作者并行安排|放行条件|
|---|---|---|
|31E 白盒海怪|已完成独立读卡器与默认关闭状态机，三怪和第 4 张动态卡夹具|同种子、暂停、复合天气、反制、存档和来源清理自检|
|31F 白盒机关|已完成显式占格掩码、十设施芯片、每日备料与打捞保底选择器|正 L 与倒 L 真三格、缺角共存、搬移撤销和旧档回归；继续保留冻结文件|
|32 接线|旗标弹窗桥、频道 C 第三席薄钩子、日备料 UI 与公开 API 转发|取消不推进计数、读档拆装不刷次数、旧流程回归|
|33 海怪接线|默认总开关关闭，注入实际布局、险道和天气，建立薄视图|危机满额无强刷，复合夜降级，暂停无偷跑|
|34 资产合入一|作者自备十设施图，补十打捞图与五遗留卡图，正式分包 ≤500 行|图键一一对应、抽取及净奖励复核，按授权核对基线真实增量|
|35 资产合入二|接三只海怪十二分件与羽化，逐怪灰度启用|船后及舷外叠加截图验层，退出无残留，通过后由作者决定开关|

**工坊待办共 27 张**。十张机关打捞插图、三只海怪每只四分件共十二张、古罗盘修绘一张及后期里程碑四张，共 26 新绘、1 修绘。十张自备透明设施贴图单独登记，不重复出图。提示词与最终落盘名统一见 `docs/v06_art_prompts_pack.md`。31G 只做文档和沙盘收口，所有正式投放及资产导入另行授权。
