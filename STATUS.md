# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3 Step 2b 完成：白昼硬封顶行动点 AP（`scenes/hud_day_actions.gd` + `data/m2_config.json`，`1` 起步、`>=24` 格 `+1`、硬封顶 `2`，支持打捞与零弹窗稳健祈愿）+ 含芯片灾害夜无伤奉纳玉 `+1` 保底 + 奉纳玉里程碑/限定家具数据闭环（`data/blocks_data.json` 扩展 `spirit_jade_cost`/`max_per_ship`/`required_flag`/`passive_modifiers` 与 `shrine_bell_1x1`/`seawater_filter_1x1`，完整接入 `BuildController` 双货币校验/撤销退玉与 `FloodSystem` `ModifierStack` 分舱/全船被动修饰器，严格 `core/grid_view.gd` 与既有 `assets/sprites/` 0 改动）
## 2. 本轮创建/修改的核心文件
- 新增：`scenes/hud_day_actions.gd`
- 修改：`data/m2_config.json`、`data/blocks_data.json`、`core/build_controller.gd`（实际位于 `scenes/build_controller.gd`）、`core/flood_system.gd`、`scenes/hud.gd`、`scenes/m2_sandbox.gd`、`tests/test_m3_events_selfcheck.gd`、`STATUS.md`
## 3. 已知问题 / 待手动验证
- 全量回归（10 套 `.tscn`）：核心 61/0、建造 38/0、夜间 44/0、M1 148/0、M2 Step1 991/0、M2 Step2 436/0、M3 美术 275/0、M2 Step3 346/0、M3 天气 60/0、M3 事件 125/0，合计 2524 项 0 失败
- 建议编辑器 F5 实机复核：白昼右下角行动点面板（打捞/祈愿）、含芯片灾害夜无伤黎明奉纳玉保底与限定家具解锁显露/双货币建造撤销退玉
## 4. 下一步
- 推进 M3 Step 3（全船局内存档/读档整合或后续波次/商店扩展，按 `AGENT.md` 规范持续推进）
