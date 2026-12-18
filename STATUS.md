# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒、第4.5A/4.5B 棒封板内容保持：水盆/溢流/唯一角标总线、四档难度、船长与同伴身高归一化及 `captain_scale_mult`、`placement_zone`、平台通行规则、避雷风向桅与视觉收口均未改动。
- 第5.1A 棒完成（仅后端数据/逻辑/存读档/测试），并已合入 5.1A 小补丁单：
  - 新增 `data/artworks/artwork_cards.json`（6 张启用示范卡，三分类各 2 张，真实 `.webp` 路径、无占位符、`reveal_sfx=artwork_reveal`）。
  - 装饰框升格为 `data/blocks/general/art_frame_2x1.json`（2×1/passable/light/indoor/max_per_ship=3/traits=["art_frame","no_ladder_overlap","no_platform_overlap"]/无静态 passive_modifiers/cost=4），旧 1×1 装饰框卡已删除，通用家具总数保持 7；`data/art_manifest.json` 键替换为 `art_frame_2x1`，暂走 `FurnitureOrnament` plaque fallback（正式绘制留待 5.1B）。
  - `core/m2_deck_ops.gd` 新增通用 `traits`（`no_ladder_overlap` / `no_platform_overlap`）驱动的双向防重叠：摆放装饰框时校验 2 格内梯子/平台/非实心甲板；建梯、架设拆板位/层内中线平台、拆实心楼板时反向校验目标格及紧邻边的该类家具；`scenes/build_controller.gd` 在 `_check_furniture` 前置同一校验，预览与点击建造共用结果；`core/furniture_space.gd` 补充两条中文拒绝文案；未声明这两个 trait 的既有家具行为不变，无家具 ID 硬编码。
  - 新增 `core/artwork_card_registry.gd`、`core/art_gallery_store.gd`（原子写/备份/降级/未知 ID 保留）、`core/artwork_modifier_bridge.gd`、`core/artwork_system.gd`（15% 掉落、4 失必出、不重复、校验先于卸载、唯一挂载、撤销防泄漏、导出/导入）。
  - `scenes/m2_sandbox.gd` 接入隔离图鉴路径、打捞事件掉落（不改原奖励/AP）、网格/撤销/拓扑同步、双存档；`core/build_undo_stack.gd` 最小补发 `undo_completed`。
  - 新增 `tests/test_baton5_artwork_selfcheck.gd/.tscn`（A01–A09、A10–A21、A22–A29、A30–A41、A42–A54、A55–A59 双向防重叠、S01–S20，图鉴路径隔离在临时目录）；`tests/test_wave2_content_merge_selfcheck.gd` 通用家具计数 6→7。

## 自检与待验
- `Godot 4.7.2 --headless --import` exit=0；全量 29 个 `tests/*.tscn` 全部 exit=0，**6198 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR**（`test_baton5_artwork_selfcheck` 206 passed，含新增 4 项双向防重叠断言及预览/建造一致性校验）。
- 红线核对：冻结区（`core/grid_view.gd`、`scenes/ship_hull_ornament.gd`、`assets/sprites/sea_props/` 18 张、`assets/sprites/batch1~3/`、`E:\TouhouArk_ArtStaging\`、48 张 `.webp`）、`hud.gd`、`navigation_overlay.gd`、`data/sfx_manifest.json` 均未改动；无新增 Autoload；未改正式存档顶层 `SCHEMA_VERSION`。
- 本棒仍未做 5.1B 的奇观弹窗、挂画 Overlay、点击交互及图鉴 UI；尚未进行 F5 人工目测。

## 下一步
- 进入第5.1B棒前端表现与交互；F5 实机确认装饰框展示、画作音效/图鉴入口与整体观感。