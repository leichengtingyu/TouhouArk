# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M2 Step N2-fix（4 合 1 水电与 UI 收口补丁）：已完成，7 套全量自检 1828 项 0 失败
## 2. 本轮创建/修改的核心文件
- scenes/m2_sandbox.gd（黎明扣血根因：`_flood` 先于 `_hazards` 订阅 `phase_changed` 且 `_end_night()` 无条件回血 +1 抵消了黎明 -1 扣血；新增 `_on_pre_phase_changed` 记录入夜前真实船体耐久并在结算确保 >=80% 真实 -1）
- core/flood_system.gd / entities/player/player.gd（合闸僵死根因：`FloodSystem` 无逐帧按住看门狗且 `Player` 切入 `bail/none` 或 `set_active(false)` 未调 `release_breaker_reset()`；新增每帧按住锁存 `_breaker_held_since_advance`、切出 `NIGHT`/非 `breaker` 立即归零；跨天核查：`test_m2_step2_selfcheck.gd` 未强制停电跨白昼，故在黎明排水后全船 <65% 时自动复位供电）
- core/grid_view.gd / scenes/hud.gd（`_breaker_frames` 移除实心红砖改为透明填充 + 2.5px 亮橙红脉冲描边与四角卡角；归零同步隐藏 `_breaker_bar_bg`；`_outage_rect` 仅 `NIGHT` + 停电可见；过载缓冲与 `[E]` 胶囊重叠避让；HUD 同步显示 `供电已随黎明恢复`）
- tests/test_m2_step2_selfcheck.gd / tests/test_m3_art_selfcheck.gd（补齐黎明真实扣血与 HUD 同步、二次跳闸松手/无帧归零、空心描边、SUMMARY 隐藏遮罩及胶囊避让断言：Step2 378→386、M3 219→223）
## 3. 已知问题 / 待手动验证
- 全量回归：核心 61/0、建造 38/0、夜间 44/0、M1 端到端 148/0、M2 Step1 928/0、M2 Step2 386/0、M3 美术 223/0，合计 1828 项 0 失败
## 4. 下一步
- 推进 M2 Step 3（东方多角色切换与轻量协同 AI）
