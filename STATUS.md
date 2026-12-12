# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3-3d 七人专属家具与可逆形态，基线 c478c05。七件均在特殊页，需本人在船；过滤器另需原事件旗标。
- 建成自动进化，拆除回退，F1 可切换船长或所选同伴形态。船员快照 v3 记录形态与基础形态偏好。
## 2. 本轮核心文件
- core/crew_forms、crew_system、flood_system、card_loader、event_bus；entities 下方块目录、船员表现、玩家及危机修复。
- scenes 下建造、HUD、F1、captain_form_view 和 m2_sandbox；专武双版图与清单、4 家具卡、7 进化卡、旧家具及两处事件 MULT。
- 新增 test_m3_signature_selfcheck，更新编制、美术、域内容及事件自检。
## 3. 验收与待实机验证
- Godot 4.7.2 无头导入及 12 套场景均退出 0。M1 291、M2 1870、M3 698，共 2859 passed，0 failed，0 SCRIPT ERROR，0 ERROR。
- 专项 77 项含虚构卡、分舱、可逆光环、读档、撤销及双版本原位热切。七张进化卡未配新立绘，沿用基础动作。
## 4. 下一步
- F5 目视检查特殊页布局、F1 对照图与贴底。复核冰柜 1 玉限 1 座后由人类锁档，早苗留待后续验收。
