# v0.6 外挂架构与出图清单 · Baton 31A

依据 v0.6-foundation / 85a4e7f。ROSETTA_SNAPSHOT §1 的 2ba2d90 是导出时点，接口以当前源码为准。下文新名、资产路径、节奏、数值均为提案，未注册、未跑玩法。建议先拍板三件事：每三次有效打捞让出一席、T2 自愿备料、海怪仅在自选险道试行。

## 一｜《疯狂水世界》海产机关

### 现有链路与缺口

- data/blocks_data.json 的 blocks 为基础定义。entities/blocks/block_catalog.gd:42–54 已装配 data/blocks/fortress/ 并默认分组。建议沿用该目录，六卡均 required_hull_tier=2、每船同款限一，sprite 对应下表键。entities/blocks/block_definition.gd:51–96 有电源、浮力、支撑与安装限制。建造限额和旗标走元数据，别向定义类塞事件逻辑。
- scenes/m2_sandbox.gd:1646 → trigger_salvage_event() → core/event_system.gd:390 trigger_pool → :869 _pick_from_pool。频道 C 使用 salvage，先过滤再只取最高 priority 档，档内才比 weight。core/event_card_registry.gd:620、760 支持 flag_not_set 和 set_flag。A 置对应旗标，scenes/build_controller.gd:215、231 用 required_flag → has_flag 放行。B 不置旗，冷却 3 天后可再遇，unique_per_run=false。解锁即退池，读档不重播。
- scenes/blueprint_unlock_modal.gd:105–121 的 recruited / flush 按 owner 扫描，现接招募（m2_sandbox.gd:1511）。新增按设施 ID 去重入队的小入口，事件结算后比较旗标变化，刷新菜单后等事件窗关闭再 flush。验证无主设施能取到展示元数据，缺失时由目录补齐，禁止伪造招募。
- docs/v05_balance_audit.md:207 记录 D9 常规流余 495–522，堡垒流仅 51–62 废料。故保留免费基础效用，强效自愿购买。新增独立整备模块，白天校验在船、未备料、余额后经 core/scrap_economy.gd:118 spend_scrap 成功才记账。全船每天一份，至黎明失效，拆移不重置，无自动续费。预览标明触发条件与过期损失。

### 六条独立奇遇线

下表全属 salvage，priority 0。新旗标统一为 bp_ 加资产表设施键。A 拿图纸放弃即时收益，B 如表。数值是首轮白盒起点。建议按成功开启的 C 卡计数，每第三次若有合格机关，新增独立选择器在最高档裁剪前仅保留机关候选，沿用资格检查和分域随机，优先未见再按权重抽。空池回落，取消或弹窗冲突不推进。其余轮次保留天气卡机会。计数和已见集随航程保存，缺省 0 和空集。

|奇遇 / 最早日 / 权重|A 捞起的机关与现成字段|新增整备效果与代价|B 当场处理|
|---|---|---|---|
|雷雨后的走线竹篓 / D4 / 24|电鳗发电机，is_power_source、power_capacity=4、power_range_x=1、power_range_y=0，speed_multiplier=0.8。比基础配电箱更挤，走过湿线减速|18 废料装铜环，首次海怪放电改为驱离，不篡改全船跳闸|拆铜得 14 废料|
|鸟居下打嗝的浮标 / D4 / 24|河豚浮力囊，buoyancy_bonus、weight 做净浮力，bottom_deck_only 限船底。无制氧模拟，不抽水|20 废料加气，首次缠底免降泵效，消耗的是气包，静态浮力不变|放生得 1 奉纳玉|
|咬住绞盘的鱼市招牌 / D6 / 16|鲨鱼搅拌机，consumes_power、power_draw=2。无水泵产能|30 废料压饵，首次缠绕自动脱困并令泵效 +20% 持续 10 秒，断电不触发。区别重泵持续排水|卸齿得 22 废料|
|河童渡口倒走的木屐 / D5 / 20|河童蟹钳木屐，structural_support、weight 为静态承重。只护安装侧|24 废料换钳，截停同侧首次拍击，不能像修补设施处理既成破洞|卖木屐得 16 废料|
|龙宫寄错的回声包裹 / D5 / 18|龙宫海螺更鼓，passable、size 仅负责占格。无需望楼供电|16 废料换鼓皮，预警提前 5 秒并使首次诱灯失效，不改变日常视野|归还得 1 奉纳玉|
|晒网架上的百鬼夜行 / D7 / 14|付丧神乌贼印台，speed_multiplier=0.9 留墨减速。无自动断路能力|28 废料印替身，第一次未被拦截的负泵效缩至 4 秒，不能消除天气效果|洗墨回收 20 废料|

