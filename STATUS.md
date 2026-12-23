## 当前里程碑与纪律（怒海开局 0 同伴起坡与全 21 船长独守平衡补修完成，待制作人验收，未 commit）

1. 分支与红线：分支 `v0.2-system-overhaul`（HEAD `dd63dd5`）；未 `git commit` / `push` / tag / 合入 `master`；全程未执行 `--import`；`assets/`、字体与 `E:\TouhouArk_ArtStaging` 零改动；正式 `user://` 三件套（`save_slot_1.json` / `art_gallery.json` / `settings.cfg`）SHA256 与开工前一致；未跟踪的 `tests/diag_v02_baton21_baseline.gd/.tscn` 未改动（SHA256 不变），0 仓库临时文件残留。
2. 核心改动清单：
   - `data/m2_config.json`：新增 `solo_opening_ramp.solo_opening_spawn_excess_scales={"1":0.35,"2":0.65}`，并在 `flood` 显式登记 `breaker_reset_hold_sec: 1.2`。
   - `scenes/m2_sandbox.gd`：0 同伴且 D1/D2 命中配置时按 `1+(diff-1)*scale` 修正难度刷洞分量（`diff_spawn_mult>1.0` 才生效）；入夜/切阶段、招募信号、遣散/读档 `refresh_roster`、难度切换与读档恢复统一同步；动态难度亚线性曲线与 ≥1 同伴、D3–D9、无尽曲线 0 偏移。
   - `scenes/hud_ledger.gd`：账本第 15 行显示实际压力速率倍率并在起坡时以纯中文标注「单人起坡」；第 13 行合闸基准改读 `flood.get_value("breaker_reset_hold_sec")`。
   - `data/crew/marisa.json`：`repair_rate_mult` `0.65→0.78`（早苗 `0.82`、琪露诺 `0.78` 不变）。`entities/player/player.gd`：船长手操按 E 合闸基础耗时统一读 `breaker_reset_hold_sec` 再走 `CrewTraits.reset_seconds`；`core/crew_system.gd` AI 同伴仍读卡面 `2.40s`。
   - `tests/test_baton4_selfcheck.gd`：同步 D1 难度间隔断言并新增 26 项专项断言（`1306/1306`）；`docs/ROSETTA_SNAPSHOT.md` 已由 `export_rosetta.py` 刷新。
3. 验证结果与已知事项：
   - 61/61 无头全量回归（7 并发、单测 360s、隔离 `APPDATA/LOCALAPPDATA/TMP/TEMP`、无 `--import`）耗时 `194.217s`：61/61 绿、`exit_code=0`、0 failed、0 `SCRIPT/Parse/运行时 ERROR`、0 新增残留进程；诚实口径：59 套原生 `passed` 合计 `11034`，baton16 `checks=55/55`，baton15 仅 `pass_marker_only`，`unparsed=0`（`E:/TouhouArk_v02_reports/regression_solo_fix_61/summary.json`）。四字库 `missing=[]`（`E:/TouhouArk_v02_reports/solo_fix_font_check.json`）；快照 `test_scenes=61, anomalies=0`，`EVENTS_INDEX.tsv` 无差异。
   - 怒海 D1 独守 63 夜（净版 0 失误外部 Bot 原驱动）：21/21 全部 `3/3` 存活（63/63，0 倾覆），水账最大误差 `0.0`、双币闭合、0 错误；魔理沙 `0/3→3/3`、峰值 `100%→11.97%`、跳闸 `4→0`，早苗峰值均值 `44.13%→11.65%`，琪露诺 `35.35%→7.02%`（`E:/TouhouArk_v02_reports/d1_captain_audit/report_after_fix.md`）。已知脚本/运行错误为 0；实机手柄/键鼠手感与界面视觉仍待人工验收。
4. 下一步：等待制作人审阅工作区与外部报告后拍板；提交、推送、打 tag 与合入均未执行。
