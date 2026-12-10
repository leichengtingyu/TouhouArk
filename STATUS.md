# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M1 白盒最小闭环 · 第 3 轮「黑夜危机 + 白盒小人 + 昼夜闭环」：已完成，等编辑器手动验收
## 2. 本轮创建/修改的核心文件
- entities/player/player.gd（新增：格子步进玩家，地面/梯子约定、阻挡与减速、仅黑夜可动）
- entities/hazards/interactable.gd（新增：可交互契约 + 闪烁色块与进度条占位）
- entities/hazards/hazard_leak.gd、hazard_window.gd（新增：破洞漏水 / 撞窗威胁）
- entities/hazards/hazard_manager.gd（新增：定时生成、上限、不重叠校验、修复/爆发/战报）
- core/deck_layout.gd（由 scenes/ 迁入 core/，补地面行 / 梯子行 / 舷窗查询）
- core/event_bus.gd（新增 hazard_spawned / repair_progress / resolved / hull_changed / night_report）
- data/m1_config.json（crisis 段补 max_active / repair_seconds / breach_seconds / hull_max）
- scenes/hud.gd（修好选中方块初始化时序；新增船体与夜间战报显示）
- scenes/sandbox_mvp.gd（串通玩家 + 危机 + HUD）、tests/test_night_selfcheck.gd + .tscn（新增 44 项）
## 3. 已知问题 / 待手动验证
- 无头实跑：核心 61/0、建造 38/0、夜间 44/0；主场景 headless 连跑 100 秒（覆盖白昼→黑夜）无报错
- 夜里危机上限 4 个、25 秒未修会爆发扣船体（3 点），默认值都在 m1_config.json
- 待编辑器手动验证：小人移动/爬梯、被自建阻挡箱挡住、减速垫减速、E 长按救火、结算战报与次日清场
## 4. 下一步
- 等手动验收通过后进入第 4 轮：M1 收尾（危机类型与结算细化），再谈 M2 / M3
