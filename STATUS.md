# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3-4a 核心航程闭环，基线 b460479（m3-step3d，含早苗 8 人），本轮未锁档。
## 2. 本轮文件
- data/voyage_config.json、core/voyage.gd、scenes/voyage_overlay.gd 与 m2_sandbox、hud、debug_panel 接入胜负、无尽、倾覆、奖励与现场快照。
- 调整 m2_config、event_system、flood_system、hazard_manager。新增 test_voyage_selfcheck 场景，更新事件奖励断言与专武测试临时目录。详见 ARCHITECTURE.md。
## 3. 验收与待实机验证
- Godot 4.7.2 无头导入与 13 套场景均退出 0，2999 passed（净增 127），0 failed，0 SCRIPT ERROR，0 ERROR。
- F5 待核对预警遮挡、结算按钮与续航手感。沿用上一轮早苗进化和觉书桌 v2/v1 目视复核项。
## 4. 下一步
- F1 跳至终局日并一键入夜，正常渡夜后续航。另测首日切无尽、注水倾覆与重开。人工验收后锁档，正式存档及标题页留给 M3-4b。
