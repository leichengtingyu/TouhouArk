# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3-4b 正式存档、动态种子、开局与系统菜单，基线 c7a4aad（m3-step4a-clean，含早苗 8 人），待人工锁档。
## 2. 本轮文件
- 新增 core/save_manager.gd、scenes/voyage_session.gd、scenes/navigation_overlay.gd，接入沙盒、结算及 F1。正式槽支持黎明自动存、白昼存读、沉船重试。
- data/voyage_config.json 收紧倾覆阈值和回退速率。data/m2_config.json 配置每日祈愿 +1 玉。新增 test_formal_save_selfcheck 并复核九日经济样例。
## 3. 验收与待实机验证
- Godot 4.7.2 无头导入和 14 套场景均退出 0，3063 passed（净增 64），0 failed，0 SCRIPT ERROR，0 ERROR。
- 768×640 窗口复跑正式存档场景，60 passed，含 F1 控件排版与键盘优先级。祈愿路线第 9 夜结余 14 / 17 玉，打捞路线 8 / 11 玉（普通 / 无伤）。
## 4. 下一步
- 人工锁档。跨轨的船壳、顶栏与新手检查单沿独立视觉轨推进。
