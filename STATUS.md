# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3 视觉回归定向还原与角色体型/气泡修复：白昼无 1×1 白边网格框、多层连续梯子通高合并（含 F3 白盒）及楼板开口、荷取身高归一化与 `泵+25%` 气泡错位完成，8 套全量自检 2269 项 0 失败
## 2. 本轮创建/修改的核心文件
- `assets/sprites/batch1/*.png` & `batch2/porthole_window_broken.png`（从 `c814b87` 还原无白边墙/地板/龙骨/舷窗与无缝三段梯子贴图，保留新角色立绘）
- `core/grid_view.gd`（美术模式下隐藏 `_frame_layer`；`_is_ladder_landing_floor` 兼容 `ATRIUM_OPEN`；地板横梁 `ladder_gap` 收窄留出梯井开口；新增 `_whitebox_ladder_layer` 在 F3 白盒模式连续绘制通高长梯）
- `data/crew_cards.json` & `core/crew_card_registry.gd`（新增可选 `visual_scale` 字段与 `> 0.0` Schema 校验，默认 `1.0`，为荷取配置 `0.90`）
- `entities/crew/companion_actor.gd`（按 `Image.get_used_rect()` 归一化对齐自机基准身高 `50px/格` 再乘 `visual_scale`，脚底居中不变；光环微标 Y 上移 15px 至 `-30.0` 错开状态气泡）
- `tests/test_m2_step3_selfcheck.gd`（补充 `visual_scale` Schema、虚构卡身高归一化、气泡错位、白昼隐藏格线与多层连续梯子合并断言）
## 3. 已知问题 / 待手动验证
- 全量回归：核心 61/0、建造 38/0、夜间 44/0、M1 端到端 148/0、M2 Step1 991/0、M2 Step2 436/0、M3 美术 261/0、M2 Step3 290/0，合计 2269 项 0 失败
- 建议编辑器按 F5（及 F3 切换白盒）目视确认白昼无 1×1 白边、多层长梯贯通、三人同框头身比例与 `泵+25%`/`待命` 气泡错位
## 4. 下一步
- 继续 M3 后续美术与音效联调；如需自机也走立绘解析器，可统一 `art_key` 后由 `GridView` 读卡取姿势
