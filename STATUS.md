## 第 21 棒 · 子任务 21b-fix 收口补修完成（待制作人验收，未 commit）
1. 里程碑与纪律：分支 `v0.2-system-overhaul`（HEAD 保持 `6a8ae94`），未 commit/push/tag/合 master，未 `--import`，未改美术/字体资产或正式 user:// 存档（3 文件哈希核验一致）；`data/m2_config.json`、`data/weather_cards.json`、`data/ship_physics_config.json` 平衡数值在本轮字节级零改动。首轮 21b 结果与日志归档在 `E:/TouhouArk_v02_reports/baton21b_archive_pre_21bfix/`。
2. 本轮 7 项生产补修（仅改限定生产文件）：合闸单步帧锁 + 原所有者自身站位判定 + `card_id` 稳定所有者快照重绑；应急计划改全局「成员×任务」统一择优；保护任务容量预填 + 临近决堤最终剩余处理者校验 + 船长须实际长按才计处理者；`persistent` 持续风险不空等赴位、保电周期预警补 `stand_candidates`、低收益舀水释放与满舱高压双人舀水；保电按真实新增排水增量计分；承诺键用稳定危机坐标类型键、`WeatherSystem.import_state` 清洗被拒副卡 `chip_runtimes`、脉冲统计补实际命中/跳闸、保电草案分舱高亮；武装选舱排除 HUD/GUI 命中不吞按钮点击。4 套 21b 自检补强至 40 / 37 / 43 / 28 全绿。
3. 门禁真实重跑结果：Gate1 全量 **60/60** 绿（11070 passed / 0 failed，含 baton15=141 与 baton16=55 修正计入；7 并发、360s、597.762s、0 SCRIPT/Parse/运行时错误、0 新增残留进程）；ROSETTA `test_scenes=60 anomalies=0`，4 字库 `missing=[]`。Gate2 18 夜真实 `rc=0` 且 `pass=true`（对照同新口径纯 HEAD 基线：副卡活跃恒 0、主卡与 `hazard_rng_state` 18/18 一致、`D/F100/F80/A80/存活` 零退化；刷洞坐标精确一致 12/18，差异夜已导出候选池与权重对照）。Gate3 68 夜全部 `rc=0`、`tech_ok`、配对 SHA、水账 `<=0.0005`、`F100<=A80<=F80` 与废料+奉纳玉双闭合全过，防秒杀护栏全达标；封板梯度 **C1 宽船全项达成，C2 塔未达**（4 指标 `AFK>CO>=Active` 与 20%/25% 降幅均达成，仅 `6/9` 配对改善项为 `5/9`），已如实写入报告。
4. 下一步：制作人审阅 `E:/TouhouArk_v02_reports/baton21b_acceptance_report.md`（原始汇总在 `baton21b_fix_run/`）后拍板；提交与合入均未执行。

## 临时小单：招募漏斗只读审计 + 左侧双抽屉常驻修复 + 账本去英文操作符（未 commit）
1. 里程碑与纪律：分支 `v0.2-system-overhaul`（HEAD `b5a6089`），未 commit/push/tag、未合 master、未 `--import`；21 张招募 JSON、招募优先级/权重、21a 平衡与核心物理参数零改动（左侧第一入口源码现名为「能源与家具」）。
2. 核心改动：`scenes/m2_sandbox.gd`（派遣打开改调 `set_build_tab("normal")` 收起列表，不再写 `drawer.visible=false` 或裸改 `drawer.expanded`）、`scenes/hud.gd`（白昼下 `set_build_tab`/`refresh_special_furniture_buttons`/`_on_build_mode_changed` 同步抽屉可见性）、`scenes/special_build_drawer.gd`（`_apply_tab_state` 保持双入口按钮可见）、`scenes/hud_ledger.gd`（`MULT` 转为百分比增减、`ADD` 转为带符号数值、`OVERRIDE` 转为「固定为 X（优先级 P）」）；`docs/ROSETTA_SNAPSHOT.md` 已重导出（`docs/EVENTS_INDEX.tsv` 无内容差异）。
3. 自检与验证：扩充 `tests/test_baton10c_rich_ledger_selfcheck.gd`（95/95，含 28 行拦截 `MULT/ADD/OVERRIDE` 与零 `vol` 及中文格式断言）和 `tests/test_v02_baton20_selfcheck.gd`（564/564，含开派遣→开见闻→关见闻、`[M]` 切换、选设施进放置态与切回普通态左入口可见断言），未新增 `.tscn`；4 字库新增文案缺字为 0；7 并发全量 **56/56** 套无头回归全绿（每套独立隔离 APPDATA，`rc=0`、0 failed、0 SCRIPT/运行时/Parse ERROR、0 新增残留 Godot 进程，未 `--import`；核验汇总 `E:/TouhouArk_v02_reports/baton_hotfix_left_ledger/full_56/summary_verified.json`）；`py -3 tools/export_rosetta.py` 实测 `test_scenes=56`、`anomalies=0`。
4. 已知事项与下一步：21 张招募卡门槛/概率表已交付制作人（荷取 `priority=80` 压制琪露诺 `75`；Day 4 `min_deck_cells=16` 需总列数 ≥8；6–8 总列数自然同伴槽仅 1 槽，而空席位只锁招募选项不拦卡池），待制作人拍板是否调早期招募池并 F5 实机复核观感；开工前已有的未跟踪 `tests/diag_v02_baton21_baseline.gd/.tscn` 保持原样未动。


## 第 21 棒 · 21a-1b 验收补修：账本动态刷新 / 分舱边界流向 / 累计舀水与 MVP / level 同源（待签收，未 commit）
1. 分支纪律：v0.2-system-overhaul，HEAD 保持 3d2d100，在 21a-1 工作区继续补修；未 commit/push/tag，未 --import，未改进排公式与美术。
2. 生产补修：hud_ledger 订阅 flood_updated 并 0.25s 节流刷新（释放断连）；FloodSystem.get_ship_water_flows_vol_per_sec 按舱干湿/满舱算有效流量与拒收流速；全船累计舀水=船长+全部同伴（night_feedback.get_ship_total_bailed_vol 汇总 CrewSystem.total_bail_vol_run）；船长 MVP 字典补 water_bailed_vol；Compartment.refresh_level_from_fills 统一 level 由 fills 派生。
3. 测试与门禁：test_baton21a1_volume_selfcheck 扩至 39/39（含双舱同水位 AI 被动速率对照、边界流量、账本节流刷新、累计与 MVP、同源恢复）；test_m2_step2 旧 6 列注释清理；diag 强化 C 预检与 D 修船账流水口径。
4. 验证：全量 55/55 回归全绿（隔离 APPDATA）；仅重跑矩阵 D 9 条更新 D.json，A1/A2/C/B 未重跑（离线核验强化门禁通过）；报告 E:/TouhouArk_v02_reports/baton21a1_acceptance_report.md 已勘误；ROSETTA 同步 test_scenes=55 anomalies=0。
5. 下一步：等待制作人最终签收。

## 第 21 棒 · 21a-1：全链路实体积进排水统一 + 守恒验收 + 最小沙盘（待制作人验收，未 commit）
1. 里程碑与分支：v0.2 第 21 棒 21a-1，分支 `v0.2-system-overhaul`（基于已提交 `21a-fix` `3d2d100`，未 push / 未 tag / 未合 master）。
2. 核心生产改动：`core/flood_system.gd`（K=0.08 七水路统一、accepted/rejected 账本、移除 capacity_factor 钳制与 `_inflow_factor`/破窗稀释、被动净速率 `get_compartment_passive_net_rate` 与实时净速率分离、BFS/阻水对称修复）、`core/voyage.gd`（真实水量加权）、`core/crew_system.gd`（被动净速率选舱、真实舀水格数记录）、`entities/player/player.gd`（倍率不重复乘）、`core/grid_view.gd`（舀水徽标真实 %/秒）、HUD/战报/指南/雷暴文案改「格 / 格/秒」、`data/m2_config.json` 删 `max_effective_dilution_cols`、`data/weather_cards.json` 雷暴文案。
3. 测试与文档：更新 `test_m2_step2` / `test_baton6a` / `test_m2_step3` A 类口径；新增 `tests/test_baton21a1_volume_selfcheck.tscn`（27/27 通过）；同步 `ARCHITECTURE.md` 与 `docs/ROSETTA_SNAPSHOT.md`（55 个 test 场景，anomalies=0）；外部最小沙盘报告 `E:/TouhouArk_v02_reports/baton21a1_acceptance_report.md`。
4. 验证状态：55/55 全量无头回归全绿（隔离临时 APPDATA，未执行 --import）；A1/A2/C/D/B 五批最小沙盘门禁全部 PASS；未触碰正式存档与 ArtStaging，无残留 Godot 进程。
5. 下一步：等待制作人验收拍板。

