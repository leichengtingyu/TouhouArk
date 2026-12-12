# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3 Step 3b-recruit 完成。HEAD e39d6cc，按用户确认接续已有暂存内容，本轮未暂存、未提交、未打标签。
## 2. 本轮修改的核心文件
- core/{crew_system,event_card_registry,event_system,weather_system}.gd、data/m2_config.json。扩建只解锁槽位，同伴最多 3 人，高潮夜每 3 天一次。
- scenes/{m2_sandbox,hud,hud_crew_strip}.gd。编制、登船、天气和黎明提示。
- data/events/milestone/crew_unlock/ 六卡、assets/sprites/events/special/ 六图及导入文件，移除根目录平铺副本。
- tests/test_{m2_step3,m3_domain_content,m3_events,m3_weather}_selfcheck.gd、ARCHITECTURE.md、STATUS.md。
## 3. 已知问题 / 待手动验证
- Godot 4.7.2 无头导入和 11 场均退出 0，2687 passed、0 failed、0 SCRIPT ERROR、0 运行时 ERROR。
- M1 291，M2 1003/443/380，M3 美术 275、域内容 37、事件 193、天气 65。正式插图 19 张无重名，evt_sub_dup 为负向测试。
- F5 待复核左下编制提示、满编头像点击、高潮夜天气与黎明横幅。旧超编快照按顺序恢复最多 3 名有效同伴。
## 4. 下一步
- 人工复核暂存区与本轮工作区并锁档，再进入 M3 Step 3c。
