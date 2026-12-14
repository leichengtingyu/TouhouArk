# STATUS.md · TouhouArk 交接

## 当前里程碑
- Wave 2 定稿美术与船体结构合入。定稿 45 张 PNG 和 2 张专武卡，海面池含 18 种卡带贴图。

## 核心文件
- 船体与旧存档：core/grid_view.gd、core/flush_hull_layout.gd、core/m2_deck_ops.gd、entities/hazards/hazard_manager.gd。
- 家具：core/furniture_space.gd、entities/blocks/、data/blocks/signature/。魔理沙 1×1 保留旧档兼容，1×2 接手建造入口。
- 海面：scenes/sea_props.gd、scenes/sea_ecology.gd、scenes/ukiyoe_sea_backdrop.gd、data/sea_visual_config.json、data/art_manifest.json。

## 自检与待验
- Godot 4.7.2 无头导入与全部 24 套自检通过。4636 passed、0 failed、0 SCRIPT ERROR、0 ERROR，最终船体专项 39 项通过。
- 45 张 PNG 与暂存定稿逐字节一致。216 条清单资源路径有效，本轮新增资产均有挂载。Wave 3A/3B 与废稿按范围隔离。

## 下一步
- Godot 实机确认昼夜圆窗透景、挑高与梯井连续木纹、跨层制冷器贴底、前浪遮住漂浮物底缘。