## 第 21 棒 · 21a-fix：配电箱按目标避让 + 船员编制防超编（待制作人验收，未 commit）
1. 当前里程碑：v0.2-system-overhaul，子任务 21a-fix 施工完成；分支 v0.2-system-overhaul（未 push / 未 tag / 未合 master）。
2. 生产代码：entities/player/player.gd（get_active_breaker_cell）、core/crew_system.gd（get_natural_crew_slots / get_onboard_crew_count / claimed_breakers 按目标让位 / 调试解锁隔离）、core/save_manager.gd（正式盘剔除调试标记）、core/m2_deck_ops.gd（ERR_CREW_CAPACITY、count_deck_columns_after_removal）、core/build_undo_stack.gd（招募清空撤销栈）、scenes/build_controller.gd（白昼拆板编制拦截与 toast）、scenes/hud.gd（文案）。
3. 测试与文档：新增 tests/test_baton21a_fix_selfcheck.gd/.tscn；修正 tests/diag_v02_baton21_baseline.gd 连续航程 D9 标准终局转 continue_endless、daytime_recovery=zero 标签与 hull_max 快照错位；刷新外部 aggregate_supplement.py 报告与 docs/ROSETTA_SNAPSHOT.md、ARCHITECTURE.md。
4. 验证状态：专项自检 50/50 通过；全量 54/54 套无头回归全绿（均 exit=0、0 failed、0 SCRIPT/运行时 ERROR，每套独立隔离 APPDATA user://，未执行 --import，未改正式存档）；export_rosetta 54 场景 anomalies=0。
5. 下一步：等待制作人验收拍板。

## 第 20 棒 · v0.2 第二拍：白昼船员派遣系统（已完成收口精修与本地 checkpoint）
- 分支与纪律：在 `v0.2-system-overhaul` 分支施工并完成本地 checkpoint commit；未执行 `git push` / 合入 `master` / 打 tag。未改动船长 AP 曲线、打捞/祈愿逻辑、224 张事件 JSON（203 文件）、21 份船员与进化 JSON、`docs/EVENTS_INDEX.tsv`、夜航平衡；存档 `version` 与 `actions.version` 保持 1，旧档兼容；派遣不消耗 AP、不入撤销栈。
- 配置与独立领域：新增 `data/dispatch_config.json` 与 `core/crew_dispatch_system.gd`（`RefCounted`，无全局 `class_name`、不写死船员 ID）：
  - 槽位阶梯 `1→1 / 3→2 / 5→3`（`max_slots=3`、`max_per_companion=1`）；船长禁派；每人每日 1 次、每工位每日 1 次；当日招募实时扩槽，离船重招不返还；`get_dispatch_block_reason` 对外含 `busy` 提交锁，内部 `_try_dispatch_inner` 走 `_block_reason_unlocked`（修复提交锁自判 `busy`）。
  - 三工位：`salvage` 海上打捞（base 2 / 契合 3；`fit_tags=["water_affinity"]`，`fit_traits=["compartment_pump_aura","dry_work_bonus","flood_wade_immunity","repair_streak_haste"]`）；`offering` 神社奉纳（20% 得 1 玉，契合 25%，未得玉废料 +1；`fit_tags=["shrine_miko","youkai_mountain"]`，`fit_traits=[]`）；`investigation` 异闻探查（`source_pools=["day_start"]`，见闻废料 +1 / 兜底 +1；`fit_tags=["scarlet_library","three_witches","chireiden","eientei"]`，`fit_traits=["crisis_surge"]`）。
  - 契合纯数据驱动：标签命中 +2、特性命中 +2、有 `form_id` 且已命中再加 1；分档 0 普通 / 2 契合 / ≥3 高度契合；实时读取在船 `comp.card`（进化/退化立即生效）；虚构船员/配置无需改代码。
  - 经济与确定性：每日硬顶 `+5 废料` 或 `+4 废料 +1 玉`（`DAILY_SCRAP_CAP=5` / `DAILY_JADE_SCRAP_CAP=4` / `DAILY_JADE_CAP=1`）；`scrap_economy.gd` 新增 `REASON_DISPATCH=&"dispatch"` 且不列入 `GAIN_MULT_REASONS`；`_clamp_reward` 加固异常超上限存档不再追加发玉；奉纳/探查各用独立域 RNG（`dispatch_offering` / `dispatch_investigation`，`EventSystem.create_domain_rng`），工位顺序不刷值、读档复现、不污染其他 RNG。
  - 21 名同伴契合覆盖实测：`FIT_COVERAGE total=21/21 salvage=10 offering=3 investigation=11`；`FIT_DETAIL salvage:alice(2) cirno(2) flandre(2) koakuma(2) meiling(2) murasa(4) nitori(4) remilia(2) sakuya(2) youmu(2)；offering:nitori(2) reimu(2) sanae(2)；investigation:alice(2) koakuma(2) koishi(2) marisa(2) orin(2) patchouli(2) reisen(2) satori(2) seija(2) tewi(4) utsuho(2)`。
