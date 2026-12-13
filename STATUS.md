# STATUS.md · TouhouArk 交接

## 当前里程碑
- M4-UX2 交互与视听反馈，基线 18a7c0c（m4-ux1-clean），未提交、未打标签。

## 核心文件
- m2_sandbox、GameCycle、HazardManager、Player 共用夜间模拟时钟。night_feedback 接入顶栏、光标报错、黎明战报与音效。
- BuildController、build_stroke、CameraRig、influence_overlay 接入连铺、右键取消、分舱与电网高亮。默认选中跳过隐藏卡，4 张访客卡修正发言人。
- crew_barks、AudioManager、navigation_overlay 与 data/crew_barks.json、data/sfx_manifest.json、assets/audio/sfx/ 接入气泡和 8 个 WAV。

## 自检与待验
- Godot 4.7.2 无头导入及 18 套场景退出码均为 0。3418 passed，0 failed、0 SCRIPT ERROR、0 ERROR。
- 既有 3347 项保留，test_ux2_feedback_selfcheck 净增 71 项。M1 和 M2 Step 1 的箱体用例显式选取原测试卡。

## 下一步
- F5 实机确认夜间暂停与倍速、缩放下气泡及高亮、连铺手感、音量与混音，再由人类锁档。
