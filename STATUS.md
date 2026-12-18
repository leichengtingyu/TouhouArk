# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第 8 棒完成并封板：48 幅名作全量入卡（46 基础 + 2 隐藏差分；美术巨作 23 / 电影与电视 9 / 电子游戏 14），结构化隐藏原作折叠区、方案 A 隐藏彩蛋格、第 6 棒 11 条新通道经名作挂框/卸框开放；全量 35 项回归 0 failed / 0 SCRIPT ERROR。

## 本棒核心文件
- 新增：`tests/test_baton8_artworks_48_selfcheck.gd`（+`.tscn`，65 条断言）；`data/artworks/artwork_cards.json` 全量 48 张名作数据。
- 修改：`core/artwork_card_registry.gd`（`origin_title/creator/year/country`、`variant_of/variant_chance`、`priority`、19 条 flood + captain 通道白名单、差分查询接口与链路校验）；`core/artwork_system.gd`（46 基础池 + 单局同组互斥 + 隐藏差分掷骰）；`core/artwork_modifier_bridge.gd`（priority 透传）；`scenes/artwork_detail_view.gd`（20 键中文 Buff 文案 + 结构化原作折叠区）；`scenes/artwork_gallery_view.gd`（「全部」页签 + 分类进度 + 方案 A 隐藏彩蛋格/金色角标）；`scenes/voyage_session.gd`（新航程继承 `artwork_gallery_path`）；`tests/test_baton5_artwork_selfcheck.gd`（48 张/46 基础/新展名/结构化出处断言同步）；`tests/{test_voyage,test_formal_save,test_m3_events}_selfcheck.gd`（图鉴路径隔离与奇观交接排空，严禁污染 `user://art_gallery.json`）。

## 实测与封板
- 46 基础池等权抽样 4600 次：每组命中 79~120 次（期望 100，无遗漏）。
- 差分掷骰 10000 次：人之子 alt 91 次（0.91%）/ 闪芙 axe 924 次（9.24%）；实机打捞端到端 3000 / 1000 局：27 次（0.90%）/ 100 次（10.00%）。
- 按需求仅当缺 `.webp.import` 才 import：48 张 `.webp` 与 48 个 `.webp.import` 齐全，本棒未执行 `--import`。
- `test_baton8_artworks_48_selfcheck` 65 passed / 0 failed；`test_baton5_artwork_selfcheck` 394 passed / 0 failed；`tests/` 全部 35 项 0 failed / 0 SCRIPT ERROR；用户 `user://art_gallery.json` 全量回归前后哈希一致。

## 已知事项 / 待人工验证
- F5 实机确认：48 张名作在图鉴（「全部」页签、分类页签、隐藏彩蛋格金色角标）、奇观弹窗、装饰框面板的实际观感；1280×720 下 48 格滚动与布局已由无头断言覆盖。
- `test_baton6a_channels_selfcheck` 退出期 2 条引擎 RID/资源泄漏 `ERROR:` 属既有噪声，断言 90 passed / 0 failed。

## 下一步
- 第 8 棒封板完成；后续扩卡沿用「数据驱动 + 仅 1 次 import + 全量回归」流程。