- 224 事件库安全复用（`core/event_system.gd`）：新增 `opened_today` / `dispatch_opened_today` 与读写接口、`get_dispatch_candidates`、`trigger_dispatch_story`（快照替换为单确认项 `dispatch_confirm`）、`resolve_option` dispatch 分支、`_is_dispatch_safe_card` 安全判定；实测安全候选结构集 96（池 118），21/21 船员候选非空；4 层优先抽取；只结算轻量见闻奖励，不执行原卡效果/奖励、不触碰唯一/旗标/招募/里程碑，不改 `_auto_popups_today` / `_draw_serial`，不修改任何原卡 JSON；当日重复防重与抽干兜底 +1 废料。
- 主控生命周期与存档（`scenes/m2_sandbox.gd`、`scenes/voyage_session.gd`、`scenes/navigation_overlay.gd`、`core/crew_dispatch_system.gd`）：白昼且运行中、无模态方可派遣；`export_state` / `import_state` 独立 `day_dispatch` 节点；导入校验在船同伴（拒绝 `ghost_crew` 等不在船/非法工位/重复条目）并保守兜底非负与硬顶；缺 `day_dispatch`、缺 `opened_today` 的旧档默认空；多次读档不重发奖；次日自动档清昨日并保留黎明待决事件；`retry_day` 回滚到保存点；继续无尽清空派遣；新航程重置；打开/读档/导航菜单前自动收起派遣条，模态与输入不透传。
- UI 与图解：`scenes/hud_day_actions.gd` 标题区紧凑入口（宽屏「同伴派遣 x/y」/ 窄屏「派遣 x/y」，0 同伴隐藏，耗尽态仍可点开看记录）；`scenes/hud_crew_dispatch.gd` 底部横向派遣条（每卡底部 3 个单点工位按钮、宽/窄文案与 tooltip 完整说明、已执勤态、白盒首字回退、首帧布局后延迟重算面板高度）；`scenes/hud_crew_strip.gd`「勤」角标/灰化/tooltip/展开隐藏；`scenes/event_modal.gd`「派遣异闻」来源角标；`scenes/hud.gd` 集成、`is_dispatch_open()` 与 F3 白盒同步；`scenes/gameplay_guide_overlay.gd` 区块 1/4 文案更新，面板按视口收缩并包入 `ScrollContainer`（修复 `768×640` 超高与首帧高度估算）；收口精修（v2）：派遣卡契合标签具体指向工位（单工位「契合·打捞/奉纳/探查」、高契「高契·…」、多工位紧凑「契合·捞/探」「契合·捞/奉」等）并独立整行，`1280×720` 与 `768×640` 均不换行裁切；契合且当前可用的工位按钮按档位加青瓷（契合）/暖金（高契）2px 描边与亮字高亮，未契合或禁用保持常规 1px 态，已执勤后清除高亮；异闻确认按钮改为自然局内文案「记下这段见闻（废料 +1）」，底层轻量结算与防重发奖逻辑不变。
- 专项自检与全量回归：新增 `tests/test_v02_baton20_selfcheck.gd/.tscn`（A–H 组，覆盖槽位/AP 隔离/数据驱动契合/事件安全复用/经济与确定性/输入与撤销隔离/旧档跨日重试无尽损坏兜底/双逻辑分辨率 UI 布局与图解），收口精修后实测 **555 passed, 0 failed**；全量 53/53 套 `tests/test_*.tscn` 串行无头回归全部 `exit=0`、`0 failed`、`0 SCRIPT ERROR`、`0 运行时报错`、`0 泄漏 WARNING`（含 `test_v02_baton19_selfcheck` 436/0、`test_v012_second_pass_selfcheck` 269/0、`test_v011_asset_integrity_selfcheck` 36/0；另 `test_baton16` 55/0、`test_baton15` 全部检查通过）。
- 窗口模式实机截图（6 张，仓库外 `E:\TouhouArk_v02_shots\`，临时截图脚本及 `.uid` 已删除）：v1 `baton20_01_collapsed_entry_1280.png`（1280×720，收起态入口 +「勤」角标）、`baton20_02_dispatch_bar_expanded_1280.png`、`baton20_03_dispatch_story_modal_1280.png`、`baton20_04_dispatch_bar_768.png`（768×640 窄屏展开态）；v2 收口精修确认 `baton20_02_dispatch_bar_expanded_1280_v2.png`（1280×720，具体工位契合标签与可用契合按钮高亮）、`baton20_03_dispatch_story_modal_1280_v2.png`（1280×720，「记下这段见闻（废料 +1）」自然确认文案）。
- 已知事项 / 待 F5 实机确认：派遣条与事件弹窗的最终观感、`768×640` 下顶栏最右侧既有按钮贴边表现（本棒未改顶栏布局）、白盒模式与横幅滚动手感；已按收口指令在 `v0.2-system-overhaul` 完成第 20 棒本地 checkpoint commit（未 push、未合 `master`、未打 tag，`master` 仍停在 `b339298`）。

## 第 18 棒 · v0.1.2 第二拍（菜单分家 / 三层轻教学 / 玩法图解 / BGM 接口）— 已完成待封板
- 任务 1：底部栏仅保留 8 个船体结构与编辑工具 + 撤销/修补（全部带图标与直白悬停说明，数字键 1–6 映射保留）；左侧改为平级互斥双入口「能源与家具」（能源供电→排水与防滑→机关与装饰，基础配电箱/抽水泵置顶）与「船员特色设施」（在船船员专属设施置顶并标角色名/进化提示），均接入 is_world_hover_blocked() 与面板防穿透，入夜自动收起；新增无供电覆盖提示「当前无供电覆盖，需先在附近建造配电箱」；席位胶囊新增空余席位悬停说明；WorldHoverCard 改按 get_removal_info_at() 真实可拆状态输出（主电闸/最后一座电源受关键设施保护）。
- 任务 2：onboarding_hints.gd 升级三层轻教学（新档第 1 天三句话总纲卡 + 3 步整备清单自动打勾/收起 + 第 1 夜破洞/破窗/跳闸首次分别触发 + 跳过全部教学；读档禁用；仅按钮可点）。
- 任务 3：顶栏常驻「? 图解」一页式四区块速查弹窗（复用现有图标；Esc/关闭按钮关闭；打开时冻结模拟并拦截底层点击/右键拆除）。
- 任务 4：新增 Autoload BgmManager（core/bgm_manager.gd）：title/day/night/victory 四槽位按 ogg→mp3→wav 探测、零曲目静默跳过、1.0s 交叉淡入淡出与循环；AudioManager 新增 [audio] bgm_volume（0–100）持久化与分贝/静音换算；设置页新增背景音乐音量滑条；export_presets include_filter 增补 *.ogg/*.mp3/*.wav。
- 核心文件：core/bgm_manager.gd、core/flood_system.gd、core/m2_deck_ops.gd、scenes/{hud,special_build_drawer,onboarding_hints,world_hover_card,build_controller,m2_sandbox,hud_crew_strip,audio_manager,navigation_overlay,gameplay_guide_overlay}.gd；新增 tests/test_v012_second_pass_selfcheck.gd/.tscn（144 断言）；同步 test_v011_rc1 / test_v012_first_pass / test_m3_domain_content / test_m3_events / test_m4_step3b_portal / test_ux4_furniture_atmosphere / test_m2_step2 / test_m2_step3 的界面与关键设施保护契约断言。
- 验收：全量 51/51 套 tests/test_*.tscn 全部 exit=0 / 0 failed / 0 SCRIPT ERROR / 0 运行时 ERROR（含资产完整性自检 36/0、新增第二拍自检 144/0）；未执行 git commit / push / tag。
- 已知事项/待 F5 手验：左侧双面板滚动手感、总纲卡/清单叠加观感、设置页滑条布局、放入真实 BGM 曲目后的交叉淡入淡出听感。
- 封板（v0.1.2）：已同步 README.txt / README.md 的 v0.1.2 操作说明与「背景音乐（BGM）由 AI 辅助生成」声明；全量改动合入 master，打附注标签 v0.1.2，并在仓库外导出 Windows 公测包。

## 第 17 棒 · v0.1.1-rc1 公开测试前收口包（屋顶隔修/朝向/长名/资源/去黑盒）
- 屋顶禁修：`core/hull_reachability.gd` 统一 `is_valid_repair_stand`（严格同层 deck_index + 排除屋顶 + 真实可站立 + 半径）；`HazardManager.find_near/repair_hazard_at`、玩家定点抢修与同伴 `_execute_companion` 全部走同一真源。新增 6+6 双层船（左右二层破窗、跨层制冰机、可通行屋顶）回归：屋顶无法锁定/读条，下梯入二楼室内才可维修。
- 21 角色朝向：`data/crew/*.json` 全部补 `sprite_default_facing`（蕾米莉亚 left 翻转取反，其余 20 人 right）；`CrewCardRegistry` 保留字段；`CrewArtLibrary.card_needs_inverted_flip` 供 `CompanionActor` 与 `CaptainFormView` 共用。
- 长名称 UI：`dawn_report.gd` MVP 与角色全名分行（16px/166px 宽、关闭 clip）；`navigation_overlay.gd` 选人卡关闭省略号强裁；队员栏/选人页/羁绊徽章悬停展示全词条+进化条件效果/当前数值；21 全名逐项自检通过。
- 换机占位符根治：`CrewArtLibrary`（域级 blocks/crew 扫描）与 `sea_props.gd` 改为 PCK 兼容 `ResourceLoader.list_directory` 并剥离 `.remap/.import` 去重；`export_presets.cfg` include_filter 增补 `*.png,*.webp,*.jpg,*.jpeg`。只读资源审计：504 引用、516 贴图、516 .import 全通过，0 大小写不一致，0 非白名单缺失（4 个预留程序回退路径已列明）。
- 体验收口：1 血白天事件扣船体选项末尾追加红字 `【警告：选择此项将直接沉船】`；破窗/破洞超时顶部红字通知；供电/耗电统一文案（提供电力 +X（电源）/消耗电力 -X）与超载指引 `电力不足，请加建配电箱或蓄电柜`；已建家具悬停卡（名称/功能/电力/100%返料小字，边界防裁切、全穿透）；新档第 1 夜/第 1 天 3 步非阻塞轻引导；夜间青色供电框确认关闭。
- 新增自检：`tests/test_v011_rc1_selfcheck`（175/0）、`tests/test_v011_asset_integrity_selfcheck`（36/0）、`tests/test_v011_shared_cell_selfcheck`（171/0，含屋顶隔修）。同步旧测试合法同层站位与队员栏悬停新契约（m1_e2e/m2_step2/m2_step3/m3_art）。未改平衡数值/存档/冻结资产。终版全量 48 套无头回归通过。

## 第 16b 棒（修复破窗误灌真 Bug + 第 16 棒自检/受影响旧测试同步 + 读档重复涌水修复）— 14/14 回归通过
- **破窗误灌真 Bug（核心修复）**：
  - 根因：`core/flood_system.gd` 的普通破洞生成瞬时涌水在长时段 `advance(30)` 中会被 `HazardManager.spawn_once()` 自动刷出的普通破洞触发（+4%），把「修好撞窗不灌水 0%」「防撞箱抵消 0%」「决堤精准 +20%」等撞窗单元断言从 0%/20% 污染成 4%/24%；`_on_hazard_spawned` 本身未把破窗 kind 错判成 leak。
  - 修复：为 `inject_leak_spawn_surge(cell, kind = LEAK_KIND)` 增加严格 kind 守卫，非 `leak`（含 `window_threat` / `window_breach`）一律返回 false 且不注水；`_on_hazard_spawned` 仅 `leak` 注入 4% 瞬时涌水，`window_breach` 只走舷窗瞬时涌水。
  - 新增 `test_baton16` 硬断言（永久锁死）：破窗/撞窗 kind 调用破洞涌水函数被拒且分舱水位严格 0.0%；普通撞窗生成瞬间 0.0%；破洞生成仍精确 +4.0%；决堤精确 +20.0%。
- **自检修复**：
  - `tests/test_baton15_balance_waterpower_selfcheck.gd`：T3 实为 1 同伴场景，按新规同步并发 4→5，并补充 0 同伴第 3 夜保持 4 的断言。
  - `tests/test_m3_signature_selfcheck.gd`：定位 120s 超时根因是 4 列 0 槽导致招募失败后访问空视觉节点脚本中断、`quit()` 永不执行；前置扩建至 6 列后 106/0 通过。
  - `tests/test_baton16_hull_surge_filter_selfcheck.gd`：替换不存在的 `expand_deck_horizontal` / `get_all_ids` 为 `apply_expand_deck` / `get_all_cards`；从 `milestone_blocks` 核查 `seawater_filter_1x1`；白昼先 `set_mode(FURNITURE)` 再选泵；55/0 通过。
- **读档重复涌水修复**：`scenes/m2_sandbox.gd` 恢复活动危机时通过 `FloodSystem.set_leak_spawn_surge_suppressed(true/false)` 屏蔽破洞生成瞬时涌水重放，避免读档凭空多加一次涌水（`test_m3_weather` 跨阶段恢复改为精确比对存档水位）。
- **10 套旧测试最小同步（仅授权规则变化，不削弱断言）**：
  - 首槽 6 列前置（先扩建至 6 列再招募/测专武）：`test_baton7a`、`test_captain`、`test_m2_step3`、`test_m3_domain_content`、`test_m3_events`、`test_m3_signature`（修超时）、`test_ux2_feedback`、`test_voyage`；`test_m2_step3` 槽位断言同步为「4 列 0 槽 / 5 列 0 槽 / 6 列 1 槽」。
  - `test_m2_step3` 另同步第 16 棒 B 规则：同伴系数 `[0, 0.45, 0.65, 0.85, 1.00]`、并发 `ceil(n/2)`、第 2 夜压力 `1.74x`；并补回夜间清空选中后在白昼重新选泵。
  - 船体 3 刀：`test_m2_step1`（初始 4、上限 12、修船 8、扩列不白加血、每 4 列 +1 上限与 12 列→6 验证）、`test_m2_step2`（普通破洞生成瞬涌 +4% 与容积稀释、N3 水位 40→44→45/41、N2 HUD 1/4 重损与 3/4）。
  - 撞窗单元隔离：`test_m2_step2` / `test_m3_weather` 在撞窗长时段推进前冻结 `_spawn_timer`，保持「修好不灌水 / 防撞箱 0% / 决堤 +20%」原始精确断言；`test_m3_weather` 恢复断言改为 `saved_water` 精确一致。
  - 海水过滤器去 `required_flag`：`test_ux1_layout`（招募荷取后蓝图弹窗正常弹出并可确认）、`test_m3_events`（滤水器无旗标显露可建；改以 `big_fat_fish_pot_1x1` 校验 `required_flag` 未解锁拒绝；选项 D 同步 2 天泵效 +15% / 跳闸 +12%，第 3 天仍生效、第 4 天到期）、`test_m3_weather`。
- **验收**：隔离 `APPDATA`/`LOCALAPPDATA` 无头跑通 14/14 套 Tier 1 测试全 PASS、0 `SCRIPT ERROR` / 0 `Parse Error`；`fontTools` 扫描全仓 `.json/.gd/.tscn` 4 份字库 `missing == 0`；仓库无 `Microsoft/` 残留；0 次 `--import`；未触碰冻结目录与 `data/events/`，未执行 `git commit / tag / reset`。


## 第 16 棒（v0.1.1 录像实锤 Bug + ABC 中期张力 + 船体系统改版 + 海水过滤器解耦）— 代码与自检脚本已完成（待本机终端跑回归）
- **任务 1（3 处硬 Bug 修复）**：
  - `scenes/build_controller.gd` / `scenes/power_overlay_view.gd`：入夜（非 `DAY`）强制清空 `_mode`、`_selected_id` 并广播 `block_selection_changed`/`build_mode_changed`，`power_overlay_view` 严格限定仅白昼建造模式绘制青色供电覆盖框。
  - `core/weather_system.gd`：`trigger_power_surge` 在 `target_zone: "top_deck"` 无上层候选时显式兜底回退现存最高楼层（单层船底舱）有效电源，不静默空放。
  - `scenes/hud_ledger.gd`：修复第 15 条混写倍率与秒数问题，改为 `速率 1.00 -> %.2f | 来源：...`，主值维持 `%.2f s / %d`。
- **任务 2（ABC 中期张力）**：
  - A（破洞瞬时拍浪涌水）：`core/flood_system.gd` 新增 `inject_leak_spawn_surge(cell)`，普通破洞生成时注入 `4.0% × 当前有效进水速率比`（含难度进水倍率与 `0.55×` 减漏下限）并经 `_add_raw` 按分舱 `capacity_factor` 稀释；不叠加在舷窗涌水上。
  - B（1 同伴压力系数与并发）：`entities/hazards/hazard_manager.gd` 与 `data/m2_config.json` 将 `companion_rate_bonuses` 调整为 `[0.0, 0.45, 0.65, 0.85, 1.00]`（0 同伴仍为 `0.0`），并发增量由 `floor(n/2)` 改为 `ceil(n/2)`（1 同伴基础并发 4→5，3 同伴 +2）。
  - C（第 1 同伴槽门槛）：`data/voyage_config.json` 将 `unlock_deck_thresholds` 首项由 `0` 提至 `6`（`[6, 9, 15, 24, 32, 42, 54]`）；老存档 `<6` 列但已有同伴时由 `CrewSystem.get_unlocked_crew_slots()` 原样保留在船。
- **任务 3（船体系统 3 刀）**：
  - `data/m2_config.json` / `core/m2_deck_ops.gd` / `entities/hazards/hazard_manager.gd` / `scenes/hud_ledger.gd`：上限曲线收窄为 `clamp(4 + floor((列-4)/4), 4, 12)`；扩列不再白送 `current_hull`（仅拆甲板降上限及老存档读档超上限时向下钳制）。
  - 船坞修船基价 `10→8` 废料；全库 `data/events/` 经 Python 扫描核实，`modify_hull > 0` 且 `add_scrap` 在 `-3/-4/-5` 的选项为 **0 条**（已有付费回血选项均已是 `-6` 或更高）。
  - `core/flood_system.gd` 订阅 `EventBus.hull_changed` 并新增 `sync_hull_damage_inflow_penalty()`（`<=50%` 施加 `leak_inflow_rate MULT +0.10`「船体受损」、`<=25%` 施加 `MULT +0.20`「船体重损」、`>50%` 清除）；`scenes/hud_ledger.gd` 补齐中文来源名；`scenes/hud.gd` 顶栏船体标签同步变色与标注 `受损` / `重损`。
- **任务 4（海水过滤器解耦 + 琪露诺/村纱招募核查）**：
  - `data/events/salvage/special_meme.json`：`salvage_seawater_filter` 优先级 `10→0`；`unlock_blueprint` 改为 2 天跳闸阈值 `+15%`（保留 `-4` 废料与 `unlocked_seawater_filter` 彩蛋旗标）；`kappa_ultimate_mod` 改为 2 天泵效 `+15%` + 跳闸阈值 `+12%`（保留旗标）。
  - `data/blocks_data.json`：`seawater_filter_1x1` 清空 `required_flag`，保留 `required_crew_onboard: "nitori"` 并同步描述。
  - 琪露诺与村纱核查：`data/events/milestone/crew_unlock/cirno.json` 与 `murasa.json` 均不依赖隐藏旧卡 `frost_freezer_1x1` 或 `palanquin_anchor_2x1`（仅 `data/crew/*.json` 中历史未使用字段 `unlock_required_block` 留有旧值），招募链路畅通，无需改动。
- **新增自检**：`tests/test_baton16_hull_surge_filter_selfcheck.gd/.tscn`。0 次 `--import`；未触碰冻结文件；未执行 `git commit / tag / reset`。
- **待本机确认**：因当前会话终端工具受临时 RPC 限制无法执行外部命令，45 套隔离 `APPDATA` 无头回归与 `fontTools` 4 字库扫描需在本机 PowerShell 跑完确认。

## 第 15 棒（v0.1.1 核心玩法张力、水电收口、难度曲线与事件数据清洗）— 已完成待封板
- **任务 1（禁止隔空舀水）**：FloodSystem.can_bail_at(cell) 成为唯一真源（有水分舱 + 实心甲板/梯底 + 积水覆盖层或分舱最底层）；玩家干高层/挂梯拦截并提示「需下到积水层舀水」；CrewSystem 舀水选格与中途失效判定同步收敛，杜绝二层隔空舀水与原地抽搐。
- **任务 2（水电 3 刀收口 + 大舱稀释核验）**：应急蓄电柜 cost 10→18、power_trip_threshold_bonus_pct 20.0→12.0；河童双联涡轮泵 pump_rate_mult 2.5→2.0；新增 3 道硬封顶（常规跳闸上限 80.0% / 雷暴激活期上限 60.0%、泵效上限 1.55×、破洞减漏下限相对难度基准 .55×）并接入 hud_ledger.gd 如实显示；核实 6 列大舱水泵已按真实 capacity_factor 稀释，无单向放大。
- **任务 3（难度曲线修正）**：保持第 1–3 夜斜率零变动；MIN_EFFECTIVE_SPAWN_INTERVAL_SEC 1.50s→1.30s；常规并发上限 6→7，第 9 夜终局与无尽模式 8（天气定向爆发硬上限同步 max(8, _max_active)）；dawn_auto_heal_hull 切分为安澜/常世 1、巨涛/怒海 ；四档高潮夜与第 9 夜奉纳玉改为显式整数表。
- **任务 4（224 张事件卡 3 项数据清洗）**：137 个事件文件完成清洗（零改动事件/选项 ID、标题与正文）：129 条旧 100 血量纲折回 10 血量纲；11 条卖血换玉纠偏为 -1 船体 + 贴合事件本身的 1 天差异化 Debuff（修补耗时/破洞进水/跳闸阈值/全船泵效/危机刷新倍率），并移除芙兰 2 条事件倒送的废料收益；79 条 leak_inflow_rate ADD 转为 MULT 并按四档防通胀校正；修正 salvage_myouren_bronze_bell::ring_the_bell 矛盾奉纳玉效果。
- **验收**：新增 	ests/test_baton15_balance_waterpower_selfcheck.gd/.tscn；4 份字库子集 missing == 0；全量 44 套无头自检隔离 APPDATA 下 44/44 PASS（0 SCRIPT ERROR）。
# STATUS.md · TouhouArk 交接

## 第 14 棒 · v0.1.1 纯代码止血：旧双卡清理 / 专武通行 / 账本口径与选船长特性展示（0 次 `--import`）
- 任务 1（清理废弃旧双卡，保老存档兼容）：`data/blocks/signature/frost_freezer_1x1.json` 增加 `hide_from_build_bar: true` 与 `deprecated: true`（保留 ID、字段与文件，旧存档可解析）；`marisa_broom_rack_1x1.json` 保持隐藏并标记 `deprecated: true`，现役卡为 `marisa_broom_rack_1x2`；`core/crew_forms.gd` 的进化判定过滤隐藏旧卡（仅现役专武触发/解锁进化，琪露诺唯一正统专武为 `cirno_fumo_icemaker_2x4`）；`core/crew_system.gd` 新增 `is_legacy_block()`；`core/grid_model.gd` 的专属锁判定忽略指向隐藏旧卡的旧锁，避免老存档锁死新专武；核查其余 19 名船员均无重复可见进化卡。同步更新 `test_baton2` 的新旧卡兼容断言与 `test_baton7a/7b` 中 `cirno_fumo_icemaker_2x4.json` 受保护 SHA-256。
- 任务 2（修复专武挡路）：`cirno_fumo_icemaker_2x4.json` 的 `passable` 由 `false` 修为 `true`（大型专武不再截断剖面走廊；仅保留隔墙类 `bulkhead_2x2` 与结构边设计阻挡）；新增自检验证放置后 `CrewNavigator` 可沿底部走廊左右穿行。
- 任务 3（船况账本修复与 HUD 口径统一）：`scenes/hud_ledger.gd` 把家具/羁绊/画框/天气/角色特性/事件等来源 ID 映射为真实中文显示名（保留未知源如测试注入 ID 原样）；第 18 条天气状态改为当前天气卡中文名（无卡时显示「晴朗」）；`core/artwork_system.gd` 新增 `get_mounted_count()`，第 25 条实时显示真实已挂载名作数（如 `2 / 3`）；面板改为不透明底色并显式开启 `clip_contents` 与更高 `z_index` 消除左上角透字穿模；`core/crew_system.gd` 新增 `get_next_slot_threshold_columns()`，编队条改为「甲板 X/Y 列解锁下一槽」、账本第 22 条统一「列（格）」双单位、结算页改为「甲板 X 列（Y 格）」。
- 任务 4（选船长画廊个人特性）：`scenes/navigation_overlay.gd` 在详情预览区新增「个人特性：」一行，从 `data/crew/*.json` 的既有 `role_summary` 与 `traits` 参数（及 `CrewTraits` 既有词条名）生成 21 名角色各自的非空中文效果文本，选中/悬停/聚焦实时联动；布局改为按实际固定行 + 预览预留动态计算滚动高度，1280×720 与 768×640 均不溢出、不破坏 7×3 等高卡片画廊。
- 验收：新增 `tests/test_baton14_v011_hotfix_selfcheck.gd/.tscn`（45 passed / 0 failed）；4 份字体 `fontTools` 扫描改动文件缺字 `missing == 0`；隔离 `APPDATA` 全量无头回归 **43/43 PASS、0 SCRIPT ERROR**（含新增第 14 棒 1 套 + 原有 42 套）。零触碰 `assets/sprites/`、`assets/artworks/`、`assets/fonts/`、`core/grid_view.gd`、`data/events/`、`data/artworks/`、`data/crew/`、`data/synergies/`、`data/difficulty_config.json`、`data/voyage_config.json`；未执行 `git commit / tag / reset`。

## 第 13 棒 · `v0.1.0-playable` 发布工程收口与打包就绪（纯代码 0 次 `--import`）
- 任务 1（修复 `test_baton12` 遗留 1 条断言）：`project.godot` 启用 `stretch/mode="canvas_items"` + `aspect="expand"`，1920x1080（与 1280x720 同为 16:9）下逻辑视口保持 `1280x720` 属引擎正常行为；已将 `tests/test_baton12_ui_polish_fullscreen_selfcheck.gd` 断言修正为校验 `canvas_items` + `expand` 规则下的逻辑视口一致性。
- 任务 2（全仓 `.pck` 导出兼容性审计与加固）：
  - `scenes/event_modal.gd:rebuild_illustration_index()` 先加载 `manifest` 中经 `ResourceLoader.exists` 校验的条目（不因目录枚举失败跳过），`_collect_image_files_recursive()` 优先调用 Godot 4 的 `ResourceLoader.list_directory()` 并回退 `DirAccess`（`_normalize_pck_entry_name()` 剥离 `.import`/`.remap` 后缀并去重）；
  - `core/card_loader.gd:_collect_json_files_recursive()` 剥离潜在 `.remap`/`.import` 后缀并去重；
  - `core/art_gallery_store.gd` 与 `core/save_manager.gd` 仅操作 `user://` / 存档绝对路径；全仓 `core/` 与 `scenes/` 零运行时硬编码本地磁盘路径（仅 `scenes/sandbox_mvp.gd:7` 为注释示例）。
- 任务 3（发布版体验与安全收口）：
  - `scenes/debug_panel.gd` 新增纯函数 `is_debug_panel_allowed(is_debug_build, cmdline_args)`，正式 Release 默认禁用 `F1` 测试面板，仅在调试构建或携带 `--dev` 启动参数时解锁；
  - `scenes/navigation_overlay.gd` 在 `Page.COVER` 右下角安全区新增纯 ASCII 半透明版本号角标 `CoverVersionLabel`（`v0.1.0`、`CaptionLabel` 12px、切入 `Page.TITLE` 等其他页自动隐藏）；
  - `project.godot` 补充 `config/version="0.1.0"`，确认 `config/name="TouhouArk"`、主场景 `res://scenes/m2_sandbox.tscn`。
- 任务 4（Windows 导出预设与随包资料）：新增 `export_presets.cfg`（`Windows Desktop` / `x86_64`、`include_filter="*.json,*.txt,*.md,*.cfg"`、`exclude_filter="tests/*,docs/*,STATUS.md"`、无硬编码导出路径、保留 `.uid`）；新增 `docs/RELEASE_README.txt`；`.gitignore` 兜底屏蔽 `releases/`、`*.exe`、`*.pck`、`*.zip`。
- 任务 5：新增 `tests/test_baton13_release_readiness_selfcheck.tscn/.gd`（0 全局 `class_name`）。零触碰冻结文件，0 次 `--import`，未执行 `git commit`。

## 第 12 棒 · UI 语义色/粗体深度精修 + 富文本自定义 Tooltip + 无边框全屏模式（纯代码 0 次 `--import`）
- 任务 1（`UkiyoRichLabel` 极性感知与真实粗体落地）：
  - `assets/ui/touhou_ark_theme.tres` 为 `RichTextLabel` 显式绑定 `fonts/normal_font = touhouark_serif_regular.otf`、`fonts/bold_font = touhouark_serif_bold.otf` 及 14px 默认字号/色；
  - `scenes/ukiyo_rich_label.gd` 修复 `set_text_variation()` 此前将 `bold_font` 误覆写为 Regular/Medium 的缺陷，强制兜底绑定 `touhouark_serif_bold.otf`；重构极性规则表同时覆盖「名词在前」与「数值在前」双语序（正向指标 `+` 绿 / `-` 红，负向指标 `-` 绿 / `+` 红，适配 `dark` / `washi` 双配色）；仅对数值变化量、`[需...]` 条件、9D 护栏提示、简短觉醒/专武名与关键警报词加粗 `[b][color=...]...[/color][/b]`，严禁整句加粗；`validate_bbcode_tags()` 与 `to_visible_text()` 校验全部 34 条 `[需...]` 零丢字。
- 任务 2（高频界面覆盖 + 富文本自定义 Tooltip）：
  - 在 `UkiyoRichLabel` 内新增静态工厂 `make_tooltip_panel(for_text, variant, max_width)`，新增无全局 `class_name` 的轻量悬停控件 `scenes/ukiyo_tooltip_button.gd` 与 `scenes/ukiyo_tooltip_label.gd`，保留全部既有 `tooltip_text` 纯文本契约零改动；接入羁绊徽章（`scenes/synergy_badges.gd`）、船员头像条（`scenes/hud_crew_strip.gd`）、HUD 顶/底栏及蓝图抽屉按钮（`scenes/hud.gd`）、选船长卡片（`scenes/navigation_overlay.gd`）；
  - 非按钮高频展示位升级 `UkiyoRichLabel`：`scenes/dawn_report.gd`（`reward` / `payout` 走 `dark`，`actions` 走 `washi`）、`scenes/blueprint_unlock_modal.gd`（`details`）、`scenes/navigation_overlay.gd`（`_preview_label`），并同步受影响测试的纯文本读取至 `.get_parsed_text()`（零削弱断言）；`scenes/event_modal.gd` 224 条剧情正文 `_body_label` 保持纯 `Label` 零侵入，选项按钮保留纯文本以杜绝双层重影与 224 卡高度溢出风险。
- 任务 3（无边框全屏模式 + 快捷键 + 持久化）：
  - 复用 `AudioManager`（`scenes/audio_manager.gd`）统一将音效档位与全屏状态持久化至 `user://settings.cfg`（支持测试注入隔离路径 `settings_path`）；切全屏统一采用 `DisplayServer.WINDOW_MODE_FULLSCREEN`（严禁独占全屏），切回窗口恢复进入前尺寸（默认 `1280x720`）并基于 `screen_get_usable_rect()` 居中防标题栏越界；headless 下仅更新内存与配置、跳过 OS 窗口调用；
  - `Page.SETTINGS` 新增 `DisplayModeToggle` 按钮，`AudioManager._input()` 全局响应 `F11` 与 `Alt+Enter`（标记事件已处理防穿透，并通过 `display_mode_changed` 信号实时同步设置页按钮文案）。
- 任务 4：新增 `tests/test_baton12_ui_polish_fullscreen_selfcheck.tscn/.gd`（0 全局 `class_name`）。零触碰冻结文件，0 次 `--import`，未执行 `git commit`。
- 热修补丁（第 12 棒）：
  - 修复 `tests/test_baton12_ui_polish_fullscreen_selfcheck.gd` 在 `--headless` 下因两处静态类型解析错误（`dialog._body_label is RichTextLabel` 静态类型为 `Label`、以及 `var gallery := nav.get_gallery_view()` 无法从 `Variant` 推断类型）导致脚本未编译执行 `_ready()/get_tree().quit()` 而挂起的问题，并显式标注 `report` / `bp_details` / `body_ctrl` / `gallery` 类型；
  - 扩展 `scenes/ukiyo_rich_label.gd` 的 `SIGNED_VALUE_PATTERN`、`R9a`、`R13` 同时识别 ASCII `-`、Unicode 数学减号 `−`（U+2212）与 en-dash `–`（U+2013）及多档斜杠串与 `个百分点` 单位，并补全全部 27 张羁绊卡的简写正负指标词表（如 `抢修`、`修补`、`舀水`、`排水`、`抽水`、`复电速度`、`跳闸线`、`跳闸延时缓冲`、`幸运闪避船体损伤`、`破口/底舱/外缘舱浪压进水`、`建造废料消耗`、`船体耐久损耗`）；在 `test_baton12` 新增 `"当前  抢修 +3%，复电耗时 −4%"` 与 `SynergySystem` 全量 27 卡（含全部数值档位）绿字加粗硬断言。

## 第 11 棒 · 名作池扩容 48 → 99（+51 新增拍板展名）+ 3 幅重绘换图 + 4 份 OFL 子集字体增量重打（代码/数据/测试已就绪，待本机执行一键转码导入脚本）
- 增量盘点（严格 1 对 1 核对 `artwork_cards.json` 与桌面原图）：48 张现役 + **51 张纯新增** = **99 张总池**（97 基础 + 2 隐藏差分 `art_the_son_of_man_alt` / `art_the_shining_axe`；图鉴分母按 `ArtworkGalleryView._base_ids_for_category()` 仅计基础名作，故 `46 → 97`）。三类明细：
  - `classical_art`（艺术名作）：现役 24（23 基础 + 1 差分）+ 新增 **19** = **43**（42 基础 + 1 差分）；
  - `film_tv`（影视漫画）：现役 10（9 基础 + 1 差分）+ 新增 **15** = **25**（24 基础 + 1 差分）；
  - `video_game`（电子游戏）：现役 14（14 基础）+ 新增 **17** = **31**（31 基础）。
  - 边界去重与 3 幅重绘定位：`art_grand_theft_auto_v`（`GTFⅢ`）确认为既有 48 幅之一无需重复建卡；`art_sonic_the_hedgehog`（`《刺猬索尼克》.png`，NEAREST+无损 WebP）、`art_super_mario`（`《超级马力欧》.png`，NEAREST+无损 WebP）、`art_fireboy_and_watergirl`（`《森林冰火人》.png`，LANCZOS+q84）仅原地覆盖 `.webp`，JSON 字段零改动。
- 数据、排版与测试更新：
  - `data/artworks/artwork_cards.json`：51 条新增记录全部严格覆写为拍板 `title`（一字不改，含 `It's dangerous to go alone! Take this.` 与 `野蛮与“核”平（仅限游戏）`），同步微调冲突题词；既有 48 条记录零改动，全部 `modifiers` 落于 `ALLOWED_TARGET_STATS`。
  - `scenes/artwork_gallery_view.gd` / `scenes/artwork_detail_view.gd`：长标题排版防爆保护——图鉴卡片 `name_label` 增补 `SIZE_EXPAND_FILL`、`max_lines_visible = 3` 与 `OVERRUN_TRIM_ELLIPSIS`；详情页 `title_label` 显式补齐 `SIZE_EXPAND_FILL` 并保留 `AUTOWRAP_WORD_SMART` 完整折行显示。
  - 同步更新 `tests/test_baton5_artwork_selfcheck.gd`、`tests/test_baton8_artworks_48_selfcheck.gd`、`tests/test_baton10d_prep_polish_selfcheck.gd` 中名作总数与图鉴分母断言（`48→99`、`46→97`、`23/9/14→42/24/31`），不削弱既有校验。
  - 更新 `tests/test_baton11_artworks_expansion_selfcheck.tscn/.gd`（0 全局 `class_name`）：硬性逐字断言全部 51 条新增拍板 `title`、3 幅重绘贴图可加载、`art_grand_theft_auto_v == "GTFⅢ"`、99 幅图鉴全量渲染及超长标题（#42 / #46）防爆校验。
- 本地一键管线：`E:\TouhouArk_ArtStaging\baton11_artworks_webp\run_baton11_pipeline.py`（自动兼容源目录 `前两轮\` 子目录，封装步骤 2 转码 51 张新增 + 3 张重绘替换 `.webp` 与 `artworks_manifest.json` 同步、步骤 4 `fontTools` 增量重打 4 份 OFL 字体并校验 `Ⅲ/“/”/…` 及新增生僻字 `missing=0`、步骤 5 恰好 1 次 `--import` + 隔离 `APPDATA` 跑通 4 套名作测试）。零触碰冻结文件，未执行 `git commit`。

## 第 10D 棒 · 账本按钮根因避让 + 方案 A 极简等高选船长 + 名作三分类文案更名（已封板基线 `v0.10d.1-baton10d` / `8e338d8`）
- 任务 1（账本避让天气状态条）：
  - 根因定位：`scenes/hud_ledger.gd:166` 中 `var hud: Control = get_parent() as Control`，因 `SandboxHud`（`scenes/hud.gd:2`）继承 `CanvasLayer` 而非 `Control`，该强转恒返回 `null`，导致 `_compute_safe_toggle_top()` 跳过全部检测并返回硬编码 `58.0`，直接压住同在 `y=58.0` 的 `WeatherForecastLabel`（`scenes/hud.gd:2007-2013`）。
  - 修复：改为 `var hud: Node = get_parent()`，使用 `is_visible_in_tree()` 与 `get_global_rect()` 读取 `AlertBanner`、`WeatherWarningBanner`、`WeatherForecastLabel` 并保留 `6px` 净空（常态与单警告态均位于 `SpecialBuildDrawer` 的 `offset_top = 150` 上方）。
  - 防假通过：`tests/test_baton10c_rich_ledger_selfcheck.gd:_check_ledger_toggle_no_overlap()` 移除静默 `if node != null:` 跳过，硬性断言天气条非空、`is_visible_in_tree()`、宽高 > 0、`btn.position.y >= weather_rect.end.y + 4.0` 且零相交。
- 任务 2（方案 A 极简等高选船长卡片，`scenes/navigation_overlay.gd`）：
  - 新增纯函数 `get_trimmed_portrait_region()`（`alpha >= 0.08` 四向提前退出扫描）与 `_make_trimmed_atlas()`（`filter_clip = true` 零像素拷贝），静态缓存 `_portrait_trim_cache` 仅存 `String -> Rect2i` 纯值类型，杜绝 `ObjectDB/RID` 泄漏。
  - 21 张船员卡片重排为 `Button -> MarginContainer -> VBoxContainer -> TextureRect(Portrait, 固定 74px 高, EXPAND_IGNORE_SIZE, STRETCH_KEEP_ASPECT_CENTERED) + Label(NameLabel, CaptionLabel)`，内部控件全部 `MOUSE_FILTER_IGNORE`；卡片表面仅显示角色全名，保留透明零宽 `Button.icon` 兼容既有 `test_captain_selfcheck.gd:81`；完整 `SynergySystem` 羁绊（含“刀与枪”等 15 条 `crew_pair`）保留在 Tooltip 与底部出航船况预览区。
- 任务 3（名作三分类展示文案更名）：仅更新 `scenes/artwork_detail_view.gd:CATEGORY_LABELS`（内部 ID 与 48 份作品名/JSON 零改动）：`classical_art` → `艺术名作`、`film_tv` → `影视漫画`、`video_game` → `电子游戏`；同步更新 `test_baton5_artwork_selfcheck.gd`、`test_baton7b_events_merge_selfcheck.gd`、`test_baton8_artworks_48_selfcheck.gd` 中精确字符串预期值。
- 任务 4：同步更新 `tests/test_baton10c_rich_ledger_selfcheck.gd` 方案 A 断言，新增 `tests/test_baton10d_prep_polish_selfcheck.tscn/.gd`。0 次 `--import`、0 新增 `class_name`、未执行 `git commit`。

## 第 10C 棒 · BBCode 语义上色器、船况数值账本与羁绊 Tooltip 精修（已封板基线 `v0.10c-baton10c` / `5acb76d`，38/38 全绿）
- 新增 `scenes/ukiyo_rich_label.gd`（继承 `RichTextLabel`，无全局 `class_name`，统一 `const UkiyoRichLabel = preload(...)`）：实现两段式管线（先将 `[` 转义为 `[lb]`，再单遍非重叠最长匹配执行 R0–R13 规则上色，支持 `dark` / `washi` 双配色），内置 `format_semantic_bbcode()` / `validate_bbcode_tags()` / `to_visible_text()` 静态纯函数；控件默认 `bbcode_enabled = true`、`fit_content = true`、`scroll_active = false`、`AUTOWRAP_WORD_SMART`、`MOUSE_FILTER_IGNORE` 并继承全局 Theme 四级字阶。
- 白名单接入：`scenes/artwork_detail_view.gd:_rebuild_modifiers()` 词条行、`scenes/hud.gd:_artwork_toast_label` 与 `scenes/hud_ledger.gd` 全部 28 行均已接入 `UkiyoRichLabel`。严格排除 `scenes/event_modal.gd` 的 `EventBodyLabel`（224 条事件剧情正文零改写）。
- 新增 `scenes/hud_ledger.gd` 并挂载至 `scenes/m2_sandbox.gd` 主 HUD 下（`HudLedger`）：严格按 `docs/overnight_audit_9c_10_balance.md` §4.8 实现 7 组 28 行实时船况数值账本，通过 `ModifierStack.entries_for()` 展示修正来源与 9D 护栏生效提示（`scrap_cost_mult >= 0.5`、`scrap_gain_mult <= 2.0`、`scrap_daily_bonus <= 12.0` 等）；默认折叠且折叠态零查询，展开态 `>=0.25s` 节流刷新，`PanelContainer + ScrollContainer` 适配 `1280x720` 与 `768x640` 并支持 `Esc` 收起。
- 羁绊徽章 Tooltip 精修：`core/synergy_system.gd` 增补只读 `tier_counts`；`scenes/synergy_badges.gd` 新增 `format_tier_ladder_tooltip()` 动态输出完整档位阶梯与满档人数（如“档位：2 / 3 / 4 人（满档 4 人）· 第 1 / 3 档”），保留 10A 多档分母与铜/银/金阶梯描边逻辑不变。
- 前置本机验证记录（热修前）：`fontTools 4.66.1` 扫描 4 份子集字体共 266 个非 ASCII UI 字符均 `missing=0`；全量 38 场无头回归 37/38 通过（0 `SCRIPT ERROR`、0 leak、`saves_unchanged=True`），唯一失败项 `test_baton10c`（`61 passed, 1 failed`）系 `event_modal.gd` 对 21 张招募卡追加纯文本后缀，已修复测试断言。
- 封板前实机热修（纯代码 0 次 `--import`）：
  1. 修复左上角 `LedgerToggleButton` 遮挡天气状态条（`WeatherForecastLabel`）：在 `scenes/hud_ledger.gd` 新增 `_compute_safe_toggle_top()` 与 `_sync_toggle_position()`，动态锚定在顶栏、`AlertBanner`、`WeatherWarningBanner` 与 `WeatherForecastLabel` 正下方（留 6px 间距，折叠态仍零 `ModifierStack` 查询），面板顶部同步下移并保留 `1280x720` / `768x640` 视口内收约束。
  2. 修复出航整备页漏显「刀与枪」等 `crew_pair` 羁绊：在 `core/synergy_system.gd` 保留 `tag_text()` 原有契约不变，新增只读单一数据源方法 `synergy_names_for_card()` 与 `all_synergy_text()`（覆盖全部 `tag` 与 `crew_pair` 羁绊）；`scenes/navigation_overlay.gd` 的 21 人选船长卡片与底部出航船况预览统一改读该接口，卡片按行宽紧凑排布避免 7×3 溢出。
  3. 同步在 `tests/test_baton10c_rich_ledger_selfcheck.gd` 补充两项硬性断言：`1280x720` 与 `768x640` 下 `LedgerToggleButton` 与顶栏/天气条/蓝图条/`ShipReadout`/底栏零相交；遍历全部 21 名船员验证出航页卡片、Tooltip 与底部预览羁绊集合与 `SynergySystem` 一致且铃仙/妖梦均含「刀与枪」。
- 新增专项无头测试：`tests/test_baton10c_rich_ledger_selfcheck.tscn/.gd`。0 次 `--import`，未触碰冻结文件与既有 JSON，未执行 `git commit`。

## 第 10B 棒 · 实景方舟两幕动态封面 + 21 全员可选船长精准收口热修（本机已验收封板）
- 根治封面首帧红方块占位符（`test_baton10b` 唯一失败项）：定位精确根因为 `core/grid_view.gd` 的 `_art_player_sprite` 在 `_update_player_art()` 内懒创建，而 `show_cover()` 首帧冻结沙盒导致 `_process()` 从未运行，故 `_art_player_sprite` 为 `null` 并触发提前返回。已在 `scenes/captain_form_view.gd:refresh_now()`（零改动冻结文件 `core/grid_view.gd`）中于 `sprite == null` 时主动调用 `_view._update_player_art()`，并兜底同步 `_player._rect` / `_player._label` 显隐，确保封面首帧即渲染真实船长立绘且彻底隐藏占位方块。
- 修复第二幕 7×3 卡片底行垂直裁切（`test_wave2` 7 项失败）：
  - 根因：`CaptainScroll` 此前仅按 `rows * (CAPTAIN_CARD_SIZE.y + gap)` 估算 3 行高度（约 354px），低估了 5 行文本卡片（立绘 + 角色名 + 4 羁绊标签）的真实最小高度，导致第 3 行 7 张卡片溢出 `CaptainScroll` 底边。
  - 修复（`scenes/navigation_overlay.gd`）：`_layout_captain_choices()` 改为取 `maxf(est_height, _captain_options.get_combined_minimum_size().y) + 4.0` 并受 `max_height` 约束（1280×720 下 `reserve_y = 230` → 490px 上限；768×640 下 `reserve_y = 270` 保持可滚动）；同时微调卡片 `icon_max_width 52 → 44`、上下内边距 `6 → 4px`、`CAPTAIN_CARD_SIZE.y 114 → 108`（保留 12px `CaptionButton` 字体与 3 行羁绊清晰显示）。
  - 同步保留此前垂直压缩：外边距 `16 → 6px`、`_box` 间距 `12 → 6px`、`PrepPreview` 紧凑 2 行且上下内边距 `4px`、隐藏冗余 `_details` 与空 `_status`。
- 修正 `_tmp_run_baton10b.ps1` 结果解析正则：兼容 `RESULT:\s*(\d+)\s+passed,\s*(\d+)\s+failed` 与 `\[[^\]]+\]\s*passed=(\d+)\s+failed=(\d+)` 两种格式，消除对 `test_baton10a_theme_synergy_selfcheck.tscn` 的误报。
- 保留前置 10B 热修成果：21 全员可选船长、预览区通过 `_host._event_system.block_catalog` 读取 `BlockDefinition.display_name` 显示中文专武名、`COVER` / `TITLE` / `SETTINGS` 三页隐藏主 HUD。0 次 `--import`，未触碰冻结文件，已封板基线 tag `v0.10b-baton10b`（37/37 无头回归全绿）。

## 第 10A 棒 · 字体子集化、全局浮世绘和纸 Theme 与羁绊徽章修复
- 字体子集化与白名单合流：使用本机 Python + `fontTools 4.66.1` 对 `SourceHanSerifSC-{Bold,SemiBold,Regular}.otf` 与 `LXGWWenKai-Medium.ttf` 子集化并合规去 RFN 重命名（暂存区输出 `E:\TouhouArk_ArtStaging\baton10_fonts\subset_out\`），仅白名单合流 4 份字体至 `assets/fonts/`，授权文件与 OFL 1.1 声明落盘 `assets/fonts/LICENSES/`。全仓 405 份 `.json/.gd/.tscn` 共 2,499 个唯一可打印字符覆盖率均达 **100.00%（0 缺字）**，0 RFN 违规。
  - `touhouark_serif_bold.otf`：1,674.71 KB（1.635 MB），5,186 字形，100.00%
  - `touhouark_serif_semibold.otf`：1,644.28 KB（1.606 MB），5,186 字形，100.00%
  - `touhouark_serif_regular.otf`：1,629.70 KB（1.591 MB），5,186 字形，100.00%
  - `touhouark_kai_medium.ttf`：1,192.62 KB（1.165 MB），3,220 字形，100.00%
- 全局浮世绘和纸 Theme：新建 `assets/ui/touhou_ark_theme.tres` 并注册 `project.godot` 的 `gui/theme/custom`，定义 4 级字阶与和纸/墨蓝语义色板（正文 14px `#e8dcc0` / 和纸墨色 `#202737`、标题 26px `#e6cf96`、副标题 16px `#d6c49c`、标注 12px `#9aa7ba`）及 Panel/Button/TooltipPanel/TooltipLabel 样式。按 `docs/overnight_audit_9c_10_balance.md` §3.3 完成清册 A（12 份 `scenes/*.gd`）、清册 B（保留冻结 `core/grid_view.gd` 未触碰及世界空间/锁定 HUD 字号并继承新字体）、清册 C（6 处 `ThemeDB.fallback_font` 改用预加载子集字体资源，2 处独立 Tooltip `Theme.new()` 改为继承全局 Theme）。
- 羁绊徽章分母修复与阶梯描边：`core/synergy_system.gd` 徽章字典增补向后兼容只读字段 `top`、`tier_index`、`tier_count`；`scenes/synergy_badges.gd` 主徽章与折叠胶囊分母改用 `int(item.get("top", tier.count))`、Tooltip 增补「档位　第 x / y 档」、接入 5 态阶梯描边与字色（未激活/白昼休眠/铜/银/金，不改盒尺寸与内边距）。同步更新 `tests/test_m4_step3_synergy_roster_selfcheck.gd` 与 `tests/test_baton6c_synergy_refactor_selfcheck.gd` 断言，新增专项自检 `tests/test_baton10a_theme_synergy_selfcheck.tscn/.gd`（29 passed, 0 failed）。
- 导入与全量回归：本棒恰好执行 1 次 `godot --headless --import`（exit 0，0 报错，4 份子集字体成功导入）；隔离 `APPDATA` 串行跑通全量 **36/36** 场 `tests/test_*.tscn`（01–26 场合计 5,896 passed；27–36 场补跑核验合计 2,193 passed，**总计 8,089 passed / 0 failed / 0 SCRIPT ERROR / 0 leaks**），核验真实 `user://` 存档哈希未变化（`saves_unchanged=True`）；收尾核查 `E:\TouhouArk\Microsoft\` 已不存在，仓库根目录无残留临时 `.txt` 日志。未执行 `git commit`。

## 第 9D 棒 · 同伴性能与数值护栏
- 同伴调度采用曼哈顿距离前三候选、不可达顺延、本轮路径复用与 0.75 秒周期重评。生成灾害、任务失效、跳闸和可工作的空闲同伴保留即时调度。白昼最多抽查 4 个站位。
- 巨浪第 4 夜进入天气池。瞬时破窗灌水在 6 列以上继续随舱宽稀释，复电后下游泵享 4 秒宽限。13 列双窗夹具由 58% 升至 70.31%。
- 招募按实际列数 0／9／15／24／32／42／54 解锁，早期 HUD 保持双排计格。核对 21 张专武卡，8 张降 1 玉。爱丽丝工坊架注明同层分舱造泵要求。
- 水电、船体、船员作业和废料消费点已接入护栏。基础泵速 2.0、DD 上限 2.6。9D 极简补丁将 `scrap_daily_bonus` 上限调至 12，先钳制再乘产出倍率，小恶魔书推车完整发放 +6。第 10 棒可调用只读的 `ModifierStack.entries_for()`。
- 主风洞每组 5 个同号种子，15 天，dt 0.1 s。已验证风洞 APPDATA 隔离，真实存档哈希前后一致。

| 9D 改前 → 改后 | 平均存活夜数 | 平均专武 | 自然最大船员 | 满编第 15 夜 AI ms |
|---|---:|---:|---:|---:|
| A / easy | 4.6 → 6.6 | 0 → 0 | 1 → 1 | — |
| A / normal | 2.4 → 3.6 | 0 → 0 | 1 → 1 | — |
| B / normal | 7.4 → 8.8 | 1.6 → 1.4 | 3 → 3 | — |
| C / easy | 15.0 → 13.8 | 3.0 → 2.2 | 未测 → 5（另跑 3 个自然样本） | 110,723 → 3,803（4 个满编样本） |

- C/easy 自然对照 3/3 完成 15 夜，船员峰值 4／5／4 人。5 人样本第 12 天达到 24 列并解锁第 4 个同伴槽。跨层选址补测的三种子分别建成 5／2／3 件，存活 15／9／15 夜。4～6 件已在一例实机达到，原策略均值仍为 2.2 件。
- 35 场串行回归及受影响场景复验完成，共 8,060 passed，0 failed，0 SCRIPT ERROR，0 运行时 ERROR，0 leaks。两场触发初始时限的界面自检均已用较宽时限复验通过。0 次无头导入，未提交。26 段风洞均从独立 APPDATA 正常结束，无截断，期间两份真实存档文件的 SHA-256 前后一致。
- 核查覆盖天气自然准入与强制预报、10／13 列破窗、2.0 基础泵速、首次跳闸和手动／自动复位、同舱泵建造限制、旧存档槽位与祈愿次数、DD 上限及日结倍率。第 10 棒接续船况数值账本。
- 极简补丁验收：Baton 6B／7A／7B 共 508 条断言通过，随后全量 35 场串行通过 8,060 条断言，0 failed、0 SCRIPT ERROR、0 运行时 ERROR、0 leaks。隔离运行前后真实存档哈希一致。0 次无头导入，未提交。

## 当前里程碑
- 第 9C 棒施工完成（待总导演审核封板）：白名单合流 4 张 2× 高清甲板/栏杆/悬挑 PNG；接入高清栏杆平铺与合并悬挑段；圆舷窗托件改暗木；吃水刻度去饱和调细；承重柱欠支权重上调至 2.0；两段式宽船相机取景落地。全量 35 项回归 7984 passed / 0 failed / 0 SCRIPT ERROR / 0 leak；本棒仅执行 1 次 `--import`（4 张重导，exit 0），未执行 git commit。

## 本棒核心文件
- 贴图（`assets/sprites/hull/`）：新增 `deck_railing_tile.png`（128×68）、`deck_railing_post.png`（10×68）、`cantilever_deck_1cell.png`（128×159）、`cantilever_deck_2cell.png`（256×159）及 `.import`；`data/art_manifest.json` 新增 `exterior_deck` 区块登记 4 路径。冻结文件 `core/grid_view.gd`、`core/flood_system.gd`、`assets/sprites/batch1~3/` 未触碰，无 `batch4`。
- `scenes/exterior_deck_view.gd`：保留 `ExteriorDeckView` / `GridView` 子节点 / `Z_LAYER.SEAM` / `get_roof_railing_runs()` 契约；`_draw_roof_run()` 按 run 宽平铺 128×68 栏板（64×34/格）、两端画 10×68 端柱，柱脚与栏板底缘均落 `surface_y=(row+1)*cs`，缺图回退程序化；新增 `get_cantilever_segments()` 按母墙侧合并 1/2 格段并记录 `dir=±1`，以母墙外缘为原点、朝左水平镜像，挑板底面落 2F 地面线（448）；斜撑下摆若下方为 `WINDOW` 或低于船底则裁至挑板底缘，保证不遮挡下层圆舷窗、不穿出船底（完整斜撑底 487.5 < 船底 576）。
- `scenes/ship_hull_ornament.gd`：`_draw_sills()` L 形框/斜撑线宽 10/7/2 → 6/4/1，主色改 `_wood.shadow`，橙红漆线改 `shadow` 1.4px 细线，4 圆钉 3.4/1.9 → 2.4/1.2 并压暗；`refresh()` 内同步相机外挂外伸量与 `viewport_edge_margin=8.0`（初始 `O_L=171 / O_R=193`）。
- `core/camera_rig.gd`：`CAMERA_CONFIG` 新增 `ornament_overhang_left/right`、`viewport_edge_margin`（默认 0.0）；`compute_safe_overview_frame()` 两段式缩放与 `center.x = hull_center.x + (O_R-O_L)/2` 包络居中，保留 `z_hull` 首段与 0.55 保底。
- 配置：`data/sea_visual_config.json` draft_marks `6.5/4.0/3.0/1.6`、`draft_white d9c9a4`、`draft_red 9c6a55`（刻度数 9 未动）；`data/ship_physics_config.json` `undersupported_hole_weight 1.45 → 2.0`（核查 tests 无 1.45 硬编码断言，欠支建造/徽章行为未动）。
- 测试：`tests/test_baton4_selfcheck.gd` 新增 9C 高清贴图/悬挑段、768×640 初始缩放严格 1.0、1280×720 下 14/15/16 列外挂完整入屏且缩放 ≥0.55（1203 → 1240）；其余 34 项无回归。`tests/diag_balance_sandbox.gd.uid` 为本次 `--import` 自动补齐副产物。

## 实测与封板
- `--import` 恰好 1 次：仅重导入 4 张新 PNG，exit 0，0 错误；全量 35 项 `tests/test_*.tscn` 逐场 exit 0，合计 7984 passed / 0 failed / 0 SCRIPT ERROR / 0 运行时 ERROR / 0 leak。
- 9C 新单测实测：768×640 初始 4 列船 `z=1.0`；1280×720 下 14 列 `z=1.0`（外挂两端屏 x=[10,1270]）、15 列 `z=0.955`、16 列 `z=0.911`，船尾木舵与船首外端均完整落入视口并保留 ≥8px 边距。

## 已知事项 / 待决（待 F5 实机确认）
- 2F 悬挑正下方为 `WINDOW` 格时，为避免斜撑遮挡圆舷窗，挑板底缘以下斜撑被裁除（仅保留上部栏杆/挑板/壁挂上铁件）；下方为开阔空域时保留完整斜撑，建议 F5 确认观感取舍。
- 建议 F5 目检：高清栏板 4 格平铺无缝与端柱脚落线、左挑台镜像后壁挂铁件贴墙、暗木托件与朱红舷缘观感、吃水刻度去饱和后的辨识度、宽船 14~16 列外挂完整入屏与 30 列满宽 0.55 保底。

## 第 9C 棒热修（悬挑无限外挑 + 简支廊桥）
- 纯代码热修（0 次 `--import`，未执行 `git commit`，未触碰冻结文件）：
  - `core/m2_deck_ops.gd`：修正 `check_build_cantilever()` 的 `run` 回溯逻辑，改为从 `cell` 向支撑侧连续回溯已建挑台格，锁定 2F 与 1F 屋顶错位船型下单侧纯悬挑绝对封顶 `max_cells`（2 格）；新增 `_is_in_bridge_gap()` 与只读 `is_cantilever_bridge(cell)`，支持同层双端实体支撑夹持且跨度 `<= max_cells` 的空档（1 格/2 格）作为简支廊桥建造（非空档低层屋顶格仍被拦截）；`_has_outer_cantilever()` 对廊桥格返回 `false`，拆除不卡 `ERR_CANTILEVER_CHAIN`。
  - `scenes/exterior_deck_view.gd`：`get_cantilever_segments()` / `_build_cantilever_segment()` 标记 `is_bridge` 并强制 `brace_clipped = true`，仅保留挑板与护栏（`0..CANTILEVER_BOARD_BOTTOM_PX`），程序化回退同步省略斜撑。
  - `core/furniture_space.gd`：新增 `&"cantilever_bridge": "廊桥仅限通行，不可放置家具"`，占位包围盒覆盖任意 `ops.is_cantilever_bridge(...)` 格即拒绝放置（不动外侧普通挑台家具域）；确认 `check_build_upper_deck()` 已拦截挑台/廊桥上方加盖，`CrewNavigator.can_stand()` 已支持屋顶↔廊桥↔屋顶连通。
  - `tests/test_baton4_selfcheck.gd`：新增 `_test_baton9c_cantilever_hotfix_and_bridge()`（1240 → 1280），覆盖错位 2 格封顶、1/2 格廊桥建造与寻路、3 格空档拦截、家具/加盖硬锁、无斜撑渲染元数据与无卡锁拆除。
- 实测：全量 35 个 `tests/test_*.tscn` 串行回归通过（`failed_scenes=0`、`script_error_scenes=0`、`leak_scenes=0`）。
