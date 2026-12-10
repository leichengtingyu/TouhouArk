# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M1 白盒最小闭环 · 第 1 轮「核心底座与配置数据」：代码与自检均已完成，暂停等确认
## 2. 本轮创建/修改的核心文件
- project.godot（新建：仅注册 Autoload EventBus，未设主场景，渲染器保持默认）
- core/event_bus.gd（Autoload，全局信号总线）
- core/config_loader.gd（JSON 读取 + 类型化取值，失败必报错）
- core/grid_model.gd（二维网格单一真源：格子类型 / 占格校验 / 阻挡 / 速度倍率）
- core/game_cycle.gd（DAY / NIGHT / SUMMARY 状态机与倒计时，含 TIME_EPSILON 浮点容差）
- data/m1_config.json（网格 12×6、格 64px、白昼/黑夜/结算时长、危机刷新间隔）
- data/blocks_data.json（1×1 阻挡、2×1 减速、2×2 大型阻挡）
- tests/test_core_selfcheck.gd + .tscn（61 项自检，headless 可跑）
- 空目录：entities/player、entities/blocks、entities/hazards、scenes
## 3. 已知问题 / 待手动验证
- 已在 Godot 4.7.2 无头实跑：61 passed / 0 failed；修复了“45.0-44.9-0.1 残差 +1.42e-15 导致阶段卡死”的 bug
- 自检须以运行场景方式启动（--script 模式不注册 Autoload 标识符，EventBus 会解析失败）
- .godot/ 为引擎导入缓存；编辑器打开工程后需再确认一次可视化与交互（本轮未做）
## 4. 下一步
- 等确认后进入第 2 轮：sandbox_mvp.tscn 白盒场景 + 网格可视化 + 方块放置/移除
