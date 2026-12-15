# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒完成：T 平台升级为透水栈桥（层间 open H-Edge 正下方可铺）；1×1 轻量家具、`allows_platform_pass` 卡带、平台/竹梯共存、平台单向速降与无梯禁爬；白昼船长方向键/点击寻路、同伴巡舱与残水/破洞协作，昼夜切换不瞬移；露天顶甲板、舷侧外挂槽、和风悬造挑台接入 `placement_zone`，不进入室内分舱 BFS；四档难度由独立配置表纯倍率驱动，Normal 保持 1.00× 零偏移。

## 核心文件
- 难度：新增 `data/difficulty_config.json`、`core/difficulty.gd`；接入 `core/voyage.gd`、`game_cycle.gd`、`scrap_economy.gd`、`ship_physics.gd`、`save_manager.gd`、`scenes/m2_sandbox.gd`、`voyage_session.gd`、`navigation_overlay.gd`、`hud.gd`、`dawn_report.gd`。
- 平台/白昼/外延：`core/m2_deck_ops.gd`、`grid_model.gd`、`furniture_space.gd`、`crew_navigator.gd`、`crew_system.gd`、`grid_view.gd`、`camera_rig.gd`、`entities/player/player.gd`、`entities/blocks/block_definition.gd`、`block_catalog.gd`、`scenes/build_controller.gd`、`m2_sandbox.gd`；新增 `scenes/exterior_deck_view.gd`。
- 卡带/配置：`lightning_vane_mast_1x1.json` → `["roof","cantilever"]`，`outrigger_pontoon_1x1.json` → `["external_mount"]`；`m2_config.json` 增挑台成本/返还，`ship_physics_config.json` 增 `cantilever.max_cells`。
- 自检：新增 `tests/test_baton4_selfcheck.gd/.tscn`；同步更新 `test_baton2`、`test_cabin_edges`、`test_m2_step1/2/3`、`test_m3_art`、`test_m4_step3b_portal`、`test_ux4`、`test_wave2_content_merge`（屋顶/外挂槽/巡舱/传送门几何的新断言）。
- 只读未改：`cabin_water_fx.gd`、`cabin_water.gdshader`、分舱 BFS、连续液面插值本体、动态下沉封顶、结构承重/海面、exclusive_group、4 名早期船员美术；未触碰 `E:\TouhouArk_ArtStaging\`。

## 自检与待验
- Godot 4.7.2 无头导入退出码 0；全部 28 个 `tests/*.tscn` 退出码 0，4589 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR。
- `test_baton4_selfcheck` 151 项：四档资源/灾害刷新/破洞进水/吃水/夜长/无尽压力/奉纳玉、Normal 零修正、旧档回退、开局选择器与确认、平台与卡带字段、白昼移动/寻路/同伴巡舱协作、屋顶登顶/外挂移槽/挑台限长与拆除、屋顶/挑台移动速度。
- 未做窗口人工目测；待 F5 实机确认顶甲板/悬造挑台视觉、平台竹梯通行手感与四档难度节奏。

## 下一步
- F5 实机目测并微调外延视觉、平台竹梯手感与难度倍率。