静态字段由目录解析（:173、226、244–254、280），具体净浮力与支撑强度待实测。表中条件、次数、左右判断均需新模块。仅临时泵效可直接借现有 ModifierStack 运算，见第二章。触发顺序为常设克制 → 单份整备 → 剩余攻势，避免双扣。代码按配置能力分派，禁止写死 ID。

### 12 张新图的交付键

每格为 data/art_manifest.json 拟加的精确键，键名即文件主名。左列 general_furniture → assets/sprites/blocks/fortress/<键>.png，右列 event_illustrations → assets/sprites/events/oddity/<键>.webp。清单值加 res:// 前缀。

|设施键|占格与成品像素|事件键|画面识别点|
|---|---|---|---|
|eel_dynamo_2x1|2×1 · 256×128|evt_salvage_eel_dynamo|青鳗绕铜线，竹篓放电|
|puffer_bag_1x1|1×1 · 128×128|evt_salvage_puffer_bag|朱绳扎圆肚，水下气泡|
|shark_mixer_2x2|2×2 · 256×256|evt_salvage_shark_mixer|木鲨大口，齿轮咬绞盘|
|kappa_crab_2x1|2×1 · 256×128|evt_salvage_kappa_crab|朱钳夹木屐，渡口逆行|
|ryugu_shell_1x1|1×1 · 128×128|evt_salvage_ryugu_shell|贝口挂鼓槌，浪中浮匣|
|squid_stamp_1x1|1×1 · 128×128|evt_salvage_squid_stamp|乌贼压印泥，墨影爬网|

设施正侧视、透明 RGBA、底边对齐、墨线木纹铜件、禁烘焙舱壁与文字，边缘留 4 px。全篇事件与预告均 800×450 WebP Q92，不透明满幅、和风版画、靛蓝浪与朱色焦点、中央八成内讲清动作，无字无水印无界面。

## 二｜浮世绘海怪外挂

### 边界与调用方向

tests/baseline_manifest.json 登记的以下十件一律只读，禁止改字节或借重算哈希放行。

- core/flood_system.gd、core/crew_traits.gd、core/scrap_economy.gd、core/art_gallery_store.gd、core/artwork_modifier_bridge.gd、core/artwork_spatial_rules.gd
- entities/hazards/hazard_manager.gd、data/artworks/artwork_cards.json、data/artworks/artwork_spatial_rules.json、data/events/salvage/touhou_satori.json

拟新增三件，场景只负责注入、转发模拟时间和退场清理。

```text
data/sea_monsters.json  →  core/sea_monster_system.gd  →  scenes/sea_monster_view.gd
                           ↑ 航路选择、夜相、布局快照       ↓ 只读阶段与锚点
                           ↓ 危机偏置、临时泵效             世界画布 + HUD 预警
```

1. 总开关缺省关，配置错误直接旁路，不消耗原随机流。core/route_system.gd:300–331 的 get_offer_route_card()、is_risky_selected() 加新配置白名单，白天预告并主动选“海怪险道”才进入。可另开无尽模式限定入口，core/weather_system.gd:171 的 is_peak_night(day) 只验周期，须另验 get_voyage_mode()，模式枚举待核实。两者命中仍只出一只。复合天气 is_compound_active() 时只演剪影。
2. core/event_bus.gd:40 phase_changed(new_phase, previous_phase) 驱动待机 → 预警 → 出招 → 退场。入夜读取最终布置和供电，模拟时间暂停则冻结，夜短直接截断。每夜最多一轮；对策按配置查在船实例，按攻击侧判断撞角，按实际通电判断望楼。无克制也只承受一次限时压力，不新增连点、血条或追击。
3. 拍舷先查 HazardManager.get_zone_candidate_cells("bottom_deck", "window")，按侧筛选。生产首版用 set_target_bias(独立来源, "bottom_deck", 2.0) 持续 8 秒后 remove_target_biases_by_source，影响区域概率，不能保证指定侧或只出窗。若须严格定点，:746 的 spawn_at 虽公开却注明调试自检，暂不接生产。未来获准后才考虑对有效外窗用 window_threat、可修地板用 leak，满额或无格跳过，禁止绕过上限。现阶段无对应侧就只演浪花。
4. 缠底经 FloodSystem.set_stat_modifier(独立来源, "pump_efficiency", ModifierStack.Op.MULT, -0.15, 10.0)；加成同理传 0.20。core/flood_system.gd:2199、2885、2913 与 core/modifier_stack.gd:7–11 表明 MULT 同区相加，不能传 0.85。禁止写吃水内部量。按轮次区分来源，退场 remove_stat_modifiers_by_source，不清整栈。
5. 缠船时取 get_active_hazards() 已有船底危机作锚，触手只画在船外。沿用现有 repair_target 与 entities/hazards/interactable.gd:55–72 的 repair、is_resolved，修好提前撤压，无锚自动超时。不得伪造登记或强制手修。切场、关开关、黎明均撤自身偏置和修饰、解绑信号并回收节点。
6. core/save_manager.gd:5 SCHEMA_VERSION 保持 1。拟增可选航程子记录，含日号、遭遇种子、阶段、剩时、已结算标志与备料状态。旧档缺省当夜无遭遇、无备料，下次白天再判。恢复时按来源核对已存修饰，禁止重复扣费和重复出招。关闭时也清理自身残留，存档接线位置待白盒核实。

