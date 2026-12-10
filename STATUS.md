# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M1 白盒最小闭环 · 第 2 轮「白盒网格可视化与白昼方块摆放」：已完成，等编辑器手动验收
## 2. 本轮创建/修改的核心文件
- core/grid_view.gd（新增：网格可视化 + 预览框 + occupant_id→视觉实例映射）
- core/event_bus.gd（新增信号 block_selection_changed）
- entities/blocks/block_definition.gd、block_catalog.gd（blocks_data.json 的强类型定义）
- entities/blocks/block_visual.gd（ColorRect + Label 纯色占位表现）
- scenes/build_controller.gd（鼠标预览 / 1-2-3 选型 / 左键放置 / 右键拆除 / 阶段门禁）
- scenes/deck_layout.gd（两层船舱：甲板各 2 行 + 中间梯子 + 左右舷窗）
- scenes/hud.gd（天数/阶段/倒计时/选型 + 跳过阶段按钮）
- scenes/sandbox_mvp.tscn + .gd（主场景，已设为 run/main_scene）
- tests/test_build_selfcheck.gd + .tscn（新增 38 项建造自检）
## 3. 已知问题 / 待手动验证
- 无头实跑：核心自检 61 passed / 0 failed，建造自检 38 passed / 0 failed，主场景 headless 冒烟无报错
- 甲板做成 2 行厚，否则 2×2 方块无处可放（已修正）
- 待编辑器手动验证：F5 可视化、预览框绿/红、数字键切换、左键放置、右键拆除、非白昼阶段禁用交互
## 4. 下一步
- 等手动验收通过后进入第 3 轮：玩家控制器（移动/爬梯/绕障）+ 黑夜危机生成与修复交互
