# TouhouArk 客观档案快照（ROSETTA_SNAPSHOT）

> 自动生成：`tools/export_rosetta.py`（只读导出；仅写入 `docs/ROSETTA_SNAPSHOT.md` 与 `docs/EVENTS_INDEX.tsv`）。
> 全部内容由当前工作区 JSON、GDScript 源码、Godot 配置与只读 git 查询直接解析生成，未手工填写；
> 不修改 `core/`、`entities/`、`scenes/`、`data/`、存档或 `export_presets.cfg`，不 commit / push，不动任何 tag。

## 1. Git 版本、Godot 工程路径与导出过滤

### 1.1 当前 Git 版本

- 当前 commit 短哈希：`77c564c`
- 完整哈希：`77c564cb057d39fa6432149e9fb11ef1a60c1f7e`
- 提交时间：`2026-12-26 12:53:42 +0800`
- 提交说明：feat(baton26b): 10 fortress facilities, T2/T3 room skin swap, workshop & 4 emergency items, cantilever dual-support & sea-edge crane, 3-tab build drawer
- 最新 tag（`git describe --tags --abbrev=0`）：`v0.3.0`
- 最新 tag（`git for-each-ref --sort=-creatordate refs/tags` 首位）：`v0.3.0`（creatordate=`2026-12-25 23:00:09 +0800`，tag 对象短哈希=`af81216`）
- HEAD 指向的 tag：（无）
- 说明：以上为只读查询结果；档案内容取自当前工作区文件（HEAD 所对应的提交见上）。

### 1.2 `project.godot` 关键配置

| 配置项 | 值 |
| --- | --- |
| `application/config/name` | TouhouArk |
| `application/config/version` | 0.2.0 |
| `application/run/main_scene` | res://scenes/m2_sandbox.tscn |
| `application/config/features` | PackedStringArray("4.7") |
| Autoload `EventBus` | `*res://core/event_bus.gd` |
| Autoload `AudioManager` | `*res://scenes/audio_manager.gd` |
| Autoload `BgmManager` | `*res://core/bgm_manager.gd` |
| `display/window/size/viewport_width` | 1280 |
| `display/window/size/viewport_height` | 720 |
| `display/window/stretch/mode` | canvas_items |
| `display/window/stretch/aspect` | expand |
| `gui/theme/custom` | `res://assets/ui/touhou_ark_theme.tres` |

### 1.3 关键目录与文件

