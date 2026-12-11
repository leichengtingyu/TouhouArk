# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M2 Step 4b UI 交互修复完成：根除 `HudCrewStrip` 卡片「悬停有 Tooltip、左键点击无法切换职责」Bug，收紧 Tooltip 字号（`13px`）与两行精简文案，并补强真实视口 `Viewport.push_input` 防假通过自检（冻结 `core/grid_view.gd` 与 `assets/sprites/`）
## 2. 本轮创建/修改的核心文件
- `scenes/hud_crew_strip.gd`（移除抢先吞掉 `BaseButton::_gui_input` 的卡片 `gui_input` 监听，改由 `MOUSE_FILTER_STOP` 原生 `Button` 消费左键点击并触发 `pressed`；外框 `_row` 改为 `MOUSE_FILTER_PASS` 使间隙点击仍由 `_on_strip_gui_input` 吞掉；`_clear_cards` 移除子节点后再 `queue_free` 防止同帧重名；新增 `13px` 紧凑 `TooltipLabel`/`TooltipPanel` 主题与两行精简 Tooltip；状态点未变化时跳过 `StyleBoxFlat` 重复分配）
- `tests/test_m2_step3_selfcheck.gd`（补强防假通过自检：递归检查非按钮子节点 `MOUSE_FILTER_IGNORE`、多次刷新 `Button` 实例 `get_instance_id()` 不重建、Tooltip 字号 `13..14px` 与 `<= 2` 行校验、以及 `DAY` 与 `NIGHT` 双阶段真实 `Viewport.push_input` 左键按下+抬起完整 4 档循环与防穿透校验）
## 3. 已知问题 / 待手动验证
- 全量回归：核心 61/0、建造 38/0、夜间 44/0、M1 端到端 148/0、M2 Step1 991/0、M2 Step2 436/0、M3 美术 275/0、M2 Step3(+4a+4b) 346/0，合计 2339 项 0 失败
- 建议编辑器 F5 实机点击左下角同伴头像卡片，目视确认左键切换职责与紧凑两行 Tooltip 表现
## 4. 下一步
- 按阶段推进 Batch 3 船壳外框 4 张贴图的渲染接入，并在解冻 `core/grid_view.gd` 时将夜间水泵灯晕移至泵贴图下方层级（`< 15`）以消除叠光泛白
