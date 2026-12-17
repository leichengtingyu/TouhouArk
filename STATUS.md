# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒完成：T 平台升级为透水栈桥（层间 open H-Edge 正下方可铺）；1×1 轻量家具、`allows_platform_pass` 卡带、平台/竹梯共存、平台单向速降与无梯禁爬；白昼船长方向键/点击寻路、同伴巡舱与残水/破洞协作，昼夜切换不瞬移；露天顶甲板、舷侧外挂槽、和风悬造挑台接入 `placement_zone`，不进入室内分舱 BFS；四档难度由独立配置表纯倍率驱动，Normal 保持 1.00× 零偏移。
- 第4.5A 棒完成：
  - 水体分舱升级为「液面连通水盆 Basin + 高位溢流」确定性结算：仅有水格经水平 open V-Edge、同层顶空或双向有水的层间 open H-Edge 连通为同一水盆；倒 U 型空气连通不再跨完好薄水隔墙瞬移积水；低洼水盆填满至溢流口后才经 3F 水平漫过隔墙顶部并从敞开的 H-Edge 豁口倾泻落入低位水盆，同步触发 `CabinWaterFX` 单格倾泻水柱；拆除 V-Edge 仍横向平衡持平；全船总水量严格守恒。
  - 水位百分比标签按独立液面水盆归属：有水水盆锚定在有效水位段最左上角有水格，干燥房间按同层独立房间标注 `0%`，不再被头顶打通的多层干燥甲板拽出视野或甩出屏幕；`StructuralSupportOverlay` 角标增加与水位标签的碰撞避让（优先水平并排，空间不足垂直错位，净距 6px），并暴露角标 Rect 供自检查询。
  - 4 名早期船员贴图/身高、四档难度、exclusive_group、远景海平线与动态下沉封顶、圆舷窗前浪、底龙骨/船首尾接缝、`structural_support` 数值规则、顶甲板/挑台/外挂槽与白昼移动逻辑均未改动；未触碰 `E:\TouhouArk_ArtStaging\`。

## 核心文件
- 难度：新增 `data/difficulty_config.json`、`core/difficulty.gd`；接入 `core/voyage.gd`、`game_cycle.gd`、`scrap_economy.gd`、`ship_physics.gd`、`save_manager.gd`、`scenes/m2_sandbox.gd`、`voyage_session.gd`、`navigation_overlay.gd`、`hud.gd`、`dawn_report.gd`。
- 平台/白昼/外延：`core/m2_deck_ops.gd`、`grid_model.gd`、`furniture_space.gd`、`crew_navigator.gd`、`crew_system.gd`、`grid_view.gd`、`camera_rig.gd`、`entities/player/player.gd`、`entities/blocks/block_definition.gd`、`block_catalog.gd`、`scenes/build_controller.gd`、`m2_sandbox.gd`；新增 `scenes/exterior_deck_view.gd`。
- 卡带/配置：`lightning_vane_mast_1x1.json` → `["roof","cantilever"]`，`outrigger_pontoon_1x1.json` → `["external_mount"]`；`m2_config.json` 增挑台成本/返还，`ship_physics_config.json` 增 `cantilever.max_cells`。
- 4.5A 水盆溢流与标签排版：`core/flood_system.gd`（`WaterBasin`、自底向上水盆结算与高位溢流、v3 按格填充快照与旧式水位快照兼容）、`scenes/cabin_water_fx.gd`（按水盆渲染分组 + 溢流单格水柱消费）、`core/grid_view.gd`（独立水盆标签/干舱房间标注/标签 Rect 查询）、`scenes/structural_support_overlay.gd`（结构欠支角标避让与绘制 Rect 查询）、`scenes/power_overlay_view.gd`（水位标签集合避让）。
- 自检：新增 `tests/test_baton4_selfcheck.gd/.tscn`；`tests/test_baton3_selfcheck.gd` 新增 4.5A 专项回归（倒 U 型防翻水、高位溢流与全船守恒、拆 V-Edge 横向平衡、3F 水位标签与结构欠支角标 Rect 严格不相交且净距 ≥4px、干燥 3F~4F 打通后 2F 有水盆地标签仍停留 2F 有效坐标）；`tests/test_m2_step2_selfcheck.gd` 更新旧标签锚点断言以匹配「有水盆地锚定 + 干燥房间独立 0% 标注」。同步更新 `test_baton2`、`test_cabin_edges`、`test_m2_step1/2/3`、`test_m3_art`、`test_m4_step3b_portal`、`test_ux4`、`test_wave2_content_merge`。

## 自检与待验
- Godot 4.7.2 `--headless --import` 退出码 0、0 ERROR / 0 SCRIPT ERROR。
- 全部 28 个 `tests/*.tscn` 退出码 0，4642 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR（`test_baton3_selfcheck` 299 项、`test_m2_step2_selfcheck` 381 项、`test_baton4_selfcheck` 151 项）。
- 未做窗口人工目测；待 F5 实机确认倒 U 型隔墙阻水/高位溢流瀑布表现、3F 角标并排/错位观感与标签锚点。

## 下一步
- F5 实机目测并微调倒 U 型高位溢流表现、水位标签与结构欠支角标排布，以及外延视觉、平台竹梯手感与难度倍率。
