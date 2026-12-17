# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒完成：T 平台升级为透水栈桥（层间 open H-Edge 正下方可铺）；1×1 轻量家具、`allows_platform_pass` 卡带、平台/竹梯共存、平台单向速降与无梯禁爬；白昼船长方向键/点击寻路、同伴巡舱与残水/破洞协作，昼夜切换不瞬移；露天顶甲板、舷侧外挂槽、和风悬造挑台接入 `placement_zone`，不进入室内分舱 BFS；四档难度由独立配置表纯倍率驱动，Normal 保持 1.00× 零偏移。
- 第4.5A 棒完成：
  - 水体分舱升级为「液面连通水盆 Basin + 高位溢流」确定性结算：仅有水格经水平 open V-Edge、同层顶空或双向有水的层间 open H-Edge 连通为同一水盆；倒 U 型空气连通不再跨完好薄水隔墙瞬移积水；低洼水盆填满至溢流口后才经 3F 水平漫过隔墙顶部并从敞开的 H-Edge 豁口倾泻落入低位水盆，同步触发 `CabinWaterFX` 单格倾泻水柱；拆除 V-Edge 仍横向平衡持平；全船总水量严格守恒。
  - 4.5A 专项修复（水体/表现/角标/拆除悬停）：
    - `FloodSystem`：新增合法下泄边 `_is_open_water_drop()`（复用 `edge_card_between`/`blocks_water_at`，透水平台保持可下泄）与可追溯 BFS 路径 `_find_gravity_path()`（固定 DOWN→LEFT→RIGHT，禁止 UP，逐段检查水路与 open H-Edge）；`_settle_compartment()` 补全重力转移与稳定性复核，删除全舱比例放大校正；新增按真实洞口聚合的 `_pending_water_transfers` 与 `consume_water_transfers()/clear_water_transfers()`（同份水经多层洞口逐段记录，`gravity` / `overflow` 区分）；排水改为锚点所在层同层连通区域局部排水（`manual_bail`/`crew_bail`/有效泵默认局部，`set_level_at` 保留全舱模式），下层舀水/抽水后由上层经真实洞口回填；`restore_snapshot()/drain_all()/setup()` 同步清理待消费事件。
    - `CabinWaterFX`：新增水盆归属渲染分组签名 `_group_signature`（成员格/物理连通变化即重建，日常抽水注水不打断插值），重建时继承当前渲染量并支持连续目标不跳变，插值收敛后合并过渡临时分组；每帧统一消费真实流动事件，同一洞口复用并续期活动水柱，停水后自然淡出；`_downward_surface_y()` 改为逐格检查实体楼板/阻水卡/无效格，删除强制 10px 穿透段；暴露水面判定按实际竖直连通边修正。
    - 唯一角标总线：`FloodSystem` 新增只读 `WaterDisplayGroup` 与 `get_water_display_groups()`（湿盆吸收所属房间干格；单低盆归属的干燥扩展层归入该盆；倒 U 干桥共享不复制标签且不重复计容量；稳定空间 key）；`GridView` 新增 `_badge_rows` + `_badge_generation` 唯一权威缓存，`refresh_water()` 统一创建/复用/核销，拓扑变化立即隐藏并从场景树摘除旧 Label，视野内最左上角湿格锚定（含相机平移缩放与 HUD 遮挡换算），状态徽章固定横排 `[百分比] 6px [结构欠支] 6px [过载缓冲]`；移除 `PowerOverlayView` 与 `GridView._process()` 的重复徽章定位，`StructuralSupportOverlay` 只按 GridView 提供的矩形绘制并支持同组多欠支层去重。
    - 拆除悬停：`BuildController` 新增 `_pick_removal_target()` 显式返回 `{cell, edge}`，薄墙使用 `floor_cell` 归一化并检查 `has_v_edge/bulkheads`，距离优先/等距优先薄墙；显式 edge 贯穿悬停、预览与点击，`_emit_preview()` 缓存键加入工具模式与接缝类型；内部甲板仍返回 `ERR_NOT_OUTERMOST`。
  - 水位百分比标签按显示分组唯一归属：有水组锚定有效水位段最左上角有水格，干燥组按独立房间/竖向连通空间标注 `0%`，不再出现同舱重复角标、旧标签残影与徽章跳动；角标行位置统一由 `GridView` 决定。
  - 4 名早期船员贴图/身高、四档难度、exclusive_group、远景海平线与动态下沉封顶、圆舷窗前浪、底龙骨/船首尾接缝、`structural_support` 数值规则、顶甲板/挑台/外挂槽与白昼移动逻辑均未改动；未触碰 `E:\TouhouArk_ArtStaging\`。

## 核心文件
- 难度：新增 `data/difficulty_config.json`、`core/difficulty.gd`；接入 `core/voyage.gd`、`game_cycle.gd`、`scrap_economy.gd`、`ship_physics.gd`、`save_manager.gd`、`scenes/m2_sandbox.gd`、`voyage_session.gd`、`navigation_overlay.gd`、`hud.gd`、`dawn_report.gd`。
- 平台/白昼/外延：`core/m2_deck_ops.gd`、`grid_model.gd`、`furniture_space.gd`、`crew_navigator.gd`、`crew_system.gd`、`grid_view.gd`、`camera_rig.gd`、`entities/player/player.gd`、`entities/blocks/block_definition.gd`、`block_catalog.gd`、`scenes/build_controller.gd`、`m2_sandbox.gd`；新增 `scenes/exterior_deck_view.gd`。
- 卡带/配置：`lightning_vane_mast_1x1.json` → `["roof","cantilever"]`，`outrigger_pontoon_1x1.json` → `["external_mount"]`；`m2_config.json` 增挑台成本/返还，`ship_physics_config.json` 增 `cantilever.max_cells`。
- 4.5A 水盆溢流与标签排版：`core/flood_system.gd`（`WaterBasin`、`WaterDisplayGroup`、重力路径与流动事件、局部排水、自底向上水盆结算与高位溢流、v3 按格填充快照与旧式水位快照兼容）、`scenes/cabin_water_fx.gd`（水盆签名渲染分组 + 真实流动事件水柱续期 + 逐段竖直阻水扫描）、`core/grid_view.gd`（`_badge_rows` 唯一角标总线、视野锚点、固定横排布局与兼容查询索引）、`scenes/structural_support_overlay.gd`（按 GridView 矩形绘制结构欠支角标）、`scenes/power_overlay_view.gd`（移除徽章坐标重定位）、`scenes/build_controller.gd`（`[X]` 薄墙显式拾取与预览缓存键）。
- 自检：新增 `tests/test_baton4_selfcheck.gd/.tscn`；`tests/test_baton3_selfcheck.gd` 新增 4.5A 专项回归（洞口重力下泄与局部排水隔离、多层连续下泄、透水平台、连续回填水柱续期与实体楼板阻挡、渲染分组收敛清理、唯一角标总线/拓扑残影清理/相机视野锚点/固定横排 6px 与倒计时稳定、`[X]` 薄墙悬停/缩放/点击一致性、倒 U 型防翻水与高位溢流守恒）；`tests/test_m2_step2_selfcheck.gd` 更新旧的「干燥 2F 额外 0% 房间标注」断言以匹配 4.5A 单低盆归并规则；其余既有测试同步保持通过。

## 自检与待验
- Godot 4.7.2 `--headless --import` 退出码 0、0 ERROR / 0 SCRIPT ERROR。
- 全部 28 个 `tests/*.tscn` 退出码 0，4856 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR（`test_baton3_selfcheck` 513 项、`test_m2_step2_selfcheck` 381 项、`test_baton4_selfcheck` 151 项、`test_ux2_feedback_selfcheck` 71 项）。
- 未做窗口人工目测；待 F5 实机确认倒 U 型隔墙阻水/高位溢流瀑布表现、洞口连续下泄/回填水柱观感、唯一角标锚点与固定横排排版、`[X]` 薄墙悬停提示。

## 下一步
- F5 实机目测并微调倒 U 型高位溢流表现、水位标签与结构欠支角标排布，以及外延视觉、平台竹梯手感与难度倍率。
