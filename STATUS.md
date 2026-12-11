# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3 Step 2a 完成：双货币底座（`scrap` + `spirit_jade` 奉纳玉）+ 通用声明式事件引擎（`EventCardRegistry` + `EventSystem`）+ 中枢 `sim_dt` 冻结与输入优先级栈 + 独立 P 社事件弹窗 UI（`EventModal`），`core/grid_view.gd` 与 `assets/sprites/batch1~3` 严格 0 改动
## 2. 本轮创建/修改的核心文件
- 新增：`data/events.json`（6 张首批事件卡）、`core/event_card_registry.gd`、`core/event_system.gd`、`scenes/event_modal.gd`、`tests/test_m3_events_selfcheck.gd`、`tests/test_m3_events_selfcheck.tscn`
- 修改：`core/event_bus.gd`、`core/scrap_economy.gd`、`scenes/hud.gd`、`scenes/m2_sandbox.gd`
## 3. 已知问题 / 待手动验证
- 全量回归：核心 61/0、建造 38/0、夜间 44/0、M1 端到端 148/0、M2 Step1 991/0、M2 Step2 436/0、M3 美术 275/0、M2 Step3 346/0、M3 天气 43/0、M3 事件 61/0，合计 2443 项 0 失败
- 注：头牌卡插图键 `evt_special_seawater_filter` 目前走复古和纸占位框（正式事件插图导入与主动打捞入口留待 M3 Step 2b 接入）
- 建议编辑器 F5 实机校验：顶栏 `奉纳玉 0` 安全区宽度、P 社弹窗和纸样式与 `F3` 白盒态切换
## 4. 下一步
- 推进 M3 Step 2b（打捞交互入口 / 奉纳玉商店或事件消耗节点，以及正式事件插图资源对接）