| 路径 | 职责说明 | 当前规模/计数（脚本枚举） |
| --- | --- | --- |
| `project.godot` | Godot 工程入口配置；主场景 `res://scenes/m2_sandbox.tscn`；Autoload：`EventBus`, `AudioManager`, `BgmManager` | 1 文件 |
| `export_presets.cfg` | 导出预设；`exclude_filter` 排除 tests/*、docs/*、tools/*、STATUS.md、AGENT.md、AGENTS.md、ARCHITECTURE.md | 1 文件 |
| `core/` | 数据读取、网格/积水/供电/船员/事件/羁绊/存档/美术系统等主板模块 | 50 个 .gd |
| `entities/blocks/` | 方块定义、目录装配、占位/装饰表现 | 4 个 .gd |
| `entities/crew/` | 船员实体外壳与立绘解析 | 2 个 .gd |
| `entities/hazards/` | 危机/交互契约与危机管理 | 4 个 .gd |
| `entities/player/` | 玩家控制与格子步进移动 | 1 个 .gd |
| `scenes/` | 主场景、HUD、弹窗、建造控制与表现脚本 | 56 个 .gd；2 个 .tscn |
| `data/` | 全部 JSON 数据卡与配置（角色、进化、羁绊、设施、事件、图鉴、航程、天气等） | 347 个 .json |
| `data/crew/` | 角色卡（一角一卡） | 21 文件 |
| `data/crew_evolutions/` | 专属设施进化卡 | 21 文件 |
| `data/synergies/` | 羁绊卡（crew_pair / tag） | 27 文件 |
| `data/blocks/` | 设施/结构卡带目录（general / signature / edges） | 41 个 .json（general 7 / signature 21 / edges 3） |
| `data/events/` | 事件卡带（day_start / salvage / milestone / gallery_visit 分层） | 218 个 .json |
| `data/artworks/artwork_cards.json` | 收藏名作图鉴卡带唯一真源 | 1 文件 |
| `assets/artworks/` | 名作图像资产与 `artworks_manifest.json` | 133 个 .webp |
| `tests/` | 自检/诊断场景（`test_*.tscn` 与诊断场景） | 76 个 test_*.tscn；76 个 .tscn 总计 |
| `docs/` | 文档与只读导出档案输出目录；被导出预设排除 | 5 个文件（生成前） |
| `tools/` | 只读导出工具脚本 | 1 个脚本（本工具） |

### 1.4 `export_presets.cfg` 过滤规则

| 预设 | 平台 | export_filter | include_filter | exclude_filter | export_path |
| --- | --- | --- | --- | --- | --- |
| `preset.0` / Windows Desktop | Windows Desktop | `all_resources` | `*.json,*.txt,*.md,*.cfg,*.png,*.webp,*.jpg,*.jpeg,*.ogg,*.mp3,*.wav` | `tests/*,docs/*,tools/*,STATUS.md,AGENT.md,AGENTS.md,ARCHITECTURE.md` | （空） |

- `preset.0`：`exclude_filter` 解析列表 = `tests/*, docs/*, tools/*, STATUS.md, AGENT.md, AGENTS.md, ARCHITECTURE.md`；包含 `docs/*`：是；包含 `tests/*`：是；`encrypt_pck=false`；`script_export_mode=2`。
- 原始行：`exclude_filter="tests/*,docs/*,tools/*,STATUS.md,AGENT.md,AGENTS.md,ARCHITECTURE.md"`
- 结论：所有预设均排除 docs/*，因此 docs/ 下两份输出不会进入导出的 .pck。

## 2. 角色总表（21 名）

说明：角色数据来自 `data/crew/<id>.json`，进化来自 `data/crew_evolutions/<id>.json`，设施中文名来自设施装配结果。
词条格式 `type(参数=值, ...)`；数值保留 JSON 源文件的十进制字面量（`Decimal` 解析，如 `0.30` 不会丢尾零）；`traits=[]` 表示角色卡无固有词条。

| id | 中文全名 | sprite_default_facing | 固有词条及精确数值 | 基础属性 stats | 进化名 | 对应设施 | 进化文案 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `alice` | 爱丽丝·玛格特罗伊德 | right | compartment_pump_aura(pump_efficiency_bonus=0.18)<br>compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.08) | {"move_speed_mult": 0.96, "repair_rate_mult": 1.16, "bail_rate_mult": 0.88, "breaker_reset_sec": 2.4} | 上海自动整备班 | 七色傀儡工坊架（alice_doll_rack_1x2） | 七色傀儡工坊架让爱丽丝的人偶们分成整备班：同舱泵效光环由 +18% 提升到 +28%，所在分舱进水再降 18%；工坊架还让所在楼层修补耗时 -20%、破洞进水 -15%，同层 ≥2 台抽水泵时泵效再 +10%，全船建造废料消耗 -15%——漏缝还没来得及变大就被缝上了。<br>新增/替换词条: compartment_pump_aura(pump_efficiency_bonus=0.28)；compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.18)<br>移除词条类型(remove_trait_types): [] |
| `cirno` | 琪露诺 | right | compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.35)<br>compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=-0.25) | {"move_speed_mult": 1.15, "repair_rate_mult": 0.78, "bail_rate_mult": 0.90, "breaker_reset_sec": 2.4} | 霜融水暖 | 凝霜冰柜（frost_freezer_1x1）<br>备选: BAKA 制冷器（跨层 Fumo 制冷机组）（cirno_fumo_icemaker_2x4） | 冰柜不再冻僵同舱水泵，琪露诺的守舱代价由 -25% 泵效转为 +5%。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=0.05)<br>移除词条类型(remove_trait_types): [] |
| `flandre` | 芙兰朵露·斯卡雷特 | right | compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=-14.0)<br>dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.34) | {"move_speed_mult": 1.15, "repair_rate_mult": 1.34, "bail_rate_mult": 0.90, "breaker_reset_sec": 2.4} | 四重存在之翼 | 红魔地下室彩晶大壁柜（flandre_crystal_cabinet_2x2） | 彩晶大壁柜让芙兰学会「把破坏力用在破洞上」：分舱电路跳闸负修正被直接转正，所在分舱进水再降一截，干燥舱抢修 +30%。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=14.0)；compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.20)；dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.30)<br>移除词条类型(remove_trait_types): [] |
| `koakuma` | 小恶魔 | right | repair_streak_haste(bonus_per_stack=0.05, max_stacks=3, decay_sec=10) | {"move_speed_mult": 1.1, "repair_rate_mult": 1.08, "bail_rate_mult": 1.1, "breaker_reset_sec": 2.4} | 大图书馆后勤链 | 魔馆快跑滚轮书车（koakuma_book_trolley_2x1） | 魔馆快跑滚轮书车把小恶魔跑成了后勤链：连续抢修每层 +8% / 最多 4 层，所在分舱进水再降 6%；书车还让所在楼层移速 +10%、修补耗时 -15%、复电耗时 -15%，全船建造废料消耗 -12% 且日结算额外回收 +6 废料——书车推到哪儿，哪儿的活就顺手。<br>新增/替换词条: repair_streak_haste(bonus_per_stack=0.08, max_stacks=4, decay_sec=14)；compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.06)<br>移除词条类型(remove_trait_types): [] |
| `koishi` | 古明地恋 | right | compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.15)<br>compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=-0.10) | {"move_speed_mult": 1.18, "repair_rate_mult": 1.12, "bail_rate_mult": 1.05, "breaker_reset_sec": 2.4} | 无意识之蔷薇 | 地底蔷薇帽架柜（koishi_rose_hatstand_1x1） | 地底蔷薇帽架柜让恋把「无意识」用在正处：分舱泵效率的负修正被直接抹平并转正，所在分舱进水再降一截，干燥舱抢修 +30%。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=0.10)；compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.22)；dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.3)<br>移除词条类型(remove_trait_types): [] |
| `marisa` | 雾雨魔理沙 | right | wading_slip_timer(min_water_pct=30.0, trigger_sec=3.0, stun_sec=0.6, cooldown_sec=4.0) | {"move_speed_mult": 1.25, "repair_rate_mult": 0.78, "bail_rate_mult": 0.85, "breaker_reset_sec": 2.4} | 星尘极速 | 八卦炉扫帚整备架（marisa_broom_rack_1x1）<br>备选: 八卦炉扫帚整备架（marisa_broom_rack_1x2） | 整备架驯服魔理沙的涉水打滑短板：深水不再踉跄，湿舱也能抢修。<br>新增/替换词条: flood_wade_immunity；dry_work_bonus(max_water_pct=20.0, repair_speed_bonus=0.35)<br>移除词条类型(remove_trait_types): ["wading_slip_timer"] |
| `meiling` | 红美铃 | right | dry_work_bonus(max_water_pct=25, repair_speed_bonus=0.26)<br>compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=8) | {"move_speed_mult": 1.06, "repair_rate_mult": 1.14, "bail_rate_mult": 1.28, "breaker_reset_sec": 2.4} | 彩光莲华护壁 | 红魔门番镇浪练功台（meiling_gate_bench_2x1） | 红魔门番镇浪练功台让红美铃把拳法用在正处：所在分舱进水再降 10%，跳闸阈值升至 +14%，并获得深水涉水免疫；练功台还让所在楼层修补耗时 -15%、全船船体受损 -18%，并且每日首次受击伤害减半——水漫甲板也能稳稳站桩抢修。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.1)；compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=14)；flood_wade_immunity<br>移除词条类型(remove_trait_types): [] |
| `murasa` | 村纱水蜜 | right | flood_wade_immunity<br>compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=-8.0) | {"move_speed_mult": 1.00, "repair_rate_mult": 0.95, "bail_rate_mult": 1.40, "breaker_reset_sec": 2.4} | 镇潮定枢 | 圣辇船镇流锚（palanquin_anchor_2x1） | 镇流锚稳住船身，村纱所在分舱的跳闸阈值由 -8% 负担转为 +8% 加成。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=8.0)<br>移除词条类型(remove_trait_types): [] |
| `nitori` | 河城荷取 | right | compartment_pump_aura(pump_efficiency_bonus=0.25) | {"move_speed_mult": 1.0, "repair_rate_mult": 0.90, "bail_rate_mult": 0.65, "breaker_reset_sec": 2.4} | 川流不息 | 魔改海水过滤器（seawater_filter_1x1） | 海水过滤机组的同舱泵效光环由 +25% 提升到 +40%，荷取所在分舱抽水更猛。<br>新增/替换词条: compartment_pump_aura(pump_efficiency_bonus=0.40)<br>移除词条类型(remove_trait_types): [] |
| `orin` | 火焰猫燐 | right | compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=0.15)<br>compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=-12.0) | {"move_speed_mult": 1.22, "repair_rate_mult": 1.06, "bail_rate_mult": 1.12, "breaker_reset_sec": 2.4} | 地狱轮祸·极速猫车 | 阿燐的猫车（orin_cat_cart_2x1） | 猫车让阿燐学会把阴火用在抽水与抢修上：分舱跳闸负修正被直接转正，排水效率再提升一档，干燥舱抢修 +25%。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=12.0)；compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=0.25)；dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.25)<br>移除词条类型(remove_trait_types): [] |
| `patchouli` | 帕秋莉·诺蕾姬 | right | compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.1) | {"move_speed_mult": 0.98, "repair_rate_mult": 1.12, "bail_rate_mult": 1.04, "breaker_reset_sec": 2.4} | 不动的大图书馆结界 | 七曜避水魔导书阁（patchouli_grimoire_altar_2x2） | 七曜避水魔导书阁撑开了整座图书馆的结界：所在分舱进水由 -10% 加深到 -18%，并额外抬高跳闸阈值 10 个百分点；书阁还让所在楼层破洞进水 -18%、跳闸阈值 +15 个百分点、供电横扩 +1，全船雷暴浪涌跳闸概率 -20%——潮气与停电都别想打扰她看书。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.18)；compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=10)<br>移除词条类型(remove_trait_types): [] |
| `reimu` | 博丽灵梦 | right | 无（traits=[]） | {"move_speed_mult": 1.0, "repair_rate_mult": 1.0, "bail_rate_mult": 1.0, "breaker_reset_sec": 1.2} | 博丽御水结界 | 博丽阴阳玉座（reimu_yinyang_altar_1x1） | 阴阳玉座为灵梦张开结界：深水不再拖慢她，干燥甲板上的抢修也更利索。<br>新增/替换词条: flood_wade_immunity；dry_work_bonus(max_water_pct=20.0, repair_speed_bonus=0.30)<br>移除词条类型(remove_trait_types): [] |
| `reisen` | 铃仙·优昙华院·因幡 | right | compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.12)<br>wading_slip_timer(min_water_pct=30, trigger_sec=3, stun_sec=0.6, cooldown_sec=4)<br>power_guardian(local_trip_threshold_bonus=10, reset_speed_mult=1.12) | {"move_speed_mult": 1.12, "repair_rate_mult": 1.06, "bail_rate_mult": 0.95, "breaker_reset_sec": 2.4} | 月兔调律 | 永远亭药香柜（reisen_medicine_cabinet_1x1） | 药香柜让铃仙的波长镇定更进一步：深水打滑的短板被彻底抹平，所在分舱进水速率与跳闸阈值同时转正，干燥舱抢修再 +30%。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.18)；power_guardian(local_trip_threshold_bonus=16.0, reset_speed_mult=1.12)；dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.3)<br>移除词条类型(remove_trait_types): ["wading_slip_timer"] |
| `remilia` | 蕾米莉亚·斯卡雷特 | left | dry_work_bonus(max_water_pct=20.0, repair_speed_bonus=0.20)<br>water_phobia_slow(min_water_pct=25.0, speed_mult=0.55, force_panic_pose=true) | {"move_speed_mult": 1.20, "repair_rate_mult": 1.30, "bail_rate_mult": 0.55, "breaker_reset_sec": 2.4} | 绯伞庇荫 | 红魔防潮阳伞座（remilia_parasol_stand_1x1） | 阳伞座让蕾米莉亚不再怕水：涉水惩罚被削弱，干燥舱抢修效率显著提升。<br>新增/替换词条: flood_wade_immunity；dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.35)<br>移除词条类型(remove_trait_types): ["water_phobia_slow"] |
| `sakuya` | 十六夜咲夜 | right | repair_streak_haste(bonus_per_stack=0.06, max_stacks=3, decay_sec=16)<br>compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=-0.1) | {"move_speed_mult": 1.2, "repair_rate_mult": 1.24, "bail_rate_mult": 0.82, "breaker_reset_sec": 2.4} | 永动银时仪 | 银时停摆钟柜（sakuya_chrono_clock_1x2） | 银时停摆钟柜把时间停在了最需要的一刻：连续抢修叠层更快更久（每层 +8% / 最多 4 层），所在分舱泵效率由 -10% 转为 +12%，合闸复位提速 35% 且局部停机阈值抬高 8 个百分点；钟柜还让所在楼层泵效 +12%、跳闸延时缓冲 +4 秒，全船复电耗时 -30% 且每日可自动复位 1 次。<br>新增/替换词条: repair_streak_haste(bonus_per_stack=0.08, max_stacks=4, decay_sec=20)；compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=0.12)；power_guardian(reset_speed_mult=1.35, local_trip_threshold_bonus=8)<br>移除词条类型(remove_trait_types): [] |
| `sanae` | 东风谷早苗 | right | compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=18.0)<br>compartment_pump_aura(pump_efficiency_bonus=0.10) | {"move_speed_mult": 1.00, "repair_rate_mult": 0.96, "bail_rate_mult": 1.15, "breaker_reset_sec": 1.8} | 神风佑航 | 守矢风祝祈雨龛（sanae_moriya_shrine_1x1） | 祈雨龛让风祝加护升级：所在分舱跳闸阈值 +18% → +24%，同舱生效泵效率 +10% → +22%，水位 45% 以下抢修 +25% 补齐木工短板。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=24.0)；compartment_pump_aura(pump_efficiency_bonus=0.22)；dry_work_bonus(max_water_pct=45.0, repair_speed_bonus=0.25)<br>移除词条类型(remove_trait_types): [] |
| `satori` | 古明地觉 | right | compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=10.0)<br>wading_slip_timer(min_water_pct=25.0, trigger_sec=2.5, stun_sec=0.8, cooldown_sec=4.0) | {"move_speed_mult": 0.85, "repair_rate_mult": 1.25, "bail_rate_mult": 0.80, "breaker_reset_sec": 2.4} | 明察秋毫 | 地灵殿读心观象仪（satori_third_eye_desk_1x1） | 观象仪替她看穿了水下的暗流：涉水不再打滑，干燥舱里的抢修也更加精准。<br>新增/替换词条: flood_wade_immunity；dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.20)<br>移除词条类型(remove_trait_types): ["wading_slip_timer"] |
| `seija` | 鬼人正邪 | right | compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.18)<br>compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=-10)<br>crisis_surge(flood_ratio_threshold=0.65, trigger_on_capsize_crisis=true, repair_speed_mult=1.12, bail_speed_mult=1.08) | {"move_speed_mult": 1.16, "repair_rate_mult": 1.22, "bail_rate_mult": 0.95, "breaker_reset_sec": 2.4} | 逆袭天邪鬼 | 天邪鬼反则道具柜（seija_cheat_chest_1x1） | 反则道具柜让正邪把逆反用在正处：电路跳闸负修正被直接抹平，所在分舱进水再降一截，干燥舱抢修 +30%。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=10.0)；compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.22)；dry_work_bonus(max_water_pct=25.0, repair_speed_bonus=0.3)<br>移除词条类型(remove_trait_types): [] |
| `tewi` | 因幡帝 | right | crisis_surge(repair_speed_mult=1.15, bail_speed_mult=1.25, flood_ratio_threshold=0.55, trigger_on_capsize_crisis=true) | {"move_speed_mult": 1.14, "repair_rate_mult": 1.04, "bail_rate_mult": 1.12, "breaker_reset_sec": 2.4} | 素兔反制机关 | 强运胡萝卜招福匣（tewi_lucky_chest_1x1） | 强运胡萝卜招福匣把因幡帝的运气拧成了机关：危急时刻抢修 +30% / 舀水 +40%，所在分舱进水再降 6%；招福匣还让全船废料获取 +15%，船体受损有 20% 概率闪避并回收 6 废料——想坑她的人，往往先被自己的坑绊倒。<br>新增/替换词条: crisis_surge(repair_speed_mult=1.3, bail_speed_mult=1.4, flood_ratio_threshold=0.5, trigger_on_capsize_crisis=true)；compartment_stat_aura(target="flood", stat_key="leak_inflow_rate", op="MULT", value=-0.06)<br>移除词条类型(remove_trait_types): [] |
| `utsuho` | 灵乌路空 | right | compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=0.2)<br>compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=-16) | {"move_speed_mult": 0.98, "repair_rate_mult": 1.06, "bail_rate_mult": 1.34, "breaker_reset_sec": 2.4} | 受控太阳炉 | 微型太阳核聚变焙炉（utsuho_solar_furnace_2x2） | 微型太阳核聚变焙炉让阿空学会收着火力：所在分舱跳闸阈值由 -16 转为 +12，排水效率光环由 +20% 提升到 +30%；焙炉还让全船黎明排水比 +25%（0.60→0.75），上下相邻楼层供电容量与供电横扩各 +1、所在楼层跳闸延时缓冲 +4 秒，但全船船体所受损伤 +5%——过热不再把舱室拖下水。<br>新增/替换词条: compartment_stat_aura(target="flood", stat_key="power_trip_threshold_pct", op="ADD", value=12)；compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=0.3)<br>移除词条类型(remove_trait_types): [] |
| `youmu` | 魂魄妖梦 | right | compartment_stat_aura(target="flood", stat_key="pump_efficiency", op="MULT", value=-0.15)<br>repair_streak_haste(bonus_per_stack=0.05, max_stacks=3, decay_sec=18) | {"move_speed_mult": 1.15, "repair_rate_mult": 1.28, "bail_rate_mult": 0.85, "breaker_reset_sec": 2.4} | 人鬼一闪 | 白玉楼樱木刀架（youmu_sword_rack_1x1） | 樱木刀架让妖梦再进一步：所在分舱泵效率 -15% 的负修正被抹平，干燥舱抢修 +30%，并获得深水涉水免疫——洪水里也能拔刀抢修。<br>新增/替换词条: flood_wade_immunity；dry_work_bonus(max_water_pct=20.0, repair_speed_bonus=0.3)<br>移除词条类型(remove_trait_types): ["compartment_stat_aura"] |

## 3. 羁绊总表（27 张）

说明：来自 `data/synergies/*.json`；`crew_pair` 成员取 `required_crew_ids`，`tag` 成员由 `data/crew/*.json` 的 `tags` 反向枚举（成员数由脚本计算）。
修饰器格式 `stat_key op value`，花括号内为其余字段（如 `scope`、`target`、`floor_radius`、`condition`）；`summary` 为源 JSON 文案，原样保留。

| id | 名称 | 成员列表（含计数） | 类型/条件 | 卡级作用域/时段等扩展字段 | 各档位精确修饰器 |
| --- | --- | --- | --- | --- | --- |
| `pair_marialice` | 禁咒的咏唱 | 雾雨魔理沙（marisa）、爱丽丝·玛格特罗伊德（alice）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["marisa", "alice"]` | — | count=2｜抢修 +2%，废料获取 +3%｜modifiers: crew.repair_speed MULT 0.02；scrap_gain_mult MULT 0.03 |
| `pair_maripatchy` | 书库攻防 | 雾雨魔理沙（marisa）、帕秋莉·诺蕾姬（patchouli）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["marisa", "patchouli"]` | — | count=2｜移速 +2%，日结算回收 +1 废料｜modifiers: crew.move_speed MULT 0.02；scrap_daily_bonus ADD 1 |
| `pair_meisaku` | 飞刀叫醒服务 | 红美铃（meiling）、十六夜咲夜（sakuya）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["meiling", "sakuya"]` | — | count=2｜跳闸延时缓冲 +1.0s，复电耗时 −3%｜modifiers: power_trip_delay_seconds ADD 1.0；crew.reset_seconds MULT -0.03 |
| `pair_orinku` | 灼热地狱的猫与鸦 | 火焰猫燐（orin）、灵乌路空（utsuho）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["orin", "utsuho"]` | — | count=2｜跳闸线 +2 个百分点，泵效 +3%｜modifiers: power_trip_threshold_pct ADD 2；pump_efficiency MULT 0.03 |
| `pair_patchyalice` | 七曜与七色 | 帕秋莉·诺蕾姬（patchouli）、爱丽丝·玛格特罗伊德（alice）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["patchouli", "alice"]` | — | count=2｜雷暴跳闸率 −10%，建造废料消耗 −3%｜modifiers: power_surge_trip_chance ADD -0.1；scrap_cost_mult MULT -0.03 |
| `pair_reimari` | 最初主角 | 博丽灵梦（reimu）、雾雨魔理沙（marisa）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["reimu", "marisa"]` | — | count=2｜抢修 +2%，移速 +1%｜modifiers: crew.repair_speed MULT 0.02；crew.move_speed MULT 0.01 |
| `pair_reimuseija` | 秩序与颠覆 | 博丽灵梦（reimu）、鬼人正邪（seija）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["reimu", "seija"]` | {"night_only": true} | count=2｜夜间抢修、舀水 +3%｜modifiers: crew.repair_speed MULT 0.03；crew.bail_speed MULT 0.03 |
| `pair_reiremi` | 红雾与巫女 | 博丽灵梦（reimu）、蕾米莉亚·斯卡雷特（remilia）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["reimu", "remilia"]` | — | count=2｜破口进水 −2%，跳闸线 +1 个百分点｜modifiers: leak_inflow_rate MULT -0.02；power_trip_threshold_pct ADD 1 |
| `pair_reisanae` | 外来者的归乡 | 铃仙·优昙华院·因幡（reisen）、东风谷早苗（sanae）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["reisen", "sanae"]` | — | count=2｜破口进水 −2%，跳闸延时缓冲 +0.8s｜modifiers: leak_inflow_rate MULT -0.02；power_trip_delay_seconds ADD 0.8 |
| `pair_reisentei` | 天地因幡 | 铃仙·优昙华院·因幡（reisen）、因幡帝（tewi）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["reisen", "tewi"]` | — | count=2｜幸运闪避船体损伤 +4%，日结算回收 +1 废料｜modifiers: hull_damage_evade_chance ADD 0.04；scrap_daily_bonus ADD 1 |
| `pair_remiflan` | 红魔姐妹 | 蕾米莉亚·斯卡雷特（remilia）、芙兰朵露·斯卡雷特（flandre）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["remilia", "flandre"]` | — | count=2｜破口进水 −4%，抢修 +2%｜modifiers: leak_inflow_rate MULT -0.04；crew.repair_speed MULT 0.02 |
| `pair_remisaku` | 命运的指针 | 蕾米莉亚·斯卡雷特（remilia）、十六夜咲夜（sakuya）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["remilia", "sakuya"]` | — | count=2｜船体耐久损耗 −3%，抢修 +2%｜modifiers: hull_damage_taken_mult MULT -0.03；crew.repair_speed MULT 0.02 |
| `pair_sakuyoumu` | 银发的从者们 | 十六夜咲夜（sakuya）、魂魄妖梦（youmu）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["sakuya", "youmu"]` | — | count=2｜抢修 +3%，复电耗时 −3%｜modifiers: crew.repair_speed MULT 0.03；crew.reset_seconds MULT -0.03 |
| `pair_satorikoishi` | 古明地姐妹 | 古明地觉（satori）、古明地恋（koishi）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["satori", "koishi"]` | {"scope": "bottom"} | count=2｜底舱破口与涌浪进水 −3%｜modifiers: inflow MULT -0.03 |
| `pair_youreisen` | 刀与枪 | 魂魄妖梦（youmu）、铃仙·优昙华院·因幡（reisen）<br>成员数: 2 | `match_type=crew_pair`；`required_crew_ids=["youmu", "reisen"]` | — | count=2｜抢修 +3%，复电耗时 −4%｜modifiers: crew.repair_speed MULT 0.03；crew.reset_seconds MULT -0.04 |
| `tag_chireiden` | 地灵殿 | 古明地恋（koishi）、火焰猫燐（orin）、古明地觉（satori）、灵乌路空（utsuho）<br>成员数: 4 | `match_type=tag`；`tag=chireiden` | — | count=2｜船体耐久损耗 −4%，跳闸线 +2 个百分点｜modifiers: hull_damage_taken_mult MULT -0.04；power_trip_threshold_pct ADD 2<br>count=3｜船体耐久损耗 −6%，跳闸线 +4 个百分点｜modifiers: hull_damage_taken_mult MULT -0.06；power_trip_threshold_pct ADD 4<br>count=4｜船体耐久损耗 −9%，跳闸线 +6 个百分点｜modifiers: hull_damage_taken_mult MULT -0.09；power_trip_threshold_pct ADD 6 |
| `tag_eientei` | 永远亭 | 铃仙·优昙华院·因幡（reisen）、因幡帝（tewi）<br>成员数: 2 | `match_type=tag`；`tag=eientei` | — | count=2｜船体耐久损耗 −5%，复电耗时 −4%｜modifiers: hull_damage_taken_mult MULT -0.05；crew.reset_seconds MULT -0.04 |
| `tag_mansion_sisters` | 红地姊妹交流会 | 芙兰朵露·斯卡雷特（flandre）、古明地恋（koishi）、蕾米莉亚·斯卡雷特（remilia）、古明地觉（satori）<br>成员数: 4 | `match_type=tag`；`tag=mansion_sisters` | — | count=2｜跳闸线 +3 个百分点，复电耗时 −5%｜modifiers: power_trip_threshold_pct ADD 3；crew.reset_seconds MULT -0.05<br>count=4｜跳闸线 +5 个百分点，复电耗时 −8%｜modifiers: power_trip_threshold_pct ADD 5；crew.reset_seconds MULT -0.08 |
| `tag_outcast_abyss` | 异端与沉渊 | 芙兰朵露·斯卡雷特（flandre）、古明地恋（koishi）、村纱水蜜（murasa）、火焰猫燐（orin）、古明地觉（satori）、鬼人正邪（seija）、灵乌路空（utsuho）<br>成员数: 7 | `match_type=tag`；`tag=outcast_abyss` | {"scope": "bottom"} | count=2｜底舱进水 −5%｜modifiers: inflow MULT -0.05<br>count=3｜底舱进水 −8%｜modifiers: inflow MULT -0.08 |
| `tag_playable_cast` | 自机组 | 雾雨魔理沙（marisa）、博丽灵梦（reimu）、铃仙·优昙华院·因幡（reisen）、十六夜咲夜（sakuya）、东风谷早苗（sanae）、魂魄妖梦（youmu）<br>成员数: 6 | `match_type=tag`；`tag=playable_cast` | — | count=2｜抢修 +3%，移速 +2%｜modifiers: crew.repair_speed MULT 0.03；crew.move_speed MULT 0.02<br>count=3｜抢修 +5%，移速 +3%｜modifiers: crew.repair_speed MULT 0.05；crew.move_speed MULT 0.03<br>count=4｜抢修 +8%，移速 +5%｜modifiers: crew.repair_speed MULT 0.08；crew.move_speed MULT 0.05 |
| `tag_scarlet_library` | 红魔大图书馆 | 小恶魔（koakuma）、帕秋莉·诺蕾姬（patchouli）<br>成员数: 2 | `match_type=tag`；`tag=scarlet_library` | — | count=2｜建造废料消耗 −5%，复电耗时 −5%｜modifiers: scrap_cost_mult MULT -0.05；crew.reset_seconds MULT -0.05 |
| `tag_scarlet_mansion` | 红魔馆 | 芙兰朵露·斯卡雷特（flandre）、小恶魔（koakuma）、红美铃（meiling）、帕秋莉·诺蕾姬（patchouli）、蕾米莉亚·斯卡雷特（remilia）、十六夜咲夜（sakuya）<br>成员数: 6 | `match_type=tag`；`tag=scarlet_mansion` | — | count=2｜跳闸延时缓冲 +1.0s，日结算回收 +1 废料｜modifiers: power_trip_delay_seconds ADD 1.0；scrap_daily_bonus ADD 1<br>count=3｜跳闸延时缓冲 +2.0s，日结算回收 +2 废料｜modifiers: power_trip_delay_seconds ADD 2.0；scrap_daily_bonus ADD 2<br>count=4｜跳闸延时缓冲 +3.0s，日结算回收 +3 废料｜modifiers: power_trip_delay_seconds ADD 3.0；scrap_daily_bonus ADD 3 |
| `tag_scarlet_mist` | 东方红魔乡 | 琪露诺（cirno）、芙兰朵露·斯卡雷特（flandre）、小恶魔（koakuma）、雾雨魔理沙（marisa）、红美铃（meiling）、帕秋莉·诺蕾姬（patchouli）、博丽灵梦（reimu）、蕾米莉亚·斯卡雷特（remilia）、十六夜咲夜（sakuya）<br>成员数: 9 | `match_type=tag`；`tag=scarlet_mist` | {"night_only": true} | count=2｜夜间抢修 +3%，移速 +2%｜modifiers: crew.repair_speed MULT 0.03；crew.move_speed MULT 0.02<br>count=3｜夜间抢修 +5%，移速 +3%｜modifiers: crew.repair_speed MULT 0.05；crew.move_speed MULT 0.03 |
| `tag_shrine_miko` | 巫女组 | 博丽灵梦（reimu）、东风谷早苗（sanae）<br>成员数: 2 | `match_type=tag`；`tag=shrine_miko` | — | count=2｜破口进水 −5%，黎明排水 +3 个百分点｜modifiers: leak_inflow_rate MULT -0.05；dawn_drain_ratio ADD 0.03 |
| `tag_three_witches` | 三魔女 | 爱丽丝·玛格特罗伊德（alice）、雾雨魔理沙（marisa）、帕秋莉·诺蕾姬（patchouli）<br>成员数: 3 | `match_type=tag`；`tag=three_witches` | — | count=2｜废料获取 +5%，雷暴跳闸率 −10%｜modifiers: scrap_gain_mult MULT 0.05；power_surge_trip_chance ADD -0.1<br>count=3｜废料获取 +9%，雷暴跳闸率 −18%｜modifiers: scrap_gain_mult MULT 0.09；power_surge_trip_chance ADD -0.18 |
| `tag_water_affinity` | 水与冰之灵 | 琪露诺（cirno）、村纱水蜜（murasa）、河城荷取（nitori）<br>成员数: 3 | `match_type=tag`；`tag=water_affinity` | — | count=2｜泵效、舀水效率 +5%｜modifiers: pump_efficiency MULT 0.05；crew.bail_speed MULT 0.05<br>count=3｜泵效、舀水效率 +8%｜modifiers: pump_efficiency MULT 0.08；crew.bail_speed MULT 0.08 |
| `tag_youkai_mountain` | 妖怪之山 | 河城荷取（nitori）、东风谷早苗（sanae）<br>成员数: 2 | `match_type=tag`；`tag=youkai_mountain` | {"scope": "outer"} | count=2｜外缘舱浪压进水 −4%｜modifiers: inflow MULT -0.04 |

## 4. 设施定义总表（39 项）

装配口径（镜像 `entities/blocks/block_catalog.gd` 与 `scenes/m2_sandbox.gd`）：
1. `data/blocks_data.json#blocks`（3 项；应用 `data/m2_config.json#blocks` 的显示名/槽位层/原子词条等覆盖）；
2. `data/m2_config.json#blocks_extra`；
3. `data/blocks_data.json#milestone_blocks` + `data/blocks/general/*.json` + `data/blocks/signature/*.json`（由 `BlockCatalog.furniture_data()` 经 `CardLoader` 按相对路径字典序扫描；general 全部收录并置 `build_tab=special`，signature 仅收录声明归属船员的卡并置 `build_tab=special`）。

- 来源分布：blocks=3；blocks_extra=3；milestone=5；general=7；signature=21。
- 结构接缝卡带 `data/blocks/edges/*.json`（3 张：`deck_floor_h` / `platform_h` / `thin_bulkhead_v`）不是家具设施，未计入本表，由 `BlockCatalog.load_edges()` 单独加载。
- 建造费用：优先取卡带 `cost`；未声明时回退 `m2_config.build.furniture[id]`（表内标注来源）；`max_per_ship` 未声明而存在 `max_count` 时按 `BuildController.register_block_meta` 口径并列显示。
- 核心规则/标签列：列出有效机制字段（未声明的 `weight_class`/`speed_multiplier`/`slot_layer` 按 `BlockDefinition` 默认标注）、`traits`、门槛/锁定字段、`passive_modifiers` 精确值、`description`/`note`、其余非视觉字段与来源；纯视觉/风味字段（`color`、`motif`、`art_key`、`state_art`、`outline_glow`、`art_width_ratio`、`art_contrast`、`unlock_quote`）不在此列重复。

| id | 中文名 | 尺寸 | 建造费用 | max_per_ship | 供电增减与范围 | 核心规则/标签 |
| --- | --- | --- | --- | --- | --- | --- |
| `crate_1x1` | 防撞箱 | 1×1 | 废料 2（m2_config.build.furniture 回退） | —（未声明 max_per_ship / max_count） | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer="floor_solid"<br>traits(标签): ["solid_body", "window_buffer"]<br>规则: hide_from_build_bar=true<br>被动(passive_modifiers): 无（未声明）<br>备注(note): 防撞箱：摆在过道上不再堵死寻路，仍可抵消邻格破窗灌水。<br>来源: blocks_data.json#blocks+m2_config.blocks 覆盖 |
| `mat_2x1` | 吸水垫 | 2×1 | 废料 3（m2_config.build.furniture 回退） | —（未声明 max_per_ship / max_count） | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=0.5, slot_layer="floor_mat"<br>traits(标签): ["flood_walkway", "passive_sponge"]<br>规则: 无额外门槛/锁定字段<br>被动(passive_modifiers): 无（未声明）<br>说明(description): 踩上减速 ×0.5 · 防滑：免疫涉水减速、深水打滑与遇水恐惧减速（不挡水、不吸水）<br>备注(note): 黏糊糊的甲板垫：能走，就是走得慢。<br>其他字段: required_hull_tier=1<br>来源: blocks_data.json#blocks+m2_config.blocks 覆盖 |
| `bulkhead_2x2` | 水密壁 | 2×2 | 废料 5（m2_config.build.furniture 回退） | —（未声明 max_per_ship / max_count） | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=false, blocks_water=true, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=0.0, slot_layer="floor_solid"<br>traits(标签): ["solid_body", "water_barrier"]<br>规则: hide_from_build_bar=true<br>被动(passive_modifiers): 无（未声明）<br>备注(note): 临时舱壁：占四格，专治各种乱放。<br>来源: blocks_data.json#blocks+m2_config.blocks 覆盖 |
| `wall_gear_1x1` | 墙挂件 | 1×1 | 废料 2（m2_config.build.furniture 回退） | —（未声明 max_per_ship / max_count） | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer="wall_mount"<br>traits(标签): ["wall_mounted"]<br>规则: hide_from_build_bar=true<br>被动(passive_modifiers): 无（未声明）<br>备注(note): 背景墙挂件：与地面铺设同格共存，不挡路。<br>来源: m2_config.json#blocks_extra |
| `pump_1x1` | 抽水泵 | 1×1 | 废料 15（m2_config.build.furniture 回退） | —（未声明 max_per_ship / max_count） | 耗电 -1（power_draw 未声明，按 BlockDefinition 默认 1） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0, slot_layer="floor_solid"<br>traits(标签): ["powered_pump"]<br>规则: 无额外门槛/锁定字段<br>被动(passive_modifiers): 无（未声明）<br>备注(note): 需电源覆盖，短路时在泵旁按住 E 复位。<br>其他字段: required_hull_tier=1<br>来源: m2_config.json#blocks_extra |
| `donation_box_1x1` | 基础配电箱<br>短名: 配电箱 | 1×1 | 废料 12（卡带 cost） | —（未声明 max_per_ship / max_count） | 供电 +2（电源；范围：左右 3 格、上下 1 层；power_trip_threshold_bonus_pct=0.0） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0, slot_layer="floor_solid"<br>traits(标签): ["main_breaker"]<br>规则: 无额外门槛/锁定字段<br>被动(passive_modifiers): 无（未声明）<br>备注(note): 左右 3 格，上下 1 层，带 2 台设备。跳闸时按住 E 合闸。<br>其他字段: required_hull_tier=1<br>来源: m2_config.json#blocks_extra |
| `shrine_bell_1x1` | 镇浪风铃<br>短名: 风铃 | 1×1 | 废料 12（卡带 cost）；奉纳玉 2 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_flag="", build_tab="special"<br>被动(passive_modifiers): pump_efficiency MULT 0.10{scope="ship", target="flood"}<br>说明(description): 全船抽水泵效率 +10%（每船限 1 座）<br>备注(note): 神社供奉的镇浪风铃：全船抽水泵效率 +10%，每船限造 1 座。<br>来源: blocks_data.json#milestone_blocks |
| `seawater_filter_1x1` | 魔改海水过滤器<br>短名: 滤水器 | 1×1 | 废料 10（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="nitori", required_flag="", build_tab="special"<br>被动(passive_modifiers): power_trip_threshold_pct ADD 20.0{scope="compartment", target="flood"}<br>说明(description): 所在分舱跳闸阈值 +20%（需荷取在船，每船限 1 座）<br>备注(note): 荷取魔改的海水过滤机组：所在分舱供电耐受 +20% 跳闸阈值，且不占抽水泵配额。<br>来源: blocks_data.json#milestone_blocks |
| `big_fat_fish_pot_1x1` | 大肥鱼的铁盆算力锅<br>短名: 算力锅 | 1×1 | 废料 8（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_flag="unlocked_big_fat_fish_pot", build_tab="special"<br>被动(passive_modifiers): pump_efficiency MULT 0.25{scope="ship", target="flood"}；power_trip_threshold_pct ADD 15.0{scope="ship", target="flood"}<br>说明(description): 全船泵效 +25% · 全船跳闸阈值 +15%（需奇遇解锁，限 1 座）<br>备注(note): 开源机制怪留下的神奇铁盆算力锅：全船抽水与供电耐受大幅提升。<br>来源: blocks_data.json#milestone_blocks |
| `emergency_capacitor_1x1` | 应急蓄电柜<br>短名: 蓄电柜 | 1×1 | 废料 18（卡带 cost）；奉纳玉 0 | 2 | 供电 +3（电源；范围：左右 2 格、上下 1 层；power_trip_threshold_bonus_pct=12.0） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_flag="", build_tab="special"<br>被动(passive_modifiers): 无（未声明）<br>说明(description): 左右 2 格，上下 1 层，带 3 台，本机跳闸阈值 +12%（限 2 座）<br>备注(note): 紧凑型防水电源，跳闸时按住 E 合闸。<br>其他字段: required_hull_tier=1<br>来源: blocks_data.json#milestone_blocks |
| `palanquin_anchor_2x1` | 圣辇船镇流锚<br>短名: 镇流锚 | 2×1 | 废料 16（卡带 cost）；奉纳玉 2 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="murasa", required_flag="", build_tab="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.15{scope="ship", target="flood"}<br>说明(description): 全船破洞进水速率 -15%（需村纱在船，限 1 座）<br>备注(note): 沉甸甸的圣辇船镇流铁锚：稳住船身并降低全船破洞进水速率 -15%。<br>来源: blocks_data.json#milestone_blocks |
| `art_frame_2x1` | 装饰画框<br>短名: 画框 | 2×1 | 废料 4（卡带 cost） | 3 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）, placement_zone=["indoor"], weight=1, allows_platform_pass=true<br>traits(标签): ["art_frame", "no_ladder_overlap", "no_floor_support_required", "no_furniture_overlap"]<br>规则: build_tab="special"<br>被动(passive_modifiers): []<br>说明(description): 室内 · 轻型可挂载收藏画作（挂载后生效词条，不阻挡通行）<br>其他字段: required_hull_tier=1<br>来源: data/blocks/general/art_frame_2x1.json |
| `gap_portal_1x1` | 隙间短距传送门<br>短名: 隙间传送门 | 1×1 | 废料 22（卡带 cost）；奉纳玉 0 | 2（max_count=2，max_per_ship 未声明） | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0（BlockDefinition 默认）, slot_layer=floor_solid（BlockDefinition 默认）, wall_mounted=true, weight=1, full_cell_art=true<br>traits(标签): []<br>规则: portal_link={"enabled": true, "group": "short_gap", "cooldown_sec": 1.2, "path_cost_cells": 1.0}, build_tab="special"<br>被动(passive_modifiers): 无（未声明）<br>说明(description): 墙挂 · 需成对建造 2 座以连通。可跨舱跨层，船长按 G 穿越，同伴自动择路。<br>来源: data/blocks/general/gap_portal_1x1.json |
| `kappa_twin_turbopump_2x1` | 河童双联涡轮泵<br>短名: 双联泵 | 2×1 | 废料 36（卡带 cost） | —（未声明 max_per_ship / max_count） | 耗电 -2（power_draw=2）；pump_rate_mult=2.0 | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）, weight=9<br>traits(标签): ["powered_pump"]<br>规则: build_tab="special"<br>被动(passive_modifiers): 无（未声明）<br>说明(description): 平整双格 · 排水 ×2.0 · 用电 2<br>其他字段: required_hull_tier=2<br>来源: data/blocks/general/kappa_twin_turbopump_2x1.json |
| `keel_pillar_1x2` | 雕花龙骨柱<br>短名: 龙骨柱 | 1×2 | 废料 16（卡带 cost） | —（未声明 max_per_ship / max_count） | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）, weight=3, structural_support=3, span_stress_reduction=0.12, occludes_porthole=true, structure_back=true<br>traits(标签): []<br>规则: build_tab="special"<br>被动(passive_modifiers): 无（未声明）<br>说明(description): 单层满高 · 外缘浪压 −0.12 · 结构支撑 +3<br>来源: data/blocks/general/keel_pillar_1x2.json |
| `lightning_vane_mast_1x1` | 避雷风向桅<br>短名: 风向桅 | 1×1 | 废料 14（卡带 cost） | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）, placement_zone=["roof", "cantilever"], weight=2, open_sky_only=true<br>traits(标签): []<br>规则: build_tab="special"<br>被动(passive_modifiers): power_trip_threshold_pct ADD 12{scope="ship", target="flood"}<br>说明(description): 露天 · 全船跳闸阈值 +12 个百分点<br>其他字段: required_hull_tier=2<br>来源: data/blocks/general/lightning_vane_mast_1x1.json |
| `outrigger_pontoon_1x1` | 外挂防浪浮筒<br>短名: 防浪浮筒 | 1×1 | 废料 12（卡带 cost） | 2 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）, placement_zone=["external_mount"], weight=1, buoyancy_bonus=14, span_stress_reduction=0.08<br>traits(标签): []<br>规则: build_tab="special"<br>被动(passive_modifiers): 无（未声明）<br>说明(description): 两侧外缘 · 浮力 +14 · 浪压 −0.08<br>其他字段: required_hull_tier=2<br>来源: data/blocks/general/outrigger_pontoon_1x1.json |
| `remote_power_interlock_1x1` | 远程配电联锁盘<br>短名: 联锁盘 | 1×1 | 废料 18（卡带 cost） | 2（max_count=2，max_per_ship 未声明） | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0（BlockDefinition 默认）, slot_layer=floor_solid（BlockDefinition 默认）, wall_mounted=true, weight=1<br>traits(标签): []<br>规则: interlock_reset_scope="ship", build_tab="special"<br>被动(passive_modifiers): 无（未声明）<br>说明(description): 墙挂 · 在盘前或故障电源处合闸，全船同步复电。可与地面设备同格。<br>其他字段: required_hull_tier=2<br>来源: data/blocks/general/remote_power_interlock_1x1.json |
| `alice_doll_rack_1x2` | 七色傀儡工坊架<br>短名: 工坊架 | 1×2 | 废料 14（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="alice", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): repair_seconds MULT -0.2{scope="floor", floor_radius=0, target="hazard"}；leak_inflow_rate MULT -0.15{scope="floor", floor_radius=0, target="flood"}；pump_efficiency MULT 0.1{scope="floor", floor_radius=0, target="flood", condition={"type": "same_floor_trait_count_gte", "trait": "powered_pump", "min": 2}}；scrap_cost_mult MULT -0.15{scope="ship", target="flood"}<br>说明(description): 所在楼层修补耗时 -20% · 破洞进水 -15% · 同层至少装有 2 台抽水泵时泵效 +10%（同层两个分舱各建 1 台，抽水时需通电） · 全船建造废料消耗 -15%（需爱丽丝在船，每船限 1 座）<br>备注(note): 爱丽丝的七色傀儡工坊架：暖胡桃木三层开放式高柜，顶层站着两只金发蓝瞳迷你木偶（一穿粉红结蓝裙、一穿暖红裙配米黄围裙），中层横杆串着红蓝暖金墨绿四色线卷与一枚黄铜小滑轮，垂下几根浅金细丝线，底层是两只带黄铜锁扣的暗红木抽屉与斜靠的黑色皮面锁扣魔导书，底部宽厚木底座水平贴地。1×2 瘦高造型，每船限造 1 座。<br>来源: data/blocks/signature/alice_doll_rack_1x2.json |
| `cirno_fumo_icemaker_2x4` | BAKA 制冷器（跨层 Fumo 制冷机组）<br>name: BAKA 制冷器；短名: 制冷器 | 2×4 | 废料 24（卡带 cost）；奉纳玉 2 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=0, slot_layer=floor_solid（BlockDefinition 默认）, span_decks=true, deck_span=2<br>traits(标签): []<br>规则: required_crew_onboard="cirno", required_flag="", exclusive_group="ice_core_specialty", exclusive_lock_mode="permanent_run", build_tab="special", category="special"<br>被动(passive_modifiers): pump_efficiency MULT 0.15{scope="ship", target="flood"}；power_trip_threshold_pct ADD 15{scope="compartment", target="flood"}<br>说明(description): 全船抽水效率 +15% · 所在分舱跳闸阈值 +15 个百分点（需琪露诺在船，每船限 1 座）<br>来源: data/blocks/signature/cirno_fumo_icemaker_2x4.json |
| `flandre_crystal_cabinet_2x2` | 红魔地下室彩晶大壁柜<br>短名: 彩晶大壁柜 | 2×2 | 废料 16（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="flandre", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): repair_seconds ADD -0.35{scope="compartment", target="hazard"}；leak_inflow_rate MULT -0.12{scope="compartment", target="flood"}<br>说明(description): 所在分舱修补耗时 -0.35s · 破洞进水 -12%（需芙兰朵露在船，每船限 1 座）<br>备注(note): 红魔地下室彩晶大壁柜：单舱暖桧木大立柜，深绯红丝绒满铺背板、绯红镶金门板配金色心形拉手，顶梁垂着七彩菱形水晶吊灯，中层摆着莱瓦汀黑杖、白瓷红茶具与一只打了补丁的泰迪熊。为芙兰朵露专门腾出的 2×2 大舱位——占地方，但抢修与堵漏都极给力，不占抽水泵配额，每船限造 1 座。<br>来源: data/blocks/signature/flandre_crystal_cabinet_2x2.json |
| `frost_freezer_1x1` | 凝霜冰柜<br>短名: 冰柜 | 1×1 | 废料 7（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="cirno", required_flag="", exclusive_group="ice_core_specialty", exclusive_lock_mode="permanent_run", deprecated=true, hide_from_build_bar=true, build_tab="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.25{scope="compartment", target="flood"}；pump_efficiency MULT -0.15{scope="compartment", target="flood"}<br>说明(description): 所在分舱进水 -25% · 泵效 -15%（需琪露诺在船，限 1 座）<br>备注(note): 冒着寒气的笨蛋冰柜：冻住破洞减缓进水，但也会冻僵同舱水泵。<br>来源: data/blocks/signature/frost_freezer_1x1.json |
| `koakuma_book_trolley_2x1` | 魔馆快跑滚轮书车<br>短名: 滚轮书车 | 2×1 | 废料 14（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="koakuma", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): move_speed MULT 0.1{scope="floor", floor_radius=0, target="crew"}；repair_seconds MULT -0.15{scope="floor", floor_radius=0, target="hazard"}；reset_seconds MULT -0.15{scope="floor", floor_radius=0, target="crew"}；scrap_cost_mult MULT -0.12{scope="ship", target="flood"}；scrap_daily_bonus ADD 6{scope="ship", target="flood"}<br>说明(description): 所在楼层移速 +10% · 修补耗时 -15% · 复电耗时 -15% · 全船建造废料消耗 -12% · 日结算额外回收 +6 废料（需小恶魔在船，每船限 1 座）<br>备注(note): 小恶魔的魔馆快跑滚轮书车：暖胡桃木双层滚轮推车，左侧手柄挂一枚暗黑蝙蝠翼黄铜饰牌，上层台面码着两摞朱红缎带交叉捆绑的古旧厚书与一盏暖黄玻璃小油灯、一只插暗红羽毛笔的陶瓷墨水瓶，下层隔板塞着草绳捆好的旧海图卷轴与一把双级木踏凳，两枚包黄铜箍的小木轮正圆平齐贴地。2×1 横向舱位，每船限造 1 座。<br>来源: data/blocks/signature/koakuma_book_trolley_2x1.json |
| `koishi_rose_hatstand_1x1` | 地底蔷薇帽架柜<br>短名: 帽架柜 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="koishi", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.15{scope="compartment", target="flood"}；repair_seconds ADD -0.20{scope="compartment", target="hazard"}<br>说明(description): 所在分舱破洞进水 -15% · 修补耗时 -0.20s（需古明地恋在船，每船限 1 座）<br>备注(note): 地底蔷薇帽架柜：暖桧木柜身衬墨绿与浅粉蔷薇织布，下层抽屉亮黄镶边配紫心拉手，上层稳稳架着黑黄蝴蝶结的「帽子先生」，台面还摆着复古黑电话与紧闭的恋之瞳摆件。古明地恋把帽子和电话都收进了这个柜子——所在分舱进水更慢、修得更快，不占抽水泵配额，每船限造 1 座。<br>来源: data/blocks/signature/koishi_rose_hatstand_1x1.json |
| `marisa_broom_rack_1x1` | 八卦炉扫帚整备架<br>短名: 整备架 | 1×1 | 废料 14（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="marisa", required_flag="", limit_group="marisa_broom_rack", deprecated=true, hide_from_build_bar=true, build_tab="special", category="special"<br>被动(passive_modifiers): repair_seconds ADD -0.5{scope="compartment", target="hazard"}；move_speed MULT 0.10{scope="compartment", target="crew"}<br>说明(description): 所在分舱抢修时间 -0.5 秒（约 -17%）· 同舱移动 +10%。需魔理沙在船，每船限 1 座<br>备注(note): 魔理沙的扫帚整备架：八卦炉、鞋钉篮与绑着星符的旧扫帚挤在架上，顺带把她的抢修手速拉满。<br>来源: data/blocks/signature/marisa_broom_rack_1x1.json |
| `marisa_broom_rack_1x2` | 八卦炉扫帚整备架<br>短名: 整备架 | 1×2 | 废料 14（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="marisa", required_flag="", limit_group="marisa_broom_rack", build_tab="special", category="special"<br>被动(passive_modifiers): repair_seconds ADD -0.5{scope="compartment", target="hazard"}；move_speed MULT 0.1{scope="compartment", target="crew"}<br>说明(description): 所在分舱抢修时间 -0.5 秒（约 -17%）· 同舱移动 +10%。需魔理沙在船，每船限 1 座<br>来源: data/blocks/signature/marisa_broom_rack_1x2.json |
| `meiling_gate_bench_2x1` | 红魔门番镇浪练功台<br>短名: 镇浪练功台 | 2×1 | 废料 14（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="meiling", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.2{scope="compartment", target="flood"}；repair_seconds MULT -0.15{scope="floor", floor_radius=0, target="hazard"}；hull_damage_taken_mult MULT -0.18{scope="ship", target="flood"}；hull_daily_first_damage_mult OVERRIDE 0.5{scope="ship", target="flood", priority=100}<br>说明(description): 所在分舱破洞进水 -20% · 所在楼层修补耗时 -15% · 全船船体受损 -18% · 每日首次受击伤害减半（需红美铃在船，每船限 1 座）<br>备注(note): 红美铃的红魔门番镇浪练功台：整条暖灰青砖厚石座连成一体水平贴地，左侧立着缠麻绳的深绿漆金边圆木练功桩与米黄打靶软垫，中间朱红暖木低鼓架上架着一只绑红绸的青铜镇浪鼓（鼓面绘金边深绿五角星徽与太极盘龙纹）与练功石锁，右侧摆两只深绿瓷水缸与折叠蒲团。2×1 低矮稳固，不挡舱内走动，每船限造 1 座。<br>来源: data/blocks/signature/meiling_gate_bench_2x1.json |
| `orin_cat_cart_2x1` | 阿燐的猫车<br>短名: 猫车 | 2×1 | 废料 14（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="orin", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): pump_efficiency MULT 0.15{scope="compartment", target="flood"}；repair_seconds ADD -0.25{scope="compartment", target="hazard"}<br>说明(description): 所在分舱排水效率 +15% · 修补耗时 -0.25s（需火焰猫燐在船，每船限 1 座）<br>备注(note): 阿燐的猫车：暖桧木手推车，翠绿藤蔓垫布上五花大绑着红麻绳草席卷，钴蓝鬼火飘在车沿，扶手末端挂着绯红大蝴蝶结与小铜铃，炭黑铁箍独轮结实耐用。为她专门腾出的 2×1 横向舱位——推着装满货的猫车来回跑，排水又快、修补又顺手，不占抽水泵配额，每船限造 1 座。<br>来源: data/blocks/signature/orin_cat_cart_2x1.json |
| `patchouli_grimoire_altar_2x2` | 七曜避水魔导书阁<br>短名: 魔导书阁 | 2×2 | 废料 18（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="patchouli", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.18{scope="floor", floor_radius=0, target="flood"}；power_trip_threshold_pct ADD 15{scope="floor", floor_radius=0, target="flood"}；power_range_x_bonus ADD 1{scope="floor", floor_radius=0, target="flood"}；power_surge_trip_chance ADD -0.2{scope="ship", target="flood"}<br>说明(description): 所在楼层破洞进水 -18% · 跳闸阈值 +15 个百分点 · 供电横扩 +1 · 全船雷暴浪涌跳闸概率 -20%（需帕秋莉在船，每船限 1 座）<br>备注(note): 帕秋莉的七曜避水魔导书阁：带黄铜包角的暖栗木与暗紫饰边双层拱形大书柜，格架上密密麻麻竖着粉紫、靛青、朱红、赭黄、墨绿的低饱和皮面厚魔导书（书脊只有星月几何纹样）；正中拱形壁龛里由黄铜三叉底托稳稳托着一具手绘浑天仪与金色新月饰环，环上对称嵌七颗火水木金土日月圆珠；柜顶缀一枚粉紫荷叶边红蓝丝带蝴蝶结，底部暗紫饰边底座水平贴地。2×2 大舱位，每船限造 1 座。<br>来源: data/blocks/signature/patchouli_grimoire_altar_2x2.json |
| `reimu_yinyang_altar_1x1` | 博丽阴阳玉座<br>短名: 阴阳玉座 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="reimu", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.10{scope="compartment", target="flood"}<br>说明(description): 所在分舱破洞进水速率 -10%（同舱堵漏，与应急蓄电柜 / 镇浪风铃错位）。需博丽灵梦在船，每船限 1 座<br>备注(note): 供奉红白阴阳玉的小神龛：注连绳镇住舱内水气，阴阳玉替这一舱挡住破洞渗水。<br>来源: data/blocks/signature/reimu_yinyang_altar_1x1.json |
| `reisen_medicine_cabinet_1x1` | 永远亭药香柜<br>短名: 药香柜 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="reisen", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.12{scope="compartment", target="flood"}；power_trip_threshold_pct ADD 12.0{scope="compartment", target="flood"}<br>说明(description): 所在分舱破洞进水 -12% · 跳闸阈值 +12%（需铃仙在船，每船限 1 座）<br>备注(note): 永远亭的百子药香柜：暖桧木柜身衬深青绿织锦与珊瑚粉桌巾，红瓶与弯月徽饰一应俱全。铃仙以波长把所在分舱的水压与电路一起安抚，破洞进水更慢、也更不容易跳闸，不占抽水泵配额，每船限造 1 座。<br>来源: data/blocks/signature/reisen_medicine_cabinet_1x1.json |
| `remilia_parasol_stand_1x1` | 红魔防潮阳伞座<br>短名: 阳伞座 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="remilia", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): repair_seconds ADD -0.75{scope="compartment", target="hazard"}<br>说明(description): 所在分舱抢修时间 -0.75 秒（约 -25%）。需蕾米莉亚在船，每船限 1 座<br>备注(note): 蕾米莉亚的防潮阳伞座：绯红伞面与蝙蝠纹篷布挡住咸湿海风，泡着水的双手也能稳住活。<br>来源: data/blocks/signature/remilia_parasol_stand_1x1.json |
| `sakuya_chrono_clock_1x2` | 银时停摆钟柜<br>短名: 停摆钟柜 | 1×2 | 废料 14（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="sakuya", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): pump_efficiency MULT 0.12{scope="floor", floor_radius=0, target="flood"}；reset_seconds MULT -0.3{scope="ship", target="crew"}；power_trip_delay_seconds ADD 4.0{scope="floor", floor_radius=0, target="flood"}；power_auto_reset_per_day ADD 1{scope="ship", target="flood"}<br>说明(description): 所在楼层排水效率 +12% · 全船复电耗时 -30% · 所在楼层跳闸延时缓冲 +4 秒 · 全船每日自动复位 +1 次（需十六夜咲夜在船，每船限 1 座）<br>备注(note): 十六夜咲夜的银时停摆钟柜：修长的深蓝漆胡桃木立式老爷钟，圆拱冠帽正中缀一簇翠绿丝带蝴蝶结，暖米黄钟盘只有极简墨点与两根黑指针，窄框玻璃门内悬着一枚银色怀表形大摆锤，柜身两侧对称挂着两把小巧银刀，底部宽厚木底座水平贴地。1×2 瘦高造型不占横向舱位，每船限造 1 座。<br>来源: data/blocks/signature/sakuya_chrono_clock_1x2.json |
| `sanae_moriya_shrine_1x1` | 守矢风祝祈雨龛<br>短名: 祈雨龛 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="sanae", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): power_trip_threshold_pct ADD 15.0{scope="compartment", target="flood"}<br>说明(description): 所在分舱跳闸阈值 +15%（需东风谷早苗在船，每船限 1 座）<br>备注(note): 守矢神社的祈雨小神龛：注连绳与纸垂镇住舱内水气，风祝的加护让这一舱更耐深水短路；不占抽水泵配额。<br>来源: data/blocks/signature/sanae_moriya_shrine_1x1.json |
| `satori_third_eye_desk_1x1` | 地灵殿读心观象仪 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="heavy", speed_multiplier=1.0（BlockDefinition 默认）, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="satori", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): power_trip_threshold_pct ADD 10.0{scope="compartment", target="flood"}<br>说明(description): 所在分舱跳闸阈值 +10%（需古明地觉在船，每船限 1 座）<br>来源: data/blocks/signature/satori_third_eye_desk_1x1.json |
| `seija_cheat_chest_1x1` | 天邪鬼反则道具柜<br>短名: 反则柜 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="seija", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): leak_inflow_rate MULT -0.15{scope="compartment", target="flood"}；repair_seconds ADD -0.25{scope="compartment", target="hazard"}<br>说明(description): 所在分舱破洞进水 -15% · 修补耗时 -0.25s（需鬼人正邪在船，每船限 1 座）<br>备注(note): 反着装的道具柜：暖桧木柜身衬红黑箭头闪避布，深蓝黑抽屉配蓝紫拉手。鬼人正邪把船舱的规矩也一并翻转了——所在分舱进水更慢、修得更快，不占抽水泵配额，每船限造 1 座。<br>来源: data/blocks/signature/seija_cheat_chest_1x1.json |
| `tewi_lucky_chest_1x1` | 强运胡萝卜招福匣<br>短名: 招福匣 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="tewi", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): scrap_gain_mult MULT 0.15{scope="ship", target="flood"}；hull_damage_evade_chance ADD 0.2{scope="ship", target="flood"}；hull_damage_evade_scrap_bonus ADD 6{scope="ship", target="flood"}<br>说明(description): 全船废料获取 +15% · 船体受损 20% 概率闪避并回收 6 废料（需因幡帝在船，每船限 1 座）<br>备注(note): 因幡帝的强运胡萝卜招福匣：朱粉漆拼原木机关百宝箱，箱身嵌黄铜小锁扣与一枚橘红胡萝卜木徽，箱盖微掀，内部冒出一串黄铜古钱、两枚亮橘红胡萝卜挂饰与一对暖米白木雕小兔耳朵弹簧玩偶，箱底两块平底木脚水平贴地。1×1 小巧不占舱位，每船限造 1 座。<br>来源: data/blocks/signature/tewi_lucky_chest_1x1.json |
| `utsuho_solar_furnace_2x2` | 微型太阳核聚变焙炉<br>短名: 太阳焙炉 | 2×2 | 废料 20（卡带 cost）；奉纳玉 2 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class=heavy（BlockDefinition 默认）, speed_multiplier=1, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="utsuho", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): dawn_drain_ratio MULT 0.25{scope="ship", target="flood"}；power_capacity_bonus ADD 1{scope="floor", floor_radius=1, target="flood"}；power_range_x_bonus ADD 1{scope="floor", floor_radius=1, target="flood"}；power_trip_delay_seconds ADD 4.0{scope="floor", floor_radius=0, target="flood"}；hull_damage_taken_mult MULT 0.05{scope="ship", target="flood"}<br>说明(description): 全船黎明排水比 +25%（0.60→0.75）· 上下相邻楼层供电容量与供电横扩各 +1 · 所在楼层跳闸延时缓冲 +4 秒 · 全船船体所受损伤 +5%（需灵乌路空在船，每船限 1 座）<br>备注(note): 灵乌路空的微型太阳核聚变焙炉：厚重灰白混凝土防爆方座水平贴地，黄铜铸铁炉身正中嵌圆形厚铁栅炉窗，窗内封着一团暖金朱红的太阳黑子涡纹小太阳；两侧对称插着六棱黄铜制御棒与铜管，正面铆一颗深红八咫乌之眼圆纹章，炉顶两根铆接弯烟囱配暗绿铜压力表。为她专门腾出的 2×2 大舱位——炉温蒸水，积水自己跑得快，每船限造 1 座。<br>来源: data/blocks/signature/utsuho_solar_furnace_2x2.json |
| `youmu_sword_rack_1x1` | 白玉楼樱木刀架<br>短名: 刀架 | 1×1 | 废料 12（卡带 cost）；奉纳玉 1 | 1 | 无供电/耗电能力（未声明 is_power_source / consumes_power） | 机制: passable=true, blocks_water=false, weight_class="light", speed_multiplier=1.0, slot_layer=floor_solid（BlockDefinition 默认）<br>traits(标签): []<br>规则: required_crew_onboard="youmu", required_flag="", build_tab="special", category="special"<br>被动(passive_modifiers): repair_seconds ADD -0.5{scope="compartment", target="hazard"}<br>说明(description): 所在分舱修补耗时 -0.5s（需魂魄妖梦在船，每船限 1 座）<br>备注(note): 白玉楼庭师的樱木刀架：暖桧木架身衬深青绿织锦，磨刀石与庭师剪一应俱全。妖梦把全船抢修工具磨得极利，所在分舱修补更快，不占抽水泵配额，每船限造 1 座。<br>来源: data/blocks/signature/youmu_sword_rack_1x1.json |

## 5. 名作图鉴数量统计

数据源：`data/artworks/artwork_cards.json`（version=`1`，reveal_sfx=`artwork_reveal`）；资产清单 `assets/artworks/artworks_manifest.json`；图像目录 `assets/artworks/*.webp`。

| 指标 | 数值 |
| --- | --- |
| 图鉴卡带总数（cards） | 133 |
| 启用中（enabled=true） | 133 |
| 已停用（enabled=false） | 0 |
| 基础名作（无 variant_of） | 131 |
| 隐藏彩蛋差分（有 variant_of） | 2 |
| `assets/artworks/*.webp` 文件数 | 133 |
| `assets/artworks/artworks_manifest.json` 条目数 | 133 |
| 卡带引用图像存在性 | 全部存在 |
| 卡带 image 集合 vs 资产清单 target_res_path | 一致 |

| category | 卡带数量 | enabled 数量 | artworks_manifest 数量 |
| --- | --- | --- | --- |
| `classical_art` | 52 | 52 | 52 |
| `film_tv` | 48 | 48 | 48 |
| `video_game` | 33 | 33 | 33 |

| 差分 id | 标题 | 基础卡 id | variant_chance | category | 状态 |
| --- | --- | --- | --- | --- | --- |
| `art_the_son_of_man_alt` | 人之子 | `art_the_son_of_man` | 0.01 | `classical_art` | 启用 |
| `art_the_shining_axe` | 闪芙 | `art_the_shining_laevateinn` | 0.1 | `film_tv` | 启用 |

## 6. 核心模块职责速查

说明：职责取自源文件顶部 `##` 文件级注释（超长截取至句界，约 <=180 字）；
入口函数按各文件顶层公开函数（`func`/`static func`，不含 `_` 私有及内部类方法）提取，优先 `load/setup/validate/build/apply/tick/rebuild/register/refresh/...` 等入口，最多列 8 个，`(+N)` 表示其余未列公开函数数量。每个文件一行。

### 6.1 `core/`

- `core/art_gallery_store.gd` — `ArtGalleryStore` — 跨存档永久收藏图鉴：user://art_gallery.json，测试可注入隔离路径。 写盘顺序：.tmp 写入并回读校验 → 有效旧档转存 .bak → 替换正式文件。 读取降级顺序：正式文件 → .bak → 完整 .tmp → 空集合。 — 入口: load_store, save_store, evaluate_completion_reward, consume_pending_completion_rewards, get_path, is_unlocked, get_unlocked_ids, is_dirty（+5 个其余公开函数未列）
- `core/artwork_card_registry.gd` — `ArtworkCardRegistry` — 收藏画作数据卡带注册表：只做数据校验与查询，不加载高清纹理、不写死任何画作 ID。 — 入口: load_from_file, load_from_data, get_card_count, has_card, get_card, is_enabled, is_category, get_all_ids（+10 个其余公开函数未列）
- `core/artwork_curation_rules.gd` — `ArtworkCurationRules` — 名作策展主题纯静态/纯数据规则模块：全表校验后一次性发布，零场景依赖、零数值修饰器。 — 入口: load_from_file, load_from_data, compute_theme_counts, validate_schema, is_loaded_valid, is_enabled, get_validation_errors, get_themes（+12 个其余公开函数未列）
- `core/artwork_modifier_bridge.gd` — `ArtworkModifierBridge` — 画作动态词条桥：按 source_id 把收藏画作词条接入积水/灾害/船长缩放四个通道。 只清理本桥施加的 source_id，不干预难度/祈愿/航程/事件等其他来源词条。 — 入口: setup, apply_frame, clear_frame, apply_spatial_modifier, clear_spatial_source, clear_all_spatial, clear_all, get_flood（+6 个其余公开函数未列）
- `core/artwork_spatial_rules.gd` — `无 class_name` — 名作 × 船舱空间联动纯逻辑规则模块（无场景依赖，显式 preload 引用）。 配置真源：res://data/artworks/artwork_spatial_rules.json；Schema 非法时安全降级关闭空间/湿态规则。 — 入口: load_from_file, load_from_data, validate_schema, is_enabled, get_validation_errors, get_environment_rules, get_resonance_rules, get_environment_rule_by_id（+13 个其余公开函数未列）
- `core/artwork_system.gd` — `ArtworkSystem` — 收藏画作局内系统：打捞掉落（15% + 连败 4 次保底）、唯一挂载、拆框暂留与撤销恢复、存读档。 并含纯局内派生的夜间展厅湿态迟滞、分舱环境适配与同层策展共鸣（不写入正式日间存档、不碰永久图鉴）。 不硬编码任何画作或家具 ID；装饰框一律按 occupant 词条 art_frame 识别。 — 入口: setup, resolve_salvage, add_salvage_pity, rebuild_modifiers, set_spatial_runtime_enabled, force_pre_dawn_night_sample, export_state, import_state（+42 个其余公开函数未列）
- `core/bgm_manager.gd` — `无 class_name` — BGM 零报错热插拔管理器（Autoload 单例名：BgmManager）。 约定： - 资源目录 res://assets/audio/bgm/，4 个逻辑槽位：title / day / night / victory。… — 入口: resolve_slot_path, stop_all, get_effective_volume_db, get_current_slot, get_current_path, is_active_playing, get_active_volume_db, get_player_count（+2 个其余公开函数未列）
- `core/build_undo_stack.gd` — `BuildUndoStack` — 白昼建造/拆除原子撤销栈（M2 3a-undo）。 职责边界： - 保存每步合法白昼建造/拆除前的全量状态快照（GridModel / M2DeckOps / ScrapEconomy / FloodSystem / 已退款甲板段）。 - 上限 MAX_UNDO_STEPS = 20，超限自动丢弃最旧条目；非法或被拦截操作绝不压栈。… — 入口: setup, set_phase, clear, restore_snapshot, get_count, is_empty, get_latest_label, can_undo（+10 个其余公开函数未列）
- `core/cabin_edges_view.gd` — `CabinEdgesView` — 2× 高清底龙骨（高度 48 = 2 × KEEL_HEIGHT，横向无缝平铺段）：整张贴图按 KEEL_HEIGHT 绘制， 不再裁切放大 batch1/hull_keel.png 的 38×14.25 局部。登记于 art_manifest.json 的 hull_ornaments.hull_keel_hd。 — 入口: setup, apply_hull_tier, set_keel_tint, refresh, advance, get_keel_tint, keel_rect, keel_crop_rect
- `core/camera_rig.gd` — `CameraRig` — 视角控制器（M2 Step 3a）：安全区自动总览（OVERVIEW）与灵梦跟随（FOLLOW）双模式。 职责边界： - 只读取 GridModel 已建船体包络与 Player 只读位置，绝不改动任何逻辑或网格坐标。 - 所有视野参数集中在 CAMERA_CONFIG，支持测试或外部通过 configure() 覆写。… — 入口: setup, configure, set_viewport_size_override, set_mode, toggle_mode, set_manual_zoom, set_draft_offset, compute_hull_world_bounds（+22 个其余公开函数未列）
- `core/card_loader.gd` — `CardLoader` — 全项目通用确定性 JSON 卡带加载器（主板通用底座，零内容 ID 硬编码）。 能力边界： - 同时支持单文件（*.json）与递归目录加载（如 res://data/events）； - 目录加载严格按相对路径小写/ASCII 字典序排序，确保 Seeded RNG 跨平台零漂移；… — 入口: load_card_entries
- `core/config_loader.gd` — `ConfigLoader` — 配置数据读取工具：把 data/*.json 读成 Dictionary，并提供类型化取值。 约定： - 读取或取值失败一律 push_error 并返回兜底值，绝不静默返回 0。 - JSON 里的数字一律是 float，本类负责按目标类型转换并校验。 — 入口: load_dict, get_dict, get_int, get_float
- `core/crew_card_registry.gd` — `CrewCardRegistry` — 角色数据卡读卡器（主板组件，零具体角色硬编码）。 职责边界： - 从 res://data/crew（经 CardLoader 一角一卡加载）或单文件加载并校验标准角色卡 Schema； - 自机与同伴共享同一套数据结构，为未来多自机选角与 Step 3c 行为芯片预留契约；… — 入口: load_from_file, load_from_array, clear, register_card_override, validate_and_normalize_card, get_loaded_files, get_last_load_errors, get_card（+6 个其余公开函数未列）
- `core/crew_dispatch_system.gd` — `CrewDispatchSystem` — 第 20 棒：白昼船员派遣系统（独立领域模块）。 职责： - 读取 data/dispatch_config.json（槽位阶梯 / 三工位参数 / 契合规则配置）； - 按「当前在船实例 comp.card」实时计算契合度（实时响应进化 / 退化）；… — 入口: setup, set_run_seed, export_state, import_state, is_config_valid, get_run_seed, get_day_scrap_scale, get_day（+34 个其余公开函数未列）
- `core/crew_forms.gd` — `CrewForms` — Rebuild from registry cards, never from a previously evolved card. — 入口: load_cards, compose, restore_choice, available, required_blocks
- `core/crew_info_text.gd` — `无 class_name` — 角色/羁绊悬停文案统一生成器（纯静态、零节点依赖、零角色硬编码）。 供选人界面、局内队员栏、世界设备悬停卡与羁绊徽章共用，保证同一数据真源。 — 入口: build_character_tooltip, format_modifier, describe_trait, describe_traits, no_trait_description, evolution_active_block_ids, evolution_condition_text, synergy_active_bonus_lines
- `core/crew_navigator.gd` — `CrewNavigator` — 确定性网格寻路（常规 BFS，含快捷边时按等效步数求最短路径）。 相邻判定供玩家与船员共用。固定按左、右、上、下扩展。 船员的接缝规则与水路独立。 判断指定格是否允许角色站立。 ignore_occupant_id（第 19 棒）：搬移落点校验时忽略正在搬移的自身实例（默认 NO_OCCUPANT 不忽略）。 — 入口: find_path, find_path_to_any, find_nearest_standable_cell, can_stand, is_ladder_cell, is_open_ladder_foot, is_open_ladder_cap, is_walkable_support（+7 个其余公开函数未列）
- `core/crew_system.gd` — `CrewSystem` — 完全数据驱动的角色招募、三档协同指令、词条芯片调度与黎明战报核心（零视图依赖、零角色硬编码）。 职责边界： - 读取 CrewCardRegistry 提供的标准角色卡（默认自机 + 可招募同伴池），严禁硬编码具体角色 ID； - 甲板只决定槽位，事件确认后显式招募。… — 入口: setup, set_captain_scale_mult_modifier, remove_captain_scale_mult_modifier, clear_member_command_state, configure_emergency_commands, set_compound_command_mode, set_command_external_warnings_provider, clear_emergency_commands（+76 个其余公开函数未列）
- `core/crew_traits.gd` — `CrewTraits` — 通用参数化词条芯片执行引擎（零具体角色硬编码、零视图依赖、零随机数）。 职责边界： - 按数据卡 traits 数组中的 `type + 参数` 驱动差异化能力，任意角色卡与自机卡均可自由组合挂载； - 光环按舱迁移，打滑和连修按模拟秒推进，危急爆发与护电专精按实际作业求值。… — 入口: normalize_trait_entry, create_runtime, sync_pump_aura, clear_pump_aura, clear_transient_slip_state, consume_stun_time, step_stationary_time, step_moving_segment（+18 个其余公开函数未列）
- `core/deck_layout.gd` — `DeckLayout` — M1 静态布局和扩建船共用自底向上的 Row 与梯子覆盖层。 — 入口: build, get_upper_deck_row, get_lower_deck_row, get_ground_rows, get_ladder_column, get_ladder_row, get_window_cells
- `core/deck_registry.gd` — `DeckRegistry` — 甲板段登记簿：记录每一段甲板（初始核心破板 / 横向扩建 / 上层加盖）的来源、成本与格子。 为什么需要它：GridModel 只知道“这一格是不是地板”， 但拆除时必须知道“这段甲板是怎么来的、值多少钱、能不能拆”， 核心破板还要额外禁止拆除 —— 这些属于建造元数据，不进空间真源。 一段甲板。 — 入口: add_segment, find_segment_at, remove_segment, add_built_column, remove_built_column, serialize, deserialize, get_segments（+4 个其余公开函数未列）
- `core/difficulty.gd` — `Difficulty` — 四档难度配置读取器。所有数值只来自 data/difficulty_config.json； 本类只做校验、归一化与相对倍率查询，绝不保存局内状态。 — 入口: normalize_id, config, reload, order, default_id, profile, display_name, short_name（+3 个其余公开函数未列）
- `core/emergency_command_system.gd` — `无 class_name` — 可暂停区域应急指挥调度器（由 CrewSystem 持有并薄封装）。 只改任务分配与目标承诺，不修改同伴属性/速度/工作效率，不消耗废料或奉纳玉，不掷随机数。 — 入口: setup, configure, set_manual_compound, set_external_warnings_provider, start_night, normalize_kind, tick, clear_active（+15 个其余公开函数未列）
- `core/emergency_item_system.gd` — `EmergencyItemSystem` — 蒸汽工坊应急消耗道具系统（纯数据驱动，零设施 ID / 天气 ID 硬编码）。 职责： - 读取 res://data/emergency_items.json； - 通过扫描已建格子的 BlockDefinition.enables_workshop_crafting 判定工坊是否就绪；… — 入口: load_definitions, clear_night_ward, export_state, import_state, get_item_definitions, get_item_def, get_count, get_total_count（+7 个其余公开函数未列）
- `core/event_bus.gd` — `无 class_name` — 全局信号总线（Autoload 单例名：EventBus）。 约定： - 模块之间只通过这里的信号通信，不跨层直接改别人的内部状态。 - 本文件只声明信号，不放业务逻辑，也不缓存任何状态。 - phase 取值见 GameCycle.Phase；reason 取值见 GridModel.REASON_* 常量。… — 入口: 无公开顶层函数（仅信号/常量/内部类）
- `core/event_card_registry.gd` — `EventCardRegistry` — 事件卡带读卡器（主板组件，零具体事件/天气/角色 ID 硬编码）。 职责边界： - 从 res://data/events（经 CardLoader 多文件分层加载）或单文件加载并校验标准事件卡 Schema；… — 入口: load_from_file, load_from_array, clear, register_card, register_card_for_test, validate_and_normalize_card, get_loaded_files, get_last_load_errors（+9 个其余公开函数未列）
- `core/event_system.gd` — `EventSystem` — 通用声明式事件引擎主板（Trigger -> Condition -> Effect）。 职责边界： - 零具体事件 ID、天气 ID 或角色 ID 硬编码； - 严禁裸调全局随机函数，所有抽选使用基于 (run_seed, day, domain) 的分域 RandomNumberGenerator；… — 入口: setup, create_domain_rng, set_run_seed, set_guest_chronicle_store, set_gallery_source, resolve_option, evaluate_conditions, evaluate_condition（+35 个其余公开函数未列）
- `core/flood_system.gd` — `FloodSystem` — 分舱内以格为体积单位。保留水电、泵和 UI 使用的满舱百分比接口。 — 入口: setup, refresh_power_distribution_if_dirty, rebuild_topology, configure_pump_group_context, consume_water_transfers, clear_water_transfers, consume_overflow_spills, clear_overflow_spills（+200 个其余公开函数未列）
- `core/flush_hull_layout.gd` — `FlushHullLayout` — Upper portholes dress structural cells without changing their furniture slots. — 入口: inset_windows
- `core/furniture_space.gd` — `FurnitureSpace` — （无文件级 ## 说明） — 入口: placement_origin, check, wrong_zone_text, bounds, visual_bounds
- `core/game_cycle.gd` — `GameCycle` — 昼夜循环状态机：DAY -> NIGHT -> SUMMARY -> DAY（day_index + 1）-> ... 职责： - 按配置时长倒计时，推进阶段并通过 EventBus 广播； - 不生成危机、不做结算内容，只回答“现在是什么阶段、还剩多久”。… — 入口: setup, set_day_timer_enabled, start, stop, advance, force_next_phase, serialize, deserialize（+4 个其余公开函数未列）
- `core/grid_model.gd` — `GridModel` — 二维离散网格 —— 全项目唯一的空间真源。 坐标约定：原点在左上角，x 向右、y 向下（与 Godot 2D 一致），单位是“格”。 格子类型语义： - VOID ：船体之外 / 未铺设，不可进入、不可占格。 - FLOOR ：地板，可站立、可占格。 - LADDER ：梯子，可攀爬、可占格。… — 入口: from_config, set_top_extent, set_cell_type, set_platform, set_platform_paid_scrap, set_cantilever, set_cantilever_paid_scrap, set_ladder_paid_scrap（+53 个其余公开函数未列）
- `core/grid_view.gd` — `GridView` — （无文件级 ## 说明） — 入口: setup, refresh_cells, add_block_visual, remove_block_visual, set_preview, resolve_block_preview_texture, compute_outward_flip_h, set_preview_ghost（+134 个其余公开函数未列）
- `core/guest_chronicle_store.gd` — `GuestChronicleStore` — 跨局永久结缘记录：默认 user://guest_chronicle.json，支持注入隔离路径。 写盘顺序：.tmp 写入并回读校验 → 有效旧档备份 .bak → 原子替换正式文件。 读取降级顺序：正式文件 → .bak → 完整 .tmp → 空记录。 — 入口: load_store, save_store, get_path, has_visited, get_visit_count, get_visited_keys, get_record, is_dirty（+2 个其余公开函数未列）
- `core/hull_reachability.gd` — `HullReachability` — 统一的船体可达性 / 修复站位判定。 规则： - 修复站位只取与目标格同层（deck_index 相同）的有效可站立格，并显式排除屋顶格，禁止隔屋顶维修； - 目标格自身若可站立（例如可通行家具脚下）也纳入站位； - 路径一律走 CrewNavigator（尊重梯子、平台、楼板开口、隔板/接缝状态），不做四邻近似；… — 入口: is_valid_repair_stand, get_repair_stand_cells, get_reachable_stand_cells, is_repair_cell_reachable, get_blocking_access_preview, get_blocking_access_warning, default_access_anchor
- `core/hull_tier_system.gd` — `HullTierSystem` — 船体三世代演进系统（纯数据驱动，支持三维进阶条件、不可逆解锁、自由选/切外观与老存档兼容）。 维护 unlocked_tier_index（只升不降）、visual_tier_id（从已解锁档位中选择）与 claimed_milestone_tiers。 — 入口: set_visual_tier, set_debug_override, compute_metrics, evaluate_auto_tier, evaluate_unlock, evaluate_tier, export_state, import_state（+17 个其余公开函数未列）
- `core/legacy_cabin_layout.gd` — `无 class_name` — 旧版每三行有一行过渡格。只在读档时解码，避免把旧格型带入运行时。 — 入口: migrate_ship, migrate_actors, convert_y
- `core/m2_deck_ops.gd` — `M2DeckOps` — 每层只有脚格和头格。结构连通、通行、积水分别查询船舱与接缝。 独立调用在操作结束时通知分舱。建造和读档事务通过 grid_changed 统一提交。 — 入口: setup, build_initial_world, place_initial_breaker_box, check_floor_toggle, toggle_floor, clear_internal_edges, find_airborne_cells, check_expand_deck（+83 个其余公开函数未列）
- `core/modifier_stack.gd` — `ModifierStack` — 轻量通用属性修饰器栈（零视图依赖、零外部节点依赖、100% 无头可测）。 职责边界： - 按 source_id + stat_key 注册、刷新、移除修饰器，绝不直接覆写数据卡基础值； - 支持 Op.ADD、Op.MULT（百分比加区乘算，如 +0.25 表示 ×1.25）、Op.OVERRIDE 三类运算；… — 入口: set_modifier, add_modifier, remove_modifier, remove_source, clear_stat, clear, tick, evaluate（+5 个其余公开函数未列）
- `core/night_mix.gd` — `无 class_name` — v0.1.2 夜间分层融色（night_mix）单一真源：集中式档位映射表 + 有限份共享 ShaderMaterial 缓存。… — 入口: apply_to_canvas_item, clear_material_cache, read_night_mix, get_material, get_cached_material_count, level_for_definition, level_for_meta, level_for_cell_art_key
- `core/portal_network.gd` — `PortalNetwork` — 从占格与卡片重建有向边。分组恰好有两个可用端点时才形成一对。 — 入口: setup, refresh, has_endpoint, partner_at, preview_partner, preview_partner_excluding, navigation_edges, cooldown_at（+1 个其余公开函数未列）
- `core/route_system.gd` — `RouteSystem` — 第 24a 棒：白昼航线抉择核心（数据驱动、零硬编码天气/航线 ID、零裸随机）。 职责边界： - 读取 data/route_cards.json 通用航线卡，校验赏格类型与权重； - 仅在白昼且满足开放条件时，以独立域 RNG day_route_offer 确定性抽取当日险道捷径报价；… — 入口: load_from_file, build_reward_text_for_day, evaluate_open, add_pending_next_day_ap, consume_pending_next_day_ap, export_state, import_state, get_scrap_tier_amount（+22 个其余公开函数未列）
- `core/save_manager.gd` — `无 class_name` — 正式槽位的版本、校验和文件替换。沙盒负责何时允许存取。 — 入口: write, read, valid_exclusive_locks
- `core/scrap_economy.gd` — `ScrapEconomy` — 废料经济：M2 的建造货币。 职责边界： - 只管余额与收支，每次变化都通过 EventBus.scrap_changed 广播，界面自己订阅刷新。 - 夜间奖励不直接找危机系统，而是订阅 EventBus 的既有信号（修好 / 过夜）， 与危机系统保持解耦。 — 入口: setup, add_spirit_jade, set_shared_modifier_stack, add_scrap, serialize, deserialize, export_snapshot, restore_snapshot（+14 个其余公开函数未列）
- `core/ship_physics.gd` — `ShipPhysics` — （无文件级 ## 说明） — 入口: configure, rebuild, compute_dry_metrics, set_sink_pressure_mult, set_weather_sink_pressure_mult, update_water, get_block_weight, get_dry_weight（+36 个其余公开函数未列）
- `core/synergy_system.gd` — `SynergySystem` — 只保存卡表和派生状态。名单、阶段和分舱拓扑变化后按来源重建。 — 入口: load_cards, clear_effects, rebuild, tag_text, synergy_names_for_card, all_synergy_text
- `core/voyage.gd` — `无 class_name` — （无文件级 ## 说明） — 入口: set_difficulty, tick, export_state, import_state, is_endgame_pressure_night, target, interval, finale（+7 个其余公开函数未列）
- `core/weather_card_registry.gd` — `WeatherCardRegistry` — 夜间灾害天气卡带读卡器（主板组件，零具体天气/角色硬编码）。 职责边界： - 从 data/weather_cards.json 加载并校验标准天气卡 Schema； - 对 chips 行为芯片执行严格白名单与参数类型校验，自动剔除非法芯片与非法权重卡片；… — 入口: normalize_compound_policy, load_from_file, load_from_array, clear, register_card, register_card_for_test, validate_and_normalize_card, set_compound_policy_for_test（+10 个其余公开函数未列）
- `core/weather_system.gd` — `WeatherSystem` — 夜间灾害天气卡带主板（零具体天气/角色硬编码、零视觉节点依赖、零裸随机数）。 支持单卡兼容模式与数据驱动无尽复合模式，结构化空间预警只走只读克隆预测。 — 入口: setup, create_domain_rng, set_run_seed, configure_jade_reward, set_voyage_context, set_difficulty_id, tick, export_state（+44 个其余公开函数未列）
- `core/z_layer.gd` — `Z_LAYER` — （无文件级 ## 说明） — 入口: 无公开顶层函数（仅信号/常量/内部类）

### 6.2 `entities/`

- `entities/blocks/block_catalog.gd` — `BlockCatalog` — 方块定义目录：把 data/blocks_data.json 读成 { id: BlockDefinition }。 只做“数据供给”，不碰网格、不碰节点表现；表现见 block_visual.gd。 — 入口: load_edges, load_all, get_definition, owner, furniture_data, tier_facilities, state_art
- `entities/blocks/block_definition.gd` — `BlockDefinition` — 单种测试方块的定义（来自 data/blocks_data.json）。 只存数据，不含任何节点或表现逻辑；渲染见 entities/blocks/block_visual.gd。 — 入口: resolve_tier_texture_path, build_tooltip_text, is_cantilever_only, describe, power_wording, occupied_size, allows_zone
- `entities/blocks/block_visual.gd` — `BlockVisual` — 单个方块的纯色占位表现：ColorRect 底色 + Label 文字（名称与尺寸）。 职责边界： - 只读 GridModel.Occupant 与 BlockDefinition，自己不改任何占格数据； - 换贴图 / 换美术只动这个文件，不影响 GridModel 的判定逻辑。 - 视觉实例由上层按 occupant_id 索引管理。… — 入口: setup, set_night_mix_active, set_night_mix_level, apply_visual_tier, set_whitebox_mode, set_powered, get_night_mix_level, get_night_mix_base_level（+13 个其余公开函数未列）
- `entities/blocks/furniture_ornament.gd` — `无 class_name` — 按卡片的图案名绘制。所有坐标以局部图案画布为准，跨舱图案拉到真实层距。 — 入口: setup, set_night_mix, apply_visual_tier, set_flip_h, get_art_contrast, get_night_mix, get_applied_contrast, is_flipped_h（+1 个其余公开函数未列）
- `entities/crew/companion_actor.gd` — `CompanionActor` — 通用船员实体外壳（零角色硬编码，完全由角色卡 palette / short_tag / art_key 与词条运行态驱动）。 视觉与层级规范： - 本体位于 Z_LAYER.CREW，且场景树中置于 Player 之前（重叠时自机始终居前）； - 头顶状态气泡位于 Z_LAYER.BUBBLE。… — 入口: setup, set_hovered, set_selected, set_bubble_stack_level, set_whitebox_mode, set_art_texture, set_panic, set_same_cell_slot（+36 个其余公开函数未列）
- `entities/crew/crew_art_library.gd` — `CrewArtLibrary` — 同伴立绘解析器（纯表现层，零角色硬编码、零运行态）。 职责边界： - 只读读取美术清单 sprites 段并缓存可用贴图，供 CompanionActor 按 `<角色卡 art_key>_<姿势后缀>` 约定取图； - 清单缺条目 / 贴图缺失或加载失败一律不缓存，由调用方自动回退白盒；… — 入口: load_from_manifest, load_domain_sprites, has_entry, get_texture, get_scale, get_anchor, get_z_index, is_domain_entry（+9 个其余公开函数未列）
- `entities/hazards/hazard_leak.gd` — `HazardLeak` — 破洞漏水：刷在甲板地面格上，靠近长按修复。 深蓝警示色：与浅青舷窗明确区分。 — 入口: get_kind, get_display_name, get_color
- `entities/hazards/hazard_manager.gd` — `HazardManager` — 危机系统：NIGHT 阶段按配置间隔生成危机，驱动修复进度、爆发判定与夜间战报。 职责边界： - 参数全部来自 m1_config.json 的 "crisis" 段。 - 生成位置必须合法：破洞漏水刷在可行走地面格（且玩家够得着）， 撞窗威胁刷在左右最外圈的舷窗格；场上数量有上限，不与已有危机重叠。… — 入口: setup, repair_hull, set_shared_modifier_stack, set_economy, apply_flood_damage, set_phase, advance, spawn_once（+68 个其余公开函数未列）
- `entities/hazards/hazard_window.gd` — `HazardWindow` — 撞窗威胁：刷在左右最外圈的舷窗格上，靠近长按修复。 — 入口: get_kind, get_display_name, get_color
- `entities/hazards/interactable.gd` — `Interactable` — 可交互对象契约：所有危机节点都实现它，玩家与危机系统只通过这一套接口打交道。 统一接口： - get_cell() / get_kind() / get_display_name() / get_color() - repair(delta) -> bool 推进修复进度，返回是否已修满 - get_progress() -> float - is_reso… — 入口: setup, repair, set_fog_masked, tick, get_cell, get_kind, get_display_name, get_color（+4 个其余公开函数未列）
- `entities/player/player.gd` — `Player` — 白盒玩家：格子步进 + 平滑插值移动，纯色矩形占位。 同伴与玩家共用 CrewNavigator 的站位和垂直邻接判定。 梯子覆盖下层头格，通向上层脚格。平台与梯子同高时可水平进出。 — 入口: apply_crew_card, set_visual_scale_modifier, remove_visual_scale_modifiers_by_source, sync_crew_auras, setup, setup_with_layout, set_interaction_blocked, set_interaction_consumed（+44 个其余公开函数未列）

### 6.3 关键场景/协调入口

- `scenes/m2_sandbox.gd` — `无 class_name` — 船舱、角色、灾害与白昼建造的场景入口。尺寸由基础配置与航程规则决定。 — 入口: apply_draft_offset, apply_difficulty, compute_night_salvage_scrap, compute_solo_opening_spawn_mult, set_hull_visual_tier, evaluate_hull_tier_progression, set_auto_day_events_enabled, build_event_context（+78 个其余公开函数未列）
- `scenes/sandbox_mvp.gd` — `无 class_name` — M1 白盒测试场景：两层船舱网格 + 白昼建造 + 黑夜危机救火 + 顶部 HUD。 运行：编辑器按 F5（project.godot 已把本场景设为 run/main_scene）。… — 入口: 无公开顶层函数（仅信号/常量/内部类）
- `scenes/voyage_session.gd` — `无 class_name` — Coordinates the formal slot, launch flow and navigation for one sandbox. — 入口: setup, save_formal, load_formal, start_new_voyage, has_navigation, is_navigation_open, can_manage_formal_save, formal_slot（+8 个其余公开函数未列）
- `scenes/event_modal.gd` — `EventModal` — P 社风格独立事件弹窗 UI（独立 Control 子节点，不堆进 hud.gd）。 职责边界： - 订阅 EventBus.event_modal_opened / event_modal_closed 自动显隐并渲染事件卡带； - 全屏半透明遮罩（MOUSE_FILTER_STOP）吞掉底层鼠标点击与滚轮，并在 _input 截断除 F3 外按键；… — 入口: setup, set_whitebox_mode, rebuild_illustration_index, is_whitebox_mode, has_paper_panel_style, is_modal_visible, get_title_text, is_dispatch_source_badge_visible（+25 个其余公开函数未列）
- `scenes/build_controller.gd` — `BuildController` — 建造交互：M1 的家具放置/拆除 + M2 的动态扩建（横向扩建 / 架梯 / 楼板 / 薄墙 / 加盖上层 / 高架平台）与白昼无损拆除。 职责边界： - 只在 GameCycle.Phase.DAY 生效；黑夜禁止建造与拆除，也不扣废料。 - 放置前一律走合法性校验；非法时不改数据，只广播 placement_rejected。… — 入口: setup, register_block_meta, setup_m2, export_refunded_segment_ids, restore_refunded_segment_ids, refresh_preview_after_undo, set_phase, set_mode（+44 个其余公开函数未列）
- `scenes/hud.gd` — `SandboxHud` — 顶部 HUD：天数 / 阶段 / 倒计时 / 当前选中方块 / 船体 / 状态栏 / 废料 / M2 建造工具栏。 只读展示 + 工具栏按钮，不直接改网格数据；阶段切换走 GameCycle.force_next_phase()。 状态栏优先级：结算阶段的夜间战报 > 建造提示。… — 入口: setup, refresh_now, refresh_build_quotes, set_artwork_visitor_highlight, set_selected_block, sync_build_mode, set_summary_voyage_running, refresh_summary_bar（+158 个其余公开函数未列）
- `scenes/hud_day_actions.gd` — `HudDayActions` — 白昼硬封顶行动点（AP）外挂面板（M3 Step 2b）。 职责边界： - 仅在 GameCycle.Phase.DAY 显示，NIGHT / SUMMARY 自动隐藏； - 定位在右下角镜头胶囊正上方安全区，严格避开顶栏、工具栏、左下同伴头像条与右下镜头胶囊； - 原地刷新按钮文案与 disabled 状态，绝不销毁重建按钮节点；按钮内部无遮挡子节点。 — 入口: refresh_state, set_visitor_reception_available, set_workshop_available, set_route_state, is_visitor_reception_available, get_reception_button, get_route_button, get_workshop_button（+12 个其余公开函数未列）
- `scenes/hud_ledger.gd` — `无 class_name` — 第 10C 棒：HUD 透明「船况数值账本」（7 组 28 行）。 严格遵循 docs/overnight_audit_9c_10_balance.md §4.8，只“读”不“算”，不引入任何新结算。… — 入口: setup, sync_hull_tier_button, toggle_expanded, set_host_suppressed, set_expanded, sync_toggle_layout, refresh_now, is_expanded（+6 个其余公开函数未列）
- `scenes/audio_manager.gd` — `无 class_name` — 全局音效与用户偏好设置管理器（Autoload：AudioManager）。 统一持久化音效档位与无边框全屏显示模式至 user://settings.cfg（测试可注入隔离路径）。 — 入口: set_level, set_bgm_volume_percent, set_fullscreen, toggle_fullscreen, save_settings, load_settings, is_headless, get_bgm_volume_linear（+4 个其余公开函数未列）

## 7. 事件索引摘要（319 条）

- 事件卡带文件数：218；合并后事件数：319；跨文件重复 id：0。
- 索引文件：`docs/EVENTS_INDEX.tsv`（UTF-8 TSV，含表头 1 行 + 数据 319 行；列：id、标题、阶段/类型、触发条件摘要、选项数量、主要效果摘要）。
- 阶段/类型 = `pool/主题目录`（直接位于 pool 根目录记作 `<pool>/core`；`crew_daily`、`crew_encounters`、`crew_unlock` 保留子目录名）。
- 触发条件摘要为事件级 `conditions` 的 `type(参数...)` 连接；空条件记为 `无（常驻可抽）`。主要效果摘要按选项顺序取源 JSON `effect_hint`（缺失时回退原子效果 `effects`），选项内条件门控写在对应 hint 中。

| pool | 数量 |
| --- | --- |
| `day_start` | 118 |
| `salvage` | 86 |
| `milestone` | 24 |
| `gallery_visit` | 11 |
| `dispatch_duo` | 80 |

| 阶段/类型 | 数量 |
| --- | --- |
| `day_start/core` | 8 |
| `day_start/crew_daily` | 110 |
| `salvage/core` | 56 |
| `salvage/crew_encounters` | 30 |
| `milestone/core` | 3 |
| `milestone/crew_unlock` | 21 |
| `gallery_visit/core` | 11 |
| `dispatch_duo/core` | 80 |

## 8. 测试清单（`tests/test_*.tscn`，76 个）

脚本枚举：`tests/test_*.tscn` = 76 个；`tests/*.tscn` 总计 = 76 个；非 `test_` 前缀的诊断场景 = 无。

| 测试场景 | 对应脚本（同 basename） | 脚本存在性 |
| --- | --- | --- |
| `tests/test_baton10a_theme_synergy_selfcheck.tscn` | `tests/test_baton10a_theme_synergy_selfcheck.gd` | 存在 |
| `tests/test_baton10b_navigation_acts_selfcheck.tscn` | `tests/test_baton10b_navigation_acts_selfcheck.gd` | 存在 |
| `tests/test_baton10c_rich_ledger_selfcheck.tscn` | `tests/test_baton10c_rich_ledger_selfcheck.gd` | 存在 |
| `tests/test_baton10d_prep_polish_selfcheck.tscn` | `tests/test_baton10d_prep_polish_selfcheck.gd` | 存在 |
| `tests/test_baton11_artworks_expansion_selfcheck.tscn` | `tests/test_baton11_artworks_expansion_selfcheck.gd` | 存在 |
| `tests/test_baton12_ui_polish_fullscreen_selfcheck.tscn` | `tests/test_baton12_ui_polish_fullscreen_selfcheck.gd` | 存在 |
| `tests/test_baton13_release_readiness_selfcheck.tscn` | `tests/test_baton13_release_readiness_selfcheck.gd` | 存在 |
| `tests/test_baton14_v011_hotfix_selfcheck.tscn` | `tests/test_baton14_v011_hotfix_selfcheck.gd` | 存在 |
| `tests/test_baton15_balance_waterpower_selfcheck.tscn` | `tests/test_baton15_balance_waterpower_selfcheck.gd` | 存在 |
| `tests/test_baton16_hull_surge_filter_selfcheck.tscn` | `tests/test_baton16_hull_surge_filter_selfcheck.gd` | 存在 |
| `tests/test_baton21a1_volume_selfcheck.tscn` | `tests/test_baton21a1_volume_selfcheck.gd` | 存在 |
| `tests/test_baton21a2_stability_selfcheck.tscn` | `tests/test_baton21a2_stability_selfcheck.gd` | 存在 |
| `tests/test_baton21a_fix_selfcheck.tscn` | `tests/test_baton21a_fix_selfcheck.gd` | 存在 |
| `tests/test_baton21b_command_selfcheck.tscn` | `tests/test_baton21b_command_selfcheck.gd` | 存在 |
| `tests/test_baton21b_dispatch_ai_selfcheck.tscn` | `tests/test_baton21b_dispatch_ai_selfcheck.gd` | 存在 |
| `tests/test_baton21b_hud_save_selfcheck.tscn` | `tests/test_baton21b_hud_save_selfcheck.gd` | 存在 |
| `tests/test_baton21b_weather_selfcheck.tscn` | `tests/test_baton21b_weather_selfcheck.gd` | 存在 |
| `tests/test_baton22_artwork_spatial_selfcheck.tscn` | `tests/test_baton22_artwork_spatial_selfcheck.gd` | 存在 |
| `tests/test_baton23_5_ux_polish_selfcheck.tscn` | `tests/test_baton23_5_ux_polish_selfcheck.gd` | 存在 |
| `tests/test_baton23_curation_visitors_selfcheck.tscn` | `tests/test_baton23_curation_visitors_selfcheck.gd` | 存在 |
| `tests/test_baton24_5_vertical_pressure_selfcheck.tscn` | `tests/test_baton24_5_vertical_pressure_selfcheck.gd` | 存在 |
| `tests/test_baton24_6a_sanae_hazards_ui_selfcheck.tscn` | `tests/test_baton24_6a_sanae_hazards_ui_selfcheck.gd` | 存在 |
| `tests/test_baton24_6b_dispatch_event_rewards_selfcheck.tscn` | `tests/test_baton24_6b_dispatch_event_rewards_selfcheck.gd` | 存在 |
| `tests/test_baton24_7_ladder_hazards_hygiene_selfcheck.tscn` | `tests/test_baton24_7_ladder_hazards_hygiene_selfcheck.gd` | 存在 |
| `tests/test_baton24_8_ukiyoe_ui_investigation_selfcheck.tscn` | `tests/test_baton24_8_ukiyoe_ui_investigation_selfcheck.gd` | 存在 |
| `tests/test_baton24a_routes_weather_selfcheck.tscn` | `tests/test_baton24a_routes_weather_selfcheck.gd` | 存在 |
| `tests/test_baton24b_weather_pack_selfcheck.tscn` | `tests/test_baton24b_weather_pack_selfcheck.gd` | 存在 |
| `tests/test_baton25a_cg_weather_events_selfcheck.tscn` | `tests/test_baton25a_cg_weather_events_selfcheck.gd` | 存在 |
| `tests/test_baton25b_artworks_easter_egg_selfcheck.tscn` | `tests/test_baton25b_artworks_easter_egg_selfcheck.gd` | 存在 |
| `tests/test_baton25c_duo_dispatch_events_selfcheck.tscn` | `tests/test_baton25c_duo_dispatch_events_selfcheck.gd` | 存在 |
| `tests/test_baton26a_hull_tiers_selfcheck.tscn` | `tests/test_baton26a_hull_tiers_selfcheck.gd` | 存在 |
| `tests/test_baton26b_fortress_workshop_selfcheck.tscn` | `tests/test_baton26b_fortress_workshop_selfcheck.gd` | 存在 |
| `tests/test_baton26c_weather_vfx_selfcheck.tscn` | `tests/test_baton26c_weather_vfx_selfcheck.gd` | 存在 |
| `tests/test_baton2_selfcheck.tscn` | `tests/test_baton2_selfcheck.gd` | 存在 |
| `tests/test_baton3_selfcheck.tscn` | `tests/test_baton3_selfcheck.gd` | 存在 |
| `tests/test_baton4_selfcheck.tscn` | `tests/test_baton4_selfcheck.gd` | 存在 |
| `tests/test_baton5_artwork_selfcheck.tscn` | `tests/test_baton5_artwork_selfcheck.gd` | 存在 |
| `tests/test_baton6a_channels_selfcheck.tscn` | `tests/test_baton6a_channels_selfcheck.gd` | 存在 |
| `tests/test_baton6b_hull_econ_save_selfcheck.tscn` | `tests/test_baton6b_hull_econ_save_selfcheck.gd` | 存在 |
| `tests/test_baton6c_synergy_refactor_selfcheck.tscn` | `tests/test_baton6c_synergy_refactor_selfcheck.gd` | 存在 |
| `tests/test_baton7a_crew_sig_merge_selfcheck.tscn` | `tests/test_baton7a_crew_sig_merge_selfcheck.gd` | 存在 |
| `tests/test_baton7b_events_merge_selfcheck.tscn` | `tests/test_baton7b_events_merge_selfcheck.gd` | 存在 |
| `tests/test_baton8_artworks_48_selfcheck.tscn` | `tests/test_baton8_artworks_48_selfcheck.gd` | 存在 |
| `tests/test_build_selfcheck.tscn` | `tests/test_build_selfcheck.gd` | 存在 |
| `tests/test_cabin_edges_selfcheck.tscn` | `tests/test_cabin_edges_selfcheck.gd` | 存在 |
| `tests/test_captain_selfcheck.tscn` | `tests/test_captain_selfcheck.gd` | 存在 |
| `tests/test_core_selfcheck.tscn` | `tests/test_core_selfcheck.gd` | 存在 |
| `tests/test_final_hull_art_selfcheck.tscn` | `tests/test_final_hull_art_selfcheck.gd` | 存在 |
| `tests/test_formal_save_selfcheck.tscn` | `tests/test_formal_save_selfcheck.gd` | 存在 |
| `tests/test_m1_e2e_smoke.tscn` | `tests/test_m1_e2e_smoke.gd` | 存在 |
| `tests/test_m2_step1_selfcheck.tscn` | `tests/test_m2_step1_selfcheck.gd` | 存在 |
| `tests/test_m2_step2_selfcheck.tscn` | `tests/test_m2_step2_selfcheck.gd` | 存在 |
| `tests/test_m2_step3_selfcheck.tscn` | `tests/test_m2_step3_selfcheck.gd` | 存在 |
| `tests/test_m3_art_selfcheck.tscn` | `tests/test_m3_art_selfcheck.gd` | 存在 |
| `tests/test_m3_domain_content_selfcheck.tscn` | `tests/test_m3_domain_content_selfcheck.gd` | 存在 |
| `tests/test_m3_events_selfcheck.tscn` | `tests/test_m3_events_selfcheck.gd` | 存在 |
| `tests/test_m3_signature_selfcheck.tscn` | `tests/test_m3_signature_selfcheck.gd` | 存在 |
| `tests/test_m3_weather_selfcheck.tscn` | `tests/test_m3_weather_selfcheck.gd` | 存在 |
| `tests/test_m4_step3_synergy_roster_selfcheck.tscn` | `tests/test_m4_step3_synergy_roster_selfcheck.gd` | 存在 |
| `tests/test_m4_step3b_portal_selfcheck.tscn` | `tests/test_m4_step3b_portal_selfcheck.gd` | 存在 |
| `tests/test_night_selfcheck.tscn` | `tests/test_night_selfcheck.gd` | 存在 |
| `tests/test_ship_physics_selfcheck.tscn` | `tests/test_ship_physics_selfcheck.gd` | 存在 |
| `tests/test_ux1_layout_selfcheck.tscn` | `tests/test_ux1_layout_selfcheck.gd` | 存在 |
| `tests/test_ux2_feedback_selfcheck.tscn` | `tests/test_ux2_feedback_selfcheck.gd` | 存在 |
| `tests/test_ux3_sea_hull_selfcheck.tscn` | `tests/test_ux3_sea_hull_selfcheck.gd` | 存在 |
| `tests/test_ux4_furniture_atmosphere_selfcheck.tscn` | `tests/test_ux4_furniture_atmosphere_selfcheck.gd` | 存在 |
| `tests/test_v011_asset_integrity_selfcheck.tscn` | `tests/test_v011_asset_integrity_selfcheck.gd` | 存在 |
| `tests/test_v011_rc1_selfcheck.tscn` | `tests/test_v011_rc1_selfcheck.gd` | 存在 |
| `tests/test_v011_shared_cell_selfcheck.tscn` | `tests/test_v011_shared_cell_selfcheck.gd` | 存在 |
| `tests/test_v012_first_pass_selfcheck.tscn` | `tests/test_v012_first_pass_selfcheck.gd` | 存在 |
| `tests/test_v012_night_crisis_selfcheck.tscn` | `tests/test_v012_night_crisis_selfcheck.gd` | 存在 |
| `tests/test_v012_second_pass_selfcheck.tscn` | `tests/test_v012_second_pass_selfcheck.gd` | 存在 |
| `tests/test_v02_baton19_selfcheck.tscn` | `tests/test_v02_baton19_selfcheck.gd` | 存在 |
| `tests/test_v02_baton20_selfcheck.tscn` | `tests/test_v02_baton20_selfcheck.gd` | 存在 |
| `tests/test_voyage_selfcheck.tscn` | `tests/test_voyage_selfcheck.gd` | 存在 |
| `tests/test_wave2_content_merge_selfcheck.tscn` | `tests/test_wave2_content_merge_selfcheck.gd` | 存在 |

## 9. 一致性与导出校验

| 数据集 | 数量 | 校验结果 |
| --- | --- | --- |
| 角色 | 21 | 与 `data/crew/*.json` 文件枚举一致（21 个文件） |
| 角色进化 | 21 | 与 21 名角色一一对应 |
| 羁绊 | 27 | 与 `data/synergies/*.json` 文件枚举一致（27 个文件） |
| 设施 | 39 | 来源分布 blocks=3, blocks_extra=3, milestone=5, general=7, signature=21 |
| 事件 | 319 | 218 个 JSON；重复 id 0 条 |
| 图鉴 | 133 | enabled 133；webp 133；manifest 133 |
| 测试场景 | 76 | `tests/test_*.tscn` 枚举 |

**自动校验：未发现引用缺失、重复定义或数量不一致。**

