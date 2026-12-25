## 当前里程碑与状态（v0.3 第 24.7 棒：3F 梯子与立体建造根治 × 灾难暗坑与 D9 终局收口 × 数据卫生，分支 `v0.3-content-expansion`）

1. 进度与红线：A/B 两模块全部落盘；8 个冻结文件 SHA 零漂移；`flood_system.gd` 未动、`hazard_manager.gd` 仅扩展动态难度折算并同步 5 套 SHA 门禁；零新图/零改字库/零 `--import`/零 git 提交类操作。
2. 核心变更文件：`entities/player/player.gd`、`scenes/build_controller.gd`、`core/m2_deck_ops.gd`、`core/grid_view.gd`、`entities/hazards/hazard_manager.gd`、`core/ship_physics.gd`、`core/weather_system.gd`、`core/weather_card_registry.gd`、`scenes/sea_command_overlay.gd`、`scenes/hud.gd`、`scenes/hud_ledger.gd`、`core/voyage.gd`、`scenes/m2_sandbox.gd`、`core/route_system.gd`、对应数据 JSON（`m2_config`/`ship_physics_config`/`weather_cards`/`route_cards`/`voyage_config`/`blocks_data`/签名与通用设施卡/日常与落日茶会事件/6 张 salvage 事件）；新增 `tests/test_baton24_7_ladder_hazards_hygiene_selfcheck.gd/.tscn`；4 套 B 类测试按 24.7 授权同步（`test_baton3`、`test_ship_physics`、`test_final_hull_art`、`test_baton2`）。
3. 验证结果：四字库全仓扫描（test_baton24b A3）missing=[]；Rosetta `test_scenes=69 anomalies=0`；隔离影子工程 69/69 全绿（65 套前序基线 + 4 套授权同步复测 + 第 69 套 51 断言含 7:14 实景爬升复现），0 SCRIPT ERROR / 0 运行时 ERROR；正式 `user://` 零写入。
4. 下一步：实机键鼠手感与画面效果待人工验收，由制作人亲手提交。