### 合成顺序

core/z_layer.gd:4–30 与 scenes/ukiyoe_sea_backdrop.gd:7、155–177 实有 mid_wave，未见 sea_mid 常量。拟以 sea_mid 命名新节点，作为背景同级世界节点，绝对 z=1（SCENERY，同层排景物后），位于 SEA_BACK=0 与 HULL_BACK=2 之间。触手和白沫绝对 z=13，落在 BULKHEAD_V=12 与 LEAK_DECAL=14 之间，低于 CREW=15、LEAK=19。HULL_FORE=20 会盖住部分根部，构图把尖端伸向舷外，严禁借 SEA_FRONT=23 跨越危机。所有部件关闭相对 z 累加。

本体与肢体各自 Sprite2D 材质挂边缘羽化 Shader，沿水线与裁切边 6–12 px 平滑衰减 alpha，保留内轮廓，额外按船体轮廓裁去室内部分。禁全屏后处理。scenes/hud.gd:2 为 CanvasLayer，预警徽章只进 HUD 预留位，忽略鼠标，弹窗时收起。验收叠加破窗、停电、水位和弹窗截图，确认实际画布与有效 z，未做实机验证。

### 三只首发与 12 张分件

下表秒数自入夜起算。建议放 assets/sprites/sea_monsters/<代号>/，每行依次为透明 PNG 本体 1536×768、透明 PNG 前件 768×512、透明 PNG 徽章 128×128、预告 WebP 800×450 Q92。新配置直接引用完整路径，不计入事件插图。墨黑剪影、米白浪尖、每只一种专色。本体下缘留 15% 入水，肢体根部居下可镜像，徽章缩至 32 px 仍可辨。

|代号与节奏|昼建夜防|目录内文件|
|---|---|---|
|lantern · 鬼火提灯鮟鱇，0–8 秒橙灯诱航，8–18 秒放电压泵，22 秒沉没|通电探照灯望楼破诱灯，或避雷风向桅截放电。海螺、电鳗为替代|body.png、lure.png、badge.png、warning.webp|
|octopus · 注连绳大章鱼，0–10 秒紫绳勒舷，10–20 秒缠底降泵，24 秒松脱|河豚或鲨鱼免缠，乌贼缩时，常规抢修可提前结束|body.png、arm.png、badge.png、warning.webp|
|whale · 鸟居背鲸，0–12 秒朱门露水，12–20 秒侧拍偏置，25 秒远航|同侧铁甲撞角自动顶开，蟹钳补空侧。无防时沿用既有危机节奏|body.png、fluke.png、badge.png、warning.webp|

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

## 四｜Baton 32 → 35

|棒次|代码与作者并行安排|放行条件|
|---|---|---|
|32 白盒底座|先搭打捞选择器、旗标弹窗桥、整备账本。用测试夹具验证六件，不挂缺图正式卡|高优连续命中仍能见机关，拒绝后可回抽，读档与拆装不刷次数|
|33 白盒海怪|开关默认关，几何占位试三种攻势、昼建反制、旧档与清理|关闭与原流程一致，危机满额无强刷，复合夜降级，暂停无偷跑|
|34 资产合入一|作者交图后接六设施、六奇遇、五遗留卡，分包每包 ≤500 行|图键一一对应，抽取与净奖励复核。按授权核对基线增量，缺字先改文案，禁止私扩字库|
|35 资产合入二|接三怪十二件与羽化，逐只灰度启用|船后与舷外截图验层，退出无残留，测试通过后由作者决定开关|

明早先修罗盘并按现成提示词补四张（5），再画电鳗、河豚、鲨鱼各一对定风格（6），接蟹钳、海螺、乌贼各一对（6），最后每怪先本体与前件再徽章与预告（12）。总计 29 件，28 新绘、1 修图。32、33 不等图，34、35 分批验收。所有后续棒另行授权，本棒未执行任何实现或导入。
