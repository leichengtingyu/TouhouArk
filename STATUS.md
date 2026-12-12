# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3-3c-fix + F1 极简测试面板 v1，基于 e64d260 和未锁档 3c 增量实现，未暂存、未提交、未打标签。
## 2. 本轮核心文件
- core/{flood_system,build_undo_stack,crew_system,event_system,weather_system}.gd，entities/{player/player,hazards/hazard_manager}.gd。
- scenes/{power_overlay_view,debug_panel,m2_sandbox,hud,build_controller}.gd，两份新脚本保留引擎生成的 .gd.uid。
- tests/test_{m2_step2,m3_events,m3_weather}_selfcheck.gd，ARCHITECTURE.md、STATUS.md。
## 3. 验收与待实机验证
- Godot 4.7.2 导入及 11 场均退出 0，2753 passed、0 failed、0 SCRIPT ERROR、0 运行时 ERROR，比 3c 净增 28。
- M1 四场 291，M2 三场 1003/481/386，M3 美术 275、域内容 37、事件 194、天气 86。
- 一楼青框 y=[4,9)，三楼泵无电。旧静态框未复现多罩一层，已区分候选浅蓝框并排除非法预览，待 F5 核对原复现场景。
- F5 复核平移缩放、蓝标与水位间距、双预警、局部暗幕、单 E、侧栏防穿透、两槽跨夜恢复。GridView 与美术目录零修改。
## 4. 下一步
- 等待人工 F5 复核与锁档，未进入 3d 或 4。
