## 当前里程碑与纪律（第 22 棒 + 22-fix 定点补修完成，待制作人验收，未 commit）
1. 分支 `v0.2-system-overhaul`（HEAD 保持 `21b` 封存 `9a5634e`）；未 `git commit` / `push` / tag / 合 master；全程未执行 `--import`；`assets/`、13 项 R1 冻结文件、平衡数值与 `artworks_manifest.json` 零改动；未重跑 24 夜沙盘；正式 `user://` 三文件 SHA256 与开工前一致，未触碰 `E:\TouhouArk_ArtStaging`。
2. 22-fix 生产改动（仅限 4 个文件：`core/artwork_system.gd`、`scenes/artwork_modal.gd`、`scenes/artwork_detail_view.gd`、`scenes/m2_sandbox.gd`）：
   - P1-01：新增 `force_pre_dawn_night_sample` 并在 `NIGHT->SUMMARY` 预钩子于 `_lock_summary` 前强制按当前水位做 ≥70/≤50 迟滞差分提交，绕过 `phase` 已为 `SUMMARY` 的门禁；跨 70% 末步瞬灌不再漏采，`dawn_drain_ratio` 等基础词条在黎明结算前撤出。
   - P1-02：空画框选中候选名作时展示候选详情容器与独立空间状态标签（`spatial_status_label` 可见性独立于 `_card`），`is_visible_in_tree()` 为 true，1280×720 / 768×640 面板与按钮不越界不遮挡。
   - P1-03：`get_mount_preview(frame_occupant_id, candidate_artwork_id)` 真正排除目标框旧画后计算基础组与联展档位；挂入/卸下成功即清 `_candidate_id` 并恢复真实挂载界面。
   - P2-01：移除 `m2_sandbox` 手动重复调用 `on_topology_changed()`，统一由 `ArtworkSystem` 对 `EventBus.compartment_topology_changed` 的单一订阅调度（在 `FloodSystem` 分舱重建后触发），一次真实拓扑变化精确回调 1 次。
3. 自检与回归口径：保留 `test_baton22_artwork_spatial_selfcheck` 原 100 例并强化 W09/U05/U17/U18，新增 E11/U21/U22，实测 **103 passed, 0 failed**；回归汇总脚本删除 `baton15` 硬填 141（标 `pass_marker_only`）、补解析 `baton16` `checks=55 fails=0`，不再混算单一断言总数。
4. 验证结果（22-fix 全量无头回归）：
   - 7 并发、单测超时 360s、逐套隔离 `APPDATA/LOCALAPPDATA/TMP/TEMP`、未 `--import`：**61/61 场景全绿、`exit=0`、`0 failed`、0 `SCRIPT`/`Parse`/运行时 `ERROR`、0 新增残留 Godot 进程**，总耗时 `718.787s`。
   - 修正统计口径：59 套原生输出 `passed` 计数套件合计 `10977`（保留各套件原生计数口径）、`test_baton16` 单独 `checks_total=55 / checks_passed=55 / checks_failed=0`、`test_baton15` 仅 `[BATON15 PASS]` 标记记为 `pass_marker_only`（不折算数字）、`unparsed=0`；明细与 `summary.json` 在 `E:/TouhouArk_v02_reports/regression_22fix_full_61/`（原始日志在同级 `logs/`）。
   - `fontTools` 扫描全仓 `data/**/*.json` + `core/`/`scenes/`/`entities/` 字面量，4 套字体全部 `missing=[]`；`export_rosetta.py` 实测 `test_scenes=61`、`anomalies=0`，`docs/EVENTS_INDEX.tsv` 无差异。
5. 下一步：制作人审阅本轮 `22-fix` 工作区与全量回归报告后拍板；提交与合入均未执行。
