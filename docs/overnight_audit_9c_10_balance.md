# 通宵体检报告 · 9C 摸底 + 第 10 棒 UI 蓝图 + 全游数值无头沙盘

> 基线：`master` @ `bcfde0f`（第 9B 棒封板待审）；执行日 2026-12-19；执行方式：单 Agent 只读摸底 + 独立无头沙盘实跑。
> 本报告只写两个白名单文件：`tests/diag_balance_sandbox.gd`（+ 同名 `.tscn`）与本文件。生产代码零改动、`--import` 零次、未 commit。
> 行号均相对 `E:\TouhouArk\`。标「实测」的数字来自 `tests/diag_balance_sandbox.gd` 的引擎内真实结算日志；标「解析」的为按源码公式手算。

## 0. 明早总导演速览摘要

**一句话**：9C 摸底、第 10 棒 UI 蓝图、全游数值沙盘三块全部完成；**生产代码 0 改动、`--import` 0 次、未 commit、真实 `user://` 存档 0 触碰**（详见 §1）。沙盘实跑 120 段航程（主矩阵 80 + 对照 40），全部 `exit 0`、0 SCRIPT ERROR、0 截断。

### 0.1 模块一 · 第 9C 棒（详见 §2）

| 问题 | 结论 | 拍板点 |
|---|---|---|
| ① 栏杆 / 外挑台归属 | 全部在 `scenes/exterior_deck_view.gd`（只读 `get_roof_railing_runs()` / `_draw_roof_run()` / `_draw_cantilever()`，程序化 `_draw`；是 GridView 的 SEAM 层子节点），**不在** `core/grid_view.gd` 的贴图管线里 | 9C 高清贴图换 `cabin_edges_view` / `ship_hull_ornament` 即可，**无需解冻 `grid_view.gd`** |
| ② 悬挑限 2 格 + 承重柱刚需 | “限 2 格”**已存在**（`data/ship_physics_config.json` `cantilever.max_cells=2` → `check_build_cantilever()` → `ERR_CANTILEVER_LIMIT`）；所有悬挑天生无支撑。没有任何测试建 ≥3 格悬挑（`test_baton4` 正面断言 2 格可建、第 3 格被拒）。承重柱真作用是第 3 层的结构支撑值（`structural_support`），**“柱子刚需”会打断 11 个测试文件里 74 处无柱建 3F/4F 的夹具** | 建议 A：只改后果（欠支时高层破洞倍率↑、加 UI 警告），不动建造校验；若要硬校验需同步 74 处夹具，代价大 |
| ③ 圆舷窗红支架 | 位于 `scenes/ship_hull_ornament.gd:219-237 _draw_sills()`：`sill` 节点在 HULL_FORE 层画红漆（`ac3725`）L 形小托 + 黄铜钉，压在 9C 高清外挂纹理之上 | 推荐 B「暗木小托件」（改 3 个颜色常量，0 次 import）；A 退役会丢“托架”语义；C 融入贴图需 1 次 import |
| ④ 吃水刻度 | `ship_hull_ornament.gd:15-24` 常量：8 根刻度、间距 5.5、色 `6B4A2B`、宽 2px。降数量会破坏 `test_baton3:216`（`segments.size() == 18` 硬断言）；**降饱和度 / 调宽是纯配置**（`data/sea_visual_config.json:22,128`，`test_baton3:108-114` 只做上界） | 建议：颜色降到 `8A6A4E` 一档 + 宽 2→1.5，**不动数量（8）** |
| ⑤ 宽船相机 | 现行公式第 14 格起外挂出屏（1280×720）。两段式新公式（第一段保留 `test_m2_step3` 的 768×640 单层 100% 契约，第二段外挂包络入视口，`edge_margin=8`、下限 0.55、按 `(O_R−O_L)/2 = +11px` 补正居中）实测：768×640 初始船仍 1.0；1280×720 14 格 1.0、15 格 0.955、16 格 0.911、32 格 0.55 触底。引擎 `--probe` 实测 `O_L=171`、`O_R=193`、`hull=384×128`、`padding=88` 与解析表逐格一致 | 相机总览缩放属保护系统，**需总导演明示授权**才动 `core/camera_rig.gd` + `CAMERA_CONFIG` 三个新键（默认 0 → 行为逐位不变） |

### 0.2 模块二 · 第 10 棒 UI 蓝图（详见 §3）

| 问题 | 结论 | 拍板点 |
|---|---|---|
| ① `synergy_badges.gd` 分母 Bug | `scenes/synergy_badges.gd:57-58` 用 `item.current.count` 当分母；根因是 `core/synergy_system.gd:122-123` 的 badge 字典没带“最高档”。27 组羁绊 = 18 单档 + 5 双档(2/3) + 1 (2/4) + 3 三档(2/3/4)。修法：badge 增补 `max_tier_count` + 4 档描边色（未激活/铜/银/金）；波及 `test_m4_step3:151`、`test_baton6c:278` | 可排进第 10 棒第一批（纯 UI，无引擎风险） |
| ② `navigation_overlay.gd` 拆幕 | 现状是单幕（标题即整备台）。拆两幕：Act 1 实景方舟封面（开始新航程 / 继续续航 / 名作图鉴 / 设置 / 退出）+ Act 2 出航整备（6 名自机 + 难度 + 船况预览）。7 个测试文件依赖旧节点名 / 启动状态（`test_formal_save`、`test_captain`、`test_wave2`、`test_baton4`、`test_baton5`、`test_m4_step3`、`test_ux2`）。**“6 名自机”是数据决定**（当前 21 名全都 `captain_eligible`） | 需拍板：① 兼容策略（推荐保留 `show_title()` 语义为 Act 2，新增 `show_cover()`，`is_title()` 两幕皆真）② 6 名自机的名单 |
| ③ 全局浮世绘和纸 Theme | 全项目无 Theme / 无字体文件，全部走 `ThemeDB.fallback_font`。实测 67 处 `add_theme_font_size_override` + 104 处 `add_theme_color_override` + 39 处 StyleBox + 40 处 `StyleBox.new` + 6 处 `fallback_font`（25 个文件），分 A 可删 48 / B 保留 19 / C 手绘 6 + 2 临时 Theme。**字体建议**：正文 思源宋体（OFL）/ 标题 霞鹜文楷或汇文明朝（需核许可）；**四级字阶**：标题 26/34 Bold、副标题 16/24 SemiBold、正文 14/22 Regular、标注 12/18 | 字体选型与授权是总导演决定项；字体文件不在“零 import”范围，需要在授权棒里花 1 次 import |
| ④ RichTextLabel 语义自动上色器 | 扫了 3142 条展示文本：项目里 **0 个 RichTextLabel、0 处 BBCode**；224 条事件正文**无任何数字**；34 条 effect_hints 以 `[需…]` 开头，直接塞进 BBCode 会当作标签 → 必须转义 `[lb]`/`[rb]`。规则表 R0–R13 见 §3.4 | 建议在字体落地后一起做；字段白名单 + 先转义再上色 |

### 0.3 模块三 · 数值沙盘（详见 §4）

**方法**：`tests/diag_balance_sandbox.gd` 直接实例化真实 `m2_sandbox.tscn`，沿引擎真实 `_process` 顺序推进，全部走真实系统（FloodSystem / HazardManager / CrewSystem / EventSystem / WeatherSystem / ScrapEconomy / BuildController / ArtworkSystem），**不手写任何结算公式**。4 流派 × 4 难度 × 5 种子（固定种子 `20261219 + i × 7919`）× 15 天 = 80 段；A 流派另做 40 段对照（A2 列数封顶 7、A3 加防撞箱）。同配置并行两遍逐字段全等（确定性已验证）。

**四条主要发现**：

1. **萌新白板 20/20 倾覆，死因集中在「巨浪袭舷 + 单舱 + 泵跳闸」**：A 平均存活 easy 4.6 / normal 2.4 / hard 1.6 / lunatic 0.0 夜；15 段非怒海死亡中 `rogue_wave` 占 12 段（80%）；20/20 死亡夜都出现过泵跳闸，死亡瞬间船体 3~7 点全是水不是船体归零。逐秒追踪（A/normal/种子 3/第 3 夜）完整复现：第 10 s 首拍涌浪 +26.6% → 第 27 s 水位 73.5% 触阈值跳闸 → 第 28 s 第二拍 +26.6% 灌满 → 第 38 s 倾覆。数学根因：`window_surge 20 ÷ 1.5 = 13.3%/次`、`泵 5.0%/s`、`单漏点 1.67%/s`、第 3 夜灾害间隔 4.6 s。
2. **对照实验说明“慢扩建”是第一缓释、防撞箱是第二**：A2（封顶 7 列）把 easy 生存从 4.6 拉到 **12.0** 夜（normal 3.6 / hard 2.2）；A3（只加防撞箱，仍 13 列）easy 7.4 / normal 2.8 / hard 1.8。但两者都救不了 lunatic（第 1 夜 16 灾害 / 1 泵 / 0 同伴）。
3. **不是通胀而是通缩**：15 天里 C 流派（槽位全开注入）能招满 7 名同伴，但 8 把专武只建成 1~3 把（玉不够：7 人招募先扣 7 玉，每人专武再要 1~3 玉；全程玉余额 0~3）。同时自然槽位曲线 9/15/64/84/102/114 列使普通玩家最多带 2 名同伴（第 3 槽要 64 列，15 天最大船 37 列）。
4. **性能护栏**：同伴 AI 的 `_assign_tasks()` 每 0.25 s 重派、每次 38~110 ms（同帧执行只 0.8~8.5 ms）；满编 8 人一夜实测 **94~226 s CPU**（1 同伴 9 ms）。真机满编夜会明显掉帧/慢动作。

**Top 5**（§4.6）：① 巨浪 + 单舱 + 跳闸死局（建议：`rogue_wave.min_day` 2→4/5、`window_surge` 随舱缩放或钳 [8,20]、跳闸加迟滞、泵 2.0→2.5）② 奉纳玉通缩（建议：祈愿每 AP 一次或专武玉价 −1 一档）③ 槽位 64 列断崖（建议 26/34/44/56 或第 9 夜后开第 3 槽）④ 同伴 AI 重派开销（建议 0.5~1.0 s + 候选剪枝）⑤ 同层双泵与单舱限装 1 泵冲突（建议放宽待机泵校验或改词条说明）。

**护栏表**（§4.7）补齐 22 条通道的“现状钳制 / 沙盘实测极值 / 建议护栏 / 优先级”，其中高优先：同伴 AI 性能、槽位断崖；中优先级：`window_surge` 无钳、`crew.*_speed` 无钳、`scrap_gain_mult` / `scrap_daily_bonus` 无钳。

**HUD「船况数值账本」**（§4.8）：7 组 28 行的指标清单、每行的现有只读取数接口、唯一所需引擎增量（`ModifierStack.entries_for(stat_key)` 只读函数），可直接排进第 10 棒。

### 0.4 需要总导演拍板的 6 件事

1. 9C 是否授权动 `core/camera_rig.gd`（两段式取景，默认行为不变）。
2. 9C 承重柱：采纳“只改后果”的 A 案，还是接受同步 74 处测试夹具做硬校验。
3. 圆舷窗红支架：B 暗木小托件（推荐） / A 退役 / C 融入贴图（需 1 次 import）。
4. 第 10 棒字体选型 + 是否给 1 次 import；`navigation_overlay` 的 6 名自机名单。
5. 数值三件套（`rogue_wave.min_day`、`window_surge` 缩放/钳、槽位阈值 64→26）是否进第 10 棒或单独开数值棒。
6. 沙盘脚本 `tests/diag_balance_sandbox.gd/.tscn` 是否随报告一并提交（当前未 commit）。



## 1. 红线与核验记录

| 红线 | 核验方式 | 结果 |
|---|---|---|
| 零生产改动（`core/ scenes/ entities/ data/ assets/ project.godot STATUS.md` 及 35 个现有回归测试） | `git status -s`（收尾时） | ✅ 仅 3 个未跟踪白名单项：`?? docs/`、`?? tests/diag_balance_sandbox.gd`、`?? tests/diag_balance_sandbox.tscn`；无任何已跟踪文件被修改，无 `.uid` 等引擎副产物 |
| 零 `--import` | 全程命令记录 | ✅ 0 次 `--headless --import`。新脚本全程只以 `res://tests/diag_balance_sandbox.tscn` 运行；未加载新贴图 / 字体 |
| 零 `user://` 污染 | ① 每次启动前设 `APPDATA=%TEMP%/touhouark_diag_tools/appdata_*`，日志用 `--log-file` 指向临时目录；② 图鉴路径设到 `OS.get_temp_dir()/touhouark_diag_gallery_<pid>_<seed>.json` 且退出时删 `""/.bak/.tmp`；③ 收尾比对真实用户目录文件 sha256 与 mtime | ✅ `DIAG_DONE.user_dir` 实测为 `…/touhouark_diag_tools/appdata_*/Godot/app_userdata/TouhouArk`。真实 `art_gallery.json` sha256 = `99618b54c8265b4d57aeb7230a4314f495fcef8ebbc17782d29f0547d5bc83e2`（mtime 2026-12-18 22:06:06）、`save_slot_1.json` sha256 = `0d97804b992da13e5c37b2699625e076903f18b5a48ee1550735677aafc6aa90`（mtime 2026-12-19 00:58:22）——**与开工基线逐字节一致**；真实 `logs/` 目录仍为 5 个文件、无新增 |
| 白名单外不写 | 文件清单 | ✅ 只新增 `docs/overnight_audit_9c_10_balance.md`、`tests/diag_balance_sandbox.gd`、`tests/diag_balance_sandbox.tscn`。全部临时脚本 / 日志 / 隔离 `APPDATA` 都在 `%TEMP%/touhouark_diag_tools/`，收尾已删除 |
| 不触碰 `E:\TouhouArk_ArtStaging` | 全程 | ✅ 未访问 |
| 严禁 `git commit` | `git log -1` | ✅ HEAD 仍为 `bcfde0f feat(baton9b): upgrade bow/stern/keel to 2x HD sprites with 0px seam alignment`，无新提交 |
| 单次运行超时保护 | 外层 `timeout 1800` / `timeout 240~300`（smoke）+ 脚本内单航程 22 分钟软截止（`VOYAGE_LIMIT_MS`）+ 整批墙钟（`WALL_CLOCK_LIMIT_MS`） | ✅ 所有正式航程 `exit 0`；0 段被外层 timeout 杀掉；0 段 `truncated` |
| 收尾 `git status -s` | 见上 | ✅ 与开工基线相同的“仅白名单未跟踪文件” |

**其他观察（未处理，仅报告）**

- 会话开始时存在一个与本次任务无关的 Godot 进程：PID 26640，`D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe`（无参数，创建于 2026-12-18 12:16:06，推测是用户自己的项目管理器窗口）。**未杀死、未触碰**；本任务启动的沙盘进程已全部结束（收尾时 Godot 进程只剩 26640）。
- 机器在 03:40 前后休眠至 08:10 左右（非重启），期间 9 个沙盘进程保持运行；唤醒后继续完成剩余航程；`D_easy_s4` 因正/逆两个驱动同时补跑各留一条 `summary` 行（同一日志、同一结果，仅计时行重复），日志本身仅 1 份且完整。
- 沙盘脚本迭代记录（均只改白名单内的 `tests/diag_balance_sandbox.gd`）：
  1. 首版船长 Bot 每格重选目标会在两舱灾害间抖动 → 重写为“目标坚持”版；
  2. 首版泵供电逻辑只搜第 0 层空格，且防撞箱会占掉上层地板 → 改为按泵所在层用切比雪夫候选、先电后泵、必要时拆箱腾位；
  3. 受 Bot 缺陷影响的早期日志已全部废弃并重跑；B_hard / B_lunatic 10 段用最终脚本重跑后与旧日志逐字段一致（确定性）；A 组 20 段是 1 泵单舱短局、修正前后建造路径等价。最终主矩阵 80 段 + 对照 40 段均为同一最终版脚本口径。

**沙盘批次清点**

| 批次 | 段数 | 运行方式 | 结果 |
|---|---|---|---|
| 主矩阵 4 流派 × 4 难度 × 5 种子 × 15 天 | 80 | 9 车道（正向 6 + 逆向 3），每车道独立 `APPDATA`、`--log-file` | 80/80 有 `DIAG_VOYAGE` + `DIAG_DONE`，每份日志 1 个引擎头、0 SCRIPT ERROR；`exit 0` 80/80；`truncated` 0 |
| 对照 A2（`--cols=7`） | 20 | 2 车道（`matrix2`） | 20/20 完成 |
| 对照 A3（`--crates=2`） | 20 | 2 车道（`matrix3`） | 20/20 完成 |
| `--probe` 相机实测 | 1 | 单独进程 | 通过，数据见 §2.5 |
| 确定性双跑（B/normal/5 天 ×2，并行） | 2 | 并行 | 去掉墙钟字段后逐字段 diff = 0 |
| `--trace` 逐秒追踪（A/normal/种子 3 等） | 5 | 单独进程 | 用于 Bot 行为核对与 Top-1 逐秒表 |
| `--profile` 微基准（D/normal/6 天） | 1 | 单独进程 | 用于 `_assign_tasks` 耗时归因 |



## 2. 模块一 · 第 9C 棒全链路只读摸底

### 2.1 甲板栏杆与外挑台渲染归属

**结论：两者都画在 `scenes/exterior_deck_view.gd`（纯程序化矢量，零 PNG、零贴图），既不在 `core/cabin_edges_view.gd`，更不在冻结的 `core/grid_view.gd`（全文检索 `railing / cantilever / 栏杆 / 挑台` 零命中）。→ 9C 更换高清贴图无需解冻 `grid_view.gd`，也无需动 `cabin_edges_view.gd`。**

挂载：`scenes/m2_sandbox.gd:204-207` 以 `ExteriorDeckView` 之名挂在 `GridView` 下；`z_index = Z_LAYER.SEAM (5)`（`exterior_deck_view.gd:25`）；`EventBus.grid_changed` 触发重绘（`:26-27`, `:36-37`）。

| 部件 | 文件:行 | 画法 |
|---|---|---|
| 顶甲板栏杆（连续段） | `scenes/exterior_deck_view.gd:94-122` `_draw_roof_run` | 矢量线 |
| 外挑台 | `scenes/exterior_deck_view.gd:125-149` `_draw_cantilever` | 矢量线 |
| 竖隔墙 | `core/cabin_edges_view.gd:81-108` | 贴图 `thin_bulkhead_v`，缺图回退矢量 |
| 底龙骨 + 屋顶封边条 | `core/cabin_edges_view.gd:122-132` `_draw_trim` | 贴图 `hull_keel_hd`（每底列一块 64×24）+ 6px / 2px 色条 |
| 外墙立柱 / 承重横梁 | `core/grid_view.gd:3357-3600`（`ArtWallPillarLayer`、`ART_FLOOR_BEAM_Z`） | 冻结 |

**栏杆几何**（`cs = cell_size = 64`，下列为 1× 逻辑像素）：

| 元素 | 行 | 锚点 | 尺寸 | 颜色 / 线宽 |
|---|---|---|---|---|
| 连续段归并 | `:50-91` `get_roof_railing_runs()` | — | 同行且横向连续的屋顶格合并为一段：`surface_y = (row+1)·cs`，`left_x = start.x·cs`，`right_x = (end.x+1)·cs` | — |
| 木板带 | `:104-112` | `(left_x + 1, surface_y − 0.22·cs)` | 高 `0.22·cs` = 14.08，宽 `run_w − 2` | `WOOD_MID 7a4a32` + 1.2px `WOOD_DARK 4a2d24` 描边 + 每格 1px 缝 + 中线 20% 高光 |
| 扶手 | `:114-115` | `y = surface_y − 0.56·cs` = `surface_y − 35.84` | `left_x + 4` → `right_x − 4` | DARK 3.0px + `WOOD_LIGHT a56b45` 1.21px |
| 中横档 | `:116-117` | `lerp(rail_y, surface_y, 0.55)` | 同上 | DARK 1.4px |
| 立柱 | `:119-122` | 柱脚 `(left_x + 4, surface_y)` / `(right_x − 4, surface_y)`，柱顶 `rail_y − 2` | 高 37.84 | DARK 3.4 + LIGHT 1.17，顶圆 r 2.2 |

- **平铺 / 拉伸逻辑：不存在。** 没有任何贴图，全部按 `cell_size` 比例实时计算（无 2× 资源、无 `_scale`）。相邻格合并成段后仅两端有立柱、扶手连续一体。
- 既有测试契约：`tests/test_baton4_selfcheck.gd:1156-1181`——节点名 `ExteriorDeckView` 挂在 `_view` 下、`get_roof_railing_runs()` 接口、柱脚落在屋顶顶边线、拆分成多段。HD 化时保留节点名、父节点与该接口即可。

**外挑台几何**（逐格独立绘制，`rect = grid.cell_to_world_rect(cell)`）：

| 元素 | 行 | 几何（1×，格内相对坐标） |
|---|---|---|
| 横梁 | `:126-130` | `Rect2(rect.x + 1, rect.y + 0.78·H, W − 2, 0.14·H)`，即 y 49.92 ~ 58.88；`WOOD_MID` + 1.2 DARK |
| 朝向判定 | `:132-136` | `inner_left = _supports(left) or is_cantilever(left)`，`inner_right` 同理；`outer_dir = 1 if (inner_left and not inner_right) else (−1 if (inner_right and not inner_left) else 1)`——两侧都连着时**默认朝右**，相邻两格悬挑各自在右端画立柱，接缝处出现共用柱 |
| 斜撑 | `:139-142` | `(inner_x, base_y) → (outer_x, rect.y + 0.42·H)`，DARK 2.0 + 橙 55% 1.0 |
| 立柱 | `:144-145` | `(outer_x, base_y) → (outer_x, rect.y + 0.30·H)`，DARK 2.0 |
| 两道扶手 | `:146-149` | `WOOD_LIGHT` 1.6 / `ROPE d9c39a` 1.0 |

**9C HD 化施工面建议**：仅 `scenes/exterior_deck_view.gd` + 新 PNG（放 `assets/sprites/<业务域>/`，严禁 batch4+）+ 路径登记（`data/sea_visual_config.json` 或 `data/art_manifest.json`）→ 恰好 1 次 `--import`。栏杆 = "横向平铺带（每 64px 一周期，2× 源 128px、高 72px）+ 两端固定宽立柱精灵（锚在柱脚）"，中横梁与木板带烘焙进平铺带；挑台 = 逐格 128×128 精灵，锚在格左上角，三变体（朝左 / 朝右 / 中间连接格）。

### 2.2 「纯悬挑限 2 格 + 承重柱刚需」可行性

**（a）承重柱当前的力学 / 规则作用：纯软约束，没有任何硬性门槛。**

卡带 `data/blocks/general/keel_pillar_1x2.json`：`structural_support: 3`、`span_stress_reduction: 0.12`、`weight 3`、`cost 16`、`passable: true`（不阻挡通行）、`blocks_water: false`、`structure_back: true`。作用链：

| 环节 | 位置 | 行为 |
|---|---|---|
| 统计 | `core/ship_physics.gd:143-171` `_rebuild_structural_support` | 楼层索引 ≥ `exempt_floor_count (2)`（即 3F 起）要求 `已建列数 × required_per_column (1.0)` 的支撑，支撑 = **正下方一层**全部已建卡带的 `structural_support` 之和；不足则进 `support_shortfall_floors` |
| 徽章 | `scenes/structural_support_overlay.gd`、`core/ship_physics.gd:226-243` | 舷外「结构欠支」角标 + 顶栏文案 |
| 破洞权重 | `entities/hazards/hazard_manager.gd:875-883`、`core/ship_physics.gd:217-223` | 欠支楼层破洞抽取权重 ×1.45，稳固高楼 ×0.85 |
| 预览 | `scenes/build_controller.gd:678-720` `get_support_preview_warning` | 仅文字预警，注释明言“只预警，不阻断任何建造” |
| 候选池 | `entities/hazards/hazard_manager.gd:885-898` | 3F+ 楼板行进入破洞候选（`upper_floor_leak_candidates: true`） |

即：一根龙骨柱（支撑 3）可稳住 3F 的 3 列，收益 = 徽章消失 + 该层破洞抽中权重 1.45 → 0.85。

**（b）「纯悬挑限 2 格」规则已经存在并封板。**

`data/ship_physics_config.json:41-43` `"cantilever": { "max_cells": 2 }` → `core/m2_deck_ops.gd:1159-1168`（`get_cantilever_config()` / `get_max_cantilever_cells()`）→ `check_build_cantilever()` `:1218-1248`：从母墙向外数连续悬挑格（`:1240-1245`），`run >= max_cells` 即返回 `ERR_CANTILEVER_LIMIT`（`:1246-1247`）。另外 `_has_lower_roof_or_cabin()` `:1202-1213` 禁止在低层屋顶 / 船舱正上方挑出——**所以现行所有悬挑按定义都是“无下方支撑的纯悬挑”**，执行单描述的规则在字面上已被完整执行；目前不存在“有支撑的外挑台”概念。

调用链：`build_controller.gd:832`（预览 `_check_current_mode`）/ `:1136-1143`（`_try_build_cantilever`）→ `check_build_cantilever()` → `_pay_and_apply()` → `apply_build_cantilever()`（`m2_deck_ops.gd:1251-1258`，内部再校验一次）→ `grid.set_cantilever()`（`core/grid_model.gd:342-350`）→ `EventBus.grid_changed`。高亮列表 `get_buildable_cantilever_cells()` `:1289-1299` 也走同一校验。

**（c）最干净的唯一校验入口：`core/m2_deck_ops.gd:1218 check_build_cantilever()`。** 预览、落建、高亮三个入口全部经过它，`apply_build_cantilever()` 还会二次调用。若 9C 想做“有承重柱支撑可外伸第 3 格”，只需改 `:1240-1247` 的计数循环（改为数“正下方无支撑柱的连续格”），其余调用方零改动；但 2F 悬挑下方是舷窗行以外的 VOID（1F 外侧），要立支撑柱需要新的摆放域 / 新卡带，属于增量内容而非规则微调。

**（d）tests/ 中会建造 ≥ 3 格悬挑的既有测试：无。** 全仓检索 `set_cantilever / apply_build_cantilever / _try_build_cantilever / check_build_cantilever / max_cells`：

| 文件:行 | 内容 | 兼容性 |
|---|---|---|
| `tests/test_baton4_selfcheck.gd:1026` | `ops.get_max_cantilever_cells() == 2`“cantilever max length comes from ship_physics_config” | 若改默认限值需同步 |
| `tests/test_baton4_selfcheck.gd:1043-1050` | 左侧建 2 格后断言第 3 格返回 `ERR_CANTILEVER_LIMIT` 且不可建 | 正是“限 2 格”的封板断言；维持规则则零风险 |
| `tests/test_baton4_selfcheck.gd:1051`, `1125-1145` | 右侧悬挑、低层屋顶正上方拦截、3F 外墙外悬挑 | 不受影响 |
| `tests/test_wave2_content_merge_selfcheck.gd:488-489` | 仅遍历 `get_buildable_cantilever_cells()` 校验卡带摆放域 | 不受影响 |
| `tests/test_m2_step1_selfcheck.gd:252` | “已移除单梯悬挑上限”（梯子，无关） | 不受影响 |

没有任何测试直接调用 `grid.set_cantilever()` 绕过校验。

**（e）「承重柱刚需」若做成硬门槛的兼容性风险：高。** 11 个测试文件共 74 处在无承重柱的情况下直接盖 3F/4F（`_try_build_upper_deck` / `apply_build_upper_deck(≥2, …)`）：baton3(33)、m2_step1(9)、m2_step2(9)、m2_step3(7)、m3_weather(4)、baton4(3)、ship_physics(3)、wave2(2)、ux4(2)、m3_art(1)、m3_domain_content(1)。其中 `tests/test_baton3_selfcheck.gd:1080-1160 _test_structural_support` 更是明确断言“3F 可在欠支状态下建成并显示徽章，补柱后徽章消失”。

**建议**（按破坏面从小到大）：
- **A · 后果型（零破坏，推荐）**：维持软约束，把“刚需”做成可感知的代价——调 `data/ship_physics_config.json:23-35` 的 `undersupported_hole_weight`（1.45 → 2.0+），或给欠支楼层叠加夜间漏率 / 浪压 MULT。纯数据，零代码零测试。
- **B · 软硬折中**：仅在“欠支楼层已建 ≥ K 列（如 4）”时才禁止继续横向扩建，入口 `check_build_upper_deck()`（`core/m2_deck_ops.gd:570-605`），新增错误码 `ERR_SUPPORT_SHORTFALL` + 拒绝文案（`core/furniture_space.gd` 同款模式）。≤K 列的既有测试不受影响，宽体 3F 夹具需逐处核对。
- **C · 硬门槛**（首列 3F 即需柱）：击穿 74 处既有断言，不建议。

### 2.3 圆舷窗程序化红支架撞车定位

**绘制代码：`scenes/ship_hull_ornament.gd:219-237 _draw_sills()`**，画在 `sill` 子节点上（声明 `:42`，创建 `:52-54`）。锚点 `base_anchor(is_bow)` `:213-216` = 底层最外侧舷窗格的外缘；按侧镜像 `Vector2(side, 1) · _scale`（`:224`）；仅当该格是 `WINDOW` 时才画（`:225-227`）——左右各一条，即“那两条”。

| 元素 | 行 | 几何（64px 局部坐标，按侧镜像） | 笔触 / 颜色 |
|---|---|---|---|
| L 形框架 | `:228`, `:230-233` | `(-65,-65) → (-8,-65) → (0,-70) → (0,-122)`：沿 y=−65 的窗台横板 + 贴船舷上升 57px 的竖边 | outline `241d28` @10px → plank `955035` @7px → grain `d08b50` @2px |
| 斜撑 | `:229`, `:230-233` | `(-1,-96) → (8,-81) → (26,-71)` | 同上 |
| **橙红漆线** | `:234` | `(-64,-61) → (-8,-61) → (25,-68)` | **`lacquer ac3725` @4px** |
| **黄圆钉 ×4** | `:235-237` | `(-53,-65)`、`(-7,-66)`、`(0,-92)`、`(0,-116)` | outline r3.4 + **`brass f6cd7d` r1.9** |

- 颜色来源：`data/sea_visual_config.json:127-128` `wood { …, brass: f6cd7d, lacquer: ac3725 }`，校验于 `scenes/ukiyoe_sea_backdrop.gd:92`（只校验 6 个必需键）。
- **层级**：`sill.z_index = GridView.ART_WALL_PILLAR_Z − z_index`（`:53`）→ 绝对层 `Z_LAYER.HULL_FORE (20)`：高于舷窗（CABIN_WALL 4 / SEAM 5），高于新 HD 船首 / 船尾贴图（本体在 `HULL_BACK 2`，`:51`），低于前浪（SEA_FRONT 23）。外挂绘制矩形 1× 下 x ∈ [−175, 64]、y ∈ [−140, 24]，**完全罩住支架** → 程序化支架盖在新船壳贴图之上，即“撞车”。

| 方案 | 改动面 | 测试影响 | `--import` |
|---|---|---|---|
| **A 退役红支架** | `ship_hull_ornament.gd:229-237`：删斜撑 + 漆线 + 圆钉（约 9 行），可保留窗台横板 | 全仓无测试引用 sill / strut / lacquer（仅 `test_baton3:734` 的无关 "overflow sill" 字符串）→ 0 | 0 |
| **B 暗木小托件** | 同函数改笔触：斜撑 10/7/2 → 6/4/1 并改用 `shadow 543132`；漆线改 `shadow` @2 或删除；圆钉 r 3.4/1.9 → 2.4/1.2。也可在 `sea_visual_config.json` 的 `wood` 增可选键 `bracket`（新增键向后兼容） | 0 | 0 |
| **C 融入新外挂** | 暂存区重出 2 张 PNG（478×328 / 514×328）把托件烘焙进船壳；代码 `refresh()` / `_draw_sills()` 在贴图存在时跳过（约 3 行）；同步 `ARCHITECTURE.md:85` 文案 | `test_baton3` 的 `[9B seam]` 17 项（接缝列实底、底缘对齐 ≤ 2px）需重跑；`test_final_hull_art` 73 项 | 1 |

推荐 **B**（零 import、零测试风险、当棒可做）；若追求一体感，排进下一次资产棒走 C。

### 2.4 吃水刻度观感优化调研

**定义**（`scenes/ship_hull_ornament.gd`）：`DRAFT_MARK_COUNT = 9`（`:15`）、`DRAFT_MARK_TOP_Y = −2.0`（`:16`）、`DRAFT_MARK_STEP = 5.5`（`:17`）、`DRAFT_MARK_BOW_X = 17.0`（`:18`）、`DRAFT_MARK_STERN_X = −36.0`（`:19`）、采样数 5（`:20`）、默认长 7.5 / 短 4.8（`:21-22`）、描边宽 3.6 / 色线宽 2.0（`:23-24`）、白 `e3d0a6` / 红 `b64a37`（`:40-41`）。外部可覆盖：`data/sea_visual_config.json:22` `draft_marks { long, short, outline_width, color_width }` 与 `:128` `wood.draft_white / draft_red`（经 `ukiyoe_sea_backdrop.gd:44-47` 校验为数值、`:124` 传入）。

**几何**：第 i 条 `a = (x + side·(i−4)·1.2, −2 − 5.5·i)`，`b = a + (长 7.5 | 短 4.8, −0.8)`（`:166-169`, `:200-203`），i = 0…8 → y 从 −2 到 −46；以船壳贴图 alpha 采样裁切（5 点，alpha > 0.10，`:130-148`）。绘制：先 `_wood.outline 241d28` @3.6，再白 / 红交替 @2.0（`:206-207`）。

**对既有断言的影响**：

| test_baton3 行 | 断言 | 调饱和度 / 线宽 | 减数量 |
|---|---|---|---|
| `:108-114` | `long ≤ 7.7`、`short ≤ 4.9`、`outline ≤ 3.75`、`color ≤ 2.25`、白条亮度 < `f8e6bd` | **全部是上界，调小即安全** | 同左 |
| `:216` | `segments.size() == 18`（两侧各 9 条全部落在船壳轮廓内） | 不变 | **会破**：需同步为 `2 × DRAFT_MARK_COUNT` |
| `:221` | `TOP_Y ≤ 0`、`BOW_X < 22`、`STERN_X > −41` | 不变 | 只要锚点不动即安全 |
| `:242-287` | UV 归一化 / 1× 与 2× 采样一致（探针点 `(17,−2)`、`(−36,−2)` 等为字面量） | 不变 | 只测映射函数，与条数无关 |
| `tests/test_ux3_sea_hull_selfcheck.gd` | 配置 4 个键必须为数值 | 改数值安全 | — |

**建议**：
- **零代码方案**（推荐先做）：仅改 `data/sea_visual_config.json`——`draft_marks → { long: 6.5, short: 4.0, outline_width: 3.0, color_width: 1.6 }`，`draft_red → 9c6a55`（去饱和砖红）、`draft_white → d9c9a4`。0 代码 0 测试 0 import（JSON 不需导入）。
- **减数量方案**：`DRAFT_MARK_COUNT 9 → 6`、`DRAFT_MARK_STEP 5.5 → 8.0`（y = −2 … −42，仍全部在船头红舷缘 y −70.5 ~ −52.5 之下，满足 `:13-14` 注释约束），需同步 `tests/test_baton3_selfcheck.gd:216` 为 12，并新增一条“刻度不侵入红舷缘”的断言。

### 2.5 宽船体出屏的相机策略

**现状数学**（`core/camera_rig.gd:296-326 compute_safe_overview_frame`）：

```
safe = (16, 80, vp.x − 32, vp.y − 160)                    # HUD 安全区
raw  = min( safe.w / (W + 2·P), safe.h / H )              # P = overview_padding_x = REACH = 88（ship_hull_ornament.gd:75 注入）
z    = clamp(raw, auto_fit_min_zoom 0.55, overview_max_zoom 1.0)
```

`W` 来自 `compute_hull_world_bounds()`（`:248-279`，含舷窗，**不含外挂**）。新外挂实际外伸：船尾左 171px、船头右 193px（1×），合计 364px，远超留白 176px。

- `test_m2_step3` 的“100%”契约（`tests/test_m2_step3_selfcheck.gd:177`）锁的是 **768×640 + 初始 6 格宽破板船（4 列 + 2 窗 = 384px）**：`raw = 736 / (384 + 176) = 1.314 → 1.0`。
- 1280×720 下 16 总格以内 `raw ≥ 1.0`，船体本身不缩；出屏的只是外挂。按解析计算：14 格右端出屏 1px；15 / 16 格木舵左出 11 / 43px、船首右出 33 / 65px——与 STATUS.md 记录的引擎实测一致。

**建议公式：两段式（保住小视口契约，宽船体外挂完整露出）**

```
# 输入：hull = compute_hull_world_bounds()；O_L / O_R = 外挂相对 hull 的左右外伸（取自 get_hull_ornament_draw_rect）
# 第一段：既有契约原样保留——船体（含舷窗）按 REACH 留白落入 HUD 安全区，封顶 100%
z_hull = clamp( min( safe.w / max(W + 2·P, 1), safe.h / max(H, 1) ), 0.55, 1.0 )

# 第二段：外挂只需完整落在“整个视口”内（左右各留 edge_margin），按视觉包络重新居中
vis_w   = W + O_L + O_R
avail   = vp.x − 2·edge_margin                       # 建议 edge_margin = 8
z       = z_hull                    if vis_w · z_hull ≤ avail
          max(avail / vis_w, 0.55)  otherwise        # 不跌破 auto_fit_min_zoom，保住 step3 的 [0.55, 0.65) 保底断言
center.x = hull_center.x + (O_R − O_L) / 2           # 包络居中（现为 +11px）
```

**数值表（解析计算，1280×720，edge_margin = 8）**：

| 总格数（含 2 窗） | W | 现行 z | 现行外挂两端（屏坐标） | 新公式 z | 新公式外挂两端 |
|---|---|---|---|---|---|
| 13 | 832 | 1.0 | 完整 | 1.0 | [42, 1238] |
| 14 | 896 | 1.0 | 船首右出 1px | **1.0** | [10, 1270] 完整 |
| 15 | 960 | 1.0 | 左出 11 / 右出 33 | **0.955** | 完整 |
| 16 | 1024 | 1.0 | 左出 43 / 右出 65 | **0.911** | 完整 |
| 17 | 1088 | 0.987 | 两侧出屏 | 0.871 | 完整 |
| 20 | 1280 | 0.857 | — | 0.769 | 完整 |
| 28 | 1792 | 0.634 | — | 0.586 | 完整 |
| 32（满宽 30 列） | 2048 | 0.561 | — | 0.550（触底） | 各出约 23px（保底优先） |

小视口契约核验（768×640，初始船）：`z_hull = 1.0`，`vis_w = 748 ≤ 768 − 16 = 752` → **仍为 100%**（余量 4px；若取 `edge_margin = 4` 余量 12px）。`test_baton3:2104-2112`（初始船外挂两端在安全框内）在新公式下为 [42, 1238] ⊂ [16, 1264]，仍成立。

**引擎内实测核验**（`diag_balance_sandbox.tscn -- --probe`，真实 `CameraRig.compute_hull_world_bounds()` / `compute_safe_overview_frame()` + 真实外挂绘制矩形）：`hull = [192, 448, 384, 128]`，船尾 `[21, 436, 239, 164]`、船头 `[512, 436, 257, 164]`，`O_L = 171`、`O_R = 193`、`overview_padding_x = 88`、`KEEL_HEIGHT = 24`；初始 4 列船在默认视口 `zoom = 1.0`、`position = (384, 512)`。两段式公式按 `edge_margin = 8` 代入：

| 视口 | 总格数 | 现行 z（实测） | 现行外挂两端 | 新公式 z | 新公式外挂两端 |
|---|---|---|---|---|---|
| 768×640 | 6（step3 契约船） | 1.0 | [21, 769] | 1.0 | [10, 758] |
| 768×640 | 10 / 13 / 14 | 0.902 / 0.730 / 0.687 | 船尾左出 59 / 45 / 41px | 0.749 / 0.629 / 0.597 | 完整 |
| 1280×720 | 13 | 1.0 | [53, 1249] 完整 | 1.0 | [42, 1238] |
| 1280×720 | 14 | 1.0 | [21, 1281] 右出 1px | **1.0** | [10, 1270] 完整 |
| 1280×720 | 15 / 16 | 1.0 / 1.0 | 左出 11 / 43，右出 33 / 65 | **0.955 / 0.911** | 完整 |
| 1280×720 | 17 / 18 / 20 | 0.987 / 0.940 / 0.857 | 两侧出屏 | 0.871 / 0.834 / 0.769 | 完整 |
| 1280×720 | 24 / 28 / 32 | 0.729 / 0.634 / 0.561 | 两侧出屏 | 0.665 / 0.586 / 0.550（触底） | 32 格时仍各出 23px |
| 1920×1080 | 13 ~ 24 | 1.0 | 完整 | 1.0 | 完整 |
| 1920×1080 | 28 / 32 | 0.959 / 0.849 | 左出 64 / 54px | 0.883 / 0.789 | 完整 |

结论：解析表与实测逐格一致（误差 < 0.001）；现行公式在 1280×720 下从第 14 格起船首开始出屏，新公式把出屏点推到 32 格触底（且可按 `(O_R − O_L)/2 = 11px` 再居中抵消）。

**改动面（供 9C / 第 10 棒授权，本次未动）**：仅 `core/camera_rig.gd` 的 `compute_safe_overview_frame()`（`:296-326`）+ `CAMERA_CONFIG` 增 `ornament_overhang_left / right`、`viewport_edge_margin` 三个键（默认 0 → 未注入时行为逐位不变）；实际外伸量由 `scenes/ship_hull_ornament.gd:75` 一并 `configure()`，相机保持内容无关。需重跑：`test_m2_step3`（`:142-222` 取景段、`:657-720` 背景铺满与缩放不变量）、`test_ux1_layout:38`（32×12 格船体入框）、`test_baton3:2095-2112`、`test_ux3_sea_hull`、`test_ship_physics`（吃水镜头跟随）、`test_m4_step3b`（30 列船）。按惯例相机总览缩放属保护系统，须由总导演明示授权后再动。

## 3. 模块二 · 第 10 棒（UI / UX）全链路只读蓝图

### 3.1 `scenes/synergy_badges.gd` 分母 Bug

**Bug 位置：`scenes/synergy_badges.gd:57-58`**

```gdscript
var tier: Dictionary = item.current if active else item.next              # :57
label.text = "%s %d/%d" % [item.name, item.members.size(), tier.count]    # :58
```

激活时取的是 `item.current.count` = **已经达成的那一档**的人数门槛，所以徽章恒显示 `N/N`，玩家永远看不出后面还有更高档。例：`tag_chireiden`（2 / 3 / 4）在船 2 人显示“地灵殿 2/2”，正确应为 2/4；`tag_playable_cast`（2 / 3 / 4）2 人显示“自机组 2/2”。

**根因在数据侧**：徽章字典由 `core/synergy_system.gd:122-123` 构造，只有 `id / name / members / current / next / active / effective`，**没有最高档**，视图无从得知上限。这个错误分母还被两条既有断言固化（见下）。

**27 组羁绊档位分布**（`data/synergies/*.json`）：

| 档位结构 | 数量 | 卡 |
|---|---|---|
| 单档（2 人） | 18 | 15 组 `crew_pair`（`pair_*`）+ `tag_eientei`、`tag_scarlet_library`、`tag_shrine_miko` |
| 两档（2 / 3） | 5 | `tag_outcast_abyss`、`tag_scarlet_mist`、`tag_three_witches`、`tag_water_affinity`、`tag_youkai_mountain` |
| 三档（2 / 3 / 4） | 3 | `tag_chireiden`、`tag_playable_cast`、`tag_scarlet_mansion` |
| 两档（2 / 4） | 1 | `tag_mansion_sisters` |

即 **9 组是多档**，当前全部显示成错误的 `N/N`。

**精确改动方案（显示最高档分母 + 阶梯色描边）**：

1. `core/synergy_system.gd:122-123` 徽章字典增三个字段（纯增量，旧读数不受影响）：
   `"top": int(card.tiers.back().count)`、`"tier_index": card.tiers.find(current)`（未激活为 −1）、`"tier_count": card.tiers.size()`。
2. `scenes/synergy_badges.gd:58` 分母改为 `int(item.get("top", tier.count))`——保留回退，手工构造的旧字典 / 测试夹具仍可用。文本 `"%s %d/%d"`，例“地灵殿 2/4”。
3. `:62-63` 悬停补一行“第 x / y 档”；`:98-100` 折叠胶囊同步用 `top`。
4. `:65-76` 阶梯色（替换现有三态边框色，`StyleBoxFlat` 仅换 `border_color` / `font_color`，不改尺寸，布局断言不受影响）：

| 状态 | 条件 | 描边 | 字色 |
|---|---|---|---|
| 未激活 | `not active`（HUD 不展示，仅选人 / 弹窗用） | `536474`（灰，沿用现值） | `b0bdc7` |
| 白昼休眠 | `active and not effective` | `7d93a8`（沿用现值） | `c4d0dc` |
| 铜 | 多档卡的**第一档** | `b4714d` | `ffd9a8` |
| 银 | 多档卡的**中间档** | `b9c4cf` | `eef3f7` |
| 金 | 单档卡（已满）或已到**最高档** | `d5a451`（沿用现值） | `ffdf96` |

5. **受影响单测清单**：

| 文件:行 | 现断言 | 改后 | 处理 |
|---|---|---|---|
| `tests/test_m4_step3_synergy_roster_selfcheck.gd:151` | `_badge("自机组 2/2")` | “自机组 2/4” | 同步（`tag_playable_cast` 最高档 4） |
| `tests/test_baton6c_synergy_refactor_selfcheck.gd:278` | `["最初主角 2/2", "自机组 2/2", "东方红魔乡 2/2"]` | `["最初主角 2/2", "自机组 2/4", "东方红魔乡 2/3"]` | 同步（`tag_scarlet_mist` 两档 2 / 3） |
| `tests/test_m4_step3_synergy_roster_selfcheck.gd:153, :169` | “最初主角 2/2”“外来者的归乡 2/2”（双人单档） | 不变 | — |
| `tests/test_m4_step3_synergy_roster_selfcheck.gd:256` | “浮冰 2/2”（虚构单档卡） | 不变 | — |
| `tests/test_m4_step3_synergy_roster_selfcheck.gd:212-235` | 6 列、6 子节点、徽章互不遮挡 | 文本等宽（`2/4` 与 `2/2` 同宽）、边框仍 1px → 不变 | — |
| `tests/test_m4_step3_synergy_roster_selfcheck.gd:144-146` | 内部预览 `next.count == 2`、HUD 不显示未激活 | 不变 | — |

建议顺手补 3 条新断言：多档卡 2 人时文本为 `x 2/4`、到顶后 `x 4/4` 且描边为金色、单档卡描边为金色。

### 3.2 `navigation_overlay.gd` 拆幕蓝图

#### 现状：节点树（`scenes/navigation_overlay.gd`）

```
NavigationOverlay  (CanvasLayer, layer 110, PROCESS_MODE_ALWAYS；由 voyage_session.gd:21-24 创建)
├─ _curtain  ColorRect  全屏 07121cf5（:11, :42-45）
│  └─ CenterContainer
│     └─ _box  VBoxContainer  min 宽 340，间距 14（:49-51）
│        ├─ _heading  Label  font 28（:13, :55）
│        ├─ _details  Label（存档摘要：第 N 天 · 模式 · 人数 · 船长 · 难度）（:105-109）
│        ├─ _captain_picker  VBoxContainer  仅 TITLE 可见（:57-68）
│        │  ├─ “选择船长”
│        │  └─ _captain_scroll  ScrollContainer "CaptainScroll"
│        │     └─ _captain_options  GridContainer  卡 164×126，最多 7 列（:18-20）
│        │        └─ Button "Captain_<id>" ×21（toggle + ButtonGroup + 待机立绘 icon）（:131-151）
│        ├─ _difficulty_row  HBoxContainer  仅 TITLE 可见（:70-78）
│        │  └─ _difficulty_picker  OptionButton "DifficultyPicker"（:74）
│        ├─ _actions  HFlowContainer  每次开页重建（:79-83）
│        └─ _status  Label（移到末位，:80）
└─ _gallery_view  ArtworkGalleryView "GalleryOverlay"  懒建（:335-348）
```

页面枚举 `Page { CLOSED, TITLE, MENU, CONFIRM, GALLERY }`（`:4`）。具名按钮：`ContinueVoyage`、`NewStandard`、`NewEndless`、`TitleGallery`（`:112-117`）；`SaveVoyage`、`LoadVoyage`、`MenuGallery`（`:232-239`）；`ConfirmNew`（`:272`）。

#### 启动流程

1. `project.godot` 主场景 `res://scenes/m2_sandbox.tscn` → `M2Sandbox._ready()`（`scenes/m2_sandbox.gd:99-385`）装配全部子系统，末尾 `session.setup(self, interactive)`（`:384-385`）。
2. `interactive = 非无头 且 挂在场景树根`（`m2_sandbox.gd:100`）。`voyage_session.setup()`（`scenes/voyage_session.gd:14-29`）：交互态把 `formal_save_path` 设为 `user://save_slot_1.json`，建 `SaveManager` 并订阅 `day_started` 自动存档；`interactive or show_navigation` 时创建导航并 `setup(host)`；`launch_seed == null` 时 `show_title()`（`:25-26`）；已开航则立即自动存档。
3. 无头直载（全部既有自检）：不建导航、不碰正式槽，直接进白昼。

#### 信号流

| 触发 | 路径 |
|---|---|
| HUD「系统 [Esc]」按钮 | `navigation_overlay.gd:37-39`（加入 `host._hud._row`）→ `show_menu()` |
| Esc | `:408-430`：TITLE 忽略；CONFIRM → `_cancel_confirm`；MENU → `close_overlay`；GALLERY → 图鉴 Esc 或返回；CLOSED 且运行中 → 先 `cancel_active_tool()` 再 `show_menu()` |
| 开 / 关幕 | `_open(page)` `:300-312` → `host.set_navigation_blocked(true)`（`m2_sandbox.gd:1568-1580`：模拟冻结 + 整个沙盒 `PROCESS_MODE_DISABLED`）；`close_overlay()` `:315-319` 反向解冻 |
| 开航 | `request_new(mode, seed, captain, difficulty)` `:243-273` → 有存档且非 MENU 页时进 CONFIRM，否则直接 `_launch` → `session.start_new_voyage()`（`voyage_session.gd:138-143`，`call_deferred` 换场景） |
| 续航 | `ContinueVoyage` → `session.continue_from_title()`（要求 `is_title()`，`voyage_session.gd:74-77`）→ `import_state` → `close_overlay()` |
| 存 / 读 | `session.save_formal()` / `load_formal()`（仅白昼） |
| 图鉴 | `show_gallery()` 懒建 → 关闭回来源页（`:323-370`） |
| 回标题 | 结算界面 `title_button`（`voyage_overlay.gd:51,75`）→ `session.return_to_title()` → `show_title()` |
| F1 重开 | `session.restart_with_seed()` / `restart_voyage()`（`voyage_session.gd:155-170`）→ 有导航走 `request_new()` |

#### 拆幕方案：两幕同层、API 向后兼容

| | 第一幕 · 实景方舟动态封面 | 第二幕 · 出航整备 |
|---|---|---|
| 页面 | 新增 `Page.COVER`，新入口 `show_cover()` | 沿用现 `Page.TITLE` 与 `show_title()`（语义改为“出航整备”） |
| 入口 | 启动（`voyage_session.gd:26`）与 `return_to_title()`（`:117`）改调 `show_cover()` | 第一幕“开始新航程” / 菜单“重新开始新航行” |
| 内容 | 左下竖排 5 个大按钮：`NewVoyage` 开始新航程 / `ContinueVoyage` 继续航程 / `TitleGallery` 名作图鉴 / `Settings` 设置 / `QuitGame` 退出；`_details` 继续显示存档摘要 | `Captain_<id>` 选人 + `_difficulty_picker` 难度 + 模式分段选择（保留 `NewStandard` / `NewEndless` 名字）+ **船况预览** + “出航” |
| 船况预览 | — | 所选船长的卡名 / 特质摘要（复用 `_trait_summary()` `:197-214`）/ 标签（`tag_text()`）/ 专武与进化名（`data/crew_evolutions/`）/ 难度四系数（`Difficulty.summary()`）/ 该难度初始废料（`20 × starting_resource_mult`） |

**兼容映射**：

| 旧 API / 节点名 | 拆幕后 | 处理 |
|---|---|---|
| `show_title()` | 打开第二幕 | **行为不变** |
| `is_title()` | `_page in [COVER, TITLE]` | 封面态续航 `continue_from_title()` 仍可用 |
| `ContinueVoyage`、`TitleGallery` | 留在第一幕 | 名字不变 |
| `NewStandard`、`NewEndless`、`ConfirmNew`、`request_new()`、`is_confirm()` | 留在第二幕 | 名字与行为不变 |
| `Captain_<id>`、`CaptainScroll`、`_captain_options`、`_difficulty_picker`、`_picked_difficulty`、`_choose_difficulty()` | 留在第二幕 | 名字不变；**在 `setup()` 时即预建**，封面态下 `item_count` 也为 4 |
| `show_menu()`、`close_overlay()`、`SaveVoyage`、`LoadVoyage`、`MenuGallery`、`show_gallery()`、`get_gallery_view()`、`is_gallery()`、`_curtain` | 不变 | `_curtain` 保留，封面态改用渐变样式 |
| 音效档位（`_toggle_sound` / `_refresh_sound` `:217-222`, `:234-236`） | 迁入新 `Page.SETTINGS` | 游戏内菜单保留入口 |
| `QuitGame` | 新增 | 仅 `interactive` 下显示，无头永不出现 |

**实景动态封面的技术要点（现状会“冻屏”）**：

1. 导航期间沙盒 `PROCESS_MODE_DISABLED`（`m2_sandbox.gd:1579`），子节点 `sea`（`:375-377`）一并停摆；且 `sea._process` 取 `_game.get_effective_sim_dt(delta)`（`ukiyoe_sea_backdrop.gd:226-227`），而它在 `_navigation_blocked` 时返回 0（`m2_sandbox.gd:614-617`）→ 海面、流云、前浪完全静止。做法：`sea.process_mode = Node.PROCESS_MODE_ALWAYS`，并在 `ukiyoe_sea_backdrop.gd:227` 加封面分支 `_navigation_blocked 时 dt = minf(delta, 1/30.0) × cover_speed`，只推进波相位与云漂移（`_process` 只读天气 / 阶段 / 吃水，不写模拟状态）。
2. 幕布 `07121cf5`（不透明度 96%）→ 封面态换半透渐变（左浓右淡，alpha 约 0.85 → 0.30），让船体、外挂、吃水刻度、舷窗海景透出；同时隐藏 HUD（否则 56px 顶栏 / 40px 工具条会透出）。
3. 封面电影感可用现有 `CameraRig.set_manual_zoom(1.15)` + `pan_by_world_delta()` 慢摇，但 `CameraRig` 同样受 `process_mode` 继承影响，需一并设 `ALWAYS` 或改由导航层驱动。
4. **「6 名自机船长」是数据决策**：现状 **21 人全部可选**（21 张卡都没有 `playable_captain` 字段，默认 `true`，`core/crew_card_registry.gd:130`）；带 `playable_cast` 标签的恰好 6 人：reimu / marisa / reisen / sakuya / sanae / youmu。`captain_eligible` 角色标签只在 reimu / marisa / nitori 三张卡上，常量 `ROLE_CAPTAIN_ELIGIBLE`（`:27`）在非测试代码里零引用。建议数据层给其余 15 张卡写 `"playable_captain": false`（符合“内容即数据”）。另注：`ARCHITECTURE.md` 写的“14 位船长”与数据（21）已不同步。

**直接依赖旧节点名或启动状态的无头测试（7 个文件）**：

| 文件:行 | 依赖内容 | 类型 | 拆幕后 |
|---|---|---|---|
| `tests/test_formal_save_selfcheck.gd:19-38` | 启动态 `is_title()`、`ContinueVoyage.disabled`、直接按 `NewStandard` → “launch goes straight to gameplay”、`return_to_title()` 后按 `NewEndless` | **启动状态** | 需同步：先按 `NewVoyage` 进第二幕；“直进玩法”改为“第二幕 → 确认 → 玩法” |
| `tests/test_formal_save_selfcheck.gd:114-130, :190, :236-249` | Esc 菜单、`SaveVoyage` / `LoadVoyage`、`_status`、`close_overlay()`、`ContinueVoyage` + `_details` 含“第 10 天 · 无尽漂流 · 在船 4 人” | 旧节点名 | 不变（`_details` 在封面态也要填充） |
| `tests/test_captain_selfcheck.gd:66-85` | 启动态 `CaptainScroll` / `NewStandard` / `NewEndless` / `_captain_options` 数量 / `Captain_reimu.button_pressed` / 图标 / 768×640 布局 | **启动状态** | 需同步：先 `show_title()` 或按 `NewVoyage` |
| `tests/test_captain_selfcheck.gd:101-105` | `return_to_title()` 后直接取 `Captain_marisa`、`NewEndless`、`ConfirmNew` | 旧流程 | 回标题改回封面 → 需补一步进第二幕 |
| `tests/test_wave2_content_merge_selfcheck.gd:41-119` | 显式 `show_title()` 后取 `CaptainScroll` 等；`:87` `_captain_options.get_child_count() == 21` | 旧节点名 | `show_title()` 行为不变则安全；但“6 名自机”使 `:87` 的 21 变 6 → **必须同步** |
| `tests/test_baton4_selfcheck.gd:186-196` | 启动态 `_difficulty_picker.item_count == 4`、`_choose_difficulty("hard")`、`_picked_difficulty` | **启动状态** | 第二幕控件预建即可不变 |
| `tests/test_baton4_selfcheck.gd:204-211` | `request_new(...)` → `is_confirm()` | 旧流程 | 不变 |
| `tests/test_baton5_artwork_selfcheck.gd:1508-1516, :2179-2278` | 启动态 `is_title()`、`_navigation_blocked`、`process_mode ALWAYS`、`layer == 110`、`TitleGallery`、图鉴往返、`_curtain.visible`、`show_menu()`、`MenuGallery` | 启动状态 + 旧节点名 | `is_title()` 对封面为真、`TitleGallery` 留封面、`_curtain` 保留 → 不变 |
| `tests/test_m4_step3_synergy_roster_selfcheck.gd:35-36, :110-113` | 显式 `show_title()` 后 `Captain_reimu` 文案、`close_overlay()` | 旧节点名 | 不变 |
| `tests/test_ux2_feedback_selfcheck.gd:28, :174-183` | `show_menu()` / `close_overlay()` 与模拟暂停 | 旧节点名 | 不变 |

建议新增专项 `tests/test_baton10_navigation_acts_selfcheck.tscn`：启动即封面、5 个入口齐备、`NewVoyage` → 第二幕 → 返回、设置页切换音效档位、无头下无 `QuitGame`、封面期间海面相位推进而模拟步长为 0、封面期间 HUD 不可见。

### 3.3 全局浮世绘和纸 Theme 与局部覆盖清册

**总览**（只统计 `core/ scenes/ entities/` 的 `.gd`）：

| 类别 | 数量 | 文件数 |
|---|---|---|
| `add_theme_font_size_override`（执行单所指的“67 处”） | **67** | 19 |
| `add_theme_color_override` | 104 | 15 |
| `add_theme_stylebox_override` | 39 | 12 |
| `StyleBox*.new()` 构造 | 40 | 12 |
| `ThemeDB.fallback_font` / `draw_string` 手绘文本 | 6 处（3 个文件） | 3 |
| 临时 `Theme.new()` | 2 | 2 |

**前置事实：全工程没有任何字体文件（`.ttf / .otf` 零个），`project.godot` 没有 `gui/theme/custom`，也没有 `add_theme_font_override`。所有中文都靠 Godot 内置回退字体（随系统字体而变）渲染。**“浮世绘和纸 Theme”的第一步必须是落地字体资源，否则换一台机器字形就不一样。

字号字面量分布：12–15 px 约 36 处、22–28 px 标题 9 处、9–11 px 角标 8 处、16 / 18 / 40 零散 3 处、命名常量 9 处（`TOOLBAR_FONT_SIZE`、`STATUS_FONT_SIZE`、`ALERT_FONT_SIZE`×2、`WATER_LABEL_FONT_SIZE`×2、`TAG_FONT_SIZE`、`FONT_SIZE`×2）、变量 1 处。

**清册 A · 可删除，交由全局 Theme 接管（48 处）**

| 文件 | 处 | 行:字号 → 字阶 |
|---|---|---|
| `scenes/artwork_modal.gd` | 9 | 178:26、229:22 → 标题；308:15、848:15 → 副标题；294:14、302:14 → 正文；194:13、353:13、856:13 → 标注 |
| `scenes/artwork_gallery_view.gd` | 8 | 103:26 → 标题；112:16、494:18 → 副标题；206:13、130:12、498:12、530:12 → 标注；549:40 字形 → 见清册 B |
| `scenes/hud.gd` | 8 | 690:15 → 副标题；1987:13、2023:13 → 标注；526 `TOOLBAR`、772 `STATUS`、1296 / 1325 `ALERT`、1502:11 → **须等值迁移**（`test_ux1` / `test_m2_step3` 锁定 56px 顶栏与 40px 工具条） |
| `scenes/artwork_detail_view.gd` | 6 | 171:22 → 标题；188:15、362:15 → 副标题；179:13、205:13、213:13 → 标注 |
| `scenes/event_modal.gd` | 5 | 344:15、336:15 → 副标题；351:14、620:14 → 正文；310:12 → 标注 |
| `scenes/navigation_overlay.gd` | 2 | 55:28 → 标题（封面大字）；135:13 → 标注 |
| `scenes/voyage_overlay.gd` | 2 | 20:24、37:22 → 标题 |
| `scenes/dawn_report.gd` | 2 | 66:25 → 标题；26 `points` 变量 → 见清册 B |
| `scenes/hud_day_actions.gd` | 2 | 59:14、88:14 → 正文 |
| `scenes/synergy_badges.gd` | 2 | 64:12、102:12 → 标注（随 §3.1 改造一并迁） |
| `scenes/blueprint_unlock_modal.gd` | 1 | 47:22 → 标题 |
| `scenes/ship_readout.gd` | 1 | 17:14 → 正文 |

对应颜色也可一并收编为语义色：纸金系 `e6cf96 / d6c49c / ffe0a6 / ffdda0 / d8c187`、青灰系 `9aa7ba / a6b2c4 / 8794a8 / 9fb0c8`、玉绿 `9ad6a8`、琥珀 `ffcf7a`、朱橙 `ffab70`、墨 `202737`。StyleBox 侧可抽成 Theme 变体：纸面面板（`blueprint_unlock_modal.gd:33-39`、`crew_barks.gd:22-27`）、对话框贴图面板（`event_modal.gd:375-388`）、吐司面板（`hud.gd:678-684`）、胶囊（`hud_crew_strip.gd:68-75`）。

**清册 B · 需保留特例（19 处）**

| 类别 | 位置 | 理由 |
|---|---|---|
| 冻结文件 | `core/grid_view.gd` 909 `TAG_FONT_SIZE`、1329:11、1498 / 1516 `WATER_LABEL_FONT_SIZE`、1823:11、3643:10、4073:10（7 处） | 文件冻结，且均为世界内水尺 / 交互提示 / 过载角标 |
| 世界空间文字（随相机缩放） | `entities/player/player.gd` 1059:14、1070:12；`entities/crew/companion_actor.gd` 465:15、500:10、512:9；`entities/hazards/interactable.gd` 106 `FONT_SIZE`；`entities/blocks/block_visual.gd` 91 `FONT_SIZE`（7 处） | 字号 = 世界像素，不属于 UI 字阶；只需切换字体引用 |
| HUD 编制条 | `scenes/hud_crew_strip.gd` 66:14、426:15、449:10（3 处） | 布局被 `test_m4_step3:212-235` 锁定 |
| 动态 / 字形 | `scenes/dawn_report.gd` 26（按分数分档）、`scenes/artwork_gallery_view.gd` 549:40（占位字形）、`scenes/hud.gd` 1502:11（镜头胶囊） | 语义特殊，各留一个 Theme 变体即可 |
| 调试面板 | `scenes/debug_panel.gd` 148:14、166:12 | 仅编辑器 / 调试构建装配 |

**清册 C · 手绘文本需切换字体引用（6 处 + 2 处临时 Theme）**

| 位置 | 现状 | 改法 |
|---|---|---|
| `scenes/structural_support_overlay.gd:196, :212, :218` | `ThemeDB.fallback_font` + `draw_string` | 改取全局字体的标题字重（“结构欠支”徽章） |
| `scenes/portal_overlay.gd:93, :99` | 同上 | 改取全局字体标注级 |
| `scenes/power_overlay_view.gd:93` | `draw_string(ThemeDB.fallback_font, …, 14, ink)` | 同上 |
| `scenes/hud.gd:1714-1716`、`scenes/hud_crew_strip.gd:561` | 各自 `Theme.new()` 临时主题（提示气泡） | 继承全局 Theme，只覆盖气泡面板样式 |

**字体选型建议（免费可商用，适合 1280×720 中文浮世绘和纸）**

| 字体 | 授权 | 气质 / 适用 | 注意 |
|---|---|---|---|
| **思源宋体 / Noto Serif SC** | SIL OFL 1.1 | 衬线宋体，典雅；7 个字重，适合**标题 + 正文**，中西文齐全 | 全量大，须子集化；OFL 子集需保留版权声明，改名需避开保留字体名 |
| **霞鹜文楷 LXGW WenKai** | SIL OFL 1.1 | 楷体手写感，最贴“和纸题跋”；适合**题跋 / 题词 / 名作铭牌** | 笔画细，≤ 12px 可读性一般；有 Lite / Screen 子族可选 |
| **汇文明朝体** | 基于思源宋体补字的日式明朝体；**授权页需人工核对**后再用 | 更“江户”味，适合大标题 | 未核实前不纳入 |
| **京華老宋体** | 发布页声明可免费商用（非 OFL） | 老宋体，封面大字 | 需随包附声明 |
| 朱雀仿宋 / 站酷系列 | OFL / 免费商用 | 标注、小字点缀 | 可选 |

推荐组合：**标题 = 思源宋体 Bold，正文 = 霞鹜文楷 Regular（或思源宋体 Regular），标注 = 思源宋体 Regular**。用 `pyftsubset`（fonttools）按“全部 `data/*.json` 字符串 + UI 字面量”的字符集子集化，每款控制在 1.5–2 MB；并加一条自检断言“数据文件全部字符 ⊂ 字体 cmap”。字体文件需 1 次 `--import`。

**4 级字阶表（1280×720 逻辑像素）**

| 级别 | 字号 / 行高 | 字重 | 用途 | 颜色 | 对应现值 |
|---|---|---|---|---|---|
| 标题 | 26 / 34（封面大字 30） | Bold 700 | 模态标题、图鉴标题、结算标题 | 纸金 `e6cf96` | 22–28 共 9 处 |
| 副标题 | 16 / 24 | SemiBold 600 | 名作名、船长名、区块标题、奇观提示 | 淡金 `d6c49c` | 15–18 共 11 处 |
| 正文 | 14 / 22 | Regular 400 | 事件正文、按钮、读数 | 米白 `e8dcc0`（纸面上用墨 `202737`） | 13–14 共 17 处 |
| 标注 | 12 / 18 | Regular 400 | 角标、提示行、`effect_hint`、禁用态 | 青灰 `9aa7ba` | 12 共 10 处 |

落地分两步：**第一步等值迁移**（Theme 里先写现有数字，48 处覆盖替换为 type variation，布局零变化，跑全量 35 项）；**第二步字阶归一**（22–28 → 26、15–18 → 16、13 → 14），重跑 `test_ux1`（按钮宽度 ≥ 文本宽、F1 面板）、`test_m4_step3`（徽章矩形）、`test_baton5`（图鉴边界）、`test_ux2`。

### 3.4 公共 RichTextLabel 语义自动上色器

**前置事实**：全工程 **0 个 `RichTextLabel`、0 处 `bbcode_enabled`、数据与代码中 0 条 BBCode 标签**。所有卡片文案都走 `Label.text` / `Button.text`（`AUTOWRAP_WORD_SMART`）。上色器是净新增组件。

**文案清册（脚本扫描，共 3142 条文本单元）**

| 来源 | 字段 | 条数 | 长度 中位 / P95 / 最大 |
|---|---|---|---|
| 224 张事件卡 | `title` / `body` | 224 / 224 | 11 / 18 / 23；87 / 142 / 210 |
| | `options[].label` / `effect_hint` | 686 / 686 | 14 / 21 / 31；15 / 35 / 71 |
| | `emit_toast` 的 `message` | 638 | 22 / 40 / 57 |
| 48 幅名作 | `title` / `epigraph` / `origin_note` 等 | 336 | 题跋 ≤ 30，来源注 ≤ 39 |
| 21 名船员 | `name` / `title` / `role_summary` | 73 | ≤ 13 |
| 21 份进化卡 | `evolution_name` / `evolution_summary` | 42 | 60 / 150 / 152 |
| 27 组羁绊 | `name` / `tiers[].summary` | 66 | 18 / 24 / 24 |
| 7+21 件家具 | `display_name` / `description` / `unlock_quote` | 123 | 47 / 83 / 94 |
| 气泡 / 天气 | `crew_barks` / `description` / `warning_text` | 44 | ≤ 55 |

**数值与词条统计**：带符号百分数 597 处（55 种，高频 `+12%` 76、`-12%` 50、`+10%` 50、`-20%` 41、`+15%` 38、`+25%` 38）；带符号秒数 188 处（`20s` 61、`35s` 37、`25s` 31、`30s` 22、`+4 秒` 4）；裸整数增减 1486 处（`+1` 143、`-1` 75、`-6` 73、`+12` 66、`+18` 64、`-4` 63）；`>=` 前置条件 12 处；`×N` 仅 1 处（`×2.5`）。资源词：废料 837、奉纳玉 128 / 玉 193（别称“灵玉”11）、船体 371、耐久 340；状态词：修补 227、排水 208、进水 207、耗时 179、跳闸 157、泵效 67、抢修 77、破洞 35。时效词“今夜”高达 609 处。执行单示例里的“体力”在全库出现 0 次，“电力”仅 6 次。

**“名词 + 符号”共现（`effect_hint` 内，取数值左侧最近名词）**

| 名词短语 | + | − | 极性 |
|---|---|---|---|
| 废料 | 257 | 175 | 资源：+ 绿 / − 琥珀（成本，不是惩罚） |
| 船体耐久 / 船体 | 128 | 66 | + 绿 / − 朱红 |
| 奉纳玉 / 灵玉 | 55 | 32 | 同废料 |
| (全船 / 今夜 / 危机) 修补耗时 `±Ns` | 3 | 109 | **− 绿 / + 红**（“耗时”是不良名词） |
| (全船 / 今夜 / 破洞) 进水(速)率 `±N%` | 7 | 82 | − 绿 / + 红 |
| (全船 / 今夜) 排水效率 `±N%` | 67 | 3 | + 绿 / − 红 |
| (今夜 / 天内 / 全船) 跳闸阈值 `±N%` | 49 | 12 | + 绿 / − 红（阈值越高越好） |
| (今夜 / 天内 / 同舱) 泵效 `±N%` | 23 | 6 | + 绿 / − 红 |
| 危机刷新倍率 | 1 | 0 | + 红 |

结论：**机制文案的名词集合是封闭的十来个短语**，极性应按“名词短语 + 符号”判定，而不是按正负号判定（`进水 -15%` 是好事、`泵效 -12%` 是坏事）。

**BBCode 语义自动上色规则表（单遍、最长匹配、先到先得；`G = #9ad6a8` 青玉绿，`R = #e0705f` 朱红，`A = #e0a86a` 琥珀，`I = #9fb0c8` 靛青，`T = #e6cf96` 纸金，`M = #8794a8` 青灰）**

| # | 模式 | 命中量 | 上色 | 备注 |
|---|---|---|---|---|
| R0 | 行首 `[需… >= N]` / `[需空余编制]` | 34 条 `effect_hint` | `A` 加粗 | 方括号须转义为 `[lb]` `[rb]`，否则被当成未知 BBCode 标签 |
| R1 | `废料 ±N` | 432 | 数值 `+G / −A`，名词淡金 | — |
| R2 | `(奉纳玉\|灵玉) ±N` | 87 | 数值 `+G / −A`，名词 `#7fd4c8` | 统一别称 |
| R3 | `船体(耐久)? ±N` | 194 | `+G / −R` | — |
| R4 | `…修补耗时 ±Ns` | 112 | `−G / +R` | “最近的名词”胜出：`修补耗时 -20%` 取“耗时” |
| R5 | `…进水(速)?率 ±N%` | 89 | `−G / +R` | — |
| R6 | `…排水效率 ±N%` | 70 | `+G / −R` | — |
| R7 | `…跳闸阈值 ±N%` | 61 | `+G / −R` | 若出现“跳闸概率 / 跳闸率”则反向 |
| R8 | `…泵效 ±N%` | 29 | `+G / −R` | — |
| R9 | `危机刷新倍率 +N%`、`×N.N` | 2 | `R` / 按名词 | 当前极少 |
| R10 | 时效词 `今夜\|当夜\|N 天内\|本局\|永久\|每日\|黎明` | 今夜 609、本局 21、每日 6 | `I` | 与数值色正交，可叠加 |
| R11 | 机制词 `高潮夜\|终局夜\|大异变夜\|羁绊\|觉醒\|进化\|专武\|名作\|奇观\|图鉴\|登船\|招募\|编制\|互斥\|每船限` | — | `T` | 仅 `description` / `summary` 类字段 |
| R12 | 比较词 `>=\|≥\|≤\|最多\|最少\|上限\|封顶\|保底\|翻倍\|减半` | 12 | `M` | — |
| R13 | 纯时长 `Ns` / `N 秒`（无符号无名词） | 175 | `T` | 不判极性 |
| 兜底 | 无名词的带符号数 | — | 淡金，不着绿 / 红 | 防误染 |

**字段白名单（零返工原 JSON，纯按字段路径决定是否上色）**

| 上色 | 不上色（剧情对白） |
|---|---|
| 事件 `options[].effect_hint`（686）、`emit_toast.message`（638）、家具 `description`（28）、进化 `evolution_summary`（21）、羁绊 `tiers[].summary`（39）、天气 `description` / `warning_text`（6）、名作词条行（由 `artwork_detail_view.gd:361-363` 生成） | 事件 `body`（实测 **0 处含阿拉伯数字**）、`title`（仅 1 处）、`options[].label`（0 处）、名作 `epigraph` / `origin_note`、船员 `title` / `role_summary`、气泡 |

**边界冲突排查**

1. **类 BBCode 方括号**：35 条字符串含 ASCII `[`，其中 34 条是 `effect_hint` 的行首前置条件。上色器入口先 `replace("[", "[lb]")` 再按 R0 还原。
2. **已有 BBCode**：全库为 0，无破坏风险；但 RichTextLabel 也是 0，需新增公共组件（如 `UkiyoRichLabel`：`bbcode_enabled`、`fit_content`、`scroll_active = false`、与原 Label 同字号 / 同 `AUTOWRAP_WORD_SMART`）。
3. **1280×720 换行溢出**：BBCode 标签不占宽，CJK 断行与 Label 一致，行数不变；风险点在 `scenes/event_modal.gd:622` 把 `label — hint` 拼进同一个 `Button.text`（Button 不支持 BBCode）。建议第一阶段只给独立的 RichTextLabel 上色（正文以外的机制说明区），选项按钮保持纯文本；第二阶段再做“Button + 子 RichTextLabel（`MOUSE_FILTER_IGNORE`）”，并重跑 `test_ux1` 的“全部正式事件弹窗边界”。
4. **Tooltip 不支持 BBCode**（`synergy_badges.gd:63`、家具悬停）→ 需自定义 TooltipPanel，列为可选。
5. **字体依赖**：上色须在 §3.3 字体落地之后做，否则 RichTextLabel 与 Label 字形不一致。

## 4. 模块三 · 全游复杂数值系统无头沙盘体检

### 4.1 先读源码再建模：乘区叠加公式与钳制清册

#### 4.1.1 求值内核

`ModifierStack.evaluate(base, key)`（`core/modifier_stack.gd:190-229`）：

```
有 OVERRIDE：直接取 priority 最高者（同级取 source_id 字典序最大），ADD/MULT 全部忽略
否则：       (base + ΣADD) × (1 + ΣMULT)          ← MULT 是“加算百分比”，彼此相加不相乘
```

- **函数内部零钳制**；所有钳制都在消费点。
- 同 `(source_id, stat_key)` 原地覆盖不叠加（`core/modifier_stack.gd:62-72`）。
- 四个相互独立的栈：`FloodSystem._stat_modifiers`（`core/flood_system.gd:183`，并作为共享栈注入 `HazardManager` / `ScrapEconomy`，`scenes/m2_sandbox.gd:174-177`）、`FloodSystem._pump_modifiers`（`:181`，分舱/楼层泵效，**拓扑重建时整体清空** `:415`）、`HazardManager._stat_modifiers`（`entities/hazards/hazard_manager.gd:54`，危机专用）、`CrewTraits.RuntimeState.work`（`core/crew_traits.gd:38`，单人 repair/bail/reset）。
- 三层局部求值 `local_stat`（`core/flood_system.gd:1958-1969`）：全船键 → 楼层键 `<stat>@deck:<idx>` → 分舱键 `<stat>:<room_id>`，每层各做一次上式。

#### 4.1.2 进水 / 排水 / 船体物理

| 通道 | 公式（引用行） | 钳制 | 结论 |
|---|---|---|---|
| 破洞进水（仅 NIGHT，每漏点） | `L = E_comp(E_floor(E_ship(2.5)))`，水位变化 %/s = `L / inflow_factor`（`core/flood_system.gd:2206-2224`, `2666-2673`, `3218-3226`） | `maxf(L, 0.5)`（`:54`） | 下限 0.5 %/s = 基值 20%；叠加超过约 −80% 后全部溢出浪费 |
| 稀释因子 | `inflow_factor = clamp(min(total_columns, 6) / 4, 0.75, 2.5)`（`:2645-2647`） | — | **超过 6 列冻结在 1.5**：宽舱外部进水不再随容量变慢，排水的 `capacity_factor` 却继续升到 2.5 |
| 破窗瞬时灌水 | `W = E(20.0, ship.window_surge:<id>)`，水位变化 = `W / inflow_factor`（`:2546-2571`） | **无任何钳制** | FloodSystem 内唯一完全无钳制的数值求值点 |
| 外缘浪压 | `wave = max(1, min(1.6, 1.15 + (excess−1)×0.025) − Σspan_stress_reduction)`，`excess = 全船跨度 − 8`（`core/ship_physics.gd:86-93`），以 `ship.wave` MULT `wave−1` 写入外缘舱 | 下限 1.0 | 宽 ≥ 27 列才触顶 1.6 |
| 底舱吃水档 | `ship.draft` MULT `tier.inflow − 1`：normal 1 / heavy 1.12 / deep 1.35 / critical 1.5（`core/ship_physics_config.json:16-21`） | — | 仅在**换档**时重写（`core/ship_physics.gd:269-270`）：wave 或分舱 id 变而档位没变时旧修饰器保留 |
| 吃水比 | `dry = lerp(0.18, 0.55, load/(1+load))`；`load = lerp(dry, 1.12, clamp(flood_fraction × sink_pressure_mult, 0, 1))`（`core/ship_physics.gd:254-261`） | flood_fraction [0,1] | 档位阈值 0 / 0.58 / 0.79 / 1.0 |
| 泵排水 | `2.0 × pump_rate_mult × effective_pump_count × eff_mult`，`eff_mult = max(E_ship → E_deck → E_comp, 0)`（`core/flood_system.gd:2406-2436`） | 仅末级下限 0 | **无上限**；每舱生效泵硬封顶 1 台（`:458`），其余为待机 |
| 舀水 | 手动 4.0 %/s；船员 `4.0 × rate_mult`（`:2850-2892`） | 无 | `rate ≤ 0` 直接不舀 |
| 黎明排水 | `scale = 1 − clamp(E(0.60), 0, 1)`（`:3315-3342`） | [0, 1] | 可叠到 1.0 = 黎明全排干 |
| 黎明泡水伤 | 任一舱 ≥ 80% → 恒 1 点（`:3323-3329`） | — | 无难度倍率 |

#### 4.1.3 供电 / 跳闸

| 通道 | 公式（引用行） | 钳制 | 结论 |
|---|---|---|---|
| 跳闸阈值 | `clamp(E(65), 20, 95) + 电源自身 power_trip_threshold_bonus_pct`（`core/flood_system.gd:1861-1885`, `3123-3125`） | [20, 95] | 本机加成在钳制**之后**相加；正向叠加很易触顶 95（基值 65 + 早苗光环 18 + 祈雨龛 15 + 避雷桅 12 = 110） |
| 泵短路 | `level ≥ T_comp(泵格)`，不加本机加成（`:3160`） | — | — |
| 跳闸延时 | `power_trip_delay_seconds` 按电源格 / 供电电源格求值（`:3089-3110`） | `≤ 0 → 0`，**无上限** | 理论可叠约 11 s；雷暴浪涌绕过延时 |
| 每日自动合闸 | `quota = max(0, round(E))`（`:3052-3076`） | 下限 0，**无上限** | 钟柜 1 + 名作《夜巡》1 = 2 次/日 |
| 浪涌跳闸率 | `clamp(E_power_surge_trip_chance(1.0), 0, 1)`（`core/weather_system.gd:383-386`） | [0, 1] | 帕秋莉书阁 −0.2 + 名作 −0.12/−0.15 + 羁绊 −0.1/−0.18 可压到 0 |
| 合闸耗时 | `max(raw / max(speed, ε), 0.5)`（`core/crew_traits.gd:614-618`） | 下限 0.5 s | reimu 1.2 × (1 − 0.30 − 0.20 − 0.08 − 0.04) = 0.408 → 触底 |
| 供电分配 | 电源按 `(y, x)` 升序；负载按 `(层差, 水平距, y, x)`；容量 `max(1, power_capacity + round(bonus))`，`power_draw ≤ remaining` 才接通（`core/flood_system.gd:1597-1626`） | 容量下限 1 | 跨层扩容 = utsuho 焙炉 `floor_radius 1` + `power_capacity_bonus +1` + `power_range_x_bonus +1` |
| 联锁盘 | 船上只要有一块，从盘或任一电源合闸即**全船**复位（`:3024-3036`） | — | — |

#### 4.1.4 危机 / 难度 / 航程

- 危机只有两类 `leak` / `window_threat`，**1:1 轮换**（`entities/hazards/hazard_manager.gd:438-441`），修满基础 3.0 s，超时 25 s，超时恒 −1 船体（`:1062-1065`）。没有“电路故障”危机类型（电路属于 FloodSystem）。
- 有效生成间隔（`entities/hazards/hazard_manager.gd:713-756`, `934-966`）：

```
间隔 = max(6.0 / M, 1.5)
M    = clamp( clamp(DD × hazard_rate_mult, 0.25, 5.2) × clamp(1 + ΣMULT, 0.5, 2.5), 0.25, 5.2 )
DD   = clamp( 1 + 0.06·(day−1) + 0.015·max(甲板格−8, 0) + 同伴加成, 1.0, 2.6 )
同伴加成 = [0, 0.25, 0.45, 0.65, 0.80][n]（n≥5 再每名 +0.15）
并发上限 = clamp(round(E), 1, 10)，基础并发 = clamp(4 + 同伴/2 + 超额格/18 + (day−1)/4, 4, 6)
```

- 航程压力 `voyage.pressure(day)`（`core/voyage.gd:38-53`）：终局夜 ×1.4；无尽 `min(cap, (1 + ⌈(day−9)/3⌉ × 0.08 × slope) × (高潮夜 1.2))`。
- 统一受击管线 `modify_hull`（`entities/hazards/hazard_manager.gd:289-354`）：闪避 `clamp(E, 0, 0.60)` → 每日首伤 OVERRIDE（`clampf(raw, 0, 1)`，`floori`）→ 常驻倍率 `taken = max(0, E)`，小数部分进 `_mitigation_bank` 跨日累积。
- 倾覆：按格数加权水位 ≥ 0.75 持续 10 s（`core/voyage.gd:87-108`）。船体上限 `clamp(3 + floor((列−4)/2), 3, 20)`，过夜 +1 回血（`core/m2_deck_ops.gd:1449-1453`，`entities/hazards/hazard_manager.gd:999-1007`）。
- **难度系数不作用于**：船体伤害、修复/爆发时长、并发上限、AP、废料奖励。

| 难度键（`data/difficulty_config.json`） | easy 安澜 | normal 常世 | hard 巨涛 | lunatic 怒海 | 作用点 |
|---|---|---|---|---|---|
| `starting_resource_mult` | 1.35 | 1.00 | 0.90 | 0.80 | 初始废料 27 / 20 / 18 / 16（`core/scrap_economy.gd:45-50`） |
| `hazard_rate_mult` | 0.70 | 1.00 | 1.25 | 1.55 | `spawn_rate_mult` MULT（`scenes/m2_sandbox.gd:459-462`） |
| `leak_rate_mult` | 0.75 | 1.00 | 1.25 | 1.45 | 破洞漏率 1.875 / 2.5 / 3.125 / 3.625（`:453-456`） |
| `sink_pressure_mult` | 0.80 | 1.00 | 1.15 | 1.30 | 吃水档位（`core/ship_physics.gd:133-134`, `257-260`） |
| `night_duration_mult` | 0.85 | 1.00 | 1.10 | 1.20 | 夜长 51 / 60 / 66 / 72 s |
| `reward_mult` / `day9_base_orbs` / `day9_no_damage_bonus_orbs` | 0.80 / 1 / 0 | 1.00 / 1 / 1 | 1.35 / 2 / 1 | 1.75 / 2 / 1 | 高潮夜玉（`core/voyage.gd:58-84`） |
| `endless_slope_mult` / `endless_cap` | 0.75 / 1.45 | 1.00 / 1.80 | 1.20 / 2.10 | 1.45 / 2.50 | 仅无尽模式 |

#### 4.1.5 天气卡（`data/weather_cards.json`）

| id | min_day | 权重 | 效果 |
|---|---|---|---|
| `calm_swell` | 1 | 40 | 无 |
| `rogue_wave` | 2 | 30 | 每 18 s（首延 10 s）定向 2 次 `window_breach` |
| `thunderstorm` | 3 | 25 | 跳闸阈值 ADD −30（65→35）；每 22 s（首延 14 s）顶层电源浪涌；露天顶舱渗漏 1.0 %/s |
| `reef_scrape` | 2 | 25 | 底层破洞权重 ×3；漏率 MULT +25% |

#### 4.1.6 经济

- 修一次危机 +5 废料（每夜上限 25）；过夜 +15；祈愿 +1 玉且当夜跳闸阈值 +8、泵效 +5%；高潮夜 1 + 1 玉；白昼修船 10 废料/点。
- 造价 `max(1, round(base × scrap_cost_mult))`（`core/scrap_economy.gd:150-157`）；产出 `round(amount × scrap_gain_mult)`（`:165-174`，仅 event / night_repair / night_survive / daily_bonus 四类入账吃倍率）；日结额外 `scrap_daily_bonus` **无上限且再吃产出倍率**。废料与玉**均无余额上限**。

#### 4.1.7 内容卡清册要点（详见各数据文件）

- **21 名船员**（`data/crew/*.json`）：全部默认可选为船长、全部无 `captain_start_bonus`；`recruit_rule` 与 `captain_eligible` 在非测试代码中**无玩法消费者**（`core/crew_system.gd:663-665` 只查空位与出生格）。特质共 9 种（`core/crew_traits.gd:13-21`），**不存在任何闪避/幸运/产出类船员特质**——“欧皇闪避”只存在于受击管线的两个 stat，由家具/羁绊/名作写入。
- **觉醒**（`data/crew_evolutions/*.json` 21 张）：**建成专武即自动觉醒**（`core/crew_system.gd:1638-1658`），只改 traits 不改 stats；21 张全部无 `min_stats` / `required_flag`。
- **7 名新人满血专武**（第 7A 棒 `0bb2090` 新增）：

| 执行单描述 | 武器 | 实现字段 | 消费点 |
|---|---|---|---|
| 跨层电网扩容 | `utsuho_solar_furnace_2x2` | `floor_radius 1` + `power_capacity_bonus +1` + `power_range_x_bonus +1`（覆盖本层及上下各一层） | `core/flood_system.gd:1553-1556`, `1618-1621` |
| 跳闸 4s 延时 | `sakuya_chrono_clock_1x2`、`utsuho_solar_furnace_2x2` | 楼层 `power_trip_delay_seconds ADD 4.0` | `:3089-3110` |
| 每日自动合闸 | `sakuya_chrono_clock_1x2` | 全船 `power_auto_reset_per_day ADD 1` | `:3052-3076` |
| 每日首伤减半 | `meiling_gate_bench_2x1` | 全船 `hull_daily_first_damage_mult OVERRIDE 0.5 priority 100` | `entities/hazards/hazard_manager.gd:312-325` |
| 废料经济 | `tewi_lucky_chest_1x1`（产出 +15%、闪避 +0.20、闪避返废料 +6）；`koakuma_book_trolley_2x1`（造价 −12%、日结 +6）；`alice_doll_rack_1x2`（造价 −15%） | `scrap_gain_mult` / `scrap_cost_mult` / `scrap_daily_bonus` | `core/scrap_economy.gd` |
| 同层双泵 | `alice_doll_rack_1x2` | 楼层泵效 +10%，条件 `same_floor_trait_count_gte powered_pump min 2` | `:1973-2019`。**注意**：每舱生效泵仍硬封顶 1 台（`:458`），第二台泵本身不排水，除非它在另一个水密舱 |
| 第 7 把 | `patchouli_grimoire_altar_2x2` | 楼层供电横扩 +1、跳闸阈值 +15；全船浪涌跳闸率 −0.2 | `:1553-1556`，`core/weather_system.gd:383-386` |

- **27 组羁绊**（`data/synergies/`，15 组 `crew_pair` 均为 2 人单档 + 12 组 `tag`）：只取已达成的**最高一档**、不累加低档（`core/synergy_system.gd:112-127`）；每卡一个 `synergy:<id>` 来源；同卡多 stat 共用。阶梯分布见 §3.1。
- **48 幅名作**（`data/artworks/artwork_cards.json`，102 条词条，46 基础 + 2 隐藏差分）：打捞后 15% 掉落、4 次保底；画框 `max_per_ship 3` → **同时最多挂 3 幅**；不同画作 = 不同 `source_id`，同 stat **线性求和**，无画作专属钳制。
- **224 张事件**（day_start 118 / milestone 24 / salvage 82）：效果芯片只有 7 种（`add_scrap` 432、`add_temp_modifier` 382、`modify_hull` 194、`add_spirit_jade` 88、`emit_toast` 638、`set_flag` 72、`recruit_crew` 21）。`add_temp_modifier` 的 `stat_key` **没有白名单**（`core/event_card_registry.gd:400-416`），可向 flood 栈写任意键；`flood.pump_efficiency` 的 ADD 与 MULT 都被当作 MULT 写入泵栈（`core/event_system.gd:638-641`）。

#### 4.1.8 钳制缺口总表（“该封顶/保底而未封”的通道）

| 通道 | 现有钳制 | 缺口 | 现有数据可达极值（解析） |
|---|---|---|---|
| `crew.repair_speed` / `crew.bail_speed` | **无** | 上下皆无；事件可写任意键 | 数据层最大负项 −0.06，尚未到 ≤ 0，但无保护 |
| 角色内部 `work` 栈（连修 + 危机 + guardian） | **无** | 仅入参 > 0 | tewi 进化危机中抢修 ×1.30、连修 +32% |
| `hull_damage_taken_mult` | `max(0, E)` | **无上限、无下限保底** | 减伤侧理论 Σ ≈ −0.72 → ×0.28；增伤侧 +0.21 |
| `hull_damage_evade_chance` | [0, 0.60] | **无每日次数锁** | 帝匣 0.20 + 天地因幡 0.04 + 名作 0.14 + 0.12 = 0.62 → 钳 0.60 |
| `hull_damage_evade_scrap_bonus` | 下限 0 | 无上限；再吃产出倍率 | +3 ~ +10/次 |
| `pump_efficiency` | 末级下限 0 | **无上限** | 全船 × 楼层 × 分舱三层连乘 |
| `power_trip_delay_seconds` | `≤0 → 0` | **无上限** | ≈ 11 s |
| `power_auto_reset_per_day` | 下限 0 | 无上限 | 2 次/日 |
| `scrap_daily_bonus` / `scrap_gain_mult` | 下限 0 | **无上限**，且日结再吃产出倍率 | 25/日 × 1.90 ≈ 48/日 |
| 破窗灌水 `ship.window_surge` | **无** | 无 | — |
| `dry_work_bonus` | 无 | 无 | 同伴加法 vs 船长乘法口径不一（`core/crew_system.gd:1239` vs `entities/player/player.gd:314`） |
| `dawn_drain_ratio` | [0, 1] | 已封顶 | 可达 1.0（黎明全排干） |
| `leak_inflow_rate` | 下限 0.5 | 无上限 | 地板可达 |
| `power_trip_threshold_pct` | [20, 95] | 已封顶 | 95 常触顶 |

### 4.2 沙盘设计与代理假设（先读源码、再复用引擎结算）

**运行方式（实测）**

| 项 | 做法 |
|---|---|
| 入口 | `tests/diag_balance_sandbox.tscn` → `tests/diag_balance_sandbox.gd`（只读诊断脚本，**不属于** 35 项回归套件）。参数：`--arch=A/B/C/D --diff=easy/normal/hard/lunatic --seeds=1 --seed-at=<0..4> --days=15 --dt=0.1`，一进程一段航程。 |
| 引擎调用 | `Godot_v4.7.2-stable_win64_console.exe --headless --path . --log-file <临时目录> res://tests/diag_balance_sandbox.tscn -- …`；外层 `timeout 1800` + 脚本内单航程 25 分钟软截止（`truncated` 标记）。**全程 0 次 `--import`。** |
| 用户目录隔离 | 启动前把 `APPDATA` 指到 `%TEMP%\touhouark_diag_tools\appdata_m<车道>`：`OS.get_user_data_dir()` 实测 = `…/appdata_m…/Godot/app_userdata/TouhouArk`；引擎日志走 `--log-file`（不落 `user://logs`）；图鉴 `artwork_gallery_path` = `OS.get_temp_dir()/touhouark_diag_gallery_<pid>_<seed>.json`，退出时删 `""/.bak/.tmp`。真实 `user://` 两个存档的 sha256 前后一致（见 §1）。 |
| 矩阵 | 4 流派 × 4 难度 × 5 种子（`SEED_BASE 20261219 + i × 7919`）× 15 天 = **80 段航程**，9 车道并行（正向 6 + 逆向 3，每车道独立 `APPDATA`）。另有 A 的两组对照各 20 段：**A2** = 列数封顶 7（`--cols=7`，萌新不急着扩建）、**A3** = 萌新 + 防撞箱（`--crates=2`）。 |
| 确定性 | 同配置并行跑两遍（B/normal/5 天）：除墙钟计时字段外**逐字段全等**（DIAG_VOYAGE 去掉 `ms_*` 后 diff = 0）。 |
| 输出 | 每段航程一行 `DIAG_VOYAGE<TAB>{json}`：逐日废料 / 奉纳玉 / 船体、按 reason 的收支流水、船况快照（列数 / 格数 / 层数 / 舱数 / 泵状态 / 船员 / 槽位 / 欠支层）、夜间灾害数 / 破洞 / 修补 / 跳闸 / 峰值水 / 倾覆计时 / 黎明损伤、激活羁绊、19 个修正键的快照与全程 min/max、事件明细、招募 / 建造 / 挂画序列、逐夜各子系统主线程毫秒。 |

**复用的真实引擎路径（不手写任何结算公式）**

- 整船：`load("res://scenes/m2_sandbox.tscn").instantiate()`，设 `launch_seed / launch_captain_id / launch_difficulty_id` 后 `add_child`。
- 夜间每帧与 `m2_sandbox._process`（`:711-733`）**同序**：`_crew.advance(dt)` → `_flood.advance(dt)` → `voyage.tick(water_ratio(), dt)` → `_weather.tick(dt)` → `_cycle.advance(dt)` → `_hazards.advance(dt)`；阶段切换走 `GameCycle.force_next_phase()`；倾覆判定沿用 `voyage.tick()` 返回 true → `_finish("game_over", "capsized")`。
- 白昼：`perform_day_prayer()` / `perform_day_salvage()`（照常扣 AP）；事件走 `EventSystem.trigger_pool / trigger_card / resolve_option`；招募走真实 `milestone_recruit_<id>` 卡 + 真实资格判定 `_is_card_eligible()`（`min_day` / `min_deck_cells` / 冷却全部生效，不绕门槛）。
- 建造：`BuildController.select_block() + place_at()`、`_try_expand_deck()`、`_try_build_upper_deck()`、`_try_build_ladder()`、`_try_build_partition()`，全部照常扣费、照常被规则拒绝（例：同舱第 2 台泵被 `build_controller.gd:899` 拒绝，见 4.4 同层双泵）。
- 名作：`ArtworkSystem.try_mount() / try_unmount()`；船体修复：`HazardManager.repair_hull()`。
- 船长：`Player._begin_step_to()` / `_advance_movement()` / `hold_interact()` / `resolve_interact_intent()` + `CrewNavigator.find_path_to_any()`；同伴完全由真实 `CrewSystem` AI 调度。

**省略项**：渲染 / 补间 / HUD / 音频 / 相机；首获名作的延迟“惊叹”弹窗按既有测试做法同步排空（`_deferred_present_wonder` + `close_all`）。

**确定性 Bot 规则**

| 决策点 | 规则（四流派共用，除注明外） |
|---|---|
| 船长（夜间，每帧） | 目标一旦选定就**坚持到完成**（修完 / 合闸 / 目标消失 / 原地卡住 1.5 s 才重选），沿真实路径逐格走。优先级：① 电源跳闸且没有同伴在处理 → 去故障格合闸；② 最紧迫的“无人认领”灾害（`剩余秒 + 步数 × 0.3` 取最小）；③ 都没有 → 去最湿且 ≥ 12% 的舱舀水；一旦出现灾害或跳闸立刻停舀。只在“交互意图与当前目标同类”时按住 E，赶路途中不顺手舀水。**不做**预判走位 / 闪避 / 卡位。 |
| 事件选项 | A：永远点第一个可选项，但不点带 `recruit_crew` 的项（萌新不招人）。B/C/D：打分 = 废料 + 6×玉 + 10×船体（船体 ≤ 1 时 ×36）+ 25（愿望单招募）+ Σ 修正收益 × 权重 × 天数；取最高分。 |
| 祈愿 / 打捞 | 奉纳玉 < 阈值先祈愿（A 99 = 每天祈愿，B 2，C 3，D 2），否则打捞；2 AP 日两样都做。 |
| 建造顺序 | 第一轮（保命）：每舱 1 台生效泵（**先电后泵**：选中的泵格 ±3 列 ±1 行内无电源就先放赛钱箱，没空位就拆最近一只防撞箱腾位）→ 修船体（10 废料/点，留储备）→ 泵“无电 / 超载”时同层补赛钱箱。第二轮（成长）：招募 → 专武 → 隔墙（同层双泵）→ 扩建 → 上层 → 梯子 → 承重柱 → 画架 → 挂评分最高 3 幅 → **防撞箱补货放最后**（舷窗随扩建外推，先扩完再贴最终窗位摆）。 |
| 流派目标 | **A**：13 列、不起上层、不招人、每舱 1 泵、**不造防撞箱**（萌新不知道这件道具）、不看结构警告。**B**：底层 9 列 + 上层补到 15 列；招募魔理沙 + 早苗（`pair_reimari` + `tag_shrine_miko` 两条羁绊）；专武 3 把；画架 2；防撞箱。**C**：底层 14 列 + 上层补到 28 列；招募咲夜 / 美铃 / 小恶魔 / 空 / 爱丽丝 / 帕秋莉 / 帝；专武 8 把；底层 12 列时在中轴旁立隔墙做同层双泵；画架 3；防撞箱。**D**：底层 12 列 + 上层补到 20 列；招募铃仙 / 美铃 / 正邪 / 小恶魔 / 帝；专武 6 把；隔墙；画架 3（按闪避 / 废料权重选画）；防撞箱。 |
| 防撞箱 | B / C / D 每个舷窗保持 1 只（`crate_1x1`，2 废料，紧邻舷窗 1 格内抵消一次破窗瞬时灌水后消耗，`core/flood_system.gd:2546-2585`），被浪打掉后次日补；实测每窗旁只有 1 格地板合法可放（放第 2 只会挤掉供电箱位置，逼出无电泵）。 |
| 储备 | 保留废料 A 10 / B 8 / C 0 / D 6；保留玉 A 0 / B 1 / C 0 / D 1。 |
| 步长 | `dt = 0.1 s`（普通夜 60 s = 600 帧）。 |

**唯一沙盘注入**：C / D 调用引擎自带 `CrewSystem.unlock_all_slots()`（`core/crew_system.gd:1581-1582`）视作已解锁全部 7 个船员槽；因 `_on_grid_changed()` 每次网格变更都会把 `_restored_slots` 清零（`:1561`），脚本在每个建造日重新调用。理由：引擎自然开槽曲线是 **9 / 15 / 64 / 84 / 102 / 114 列**才逐个开槽（`data/voyage_config.json:3`），15~20 天内自然满编不可能，不注入则“满血专武成型”与“极端叠加压测”无从谈起。A / B 不注入。

**已知局限**

1. 船长 Bot 四流派相同，流派间差异只来自建造与配置，不含操作水平差异；真人萌新比 Bot 差，**A 的数字偏乐观**。
2. `dt = 0.1` 比 60 fps 粗。敏感性实测（D / normal / 种子 1，5 天）：`dt=0.05` 第 5 夜 20 灾害 / 3 破洞 / 船体 6→4；`dt=0.1` 19 / 3 / 6→4；`dt=0.2` 19 / 5 / 6→2——粗步长会惩罚操作，0.1 与 0.05 结果接近而耗时减半，故取 0.1。
3. 无头视口为 1280×1280；相机数值来自 `--probe` 用显式视口尺寸计算（§2.5）。
4. “船长 Bot” 一列的主线程耗时含本脚本的寻路调用；同伴 / 积水 / 灾害三列是纯引擎开销。
5. **首版船长 Bot 有缺陷，已重写**：旧版每走一格就重选目标，会在船两端的灾害之间来回抖动、赶路时顺手舀水。用 `--trace` 逐秒追踪（`A/normal/种子 3/第 3 夜`）发现后改为“目标坚持”版（见上表船长行）。对照追踪显示新旧两版在同一夜的结局相同（都是第 38 s 倾覆，见 §4.6 第 1 条的逐秒表），**但旧 Bot 跑出的 55 段航程全部作废**，本报告所有曲线均来自重写后的 Bot。
6. **泵供电 Bot 也修过一轮**：首版只在第 0 层找赛钱箱空位，上层泵放出来会长期“无电”；且防撞箱会占掉上层唯一的供电箱地板。修正为“按泵所在层取切比雪夫候选 + 先电后泵 + 拆箱腾位”后，上层泵全程带电。受影响的 50 段（B_normal 5、B_easy 5、C 20、D 20）已全部用最终脚本重跑；其余 30 段（A 20 + B_hard 5 + B_lunatic 5，均为 1 泵单舱）用最终脚本也重跑了 B_hard/lunatic 10 段，结果与旧日志逐字段一致，故 80 段可视为同一最终版口径。T6 里的“无电泵夜数”（B 30 夜、C 46 夜、D 33 夜）主要来自夜间跳闸/进水导致的瞬间失电（泵在夜里开始时有电、夜里被淹），以及赛钱箱容量 2 + 供电半径 3 列的覆盖上限——后者是一条真实规则（见 §4.7）。
7. 模型局限：`--arch=D` 的“极限闪避 / 极端叠加”只跑到 3 幅名作 + 6 把专武，没有专门堆帝匣闪避（实测最大闪避率 0.38，未触 0.60 上限）；`evade` / `trip_delay` 的满配极值仍是 §4.1.8 的解析值。

### 4.3 生存总览与逐日曲线

#### T1 生存总览（每格 = 5 种子均值）

| 流派 | 难度 | 航程数 | 存活夜数均值 | 最短~最长 | 死亡数 | 死因 | 活过第 9 夜 | 终局废料 | 终局奉纳玉 | 终局列数 | 终局船员 | 已建专武/名作等(除基建) | 终局舱数/泵数 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| A | easy | 5 | 4.6 | 2~9 | 5 | capsized×5 | 1 | 111 | 5.8 | 12.2 | 1.0 | 0.0 | 1.0/1.0 |
| A | normal | 5 | 2.4 | 1~4 | 5 | capsized×5 | 0 | 52 | 4.2 | 10.2 | 1.0 | 0.0 | 1.0/1.0 |
| A | hard | 5 | 1.6 | 1~2 | 5 | capsized×5 | 0 | 41 | 2.6 | 8.4 | 1.0 | 0.0 | 1.0/1.0 |
| A | lunatic | 5 | 0.0 | 0~0 | 5 | capsized×5 | 0 | 41 | 1.0 | 4.0 | 1.0 | 0.0 | 1.0/0.0 |
| B | easy | 5 | 15.0 | 15~15 | 0 | - | 5 | 59 | 3.0 | 26.2 | 3.0 | 1.4 | 4.0/4.0 |
| B | normal | 5 | 7.4 | 4~13 | 5 | capsized×1, hull_destroyed×4 | 2 | 40 | 2.2 | 12.6 | 2.4 | 1.6 | 3.8/3.6 |
| B | hard | 5 | 2.0 | 1~4 | 5 | capsized×4, hull_destroyed×1 | 0 | 42 | 2.0 | 8.6 | 1.2 | 0.2 | 1.8/1.4 |
| B | lunatic | 5 | 0.0 | 0~0 | 5 | capsized×5 | 0 | 39 | 1.0 | 4.0 | 1.0 | 0.0 | 1.0/0.0 |
| C | easy | 5 | 15.0 | 15~15 | 0 | - | 5 | 44 | 2.6 | 24.2 | 8.0 | 3.0 | 5.0/4.6 |
| C | normal | 5 | 7.2 | 2~15 | 4 | capsized×2, hull_destroyed×2 | 1 | 34 | 2.6 | 15.0 | 4.4 | 1.4 | 3.4/3.2 |
| C | hard | 5 | 6.8 | 2~14 | 5 | capsized×2, hull_destroyed×3 | 1 | 31 | 3.4 | 14.6 | 4.4 | 1.2 | 3.6/3.0 |
| C | lunatic | 5 | 1.8 | 1~3 | 5 | capsized×5 | 0 | 33 | 1.0 | 8.2 | 1.0 | 1.0 | 1.0/1.0 |
| D | easy | 5 | 15.0 | 15~15 | 0 | - | 5 | 62 | 2.4 | 28.0 | 6.0 | 1.6 | 5.0/4.8 |
| D | normal | 5 | 5.8 | 2~14 | 5 | capsized×3, hull_destroyed×2 | 2 | 39 | 2.2 | 12.4 | 2.8 | 0.6 | 2.6/2.4 |
| D | hard | 5 | 1.6 | 1~2 | 5 | capsized×5 | 0 | 42 | 2.0 | 8.4 | 1.0 | 0.0 | 1.0/1.0 |
| D | lunatic | 5 | 0.0 | 0~0 | 5 | capsized×5 | 0 | 39 | 1.0 | 4.0 | 1.0 | 0.0 | 1.0/0.0 |

#### T2 逐日曲线（每格 = 同日仍存活航程的均值；n 为样本数；全 15 天逐日明细见附录 T2b）

### A 萌新白板 × easy

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 |
|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 3 | 1 | 1 |
| 废料(日末) | 52 | 63 | 80 | 168 | 254 |
| 日净废料 | +25.0 | +1.0 | +15.0 | +40.0 | +40.0 |
| 奉纳玉(日末) | 1.0 | 3.0 | 5.0 | 7.0 | 10.0 |
| 船体/上限 | 3.0/3.0 | 5.6/6.0 | 7.0/7.0 | 7.0/7.0 | 6.0/7.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 1.0 | 13.0 / 1.0 | 13.0 / 1.0 | 13.0 / 1.0 |
| 船员数 | 1.0 | 1.0 | 1.0 | 1.0 | 1.0 |
| 夜间灾害数 | 6.0 | 10.4 | 10.0 | 10.0 | 15.0 |
| 破洞(超时)数 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 |
| 修补 船长+同伴 | 5.6+0.0 | 7.6+0.0 | 7.0+0.0 | 9.0+0.0 | 10.0+0.0 |
| 跳闸次数 | 0.00 | 1.20 | 1.33 | 0.00 | 2.00 |
| 峰值水占比 | 0.000 | 0.622 | 0.490 | 0.298 | 0.999 |
| 最大倾覆计时(s) | 0.0 | 4.9 | 3.3 | 0.0 | 5.6 |
| 黎明泡水伤 | 0.00 | 0.40 | 0.00 | 0.00 | 1.00 |
| 泵 OK/无电/超载/跳闸 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 同伴AI ms/夜 | 16 | 18 | 18 | 18 | 15 |

### A 萌新白板 × normal

| 指标 / 日 | D1 | D3 | D5 |
|---|---|---|---|
| 样本数 n | 5 | 4 | 1 |
| 废料(日末) | 60 | 52 | 70 |
| 日净废料 | +40.0 | -13.5 | +5.0 |
| 奉纳玉(日末) | 1.0 | 4.0 | 7.0 |
| 船体/上限 | 3.0/3.0 | 6.0/6.0 | 7.0/7.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 1.0 | 13.0 / 1.0 |
| 船员数 | 1.0 | 1.0 | 1.0 |
| 夜间灾害数 | 10.0 | 11.5 | 10.0 |
| 破洞(超时)数 | 0.00 | 0.00 | 0.00 |
| 修补 船长+同伴 | 9.0+0.0 | 8.8+0.0 | 6.0+0.0 |
| 跳闸次数 | 0.00 | 1.25 | 3.00 |
| 峰值水占比 | 0.080 | 0.734 | 0.999 |
| 最大倾覆计时(s) | 0.0 | 5.1 | 10.0 |
| 黎明泡水伤 | 0.00 | 0.00 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 0.0 |
| 同伴AI ms/夜 | 27 | 10 | 3 |

### A 萌新白板 × hard

| 指标 / 日 | D1 | D3 |
|---|---|---|
| 样本数 n | 5 | 3 |
| 废料(日末) | 58 | 37 |
| 日净废料 | +40.0 | -26.0 |
| 奉纳玉(日末) | 1.0 | 3.0 |
| 船体/上限 | 3.0/3.0 | 6.0/6.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 1.0 |
| 船员数 | 1.0 | 1.0 |
| 夜间灾害数 | 13.0 | 8.3 |
| 破洞(超时)数 | 0.00 | 0.00 |
| 修补 船长+同伴 | 13.0+0.0 | 4.0+0.0 |
| 跳闸次数 | 0.00 | 1.67 |
| 峰值水占比 | 0.104 | 1.000 |
| 最大倾覆计时(s) | 0.0 | 10.0 |
| 黎明泡水伤 | 0.00 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 | 0.7/0.3/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 |
| 同伴AI ms/夜 | 21 | 7 |

### A 萌新白板 × lunatic

| 指标 / 日 | D1 |
|---|---|
| 样本数 n | 5 |
| 废料(日末) | 41 |
| 日净废料 | +25.0 |
| 奉纳玉(日末) | 1.0 |
| 船体/上限 | 3.0/3.0 |
| 列数 / 舱数 | 4.0 / 1.0 |
| 船员数 | 1.0 |
| 夜间灾害数 | 16.0 |
| 破洞(超时)数 | 0.00 |
| 修补 船长+同伴 | 13.6+0.0 |
| 跳闸次数 | 1.00 |
| 峰值水占比 | 1.000 |
| 最大倾覆计时(s) | 10.0 |
| 黎明泡水伤 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 |
| 同伴AI ms/夜 | 14 |

### B 常规双羁绊 × easy

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 | D11 | D13 | D15 |
|---|---|---|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| 废料(日末) | 50 | 58 | 59 | 55 | 59 | 60 | 50 | 59 |
| 日净废料 | +23.0 | +4.0 | +0.8 | +2.2 | +3.4 | +1.8 | -7.6 | +1.8 |
| 奉纳玉(日末) | 1.0 | 2.0 | 1.0 | 1.4 | 3.0 | 3.2 | 2.6 | 3.0 |
| 船体/上限 | 3.0/3.0 | 5.0/6.0 | 4.8/7.4 | 7.2/7.8 | 8.0/9.4 | 9.8/11.4 | 9.4/12.6 | 10.4/13.8 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.8 / 2.8 | 13.0 / 4.0 | 14.2 / 4.0 | 17.8 / 4.0 | 21.2 / 4.0 | 23.8 / 4.0 | 26.2 / 4.0 |
| 船员数 | 1.0 | 1.0 | 2.6 | 3.0 | 3.0 | 3.0 | 3.0 | 3.0 |
| 夜间灾害数 | 6.0 | 11.2 | 13.2 | 13.2 | 19.4 | 16.8 | 17.8 | 18.6 |
| 破洞(超时)数 | 0.00 | 1.40 | 2.60 | 1.60 | 2.80 | 2.60 | 3.80 | 3.60 |
| 修补 船长+同伴 | 5.6+0.0 | 7.0+0.0 | 7.6+3.8 | 9.6+5.0 | 12.6+6.6 | 10.6+7.4 | 9.4+6.8 | 11.0+9.0 |
| 跳闸次数 | 0.00 | 0.00 | 0.80 | 0.00 | 0.40 | 0.00 | 0.60 | 1.20 |
| 峰值水占比 | 0.000 | 0.220 | 0.166 | 0.080 | 0.061 | 0.066 | 0.155 | 0.191 |
| 最大倾覆计时(s) | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.20 | 0.40 | 0.00 | 0.00 | 0.00 | 0.20 | 0.40 |
| 泵 OK/无电/超载/跳闸 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 2.0/1.0/0.0/0.0 | 3.4/0.4/0.0/0.0 | 3.6/0.4/0.0/0.0 | 4.0/0.0/0.0/0.0 | 4.0/0.0/0.0/0.0 | 4.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 3.2 | 4.0 | 4.0 | 4.0 | 4.0 | 4.0 |
| 同伴AI ms/夜 | 3 | 3 | 10923 | 11728 | 13136 | 15705 | 20735 | 19275 |

### B 常规双羁绊 × normal

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 | D11 | D13 |
|---|---|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 5 | 3 | 2 | 1 | 1 |
| 废料(日末) | 58 | 61 | 48 | 54 | 56 | 52 | 49 |
| 日净废料 | +38.0 | +1.6 | -9.8 | -0.3 | -1.5 | -14.0 | +0.0 |
| 奉纳玉(日末) | 1.0 | 3.2 | 1.4 | 2.3 | 2.5 | 3.0 | 4.0 |
| 船体/上限 | 3.0/3.0 | 4.8/6.0 | 1.8/6.4 | 2.7/6.7 | 4.0/7.0 | 2.0/7.0 | 4.0/7.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 2.0 | 11.6 / 3.4 | 12.0 / 3.7 | 12.5 / 3.5 | 13.0 / 4.0 | 13.0 / 4.0 |
| 船员数 | 1.0 | 1.0 | 2.2 | 3.0 | 3.0 | 3.0 | 3.0 |
| 夜间灾害数 | 10.0 | 15.0 | 18.8 | 22.3 | 29.5 | 30.0 | 31.0 |
| 破洞(超时)数 | 0.00 | 1.20 | 3.60 | 4.00 | 4.00 | 5.00 | 4.00 |
| 修补 船长+同伴 | 9.0+0.0 | 11.0+0.0 | 12.6+4.4 | 15.3+7.0 | 22.0+10.0 | 22.0+11.0 | 23.0+14.0 |
| 跳闸次数 | 0.00 | 0.80 | 1.40 | 0.00 | 0.00 | 0.00 | 0.00 |
| 峰值水占比 | 0.077 | 0.509 | 0.305 | 0.178 | 0.162 | 0.136 | 0.165 |
| 最大倾覆计时(s) | 0.0 | 2.2 | 2.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.40 | 0.40 | 0.67 | 0.00 | 0.00 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.8/0.8/0.0/0.0 | 2.7/0.7/0.0/0.0 | 3.0/0.5/0.0/0.0 | 4.0/0.0/0.0/0.0 | 4.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 2.6 | 4.0 | 4.0 | 4.0 | 4.0 |
| 同伴AI ms/夜 | 3 | 8 | 10452 | 15119 | 11504 | 9425 | 9158 |

### B 常规双羁绊 × hard

| 指标 / 日 | D1 | D3 | D5 |
|---|---|---|---|
| 样本数 n | 5 | 3 | 1 |
| 废料(日末) | 56 | 49 | 36 |
| 日净废料 | +38.0 | -8.0 | -20.0 |
| 奉纳玉(日末) | 1.0 | 2.7 | 2.0 |
| 船体/上限 | 3.0/3.0 | 4.7/6.0 | 0.0/6.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 2.0 | 11.0 / 3.0 |
| 船员数 | 1.0 | 1.0 | 2.0 |
| 夜间灾害数 | 13.0 | 16.3 | 23.0 |
| 破洞(超时)数 | 0.00 | 1.67 | 3.00 |
| 修补 船长+同伴 | 13.0+0.0 | 11.0+0.0 | 17.0+7.0 |
| 跳闸次数 | 0.00 | 1.00 | 3.00 |
| 峰值水占比 | 0.096 | 0.674 | 0.148 |
| 最大倾覆计时(s) | 0.0 | 6.7 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.00 | 1.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 | 0.7/0.3/0.0/0.0 | 2.0/1.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 3.0 |
| 同伴AI ms/夜 | 5 | 6 | 6018 |

### B 常规双羁绊 × lunatic

| 指标 / 日 | D1 |
|---|---|
| 样本数 n | 5 |
| 废料(日末) | 39 |
| 日净废料 | +23.0 |
| 奉纳玉(日末) | 1.0 |
| 船体/上限 | 3.0/3.0 |
| 列数 / 舱数 | 4.0 / 1.0 |
| 船员数 | 1.0 |
| 夜间灾害数 | 16.4 |
| 破洞(超时)数 | 0.00 |
| 修补 船长+同伴 | 14.2+0.0 |
| 跳闸次数 | 1.00 |
| 峰值水占比 | 1.000 |
| 最大倾覆计时(s) | 10.0 |
| 黎明泡水伤 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 |
| 同伴AI ms/夜 | 4 |

### C 满血专武成型 × easy

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 | D11 | D13 | D15 |
|---|---|---|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| 废料(日末) | 50 | 56 | 49 | 52 | 52 | 51 | 53 | 44 |
| 日净废料 | +23.0 | +2.0 | -13.2 | +1.0 | -1.0 | +1.2 | -4.0 | -4.0 |
| 奉纳玉(日末) | 1.0 | 1.0 | 0.2 | 0.2 | 1.4 | 1.8 | 1.4 | 2.6 |
| 船体/上限 | 3.0/3.0 | 5.0/5.0 | 7.0/7.0 | 7.8/8.4 | 7.6/9.6 | 8.4/10.4 | 8.2/12.0 | 8.6/12.8 |
| 列数 / 舱数 | 4.0 / 1.0 | 9.0 / 1.0 | 12.0 / 2.0 | 15.8 / 3.8 | 18.0 / 5.0 | 19.4 / 5.0 | 22.4 / 5.0 | 24.2 / 5.0 |
| 船员数 | 1.0 | 1.0 | 3.0 | 5.0 | 6.8 | 7.8 | 8.0 | 8.0 |
| 夜间灾害数 | 6.0 | 10.6 | 13.4 | 16.2 | 22.0 | 16.8 | 17.0 | 18.4 |
| 破洞(超时)数 | 0.00 | 0.00 | 0.00 | 1.80 | 2.80 | 3.40 | 5.20 | 4.20 |
| 修补 船长+同伴 | 5.6+0.0 | 9.6+0.0 | 13.4+11.4 | 11.6+8.4 | 15.8+11.6 | 10.8+7.8 | 6.6+5.2 | 9.6+7.6 |
| 跳闸次数 | 0.00 | 0.00 | 0.80 | 0.00 | 0.00 | 0.00 | 0.00 | 0.80 |
| 峰值水占比 | 0.000 | 0.242 | 0.109 | 0.061 | 0.099 | 0.124 | 0.196 | 0.215 |
| 最大倾覆计时(s) | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.00 | 0.00 | 0.00 | 0.40 | 0.40 | 0.80 | 0.80 |
| 泵 OK/无电/超载/跳闸 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.4/0.0/0.0/0.0 | 2.4/1.0/0.0/0.0 | 2.8/1.6/0.0/0.0 | 3.0/1.6/0.0/0.0 | 3.8/0.8/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 1.0 | 3.2 | 6.4 | 7.0 | 7.0 | 7.0 |
| 同伴AI ms/夜 | 2 | 4 | 7424 | 37101 | 47894 | 74563 | 120449 | 110723 |

### C 满血专武成型 × normal

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 | D11 | D13 | D15 |
|---|---|---|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 3 | 3 | 3 | 1 | 1 | 1 |
| 废料(日末) | 43 | 46 | 53 | 50 | 37 | 62 | 48 | 44 |
| 日净废料 | +23.0 | -1.0 | +7.7 | +1.0 | -17.3 | +1.0 | -6.0 | -1.0 |
| 奉纳玉(日末) | 1.0 | 2.2 | 1.0 | 2.3 | 3.0 | 3.0 | 3.0 | 3.0 |
| 船体/上限 | 3.0/3.0 | 4.4/5.0 | 7.0/7.0 | 8.0/8.0 | 1.7/9.3 | 5.0/10.0 | 6.0/11.0 | 7.0/11.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 9.0 / 1.0 | 12.3 / 2.0 | 15.0 / 3.0 | 17.3 / 5.0 | 19.0 / 5.0 | 20.0 / 5.0 | 20.0 / 5.0 |
| 船员数 | 1.0 | 1.0 | 3.0 | 5.0 | 6.3 | 7.0 | 8.0 | 8.0 |
| 夜间灾害数 | 10.0 | 14.8 | 22.7 | 26.0 | 33.7 | 26.0 | 34.0 | 31.0 |
| 破洞(超时)数 | 0.00 | 0.20 | 0.00 | 1.33 | 4.67 | 6.00 | 6.00 | 6.00 |
| 修补 船长+同伴 | 9.0+0.0 | 12.6+0.0 | 21.7+15.7 | 22.7+18.7 | 25.3+18.0 | 16.0+12.0 | 24.0+21.0 | 20.0+18.0 |
| 跳闸次数 | 0.00 | 1.20 | 1.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 |
| 峰值水占比 | 0.012 | 0.569 | 0.163 | 0.077 | 0.094 | 0.126 | 0.218 | 0.163 |
| 最大倾覆计时(s) | 0.0 | 3.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.40 | 0.00 | 0.00 | 0.67 | 1.00 | 1.00 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.3/0.0/0.0/0.0 | 2.0/0.0/0.0/0.0 | 3.0/1.0/0.3/0.0 | 3.0/2.0/0.0/0.0 | 3.0/2.0/0.0/0.0 | 3.0/2.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 1.0 | 2.7 | 5.7 | 7.0 | 7.0 | 7.0 |
| 同伴AI ms/夜 | 3 | 5 | 6060 | 17819 | 45592 | 91289 | 68337 | 87523 |

### C 满血专武成型 × hard

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 | D11 | D13 | D15 |
|---|---|---|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 3 | 3 | 2 | 1 | 1 | 1 |
| 废料(日末) | 41 | 44 | 52 | 54 | 38 | 53 | 61 | 29 |
| 日净废料 | +23.0 | -1.0 | +7.7 | +3.7 | -12.5 | +8.0 | +0.0 | -24.0 |
| 奉纳玉(日末) | 1.0 | 4.2 | 3.0 | 3.7 | 5.5 | 6.0 | 7.0 | 5.0 |
| 船体/上限 | 3.0/3.0 | 5.0/5.0 | 6.7/7.0 | 4.0/9.0 | 1.5/9.5 | 4.0/9.0 | 5.0/9.0 | 0.0/9.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 9.0 / 1.0 | 13.0 / 2.0 | 16.3 / 4.3 | 17.0 / 4.5 | 16.0 / 4.0 | 16.0 / 4.0 | 17.0 / 5.0 |
| 船员数 | 1.0 | 1.0 | 3.0 | 5.3 | 5.5 | 7.0 | 8.0 | 8.0 |
| 夜间灾害数 | 13.0 | 15.4 | 25.3 | 35.0 | 33.5 | 44.0 | 49.0 | 43.0 |
| 破洞(超时)数 | 0.00 | 0.00 | 0.00 | 4.67 | 3.50 | 4.00 | 3.00 | 5.00 |
| 修补 船长+同伴 | 13.0+0.0 | 13.6+0.0 | 23.0+16.0 | 26.7+20.0 | 27.0+19.0 | 37.0+33.0 | 43.0+41.0 | 33.0+24.0 |
| 跳闸次数 | 0.00 | 0.40 | 2.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 |
| 峰值水占比 | 0.032 | 0.228 | 0.209 | 0.151 | 0.085 | 0.232 | 0.344 | 0.142 |
| 最大倾覆计时(s) | 0.0 | 2.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.00 | 0.33 | 0.67 | 0.50 | 1.00 | 1.00 | 1.00 |
| 泵 OK/无电/超载/跳闸 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 2.0/0.0/0.0/0.0 | 3.0/0.5/0.5/0.0 | 2.0/1.0/1.0/0.0 | 2.0/1.0/1.0/0.0 | 2.0/2.0/1.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 1.0 | 2.7 | 3.5 | 7.0 | 7.0 | 7.0 |
| 同伴AI ms/夜 | 6 | 3 | 2754 | 35060 | 27216 | 33243 | 48237 | 42801 |

### C 满血专武成型 × lunatic

| 指标 / 日 | D1 | D3 |
|---|---|---|
| 样本数 n | 5 | 3 |
| 废料(日末) | 41 | 37 |
| 日净废料 | +25.0 | -8.0 |
| 奉纳玉(日末) | 1.0 | 1.7 |
| 船体/上限 | 3.0/3.0 | 4.3/5.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 9.0 / 1.0 |
| 船员数 | 1.0 | 1.0 |
| 夜间灾害数 | 18.0 | 14.0 |
| 破洞(超时)数 | 0.00 | 0.33 |
| 修补 船长+同伴 | 18.0+0.0 | 10.3+0.0 |
| 跳闸次数 | 0.00 | 2.00 |
| 峰值水占比 | 0.051 | 1.000 |
| 最大倾覆计时(s) | 0.0 | 9.3 |
| 黎明泡水伤 | 0.00 | 0.33 |
| 泵 OK/无电/超载/跳闸 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 |
| 同伴AI ms/夜 | 5 | 4 |

### D 极限闪避 / 叠加压测 × easy

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 | D11 | D13 | D15 |
|---|---|---|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| 废料(日末) | 50 | 66 | 58 | 56 | 55 | 58 | 62 | 62 |
| 日净废料 | +23.0 | +11.6 | +6.6 | -0.6 | -1.0 | +5.8 | -3.8 | -3.0 |
| 奉纳玉(日末) | 1.0 | 2.0 | 1.0 | 1.0 | 2.8 | 1.8 | 2.2 | 2.4 |
| 船体/上限 | 3.0/3.0 | 5.8/6.0 | 7.0/7.6 | 7.2/8.8 | 5.6/9.2 | 10.0/10.0 | 11.6/12.2 | 13.4/14.8 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 1.0 | 13.6 / 3.6 | 16.0 / 4.8 | 17.0 / 5.0 | 18.8 / 5.0 | 23.0 / 5.0 | 28.0 / 5.0 |
| 船员数 | 1.0 | 1.0 | 2.8 | 4.8 | 5.0 | 6.0 | 6.0 | 6.0 |
| 夜间灾害数 | 6.0 | 11.0 | 14.0 | 15.6 | 22.2 | 17.2 | 19.4 | 20.0 |
| 破洞(超时)数 | 0.00 | 0.00 | 1.00 | 2.20 | 2.80 | 0.40 | 1.20 | 2.20 |
| 修补 船长+同伴 | 5.6+0.0 | 8.2+0.0 | 11.0+8.6 | 10.6+9.4 | 16.0+14.0 | 15.0+13.6 | 16.4+15.6 | 15.6+13.6 |
| 跳闸次数 | 0.00 | 1.00 | 0.80 | 0.00 | 0.40 | 0.00 | 0.40 | 1.00 |
| 峰值水占比 | 0.000 | 0.473 | 0.153 | 0.085 | 0.077 | 0.033 | 0.056 | 0.073 |
| 最大倾覆计时(s) | 0.0 | 0.4 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.20 | 0.20 | 0.20 | 0.20 | 0.00 | 0.00 | 0.20 |
| 泵 OK/无电/超载/跳闸 | 1.0/0.0/0.0/0.0 | 1.0/0.0/0.0/0.0 | 1.8/0.0/0.2/0.0 | 2.0/0.8/0.2/0.0 | 4.2/0.2/0.0/0.0 | 4.2/0.2/0.0/0.0 | 4.4/0.2/0.0/0.0 | 4.6/0.2/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 1.8 | 3.8 | 4.0 | 6.0 | 6.0 | 6.0 |
| 同伴AI ms/夜 | 3 | 4 | 8870 | 28030 | 28206 | 31574 | 45354 | 51888 |

### D 极限闪避 / 叠加压测 × normal

| 指标 / 日 | D1 | D3 | D5 | D7 | D9 | D11 | D13 | D15 |
|---|---|---|---|---|---|---|---|---|
| 样本数 n | 5 | 5 | 2 | 2 | 2 | 1 | 1 | 1 |
| 废料(日末) | 58 | 50 | 52 | 52 | 52 | 63 | 48 | 31 |
| 日净废料 | +38.0 | -9.4 | -8.5 | +3.5 | +4.5 | +7.0 | -6.0 | -22.0 |
| 奉纳玉(日末) | 1.0 | 2.8 | 1.0 | 2.0 | 2.5 | 2.0 | 3.0 | 3.0 |
| 船体/上限 | 3.0/3.0 | 6.0/6.0 | 5.5/7.5 | 2.5/8.0 | 3.5/8.0 | 6.0/8.0 | 3.0/9.0 | 0.0/9.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 1.0 | 13.5 / 3.5 | 14.0 / 4.0 | 14.5 / 4.5 | 15.0 / 5.0 | 17.0 / 5.0 | 17.0 / 5.0 |
| 船员数 | 1.0 | 1.0 | 3.0 | 3.5 | 5.0 | 6.0 | 6.0 | 6.0 |
| 夜间灾害数 | 10.0 | 11.2 | 22.0 | 22.0 | 34.5 | 27.0 | 29.0 | 31.0 |
| 破洞(超时)数 | 0.00 | 0.00 | 2.00 | 3.50 | 4.50 | 3.00 | 6.00 | 7.00 |
| 修补 船长+同伴 | 9.0+0.0 | 8.2+0.0 | 17.5+15.0 | 15.5+15.0 | 27.0+22.0 | 20.0+18.0 | 18.0+16.0 | 20.0+17.0 |
| 跳闸次数 | 0.00 | 0.60 | 1.50 | 0.00 | 1.50 | 0.00 | 0.00 | 3.00 |
| 峰值水占比 | 0.077 | 0.646 | 0.170 | 0.069 | 0.092 | 0.057 | 0.153 | 0.226 |
| 最大倾覆计时(s) | 0.0 | 6.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| 黎明泡水伤 | 0.00 | 0.00 | 0.50 | 1.00 | 0.50 | 0.00 | 1.00 | 1.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 | 0.4/0.6/0.0/0.0 | 1.0/0.0/0.0/0.0 | 2.5/0.5/0.0/0.0 | 2.5/1.0/0.0/0.0 | 2.0/2.0/0.0/0.0 | 2.0/2.0/0.0/0.0 | 0.0/4.0/0.0/0.0 |
| 激活羁绊数 | 0.0 | 0.0 | 2.0 | 2.5 | 4.0 | 6.0 | 6.0 | 6.0 |
| 同伴AI ms/夜 | 4 | 6 | 9266 | 19073 | 25758 | 31940 | 55422 | 44617 |

### D 极限闪避 / 叠加压测 × hard

| 指标 / 日 | D1 | D3 |
|---|---|---|
| 样本数 n | 5 | 3 |
| 废料(日末) | 56 | 42 |
| 日净废料 | +38.0 | -15.0 |
| 奉纳玉(日末) | 1.0 | 2.0 |
| 船体/上限 | 3.0/3.0 | 5.0/6.0 |
| 列数 / 舱数 | 4.0 / 1.0 | 10.0 / 1.0 |
| 船员数 | 1.0 | 1.0 |
| 夜间灾害数 | 13.0 | 11.0 |
| 破洞(超时)数 | 0.00 | 1.00 |
| 修补 船长+同伴 | 13.0+0.0 | 6.7+0.0 |
| 跳闸次数 | 0.00 | 1.67 |
| 峰值水占比 | 0.096 | 1.000 |
| 最大倾覆计时(s) | 0.0 | 10.0 |
| 黎明泡水伤 | 0.00 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 | 0.0/0.3/0.0/0.7 |
| 激活羁绊数 | 0.0 | 0.0 |
| 同伴AI ms/夜 | 6 | 2 |

### D 极限闪避 / 叠加压测 × lunatic

| 指标 / 日 | D1 |
|---|---|
| 样本数 n | 5 |
| 废料(日末) | 39 |
| 日净废料 | +23.0 |
| 奉纳玉(日末) | 1.0 |
| 船体/上限 | 3.0/3.0 |
| 列数 / 舱数 | 4.0 / 1.0 |
| 船员数 | 1.0 |
| 夜间灾害数 | 16.4 |
| 破洞(超时)数 | 0.00 |
| 修补 船长+同伴 | 14.2+0.0 |
| 跳闸次数 | 1.00 |
| 峰值水占比 | 1.000 |
| 最大倾覆计时(s) | 10.0 |
| 黎明泡水伤 | 0.00 |
| 泵 OK/无电/超载/跳闸 | 0.0/0.0/0.0/0.0 |
| 激活羁绊数 | 0.0 |
| 同伴AI ms/夜 | 6 |

### 4.4 经济流水与事件期望

#### T3 经济流水（全程累计后按存活天折算为“每日”，5 种子均值）

| 流派 | 难度 | 日收入·夜修(封顶25) | 日收入·夜生存 | 日收入·事件 | 日收入·每日加成 | 日收入·夜奉纳 | 日支出·建造 | 日支出·修船 | 日支出·事件 | 日净 | 打捞/日 | 祈愿/日 | 事件/日 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A | easy | 25.0 | 11.8 | 1.3 | 0.0 | 0.0 | 23.8 | 2.1 | 0.4 | +13.7 | 0.23 | 1.00 | 0.23 |
| A | normal | 25.0 | 10.2 | 0.0 | 0.0 | 0.0 | 25.4 | 0.0 | 0.0 | +9.7 | 0.04 | 1.00 | 0.04 |
| A | hard | 24.0 | 9.0 | 0.0 | 0.0 | 0.0 | 23.2 | 0.0 | 0.0 | +9.0 | 0.00 | 1.00 | 0.00 |
| A | lunatic | 25.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | +21.0 | 0.00 | 1.00 | 0.00 |
| B | easy | 24.5 | 15.0 | 8.6 | 0.0 | 0.0 | 31.6 | 13.9 | 0.5 | +2.6 | 1.35 | 0.35 | 1.35 |
| B | normal | 25.0 | 12.9 | 5.0 | 0.0 | 0.0 | 25.6 | 13.3 | 1.3 | +2.7 | 0.74 | 0.48 | 0.74 |
| B | hard | 25.0 | 9.4 | 4.0 | 0.0 | 0.0 | 26.6 | 6.0 | 0.4 | +8.2 | 0.21 | 0.79 | 0.21 |
| B | lunatic | 25.0 | 0.0 | 0.0 | 0.0 | 0.0 | 2.0 | 0.0 | 0.0 | +19.0 | 0.00 | 1.00 | 0.00 |
| C | easy | 24.5 | 15.7 | 3.9 | 1.8 | 0.0 | 31.1 | 11.1 | 2.6 | +1.6 | 0.79 | 0.88 | 0.79 |
| C | normal | 25.0 | 12.7 | 3.5 | 0.9 | 0.0 | 30.9 | 7.5 | 2.1 | +2.2 | 0.53 | 0.82 | 0.53 |
| C | hard | 25.0 | 12.4 | 4.8 | 0.7 | 0.0 | 31.4 | 11.8 | 1.6 | +2.0 | 0.78 | 0.58 | 0.78 |
| C | lunatic | 25.0 | 9.2 | 3.5 | 0.0 | 0.0 | 28.2 | 2.5 | 0.0 | +4.7 | 0.05 | 0.95 | 0.05 |
| D | easy | 25.0 | 15.4 | 4.6 | 1.0 | 0.0 | 34.7 | 6.7 | 2.3 | +2.8 | 1.24 | 0.49 | 1.24 |
| D | normal | 25.0 | 11.5 | 4.4 | 0.5 | 0.0 | 28.4 | 17.0 | 2.1 | +5.1 | 0.71 | 0.52 | 0.71 |
| D | hard | 25.0 | 9.0 | 4.7 | 0.0 | 0.0 | 27.2 | 0.0 | 0.0 | +8.8 | 0.20 | 0.80 | 0.20 |
| D | lunatic | 25.0 | 0.0 | 0.0 | 0.0 | 0.0 | 2.0 | 0.0 | 0.0 | +19.0 | 0.00 | 1.00 | 0.00 |

#### T5 事件期望（全部航程合并；Δ 为该事件结算前后的废料 / 奉纳玉 / 船体差）

事件结算共 **536** 次，涉及 **72** 个不同事件卡。

| 事件 id | 次数 | 占比 | 均废料Δ | 均玉Δ | 均船体Δ | 流派 | 难度 |
|---|---|---|---|---|---|---|---|
| salvage_reef_crate | 55 | 10.3% | +4.5 | +0.00 | +0.00 | ABCD | ea ha no |
| salvage_insulated_crate | 52 | 9.7% | +6.9 | +0.00 | +0.00 | ABCD | ea ha no |
| salvage_seawater_filter | 43 | 8.0% | +12.7 | +0.00 | +0.00 | ABCD | ea ha lu no |
| salvage_crest_wreck | 39 | 7.3% | -3.6 | +0.00 | +0.41 | ABCD | ea ha no |
| salvage_floating_crates | 18 | 3.4% | +6.0 | +0.00 | +0.00 | BCD | ea ha no |
| milestone_recruit_meiling | 18 | 3.4% | -9.0 | -1.00 | +0.00 | CD | ea ha no |
| milestone_recruit_koakuma | 18 | 3.4% | -8.0 | -1.00 | +0.00 | CD | ea ha no |
| milestone_recruit_tewi | 13 | 2.4% | -10.0 | -1.00 | +0.00 | CD | ea ha no |
| milestone_recruit_alice | 11 | 2.1% | -10.0 | -1.00 | +0.00 | C | ea ha no |
| milestone_recruit_utsuho | 11 | 2.1% | -10.0 | -1.00 | +0.00 | C | ea ha no |
| milestone_recruit_marisa | 10 | 1.9% | -8.0 | -1.00 | +0.00 | B | ea ha no |
| salvage_moriya_sea_branch_flyer | 10 | 1.9% | +11.1 | +0.00 | +0.00 | BCD | ea ha no |
| salvage_foggy_derelict_fishing_boat | 10 | 1.9% | +8.0 | +0.00 | +0.00 | BCD | ea no |
| milestone_recruit_patchouli | 10 | 1.9% | -12.0 | -1.00 | +0.00 | C | ea ha no |
| milestone_recruit_sanae | 8 | 1.5% | -10.0 | -1.00 | +0.00 | B | ea no |
| salvage_ghost_torii_deep_sea | 8 | 1.5% | +0.0 | +0.00 | +0.75 | BCD | ea ha no |
| salvage_whirlpool_drift_tool_barrel | 8 | 1.5% | +6.1 | +0.00 | +0.00 | BCD | ea ha no |
| salvage_ghost_lantern_buoy | 8 | 1.5% | +7.0 | +0.00 | +0.00 | BCD | ea ha no |
| milestone_recruit_sakuya | 8 | 1.5% | -10.0 | -1.00 | +0.00 | C | ea ha no |
| salvage_ad_lv99_raft | 7 | 1.3% | +13.9 | +0.00 | +0.00 | BC | ea ha no |
| salvage_orin_burning_cat_cart_wheel | 7 | 1.3% | +7.0 | +0.00 | +0.00 | BCD | ea |
| salvage_youmu_hakugyokurou_toolbox | 7 | 1.3% | +7.0 | +0.00 | +0.00 | BC | ea ha no |
| milestone_recruit_reisen | 7 | 1.3% | -9.0 | -1.00 | +0.00 | D | ea no |
| milestone_recruit_seija | 7 | 1.3% | -10.0 | -1.00 | +0.00 | D | ea no |
| salvage_red_or_blue_gate | 6 | 1.1% | +0.0 | +0.00 | +0.00 | BCD | ea ha |
| salvage_ad_filter_upgrade | 6 | 1.1% | +7.0 | +0.00 | +0.00 | BC | ea no |
| salvage_eientei_herb_buoy | 6 | 1.1% | +7.0 | +0.17 | +0.00 | BCD | ea ha no |
| salvage_scarlet_wine_cask | 5 | 0.9% | +6.0 | +0.00 | +0.00 | ABD | ea no |
| salvage_thinking_big_fish | 5 | 0.9% | +0.0 | +0.00 | +0.00 | ABCD | ea |
| salvage_abandoned_supply_raft | 5 | 0.9% | +6.4 | +0.00 | +0.00 | BCD | ea |
| salvage_kappa_scrap_barge | 5 | 0.9% | +16.4 | +0.00 | +0.00 | BC | ea no |
| salvage_library_waterproof_case | 5 | 0.9% | +12.2 | +0.00 | +0.00 | BCD | ea ha no |
| salvage_yukari_gap_parcel | 5 | 0.9% | +0.0 | +1.00 | +0.00 | BCD | ea ha |
| salvage_kelp_wrapped_hand_pump | 5 | 0.9% | +7.0 | +0.00 | +0.00 | BCD | ea ha |
| salvage_baka_iceberg_drift | 5 | 0.9% | +8.2 | +0.00 | +0.00 | CD | ea ha no |
| enc_cirno_ice_delivery | 4 | 0.7% | +1.8 | +0.00 | +0.00 | BD | ea no |
| enc_flandre_crystal_wave | 4 | 0.7% | +8.0 | +0.00 | +0.00 | BC | ea ha |
| salvage_koishi_drifting_black_phone | 4 | 0.7% | +7.2 | +0.00 | +0.00 | BD | ea no |
| salvage_broken_bamboo_raft_jar | 4 | 0.7% | +5.2 | +0.00 | +0.00 | BCD | ea no |
| salvage_murasa_ladle | 4 | 0.7% | +4.0 | +0.00 | +0.00 | BD | ea no |

按池计数：milestone=121, salvage=415

### 4.5 修正极值、风险记录与主线程开销

#### T4 修正极值（每格 = 5 种子 × 全部夜间的 min~max；括号内为无加成裸值）

| 流派/难度 | leak 进水速率(2.5) | pump 泵效(1) | trip 跳闸阈值(65/73) | evade 闪避(0) | dmg 受击(1) | first_dmg 首伤(1) | repair_s 修补秒(3.0) | spawn_iv 灾害间隔(6) | max_active 并发(4) | reset_s 合闸用时(1) | repair_spd 同伴修速(1) | scrap_gain 产出(1) | scrap_cost 造价(1) | daily_bonus 日结加成(0) | trip_delay 跳闸延时(0) | auto_reset 自动合闸(0) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A/easy | 1.500~1.875 | 1.00~1.00 | 73~95 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 2.6~3.0 | 4.90~8.57 | 4~6 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| A/normal | 2.500~2.500 | 1.00~1.00 | 73~85 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 4.23~6.00 | 4~4 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| A/hard | 3.125~3.125 | 1.00~1.00 | 73~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 4.29~4.80 | 4~4 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| A/lunatic | 3.625~3.625 | 1.00~1.00 | 73~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 3.87~3.87 | 4~4 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| B/easy | 1.375~2.000 | 1.00~1.00 | 65~79 | 0.00~0.14 | 0.88~1.00 | 1.00~1.00 | 3.0~3.0 | 3.30~8.57 | 4~6 | 1.00~1.00 | 1.00~1.07 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| B/normal | 2.375~2.500 | 1.00~1.00 | 65~73 | 0.00~0.14 | 1.00~1.00 | 1.00~1.00 | 2.6~3.0 | 2.46~6.00 | 4~6 | 1.00~1.00 | 1.00~1.07 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| B/hard | 3.125~3.125 | 1.00~1.00 | 65~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 2.93~4.80 | 4~4 | 1.00~1.00 | 1.00~1.05 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| B/lunatic | 3.625~3.625 | 1.00~1.00 | 73~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 3.87~3.87 | 4~4 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| C/easy | 1.770~1.875 | 1.00~1.00 | 65~87 | 0.00~0.20 | 0.82~1.00 | 0.50~1.00 | 2.8~3.0 | 3.30~8.57 | 4~6 | 0.62~1.00 | 1.00~1.03 | 1.00~1.20 | 0.77~1.00 | 0~3 | 0~4 | 0~1 |
| C/normal | 2.500~2.500 | 1.00~1.00 | 65~73 | 0.00~0.00 | 0.82~1.00 | 0.50~1.00 | 3.0~3.0 | 2.31~6.00 | 4~6 | 0.62~1.00 | 1.00~1.03 | 1.00~1.05 | 0.92~1.00 | 0~3 | 0~4 | 0~1 |
| C/hard | 2.620~3.125 | 1.00~1.00 | 65~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 1.85~4.80 | 4~6 | 0.52~1.00 | 1.00~1.03 | 1.00~1.20 | 0.82~1.00 | 0~3 | 0~4 | 0~2 |
| C/lunatic | 3.625~3.625 | 1.00~1.00 | 65~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 3.05~3.87 | 4~4 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| D/easy | 1.404~1.875 | 1.00~1.00 | 65~91 | 0.00~0.38 | 0.83~1.00 | 1.00~1.00 | 2.6~3.0 | 3.30~8.57 | 4~6 | 0.82~1.00 | 1.00~1.15 | 1.00~1.15 | 0.90~1.00 | 0~2 | 0~1 | 0~0 |
| D/normal | 1.989~2.500 | 1.00~1.00 | 65~79 | 0.00~0.14 | 0.95~1.00 | 1.00~1.00 | 3.0~3.0 | 2.31~6.00 | 4~6 | 0.96~1.00 | 1.00~1.03 | 1.00~1.00 | 1.00~1.00 | 0~2 | 0~1 | 0~0 |
| D/hard | 3.125~3.125 | 1.00~1.00 | 65~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 4.29~4.80 | 4~4 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |
| D/lunatic | 3.625~3.625 | 1.00~1.00 | 73~73 | 0.00~0.00 | 1.00~1.00 | 1.00~1.00 | 3.0~3.0 | 3.87~3.87 | 4~4 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 1.00~1.00 | 0~0 | 0~0 | 0~0 |

未进表的键（极值同样来自日志）：`bail_spd`、`move`、`dawn_drain`、`evade_bonus`、`power_cap`、`power_range`、`surge`。

#### T6 风险记录（每格 5 种子的最坏值）

| 流派 | 难度 | 单夜最大破洞 | 单日最大船体损失 | 最大峰值水 | 最小船体占比 | 跳闸夜数 | 无电/超载泵出现夜数 | 欠支夜数 | 最高废料 | 最高奉纳玉 | 最快成型日(3专武) | 满员日 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A | easy | 0 | 1 | 1.00 | 83% | 11 | 0 | 0 | 269 | 11 | 0.0 | 1.0 |
| A | normal | 1 | 0 | 1.00 | 86% | 6 | 0 | 0 | 70 | 7 | 0.0 | 1.0 |
| A | hard | 1 | 0 | 1.00 | 75% | 5 | 1 | 0 | 63 | 3 | 0.0 | 1.0 |
| A | lunatic | 0 | 0 | 1.00 | 100% | 5 | 0 | 0 | 41 | 1 | 0.0 | 1.0 |
| B | easy | 6 | 4 | 0.48 | 18% | 18 | 14 | 43 | 73 | 4 | 1.4 | 3.0 |
| B | normal | 8 | 5 | 0.93 | 0% | 12 | 13 | 25 | 66 | 5 | 1.6 | 2.4 |
| B | hard | 4 | 5 | 1.00 | 0% | 5 | 3 | 2 | 59 | 4 | 0.2 | 1.2 |
| B | lunatic | 0 | 0 | 1.00 | 100% | 5 | 0 | 0 | 39 | 1 | 0.0 | 1.0 |
| C | easy | 6 | 3 | 0.52 | 25% | 15 | 28 | 30 | 76 | 4 | 3.0 | 8.0 |
| C | normal | 8 | 5 | 1.00 | 0% | 8 | 9 | 12 | 62 | 4 | 1.4 | 4.4 |
| C | hard | 8 | 7 | 1.00 | 0% | 9 | 10 | 14 | 61 | 8 | 1.2 | 4.4 |
| C | lunatic | 1 | 0 | 1.00 | 80% | 6 | 0 | 0 | 47 | 3 | 1.0 | 1.0 |
| D | easy | 5 | 4 | 0.81 | 22% | 20 | 18 | 36 | 81 | 3 | 1.6 | 6.0 |
| D | normal | 7 | 4 | 1.00 | 0% | 9 | 16 | 15 | 66 | 4 | 0.6 | 2.8 |
| D | hard | 2 | 1 | 1.00 | 50% | 5 | 2 | 0 | 57 | 2 | 0.0 | 1.0 |
| D | lunatic | 0 | 0 | 1.00 | 100% | 5 | 0 | 0 | 39 | 1 | 0.0 | 1.0 |

#### T7 逐夜主线程开销（毫秒 / 夜，dt = 0.1；同格 5 种子均值）

| 流派 | 难度 | 日 | 船员 | 同伴 AI | 积水 | 船长 Bot | 灾害 | 合计 |
|---|---|---|---|---|---|---|---|---|
| A | easy | 1 | 1.0 | 16 | 1257 | 791 | 128 | 2221 |
| A | easy | 5 | 1.0 | 18 | 17916 | 1645 | 206 | 19880 |
| A | easy | 10 | 1.0 | 2 | 20794 | 2264 | 223 | 23328 |
| A | normal | 1 | 1.0 | 27 | 1625 | 1854 | 167 | 3710 |
| A | normal | 5 | 1.0 | 3 | 29360 | 1753 | 227 | 31394 |
| A | hard | 1 | 1.0 | 21 | 2257 | 2734 | 250 | 5292 |
| A | lunatic | 1 | 1.0 | 14 | 5417 | 1793 | 323 | 7576 |
| B | easy | 1 | 1.0 | 3 | 242 | 154 | 23 | 428 |
| B | easy | 5 | 2.6 | 10923 | 2748 | 2100 | 72 | 15873 |
| B | easy | 10 | 3.0 | 17966 | 1648 | 2134 | 91 | 21852 |
| B | easy | 15 | 3.0 | 19275 | 4333 | 3082 | 136 | 26846 |
| B | normal | 1 | 1.0 | 3 | 308 | 380 | 33 | 730 |
| B | normal | 5 | 2.2 | 10452 | 3782 | 2132 | 119 | 16517 |
| B | normal | 10 | 3.0 | 21262 | 2140 | 3542 | 181 | 27141 |
| B | hard | 1 | 1.0 | 5 | 374 | 455 | 41 | 883 |
| B | hard | 5 | 2.0 | 6018 | 7913 | 2798 | 207 | 16995 |
| B | lunatic | 1 | 1.0 | 4 | 764 | 275 | 55 | 1104 |
| C | easy | 1 | 1.0 | 2 | 159 | 111 | 17 | 293 |
| C | easy | 5 | 3.0 | 7424 | 2303 | 539 | 56 | 10357 |
| C | easy | 10 | 7.4 | 73475 | 1025 | 3579 | 109 | 78200 |
| C | easy | 15 | 8.0 | 110723 | 4448 | 4588 | 141 | 119923 |
| C | normal | 1 | 1.0 | 3 | 435 | 173 | 28 | 646 |
| C | normal | 5 | 3.0 | 6060 | 3389 | 739 | 76 | 10304 |
| C | normal | 10 | 7.0 | 69516 | 565 | 2984 | 171 | 73247 |
| C | normal | 15 | 8.0 | 87523 | 1345 | 4690 | 200 | 93767 |
| C | hard | 1 | 1.0 | 6 | 667 | 243 | 39 | 964 |
| C | hard | 5 | 3.0 | 2754 | 3719 | 590 | 97 | 7201 |
| C | hard | 10 | 5.0 | 27650 | 90 | 1922 | 185 | 29859 |
| C | hard | 15 | 8.0 | 42801 | 5561 | 2147 | 250 | 50795 |
| C | lunatic | 1 | 1.0 | 5 | 950 | 313 | 56 | 1332 |
| D | easy | 1 | 1.0 | 3 | 190 | 142 | 20 | 359 |
| D | easy | 5 | 2.8 | 8870 | 2624 | 1341 | 59 | 12921 |
| D | easy | 10 | 5.6 | 30564 | 902 | 1411 | 89 | 32975 |
| D | easy | 15 | 6.0 | 51888 | 2592 | 1633 | 105 | 56237 |
| D | normal | 1 | 1.0 | 4 | 286 | 348 | 32 | 675 |
| D | normal | 5 | 3.0 | 9266 | 3296 | 1997 | 93 | 14688 |
| D | normal | 10 | 5.5 | 39186 | 503 | 2387 | 150 | 42238 |
| D | normal | 15 | 6.0 | 44617 | 5930 | 3996 | 242 | 54827 |
| D | hard | 1 | 1.0 | 6 | 410 | 488 | 45 | 958 |
| D | lunatic | 1 | 1.0 | 6 | 912 | 339 | 62 | 1329 |


### 4.6 Top 5 数值崩坏 / 通胀 / 死局点

#### ① 死局点：「巨浪袭舷」夜 + 单舱 + 泵跳闸 —— 萌新白板 20/20 倾覆，简单难度也活不过第 6 夜

**实测**（主矩阵 80 段，新 Bot，4 难度 × 5 种子 × 15 天）：A 流派 20 段**全部** `capsized`。平均存活夜数 easy 4.6（2~9）/ normal 2.4（1~4）/ hard 1.6（1~2）/ lunatic 0.0（第 1 夜即沉，且天气是 `calm_swell`）。15 段非怒海航程里，死亡夜天气 = `rogue_wave` 12 次（80%）、`reef_scrape` 2 次、`thunderstorm` 1 次；**20/20 段的死亡夜都出现过泵跳闸**；死亡瞬间船体 3~7 点——没有一次是船体归零，全是水。

**两组对照实验（各 4 难度 × 5 种子 × 15 天，均 40 段跑完）**：

| 组 | 变量 | easy 均夜数 | normal 均夜数 | hard 均夜数 | lunatic 均夜数 | 结论 |
|---|---|---|---|---|---|---|
| A（基线） | 萌新 13 列 / 无防撞箱 | 4.6 | 2.4 | 1.6 | 0.0 | — |
| A2（`--cols=7`） | 只把扩建封顶压到 7 列 | **12.0**（2 段跑满 15 夜） | 3.6 | 2.2 | 0.0 | 慢扩建让 easy 生存 ×3.4：格数直接进灾害速率 DD（`0.015 × max(格−8, 0)`）与舷窗目标数，小船前 5 夜灾害少一半 |
| A3（`--crates=1..2`） | 只补防撞箱（仍扩到 13 列） | 7.4 | 2.8 | 1.8 | 0.0 | 防撞箱有效但弱于慢扩建（每窗 1 只只吃第 1 拍）；hard / lunatic 几乎无效 |

即：**“扩建速度”是前 5 夜死亡的主导变量，防撞箱是次级缓释**；但两者都救不了 lunatic（第 1 夜 `calm_swell` 就 16 灾害 / 1 泵 / 无同伴，纯数值碾压）与 rogue-wave 跳闸死局本身。同一结论在 B / C / D 上复现：hard 存活 1.6~6.8 夜、lunatic 0~1.8 夜，死亡原因在 `capsized` 与 `hull_destroyed` 之间各半（T1）。

**逐秒解剖**（`--trace`，A / normal / 种子 3 / 第 3 夜，10 列单舱，1 泵，船长按新 Bot 行动）：

| 时刻 | 发生了什么 | 舱内水位 | 泵 |
|---|---|---|---|
| t = 3~9 | 船长修完 2 个灾害（各按住 E 约 3 s） | 0 → 2.1% | 正常 |
| t = 10 | 巨浪第 1 拍：2 次破窗瞬时灌水 | **34.6%** | 正常 |
| t = 14~26 | 灾害每 ~4.6 s 出 1 个，同时 2~3 个活跃；船长从 x=2 追到 x=10 边走边修，修完 4 个又来 5 个 | 37% → 69%（+1.4 %/s） | 正常，但排水 5 %/s 追不上 3 漏点 5 %/s + 涌浪 1.48 %/s |
| t = 27 | 水位 73.5% ≥ 跳闸阈值 73%（65 + 祈愿 8） | 73.5% | **跳闸** |
| t = 28 | 巨浪第 2 拍：+26.6% | **98.9% → 100%** | 停 |
| t = 29~32 | 船长赶回赛钱箱（期间深水打滑硬直） | 100% | 停 |
| t = 33 | 合闸成功 | 100% | 恢复 |
| t = 33~38 | 3~4 个漏点 ≥ 泵 5 %/s，水位不再下降 | 99.9% | 恢复也无用 |
| t ≈ 38 | 加权水位 ≥ 75% 持续 10 s | 100% | **倾覆** |

**为什么是数学上的必然**（全部取自引擎常量）：

```
破窗瞬时灌水   window_surge_amount 20 ÷ inflow_factor 1.5（> 6 列后冻结）= 13.3% / 次
巨浪节奏       每 18 s 两拍 → 平均 +1.48 %/s，且单拍 +26.6% 一步跨过 73% 阈值
泵排水         2.0 × capacity_factor（10 列 = 2.5）= 5.0 %/s（跳闸后 = 0）
单个未修漏点   2.5 ÷ 1.5 = 1.67 %/s（normal；hard 2.08，lunatic 2.42）
跳闸阈值       clamp(65, 20, 95) + 祈愿 8 = 73%；雷暴 −30 → 43%
灾害间隔       第 3 夜 ≈ 4.6 s；船长单次修补 3 s + 走位 ≈ 5 s → 追不平
```

即：**一个漏点（1.67 %/s）就吃掉泵相对涌浪的全部余量（5.0 − 1.48 − 1.67 = +1.85 → 再来一个漏点就转负）**；水位一旦摸到 73%，下一拍涌浪直接灌满，之后合闸也救不回来。第 2~4 夜正是同伴尚未登船（最早招募日第 3~5 天）的窗口，所以这条曲线对所有流派的前 4 夜都成立（见 §4.3 T1：B / C / D 在 hard / lunatic 同样是 100% 倾覆）。

**引擎里已有的解法与 Bot 覆盖情况**：防撞箱（`crate_1x1`，2 废料，紧邻舷窗 1 格内抵消一次破窗灌水后消耗，`core/flood_system.gd:2546-2585`）实测能吃掉第 1 拍，但每窗旁只有端部一列可放 → 每窗 1 只，第 2 拍起失效；防滑垫（`mat_2x1`，涉水免疫、免深水打滑）Bot 未使用；隔墙（3 废料）把单舱一分为二后涌浪只灌一侧、加权水位减半，Bot 仅 C / D 在 12 列后才立。对照实验明细见 §4.9 T9；防撞箱在 hard / lunatic 几乎无效的另一原因：每窗旁只有 1 格地板可放（其余被引擎判为非法位），想多放也没有格子。

**建议（供拍板，本次未动任何数值）**：
1. `rogue_wave.min_day` 2 → 4 或 5：把“两拍跨过阈值”的天气挪到首名同伴登船之后。
2. `window_surge_amount` 随舱容量缩放（例：`20 × min(总列数, 6) / 实际列数`）或直接钳到 [8, 20]——现在大船小船一拍都是 13.3%。
3. 跳闸加迟滞 / 宽限：合闸后 N 秒内不再跳，或阈值改为“连续 ≥ 阈值 2 s 才跳”，给船长一个可救的窗口。
4. 泵基础排水 2.0 → 2.5，或把祈愿的 +8 阈值改为默认（萌新不点祈愿时阈值只有 65）。
5. 新手引导：第 2 天弹一次性提示“巨浪将至：在舷窗旁放防撞箱 / 船长优先修窗”。

#### ② 节奏点：奉纳玉瓶颈 —— 满编 + 专武成型排在第 20 天以后

奉纳玉进账只有两条：祈愿（每日限 1 次，+1）与灾害夜奉纳（`hazard_night_jade_reward`，0~2）。C 流派 5 种子实测：15 天结束时 7 名同伴全部登船（8 人满编，靠 `unlock_all_slots` 注入），**但 8 把专武只建成 1~3 把**（T1“已建专武”列 C easy 均值 3.0；逐段看 `C_easy_s0` 只建了灵梦阴阳玉座 1 把，`C_easy_s4` / `C_normal_s1` 建了 3 把：阴阳玉座 + 美铃练功台 + 咲夜钟柜），终局玉余额 1.0~2.6。原因是招募 7 人先扣 7 玉（含 `min_day` 5~10 的门槛），每人专武再要 1~3 玉，15 天里约 1.3 玉/天的进账只够“先招人、后补一两把”。执行单点名的“每日首伤减半 / 跳闸 4 s 延时 / 每日自动合闸”集中在美铃 + 咲夜两把，能否出现取决于招募顺序。这不是通胀而是**通缩**：专武是第 7A 棒的主打内容，却在常规 15 天航程里只露出 1/3。

建议：祈愿改为每 AP 一次（2 AP 日可祈 2 次），或专武玉价 2~3 → 1~2，或首名同伴登船赠送 2 玉。

#### ③ 断崖：同伴槽位曲线 9 / 15 / 64 / 84 / 102 / 114 列

`data/voyage_config.json:3` `unlock_deck_thresholds = [0, 18, 30, 64, 84, 102, 114]`，`legacy_cell_slots = 3`：前 3 个槽按“列数 × 2”计，之后按列数计（`core/crew_system.gd:627-644`）。换算成总列数：第 1 名同伴 9 列、第 2 名 15 列、**第 3 名要 64 列**、第 4 名 84 列。主矩阵里 15 天最大船 37 列（B easy，上层不受总列数上限约束），仍远不到 64 列，所以自然规则下**任何流派最多 3 个槽 = 船长 + 2 名同伴**（T1：B easy 终局船员 3.0）；21 张船员卡、15 组双人羁绊里的大多数、7 把新人专武里的 5 把，在常规航程中不可达。C / D 的满编曲线是靠 `unlock_all_slots()` 注入才跑出来的。

建议：把 64 / 84 / 102 / 114 改成按“每层可站立列数”计的 26 / 34 / 44 / 56 一类，或在第 9 夜（终局夜）后解锁第 3 槽。

#### ④ 性能：同伴任务重派 `_assign_tasks` 每次 38~110 ms，满编时一夜实测 94~226 s CPU

`core/crew_system.gd:67` `RETARGET_INTERVAL_SEC = 0.25` → 每 0.25 s 模拟时间重派一次任务；`_assign_tasks()`（`:962`）对每名同伴 × 每个候选灾害各做一次 `CrewNavigator.find_path_to_any()`。微基准（`--profile`，D / normal，机器 9 车道满载）：2 名同伴时单次 **38~82 ms**，3 名 **75~82 ms**，而同帧的 `_execute_companion` 只有 0.8~8.5 ms。主矩阵逐夜统计（`ms_night.crew`，dt = 0.1，一夜 = 600 帧）：船长 + 1 同伴 9 ms（均值）→ 3 人 13.9 s → 5 人 28.6 s → 7 人 63.9 s → **满编 8 人均值 94.3 s、最大 226.4 s**（C easy 种子 4 第 15 夜，29 列 5 舱）。即真机上满编夜会变成 2~4 倍慢动作或严重掉帧。白昼的 `_pick_day_patrol_cell()`（`:898-935`）同样对每个候选格各寻路一次。

建议：重派间隔 0.25 → 0.5~1.0 s；`_assign_tasks` 改为“先按曼哈顿距离取最近 3 个候选再寻路”；巡舱候选按可达性缓存。

#### ⑤ 规则冲突：「同层双泵」被“单舱限装 1 泵”挡住

爱丽丝工坊架的楼层泵效 +10% 要求 `same_floor_trait_count_gte powered_pump 2`（同层 2 台带电泵），但 `scenes/build_controller.gd:892-901` 对带 `powered_pump` 词条的耗电方块返回 `REASON_COMPARTMENT_HAS_PUMP`——同舱第 2 台泵根本放不下；`core/flood_system.gd:458-463` 专门维护的“冗余待机泵”分支，正常建造流程到不了。唯一出路是先花 3 废料立一道隔墙把同一层分成两个水密分舱（Bot 正是这么做的，`partition_failed` 全为 false），而 UI 没有任何提示。

建议：二选一——放宽同舱第 2 台泵的建造校验并让它按待机泵计入条件；或在工坊架词条里写明“需同层两舱各一台泵”。

### 4.7 引擎全局上下限护栏表（建议稿）

原则：**每一条进入乘区的通道，要么有消费点钳制，要么有“数据可达极值”的证明**。下表把 §4.1.8 的钳制缺口、§4.5 T4 的沙盘实测极值与建议护栏对齐；“实测极值”= 主矩阵 80 段航程 16 组 × 5 种子全部夜间快照的 min~max。

| 通道 | 引擎现状（钳制位置） | 实测极值（主矩阵 T4） | 建议护栏（具体取值/位置） | 优先级 |
|---|---|---|---|---|
| `hole_leak_rate`（进水速率） | `maxf(E, 0.5)`（`flood_system.gd:2208`） | 1.404 ~ 3.625 %/s（难度 × 0.75~1.45，叠事件/暗礁 ±25%） | **保持 [0.5, 5.0]**：下限防叠穿，上限防“暗礁 + 难度 + 事件”叠出 >3.625 | 低 |
| `ship.window_surge`（破窗瞬时灌水） | **无任何钳制**（`:2567`） | 恒 20.0 → 每次 13.3% 水位 | **无上限可叠**：任何给 `ship.window_surge` 写 MULT 的家具/名作都会线性放大；建议 `clamp(E, 5.0, 30.0)` | 中 |
| `pump_efficiency` | 末级 `max(..., 0)`（`:2436`） | 1.00 ~ 1.00（本矩阵无泵效词条被触发；理论可 ×1.10×1.12×1.25） | **上限 2.0**：船 × 层 × 舱三层连乘无帽 | 中 |
| `power_trip_threshold_pct` | `clamp(E, 20, 95)` + 本机加成（`:1861-1885`） | 65 ~ **95**（A/easy 已触顶 95） | 触顶已在输出上可见；保留 [20, 95]，但**本机加成应并入钳制前**（现在是钳后相加，可破 95） | 中 |
| `power_trip_delay_seconds` | `≤ 0 → 0`（`:3089-3110`） | 0 ~ 4 s（C/D 钟柜/焙炉） | **上限 8 s**；雷暴浪涌绕过延时，属合理设计 | 低 |
| `power_auto_reset_per_day` | 下限 0（`:3052-3076`） | 0 ~ 2 次/日 | **上限 2 次/日**（数据设计如此） | 低 |
| `hull_damage_evade_chance` | `clamp(E, 0, 0.60)`（`hazard_manager.gd:241-245`） | 0.00 ~ 0.38（D/easy，帝匣 +0.20 + 天地因幡 +0.04 + 名作） | 保留 0.60 上限；**建议加每夜 5 次锁**（当前无次数限制，0.60 闪避 = 60% 伤害免掉） | 中 |
| `hull_damage_taken_mult` | `max(0, E)`（`:289-354`） | 0.82 ~ 1.00（美铃练功台 OVERRIDE 0.5 首伤 + 减伤乘区） | **下限 0.15、上限 2.0**；现在可被名作/专武叠到接近 0 | 低 |
| `hull_daily_first_damage_mult` | OVERRIDE `clampf(raw, 0, 1)` | 0.50 ~ 1.00 | 保持；只允许 OVERRIDE 语义防乘算叠穿 | 低 |
| `hull_damage_evade_scrap_bonus` | 下限 0，无上限 | 0 ~ 未触发（D 未建帝匣） | 随 `scrap_gain_mult` 一起封顶（见下） | 低 |
| `crew.repair_speed` / `crew.bail_speed` | **无任何钳制** | 0.50 ~ 1.43（C/easy 等：觉醒 + 专武 + 羁绊） | **[0.25, 3.0]** | 中 |
| `crew.reset_seconds` | 合闸用时末级 `max(raw/speed, 0.5)` | 0.52 ~ 1.00（乘区 0.52 触底 0.5） | 底部已触底；**speed 本身无上限**（当前实测 1.43）→ 同 `crew.*_speed` 封顶 | 中 |
| `crew.move_speed` | 同 `crew.*_speed`，无 | 1.00 ~ 1.03 | 同上 | 中 |
| `dawn_drain_ratio` | `clamp(E, 0, 1)`（`:3315-3342`） | 0.60 ~ 0.72 | 已封顶，保留 | 低 |
| `scrap_gain_mult` | 下限 0，**无上限** | 1.00 ~ 1.20（帝匣 +0.15 + 三魔女 +0.05） | **上限 2.0**；并去掉日结 `scrap_daily_bonus` 再吃产出倍率（现在是 `bonus × gain`） | 中 |
| `scrap_cost_mult` | 下限 0（`quote_build_cost`，`scrap_economy.gd:150-157`） | 0.77 ~ 1.00（小恶魔 −0.12、爱丽丝 −0.15、羁绊 −0.03） | **下限 0.5**；`max(1, round(base×mult))` 现有地板保证不为 0 | 低 |
| `scrap_daily_bonus` | 下限 0，**无上限** | 0 ~ 3 / 日（实测最高 8/日 单日，C 长局 +3） | **上限 5/日** | 中 |
| `max_concurrent_hazards` | `clamp(..., 1, 10)`，基础并发 `clamp(..., 4, 6)` | 4 ~ 6 | 已封顶，保留 | 低 |
| `hazard_spawn_interval` | `max(6/M, 1.5)`，M ∈ [0.25, 5.2] | 1.85 ~ 8.57 s（C/hard 最小 1.85） | 下限 1.5 已保护；**建议把 DD 宽度上限从 2.6 降到 2.2**（第 9 夜后 1.85 s 一灾害 → 全员追不平） | 中 |
| `hull_max` | `clamp(3 + floor((cols−4)/2), 3, 20)` | 3 ~ 12（C/D 终局 12） | 上限 20 已保护 | 低 |
| 倾覆阈值 | 加权水位 ≥ 0.75 持续 10 s（`voyage.gd:87-108`） | 20/20 A 死亡、B/C/D 多数死亡都触发 | 保留；**建议加“每夜首次进入 0.75 给 1.5 s 宽限 + HUD 倒计时”** | 中 |
| 结构欠支（`support_shortfall_floors`） | 第 3 层起：列数 × 1.0 ≤ 正下层支撑，仅影响高层破洞倍率 | B/C/D 分别 70/56/51 个夜间处于欠支 | **建议提高后果可见性**（已在 §4.8 行 17），不要只靠 badge | 低 |
| 同伴 AI 耗时 | 无（`_assign_tasks` 0.25 s 一次） | 满编 8 人一夜 94~226 s CPU（T7） | **性能护栏**：重派间隔 0.5~1.0 s；候选先按距离剪枝；满编夜加帧时间告警 | **高** |
| 招募槽位 | `unlock_deck_thresholds` 9/15/64/84/102/114 列 | 自然规则最多 3 槽（实测 B easy 3 人） | 第 3 槽 64 → 26 列左右（见 §4.6 ③） | **高** |



### 4.8 HUD 透明「船况数值账本」核心聚合指标清单（施工蓝图）

**设计原则**：账本只“读”不“算”——每一行 = `名称 · 当前值 · [引擎钳制区间] · 来源账目（source_id / ADD·MULT·OVERRIDE / 数值 / 剩余天数）`。沙盘脚本每夜采样的 19 个修正键 + 12 项船况快照，就是按“玩家需要哪些数字才能解释今晚为什么沉”反推出来的最小集合，直接可作为账本的行定义。全部取数都来自**现有只读接口**，账本本身不引入任何新结算。

**七组 28 行**

| 组 | # | 指标（账本行） | 取数接口（均为现有） | 显示口径 / 公式 / 钳制 | 为什么必须透明 |
|---|---|---|---|---|---|
| 船体 | 1 | 船体 HP / 上限 | `HazardManager.get_hull()` / `get_hull_max()` | 上限 = `clamp(3 + ⌊(列−4)/2⌋, 3, 20)`；过夜 +1 回血 | 上限随列数长，玩家看不到“为什么上限变了” |
| 船体 | 2 | 受击乘区 | `hazard.shared_eval(1.0, &"hull_damage_taken_mult")` | `(1 + ΣADD)(1 + ΣMULT)`，下限 0 | 美铃练功台 −18%、羁绊 −3%~−8% 都在这里叠加 |
| 船体 | 3 | 闪避率 / 每日首伤乘区 / 减伤小数池 | `get_evade_chance()`、`shared_eval(1.0, &"hull_daily_first_damage_mult")`、`get_mitigation_bank()` | 闪避 [0, 0.60]；首伤 OVERRIDE；小数池跨日累积 | 帝匣 0.20 + 羁绊 0.04 + 名作 → 触顶 0.60 后多余部分被吃掉 |
| 船体 | 4 | 倾覆倒计时 | `voyage.capsize_timer` | 加权水位 ≥ 75% 持续 10 s 倾覆 → 显示“还剩 N s” | 现在只有视觉预警，没有数字 |
| 水密 | 5 | 全船水占比 + 每舱水位 | `water_ratio()`、`FloodSystem.get_compartments()[].level` | 按格数加权 | 决定吃水档与倾覆 |
| 水密 | 6 | 进水速率 | `get_effective_leak_inflow_rate()` | `2.5 × 难度 × 船/层/舱三级`，下限 0.5 %/s；再 `/ inflow_factor` | 事件“今夜进水 −12%”到底落到哪一级，玩家无从得知 |
| 水密 | 7 | 泵盘点 | `is_pump_cell_effective()` / `is_pump_cell_redundant()` / `power_status(cell)` | 生效 N / 待机 M / 无电·超载·跳闸·短路 各几台；单舱生效封顶 1 | “同层双泵”规则与“待机泵”概念目前完全不可见 |
| 水密 | 8 | 泵效乘区 | `get_stat(&"pump_efficiency", 1.0)`（船 → 层 → 舱三级） | 三层连乘，无上限 | 咲夜钟柜 +12%、爱丽丝条件 +10% 是否点亮 |
| 水密 | 9 | 黎明排水比 / 黎明泡水伤 | `dawn_drain_ratio()`；任一舱 ≥ 80% → 恒 1 点 | 排水比 [0, 1] | 黎明那 1 点伤与难度无关，容易被误解 |
| 水密 | 10 | 吃水档 / 载荷比 | `ShipPhysics.tier.label`、`load_ratio`、`flood_fraction` | normal 1 / heavy 1.12 / deep 1.35 / critical 1.5 | 换档即改漏率，是进水突增的隐藏原因 |
| 电力 | 11 | 跳闸阈值 / 安全裕度 | `get_effective_power_trip_threshold_pct()` | `clamp(65 + Σ, 20, 95) + 本机加成`；裕度 = 阈值 − 带电舱最高水位 | 雷暴 −30 直接把 65 压到 35 |
| 电力 | 12 | 跳闸延时 / 每日自动合闸余量 / 浪涌跳闸率 | `get_stat(&"power_trip_delay_seconds")`、`get_stat(&"power_auto_reset_per_day")`、`get_stat(&"power_surge_trip_chance")` | 延时无上限；合闸无上限；浪涌 [0, 1] | 咲夜钟柜的两条核心词条没有任何 UI 反馈 |
| 电力 | 13 | 合闸用时 | `CrewTraits.reset_seconds(runtime, cell, flood, base)` | `max(raw / max(speed, ε), 0.5)`，下限 0.5 s | 多人叠加后恒触底，多余加成被浪费 |
| 电力 | 14 | 电源容量 / 负载 / 覆盖 | `FloodSystem.get_sources()`、`get_load_cells()`、`power_status()` | 容量 `max(1, cap + round(bonus))` | “无电”与“超载”对玩家是两种完全不同的修法 |
| 危机 | 15 | 灾害间隔 / 并发上限 | `get_spawn_interval()` / `get_max_active()` | `max(6/M, 1.5)`，M ∈ [0.25, 5.2]；并发 `clamp(round(E), 1, 10)` | 唯一能提前看出“今晚要爆”的指标 |
| 危机 | 16 | 单洞修补秒 / 超时秒 | `get_repair_seconds()` / `get_breach_seconds()` | 基值 3.0 s；超时 25 s 恒 −1 | 决定“来得及几个” |
| 危机 | 17 | 结构欠支 | `ShipPhysics.support_shortfall_floors` | 第 3 层起 `列数 × 1.0 ≤ 正下层支撑` | 现在只有一个 badge 文本，看不到差多少 |
| 危机 | 18 | 天气卡与剩余效果倒计时 | `WeatherSystem.get_active_card_id()` | 浪 18 s / 雷暴 22 s / 暗礁常驻 | 见 §4.1.5 |
| 经济 | 19 | 废料 / 奉纳玉余额 | `ScrapEconomy.get_scrap()` / `get_spirit_jade()` | 无上限 | — |
| 经济 | 20 | 今晚预期收支（派生行） | HUD 用配置自算：`5 × min(可修数, 5) + 15 + 日结加成`，再 × 产出乘区；玉 = 祈愿 1 + 夜奉纳 | 夜修封顶 25 | 固定 +40/夜 的封顶感目前完全不可见 |
| 经济 | 21 | 产出 / 造价 / 日结加成 | `shared_eval(1.0, &"scrap_gain_mult")`、`quote_build_cost()`、`shared_eval(0.0, &"scrap_daily_bonus")` | 日结无上限且再吃产出倍率 | 帝匣 +15%、小恶魔 −12%、三魔女 +9% 的实际手感 |
| 船员 | 22 | 槽位进度 | `get_unlocked_crew_slots()` / `get_next_slot_threshold()` / `get_total_deck_columns()` | 9 / 15 / 64 / 84 / 102 / 114 列 | §4.6 第 3 条：15→64 列的断崖必须让玩家看见 |
| 船员 | 23 | 每人工作乘区 | `get_stat(&"crew.repair_speed" / bail_speed / reset_seconds / move_speed, 1.0)` | 修速 / 舀水 / 合闸 / 移速四个乘区 | 觉醒、专武、羁绊都写这四键 |
| 船员 | 24 | 羁绊账目 | `CrewSystem.synergies.badges`（`current` / `next` / `members`） | 当前档 / 下一档 / 已有 ÷ 分母 | §3.1 分母 Bug 修好后这里是唯一真相源 |
| 船员 | 25 | 专武 / 觉醒 / 名作 | `count_built_blocks()`、`ArtworkSystem.get_mounted_artwork()` | 专武每船限 1；画框 `max_per_ship 3` | 词条来源归属 |
| 航程 | 26 | 天数 / 航程压力倍率 / 高潮夜 | `voyage.pressure(day)` | 终局夜 ×1.4；高潮夜 ×1.2 | 压力陡增的那一夜要提前预报 |
| 航程 | 27 | 难度系数摘要 | `data/difficulty_config.json` 六键 | 见 §4.1.4 表 | 让“难度只改率、不改量”这件事自解释 |
| 航程 | 28 | AP / 今夜夜长 | `get_day_ap_remaining()` / `get_day_ap_max()`、`GameCycle.get_phase_duration()` | 1~2 AP；夜长 51~72 s | — |

**实现要点（供第 10 棒排期，本次未动）**

- 新增 `scenes/hud_ledger.gd`（`PanelContainer` + `RichTextLabel`，可折叠，默认透明度跟随 HUD），按键或 HUD 按钮开关；刷新走“签名比对”（同 `scenes/hud.gd:368 _quote_signature()` 的做法），只在 `grid_changed / night_started / weather_changed / economy 变更` 时重建，避免每帧字符串拼接。
- 行文本复用 §3.3 字阶（标注级 12/18）与 §3.4 语义上色器（数值正负极性、钳制触顶标金色）。
- **唯一需要的引擎增量**：`ModifierStack.entries_for(stat_key) -> Array[Dictionary]`（只读，列出某键当前全部 `source_id / op / value / priority`）。纯新增函数，默认无人调用时行为逐位不变；四条栈（flood 共享栈 / 泵栈 / 危机栈 / 船员 work 栈）各暴露一次即可覆盖全部 28 行。
- 自检建议：新增 `tests/test_baton10_ledger_selfcheck.tscn`——固定夹具船（美铃练功台 + 帝匣 + 钟柜 + 一幅名作）上逐行断言“账本显示值 == 取数接口返回值”，并断言“来源账目按 `(base + ΣADD)(1 + ΣMULT)` 重算 == `get_stat()`”，OVERRIDE 行断言只显示最高 priority 一条。

### 4.9 附录：逐日明细与逐航程日志

#### T2b 逐日明细（每格 5 种子均值；只统计仍存活的航程）

### A 萌新白板 × easy

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 52 | +25 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 6.0 | 0.00 | 5.6+0.0 | 0.00 | 0.000/0.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 62 | +10 | 2.0 | 4.0/4.0 | 7.0 | 1.0 | 1.0 | 9.4 | 0.00 | 7.8+0.0 | 0.00 | 0.195/0.483 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 63 | +1 | 3.0 | 5.6/6.0 | 10.0 | 1.0 | 1.0 | 10.4 | 0.00 | 7.6+0.0 | 1.20 | 0.622/0.999 | 1.0/0.0/0.0/0.0 | 0.40 | 0.0 |
| 4 | 4 | 63 | -3 | 4.0 | 7.0/7.0 | 12.0 | 1.0 | 1.0 | 8.5 | 0.00 | 7.2+0.0 | 1.00 | 0.412/0.982 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 5 | 3 | 80 | +15 | 5.0 | 7.0/7.0 | 13.0 | 1.0 | 1.0 | 10.0 | 0.00 | 7.0+0.0 | 1.33 | 0.490/1.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 6 | 2 | 118 | +32 | 6.0 | 7.0/7.0 | 13.0 | 1.0 | 1.0 | 10.5 | 0.00 | 8.5+0.0 | 2.00 | 0.668/1.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 7 | 1 | 168 | +40 | 7.0 | 7.0/7.0 | 13.0 | 1.0 | 1.0 | 10.0 | 0.00 | 9.0+0.0 | 0.00 | 0.298/0.298 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 8 | 1 | 214 | +46 | 8.0 | 7.0/7.0 | 13.0 | 1.0 | 1.0 | 10.0 | 0.00 | 9.0+0.0 | 0.00 | 0.120/0.120 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 9 | 1 | 254 | +40 | 10.0 | 6.0/7.0 | 13.0 | 1.0 | 1.0 | 15.0 | 0.00 | 10.0+0.0 | 2.00 | 0.999/0.999 | 1.0/0.0/0.0/0.0 | 1.00 | 0.0 |
| 10 | 1 | 269 | +15 | 11.0 | 7.0/7.0 | 13.0 | 1.0 | 1.0 | 8.0 | 0.00 | 5.0+0.0 | 2.00 | 1.000/1.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |

### A 萌新白板 × normal

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 60 | +40 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 10.0 | 0.00 | 9.0+0.0 | 0.00 | 0.080/0.085 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 62 | +2 | 2.0 | 4.0/4.0 | 6.0 | 1.0 | 1.0 | 13.0 | 0.00 | 11.4+0.0 | 0.40 | 0.310/0.999 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 4 | 52 | -14 | 4.0 | 6.0/6.0 | 10.0 | 1.0 | 1.0 | 11.5 | 0.00 | 8.8+0.0 | 1.25 | 0.734/1.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 4 | 2 | 58 | -2 | 6.0 | 6.5/7.0 | 12.0 | 1.0 | 1.0 | 12.0 | 0.50 | 8.5+0.0 | 1.00 | 0.722/1.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 5 | 1 | 70 | +5 | 7.0 | 7.0/7.0 | 13.0 | 1.0 | 1.0 | 10.0 | 0.00 | 6.0+0.0 | 3.00 | 0.999/0.999 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |

### A 萌新白板 × hard

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 58 | +40 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 13.0 | 0.00 | 13.0+0.0 | 0.00 | 0.104/0.106 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 57 | -1 | 2.0 | 3.8/4.0 | 6.0 | 1.0 | 1.0 | 14.4 | 0.20 | 12.2+0.0 | 0.80 | 0.419/1.000 | 0.8/0.0/0.0/0.2 | 0.00 | 0.0 |
| 3 | 3 | 37 | -26 | 3.0 | 6.0/6.0 | 10.0 | 1.0 | 1.0 | 8.3 | 0.00 | 4.0+0.0 | 1.67 | 1.000/1.000 | 0.7/0.3/0.0/0.0 | 0.00 | 0.0 |

### A 萌新白板 × lunatic

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 41 | +25 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 16.0 | 0.00 | 13.6+0.0 | 1.00 | 1.000/1.000 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |

### B 常规双羁绊 × easy

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 50 | +23 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 6.0 | 0.00 | 5.6+0.0 | 0.00 | 0.000/0.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 54 | +4 | 2.0 | 4.0/4.0 | 7.0 | 1.0 | 1.0 | 9.4 | 0.00 | 8.0+0.0 | 0.00 | 0.103/0.265 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 58 | +4 | 2.0 | 5.0/6.0 | 10.8 | 2.8 | 1.0 | 11.2 | 1.40 | 7.0+0.0 | 0.00 | 0.220/0.477 | 1.0/0.0/0.0/0.0 | 0.20 | 0.0 |
| 4 | 5 | 58 | -0 | 1.4 | 5.8/6.4 | 11.4 | 3.4 | 1.6 | 10.2 | 1.20 | 6.8+2.8 | 0.80 | 0.122/0.175 | 2.0/0.6/0.0/0.0 | 0.00 | 1.8 |
| 5 | 5 | 59 | +1 | 1.0 | 4.8/7.4 | 13.0 | 4.0 | 2.6 | 13.2 | 2.60 | 7.6+3.8 | 0.80 | 0.166/0.249 | 2.0/1.0/0.0/0.0 | 0.40 | 3.2 |
| 6 | 5 | 53 | -6 | 1.6 | 5.2/7.6 | 13.4 | 4.0 | 2.6 | 12.8 | 1.60 | 7.8+3.4 | 0.80 | 0.149/0.305 | 3.2/0.6/0.0/0.0 | 0.60 | 3.2 |
| 7 | 5 | 55 | +2 | 1.4 | 7.2/7.8 | 14.2 | 4.0 | 3.0 | 13.2 | 1.60 | 9.6+5.0 | 0.00 | 0.080/0.228 | 3.4/0.4/0.0/0.0 | 0.00 | 4.0 |
| 8 | 5 | 56 | +1 | 1.8 | 7.6/8.8 | 16.2 | 4.0 | 3.0 | 13.8 | 1.60 | 9.0+6.4 | 0.40 | 0.117/0.310 | 3.4/0.4/0.0/0.0 | 0.40 | 4.0 |
| 9 | 5 | 59 | +3 | 3.0 | 8.0/9.4 | 17.8 | 4.0 | 3.0 | 19.4 | 2.80 | 12.6+6.6 | 0.40 | 0.061/0.136 | 3.6/0.4/0.0/0.0 | 0.00 | 4.0 |
| 10 | 5 | 58 | -1 | 3.2 | 8.0/10.6 | 19.8 | 4.0 | 3.0 | 15.2 | 3.00 | 8.8+7.2 | 0.20 | 0.105/0.250 | 3.6/0.4/0.0/0.0 | 0.20 | 4.0 |
| 11 | 5 | 60 | +2 | 3.2 | 9.8/11.4 | 21.2 | 4.0 | 3.0 | 16.8 | 2.60 | 10.6+7.4 | 0.00 | 0.066/0.117 | 4.0/0.0/0.0/0.0 | 0.00 | 4.0 |
| 12 | 5 | 58 | -2 | 2.8 | 8.8/12.0 | 22.8 | 4.0 | 3.0 | 21.0 | 3.40 | 12.4+7.2 | 0.80 | 0.147/0.352 | 4.0/0.0/0.0/0.0 | 0.40 | 4.0 |
| 13 | 5 | 50 | -8 | 2.6 | 9.4/12.6 | 23.8 | 4.0 | 3.0 | 17.8 | 3.80 | 9.4+6.8 | 0.60 | 0.155/0.263 | 4.0/0.0/0.0/0.0 | 0.20 | 4.0 |
| 14 | 5 | 57 | +6 | 2.8 | 9.8/13.0 | 24.6 | 4.0 | 3.0 | 16.4 | 3.40 | 8.6+6.8 | 2.20 | 0.239/0.377 | 4.0/0.0/0.0/0.0 | 0.60 | 4.0 |
| 15 | 5 | 59 | +2 | 3.0 | 10.4/13.8 | 26.2 | 4.0 | 3.0 | 18.6 | 3.60 | 11.0+9.0 | 1.20 | 0.191/0.429 | 4.0/0.0/0.0/0.0 | 0.40 | 4.0 |

### B 常规双羁绊 × normal

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 58 | +38 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 10.0 | 0.00 | 9.0+0.0 | 0.00 | 0.077/0.077 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 59 | +1 | 2.0 | 4.0/4.0 | 6.0 | 1.0 | 1.0 | 13.0 | 0.00 | 11.8+0.0 | 0.00 | 0.246/0.625 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 61 | +2 | 3.2 | 4.8/6.0 | 10.0 | 2.0 | 1.0 | 15.0 | 1.20 | 11.0+0.0 | 0.80 | 0.509/0.927 | 1.0/0.0/0.0/0.0 | 0.40 | 0.0 |
| 4 | 5 | 58 | -3 | 1.4 | 3.6/6.2 | 10.8 | 2.8 | 1.6 | 16.0 | 2.40 | 11.0+2.8 | 1.40 | 0.287/0.421 | 1.8/0.0/0.0/0.0 | 0.60 | 1.8 |
| 5 | 5 | 48 | -10 | 1.4 | 1.8/6.4 | 11.6 | 3.4 | 2.2 | 18.8 | 3.60 | 12.6+4.4 | 1.40 | 0.305/0.878 | 1.8/0.8/0.0/0.0 | 0.40 | 2.6 |
| 6 | 3 | 54 | -1 | 3.0 | 3.3/6.3 | 11.7 | 3.3 | 2.7 | 20.0 | 3.00 | 14.3+6.7 | 1.00 | 0.115/0.165 | 2.3/0.7/0.0/0.0 | 0.67 | 3.3 |
| 7 | 3 | 54 | -0 | 2.3 | 2.7/6.7 | 12.0 | 3.7 | 3.0 | 22.3 | 4.00 | 15.3+7.0 | 0.00 | 0.178/0.368 | 2.7/0.7/0.0/0.0 | 0.67 | 4.0 |
| 8 | 3 | 52 | -2 | 2.0 | 2.0/7.0 | 12.3 | 3.7 | 3.0 | 23.0 | 4.00 | 16.3+11.3 | 1.00 | 0.259/0.420 | 2.7/1.0/0.0/0.0 | 0.67 | 4.0 |
| 9 | 2 | 56 | -2 | 2.5 | 4.0/7.0 | 12.5 | 3.5 | 3.0 | 29.5 | 4.00 | 22.0+10.0 | 0.00 | 0.162/0.220 | 3.0/0.5/0.0/0.0 | 0.00 | 4.0 |
| 10 | 2 | 54 | -2 | 2.5 | 1.0/7.5 | 14.0 | 4.0 | 3.0 | 23.5 | 6.00 | 13.0+5.0 | 0.50 | 0.214/0.240 | 2.0/1.5/0.0/0.0 | 1.00 | 4.0 |
| 11 | 1 | 52 | -14 | 3.0 | 2.0/7.0 | 13.0 | 4.0 | 3.0 | 30.0 | 5.00 | 22.0+11.0 | 0.00 | 0.136/0.136 | 4.0/0.0/0.0/0.0 | 0.00 | 4.0 |
| 12 | 1 | 49 | -3 | 5.0 | 3.0/7.0 | 13.0 | 4.0 | 3.0 | 30.0 | 3.00 | 24.0+18.0 | 3.00 | 0.361/0.361 | 4.0/0.0/0.0/0.0 | 1.00 | 4.0 |
| 13 | 1 | 49 | +0 | 4.0 | 4.0/7.0 | 13.0 | 4.0 | 3.0 | 31.0 | 4.00 | 23.0+14.0 | 0.00 | 0.165/0.165 | 4.0/0.0/0.0/0.0 | 0.00 | 4.0 |
| 14 | 1 | 44 | -5 | 2.0 | 0.0/7.0 | 13.0 | 4.0 | 3.0 | 29.0 | 6.00 | 18.0+15.0 | 3.00 | 0.195/0.195 | 2.0/2.0/0.0/0.0 | 1.00 | 4.0 |

### B 常规双羁绊 × hard

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 56 | +38 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 13.0 | 0.00 | 13.0+0.0 | 0.00 | 0.096/0.097 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 51 | -5 | 2.0 | 3.4/4.0 | 6.0 | 1.0 | 1.0 | 15.0 | 0.60 | 12.8+0.0 | 0.60 | 0.419/1.000 | 0.6/0.2/0.0/0.2 | 0.00 | 0.0 |
| 3 | 3 | 49 | -8 | 2.7 | 4.7/6.0 | 10.0 | 2.0 | 1.0 | 16.3 | 1.67 | 11.0+0.0 | 1.00 | 0.674/0.927 | 0.7/0.3/0.0/0.0 | 0.00 | 0.0 |
| 4 | 1 | 56 | -3 | 1.0 | 1.0/6.0 | 11.0 | 3.0 | 2.0 | 20.0 | 4.00 | 13.0+3.0 | 0.00 | 0.115/0.115 | 2.0/0.0/0.0/0.0 | 1.00 | 3.0 |
| 5 | 1 | 36 | -20 | 2.0 | 0.0/6.0 | 11.0 | 3.0 | 2.0 | 23.0 | 3.00 | 17.0+7.0 | 3.00 | 0.148/0.148 | 2.0/1.0/0.0/0.0 | 1.00 | 3.0 |

### B 常规双羁绊 × lunatic

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 39 | +23 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 16.4 | 0.00 | 14.2+0.0 | 1.00 | 1.000/1.000 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |

### C 满血专武成型 × easy

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 50 | +23 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 6.0 | 0.00 | 5.6+0.0 | 0.00 | 0.000/0.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 54 | +4 | 0.0 | 4.0/4.0 | 6.0 | 1.0 | 1.0 | 9.4 | 0.00 | 8.0+0.0 | 0.00 | 0.107/0.267 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 56 | +2 | 1.0 | 5.0/5.0 | 9.0 | 1.0 | 1.0 | 10.6 | 0.00 | 9.6+0.0 | 0.00 | 0.242/0.441 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 4 | 5 | 62 | +6 | 2.0 | 6.0/6.0 | 11.0 | 1.0 | 1.0 | 9.0 | 0.00 | 8.4+0.0 | 0.80 | 0.176/0.516 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 5 | 5 | 49 | -13 | 0.2 | 7.0/7.0 | 12.0 | 2.0 | 3.0 | 13.4 | 0.00 | 13.4+11.4 | 0.80 | 0.109/0.212 | 1.0/0.0/0.0/0.0 | 0.00 | 1.0 |
| 6 | 5 | 51 | +2 | 0.0 | 7.6/7.6 | 13.4 | 2.0 | 4.2 | 14.4 | 0.00 | 14.2+12.0 | 0.80 | 0.082/0.204 | 1.4/0.0/0.0/0.0 | 0.00 | 3.2 |
| 7 | 5 | 52 | +1 | 0.2 | 7.8/8.4 | 15.8 | 3.8 | 5.0 | 16.2 | 1.80 | 11.6+8.4 | 0.00 | 0.061/0.168 | 1.4/0.0/0.0/0.0 | 0.00 | 3.2 |
| 8 | 5 | 53 | +1 | 0.4 | 8.4/8.8 | 16.2 | 4.2 | 5.8 | 16.2 | 1.20 | 13.0+9.0 | 0.40 | 0.069/0.193 | 2.2/0.8/0.0/0.0 | 0.20 | 4.8 |
| 9 | 5 | 52 | -1 | 1.4 | 7.6/9.6 | 18.0 | 5.0 | 6.8 | 22.0 | 2.80 | 15.8+11.6 | 0.00 | 0.099/0.187 | 2.4/1.0/0.0/0.0 | 0.40 | 6.4 |
| 10 | 5 | 50 | -2 | 1.8 | 7.4/10.0 | 18.6 | 5.0 | 7.4 | 16.0 | 3.20 | 9.2+6.4 | 0.00 | 0.107/0.141 | 2.6/1.8/0.0/0.0 | 0.60 | 7.0 |
| 11 | 5 | 51 | +1 | 1.8 | 8.4/10.4 | 19.4 | 5.0 | 7.8 | 16.8 | 3.40 | 10.8+7.8 | 0.00 | 0.124/0.204 | 2.8/1.6/0.0/0.0 | 0.40 | 7.0 |
| 12 | 5 | 57 | +6 | 2.0 | 8.0/11.2 | 21.0 | 5.0 | 7.8 | 21.4 | 4.40 | 12.0+10.0 | 0.60 | 0.160/0.221 | 3.0/1.6/0.0/0.0 | 0.80 | 7.0 |
| 13 | 5 | 53 | -4 | 1.4 | 8.2/12.0 | 22.4 | 5.0 | 8.0 | 17.0 | 5.20 | 6.6+5.2 | 0.00 | 0.196/0.235 | 3.0/1.6/0.0/0.0 | 0.80 | 7.0 |
| 14 | 5 | 48 | -5 | 2.0 | 8.0/12.6 | 23.6 | 5.0 | 8.0 | 16.2 | 4.80 | 6.0+4.8 | 1.00 | 0.218/0.267 | 3.0/1.6/0.0/0.0 | 0.80 | 7.0 |
| 15 | 5 | 44 | -4 | 2.6 | 8.6/12.8 | 24.2 | 5.0 | 8.0 | 18.4 | 4.20 | 9.6+7.6 | 0.80 | 0.215/0.334 | 3.8/0.8/0.0/0.0 | 0.80 | 7.0 |

### C 满血专武成型 × normal

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 43 | +23 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 10.0 | 0.00 | 9.0+0.0 | 0.00 | 0.012/0.012 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 47 | +4 | 0.0 | 4.0/4.0 | 6.0 | 1.0 | 1.0 | 13.4 | 0.00 | 12.2+0.0 | 0.00 | 0.176/0.439 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 46 | -1 | 2.2 | 4.4/5.0 | 9.0 | 1.0 | 1.0 | 14.8 | 0.20 | 12.6+0.0 | 1.20 | 0.569/0.999 | 1.0/0.0/0.0/0.0 | 0.40 | 0.0 |
| 4 | 4 | 42 | -7 | 3.0 | 6.2/6.5 | 11.5 | 1.5 | 1.0 | 13.5 | 0.00 | 11.0+0.0 | 1.00 | 0.473/1.000 | 1.0/0.0/0.0/0.0 | 0.25 | 0.0 |
| 5 | 3 | 53 | +8 | 1.0 | 7.0/7.0 | 12.3 | 2.0 | 3.0 | 22.7 | 0.00 | 21.7+15.7 | 1.00 | 0.163/0.244 | 1.3/0.0/0.0/0.0 | 0.00 | 1.0 |
| 6 | 3 | 49 | -4 | 1.7 | 6.3/7.3 | 13.7 | 2.3 | 4.7 | 22.3 | 0.67 | 21.0+15.7 | 2.00 | 0.057/0.144 | 1.7/0.0/0.0/0.0 | 0.33 | 2.7 |
| 7 | 3 | 50 | +1 | 2.3 | 8.0/8.0 | 15.0 | 3.0 | 5.0 | 26.0 | 1.33 | 22.7+18.7 | 0.00 | 0.077/0.159 | 2.0/0.0/0.0/0.0 | 0.00 | 2.7 |
| 8 | 3 | 54 | +4 | 2.0 | 4.3/9.3 | 17.0 | 4.7 | 6.0 | 26.7 | 4.33 | 18.0+14.3 | 0.00 | 0.123/0.181 | 2.3/0.0/0.3/0.0 | 1.00 | 5.3 |
| 9 | 3 | 37 | -17 | 3.0 | 1.7/9.3 | 17.3 | 5.0 | 6.3 | 33.7 | 4.67 | 25.3+18.0 | 0.00 | 0.094/0.117 | 3.0/1.0/0.3/0.0 | 0.67 | 5.7 |
| 10 | 1 | 61 | +10 | 3.0 | 7.0/9.0 | 17.0 | 5.0 | 7.0 | 27.0 | 5.00 | 19.0+18.0 | 0.00 | 0.091/0.091 | 3.0/2.0/0.0/0.0 | 0.00 | 7.0 |
| 11 | 1 | 62 | +1 | 3.0 | 5.0/10.0 | 19.0 | 5.0 | 7.0 | 26.0 | 6.00 | 16.0+12.0 | 0.00 | 0.126/0.126 | 3.0/2.0/0.0/0.0 | 1.00 | 7.0 |
| 12 | 1 | 54 | -8 | 4.0 | 5.0/11.0 | 20.0 | 5.0 | 7.0 | 35.0 | 7.00 | 23.0+21.0 | 0.00 | 0.160/0.160 | 3.0/2.0/0.0/0.0 | 1.00 | 7.0 |
| 13 | 1 | 48 | -6 | 3.0 | 6.0/11.0 | 20.0 | 5.0 | 8.0 | 34.0 | 6.00 | 24.0+21.0 | 0.00 | 0.218/0.218 | 3.0/2.0/0.0/0.0 | 1.00 | 7.0 |
| 14 | 1 | 45 | -3 | 1.0 | 6.0/11.0 | 20.0 | 5.0 | 8.0 | 24.0 | 8.00 | 10.0+10.0 | 1.00 | 0.165/0.165 | 3.0/2.0/0.0/0.0 | 0.00 | 7.0 |
| 15 | 1 | 44 | -1 | 3.0 | 7.0/11.0 | 20.0 | 5.0 | 8.0 | 31.0 | 6.00 | 20.0+18.0 | 0.00 | 0.163/0.163 | 3.0/2.0/0.0/0.0 | 0.00 | 7.0 |

### C 满血专武成型 × hard

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 41 | +23 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 13.0 | 0.00 | 13.0+0.0 | 0.00 | 0.032/0.032 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 45 | +4 | 0.0 | 4.0/4.0 | 6.0 | 1.0 | 1.0 | 17.4 | 0.00 | 16.0+0.0 | 0.00 | 0.133/0.517 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 44 | -1 | 4.2 | 5.0/5.0 | 9.0 | 1.0 | 1.0 | 15.4 | 0.00 | 13.6+0.0 | 0.40 | 0.228/0.999 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 4 | 4 | 40 | -7 | 5.0 | 6.2/7.0 | 12.0 | 2.0 | 1.0 | 14.5 | 0.50 | 11.5+0.0 | 1.25 | 0.294/0.954 | 1.0/0.0/0.0/0.0 | 0.25 | 0.0 |
| 5 | 3 | 52 | +8 | 3.0 | 6.7/7.0 | 13.0 | 2.0 | 3.0 | 25.3 | 0.00 | 23.0+16.0 | 2.00 | 0.209/0.442 | 1.0/0.0/0.0/0.0 | 0.33 | 1.0 |
| 6 | 3 | 51 | -1 | 3.7 | 7.0/8.0 | 14.7 | 2.7 | 5.0 | 31.0 | 1.00 | 28.0+21.7 | 2.00 | 0.099/0.163 | 1.3/0.0/0.0/0.0 | 0.33 | 2.7 |
| 7 | 3 | 54 | +4 | 3.7 | 4.0/9.0 | 16.3 | 4.3 | 5.3 | 35.0 | 4.67 | 26.7+20.0 | 0.00 | 0.151/0.279 | 2.0/0.0/0.0/0.0 | 0.67 | 2.7 |
| 8 | 3 | 44 | -11 | 3.3 | 1.0/9.3 | 17.0 | 4.7 | 5.7 | 33.7 | 5.33 | 24.3+20.0 | 0.00 | 0.148/0.205 | 2.0/1.3/0.3/0.0 | 0.67 | 3.7 |
| 9 | 2 | 38 | -12 | 5.5 | 1.5/9.5 | 17.0 | 4.5 | 5.5 | 33.5 | 3.50 | 27.0+19.0 | 0.00 | 0.085/0.118 | 3.0/0.5/0.5/0.0 | 0.50 | 3.5 |
| 10 | 1 | 45 | +4 | 8.0 | 6.0/9.0 | 16.0 | 4.0 | 5.0 | 38.0 | 3.00 | 32.0+27.0 | 0.00 | 0.088/0.088 | 2.0/1.0/1.0/0.0 | 0.00 | 2.0 |
| 11 | 1 | 53 | +8 | 6.0 | 4.0/9.0 | 16.0 | 4.0 | 7.0 | 44.0 | 4.00 | 37.0+33.0 | 0.00 | 0.232/0.232 | 2.0/1.0/1.0/0.0 | 1.00 | 7.0 |
| 12 | 1 | 61 | +8 | 7.0 | 4.0/9.0 | 16.0 | 4.0 | 8.0 | 43.0 | 4.00 | 37.0+36.0 | 2.00 | 0.254/0.254 | 2.0/1.0/1.0/0.0 | 1.00 | 7.0 |
| 13 | 1 | 61 | +0 | 7.0 | 5.0/9.0 | 16.0 | 4.0 | 8.0 | 49.0 | 3.00 | 43.0+41.0 | 0.00 | 0.344/0.344 | 2.0/1.0/1.0/0.0 | 1.00 | 7.0 |
| 14 | 1 | 53 | -8 | 5.0 | 1.0/9.0 | 17.0 | 5.0 | 8.0 | 38.0 | 7.00 | 28.0+26.0 | 1.00 | 0.149/0.149 | 2.0/1.0/1.0/0.0 | 1.00 | 7.0 |
| 15 | 1 | 29 | -24 | 5.0 | 0.0/9.0 | 17.0 | 5.0 | 8.0 | 43.0 | 5.00 | 33.0+24.0 | 0.00 | 0.142/0.142 | 2.0/2.0/1.0/0.0 | 1.00 | 7.0 |

### C 满血专武成型 × lunatic

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 41 | +25 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 18.0 | 0.00 | 18.0+0.0 | 0.00 | 0.051/0.052 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 39 | -2 | 0.0 | 4.0/4.0 | 6.0 | 1.0 | 1.0 | 18.2 | 0.00 | 16.0+0.0 | 0.80 | 0.420/1.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 3 | 37 | -8 | 1.7 | 4.3/5.0 | 9.0 | 1.0 | 1.0 | 14.0 | 0.33 | 10.3+0.0 | 2.00 | 1.000/1.000 | 1.0/0.0/0.0/0.0 | 0.33 | 0.0 |
| 4 | 1 | 42 | -5 | 3.0 | 6.0/6.0 | 11.0 | 1.0 | 1.0 | 7.0 | 0.00 | 5.0+0.0 | 2.00 | 0.999/0.999 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |

### D 极限闪避 / 叠加压测 × easy

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 50 | +23 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 6.0 | 0.00 | 5.6+0.0 | 0.00 | 0.000/0.000 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 54 | +4 | 2.0 | 4.0/4.0 | 7.0 | 1.0 | 1.0 | 9.4 | 0.00 | 8.0+0.0 | 0.00 | 0.103/0.265 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 66 | +12 | 2.0 | 5.8/6.0 | 10.0 | 1.0 | 1.0 | 11.0 | 0.00 | 8.2+0.0 | 1.00 | 0.473/0.815 | 1.0/0.0/0.0/0.0 | 0.20 | 0.0 |
| 4 | 5 | 52 | -14 | 1.2 | 7.0/7.0 | 12.6 | 2.6 | 1.8 | 10.8 | 0.60 | 8.4+3.2 | 1.00 | 0.243/0.550 | 1.0/0.0/0.0/0.0 | 0.00 | 0.8 |
| 5 | 5 | 58 | +7 | 1.0 | 7.0/7.6 | 13.6 | 3.6 | 2.8 | 14.0 | 1.00 | 11.0+8.6 | 0.80 | 0.153/0.204 | 1.8/0.0/0.2/0.0 | 0.20 | 1.8 |
| 6 | 5 | 57 | -2 | 1.0 | 7.6/8.2 | 14.8 | 4.6 | 3.8 | 14.0 | 1.00 | 11.4+10.2 | 0.80 | 0.094/0.188 | 1.8/0.6/0.2/0.0 | 0.20 | 2.8 |
| 7 | 5 | 56 | -1 | 1.0 | 7.2/8.8 | 16.0 | 4.8 | 4.8 | 15.6 | 2.20 | 10.6+9.4 | 0.00 | 0.085/0.214 | 2.0/0.8/0.2/0.0 | 0.20 | 3.8 |
| 8 | 5 | 56 | +0 | 1.2 | 6.0/9.0 | 16.4 | 5.0 | 5.0 | 15.8 | 2.80 | 10.0+7.4 | 0.40 | 0.088/0.211 | 3.4/0.4/0.0/0.0 | 0.40 | 4.0 |
| 9 | 5 | 55 | -1 | 2.8 | 5.6/9.2 | 17.0 | 5.0 | 5.0 | 22.2 | 2.80 | 16.0+14.0 | 0.40 | 0.077/0.142 | 4.2/0.2/0.0/0.0 | 0.20 | 4.0 |
| 10 | 5 | 53 | -3 | 2.2 | 8.6/9.6 | 17.6 | 5.0 | 5.6 | 16.0 | 1.80 | 11.4+9.8 | 0.00 | 0.024/0.057 | 4.2/0.2/0.0/0.0 | 0.00 | 5.2 |
| 11 | 5 | 58 | +6 | 1.8 | 10.0/10.0 | 18.8 | 5.0 | 6.0 | 17.2 | 0.40 | 15.0+13.6 | 0.00 | 0.033/0.102 | 4.2/0.2/0.0/0.0 | 0.00 | 6.0 |
| 12 | 5 | 66 | +7 | 1.6 | 10.6/11.2 | 20.8 | 5.0 | 6.0 | 22.4 | 1.60 | 17.0+14.6 | 1.00 | 0.076/0.188 | 4.2/0.2/0.0/0.0 | 0.20 | 6.0 |
| 13 | 5 | 62 | -4 | 2.2 | 11.6/12.2 | 23.0 | 5.0 | 6.0 | 19.4 | 1.20 | 16.4+15.6 | 0.40 | 0.056/0.095 | 4.4/0.2/0.0/0.0 | 0.00 | 6.0 |
| 14 | 5 | 65 | +3 | 2.4 | 12.4/13.4 | 25.4 | 5.0 | 6.0 | 17.0 | 1.80 | 13.0+12.8 | 1.80 | 0.064/0.255 | 4.6/0.2/0.0/0.0 | 0.20 | 6.0 |
| 15 | 5 | 62 | -3 | 2.4 | 13.4/14.8 | 28.0 | 5.0 | 6.0 | 20.0 | 2.20 | 15.6+13.6 | 1.00 | 0.073/0.260 | 4.6/0.2/0.0/0.0 | 0.20 | 6.0 |

### D 极限闪避 / 叠加压测 × normal

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 58 | +38 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 10.0 | 0.00 | 9.0+0.0 | 0.00 | 0.077/0.077 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 59 | +1 | 2.0 | 4.0/4.0 | 6.0 | 1.0 | 1.0 | 13.0 | 0.00 | 11.8+0.0 | 0.00 | 0.246/0.625 | 1.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 3 | 5 | 50 | -9 | 2.8 | 6.0/6.0 | 10.0 | 1.0 | 1.0 | 11.2 | 0.00 | 8.2+0.0 | 0.60 | 0.646/1.000 | 0.4/0.6/0.0/0.0 | 0.00 | 0.0 |
| 4 | 2 | 61 | +2 | 2.0 | 6.0/6.0 | 11.0 | 1.0 | 2.0 | 19.0 | 0.00 | 18.0+10.5 | 0.00 | 0.254/0.503 | 1.0/0.0/0.0/0.0 | 0.00 | 1.0 |
| 5 | 2 | 52 | -8 | 1.0 | 5.5/7.5 | 13.5 | 3.5 | 3.0 | 22.0 | 2.00 | 17.5+15.0 | 1.50 | 0.170/0.198 | 1.0/0.0/0.0/0.0 | 0.50 | 2.0 |
| 6 | 2 | 48 | -4 | 3.0 | 4.5/7.5 | 13.5 | 3.5 | 3.0 | 20.0 | 2.00 | 17.0+13.5 | 1.50 | 0.090/0.154 | 2.5/0.5/0.0/0.0 | 0.50 | 2.0 |
| 7 | 2 | 52 | +4 | 2.0 | 2.5/8.0 | 14.0 | 4.0 | 3.5 | 22.0 | 3.50 | 15.5+15.0 | 0.00 | 0.069/0.071 | 2.5/0.5/0.0/0.0 | 1.00 | 2.5 |
| 8 | 2 | 48 | -4 | 2.5 | 5.0/8.0 | 14.0 | 4.0 | 4.0 | 23.0 | 2.00 | 19.0+17.0 | 0.00 | 0.061/0.065 | 2.5/1.0/0.0/0.0 | 0.00 | 3.0 |
| 9 | 2 | 52 | +4 | 2.5 | 3.5/8.0 | 14.5 | 4.5 | 5.0 | 34.5 | 4.50 | 27.0+22.0 | 1.50 | 0.092/0.128 | 2.5/1.0/0.0/0.0 | 0.50 | 4.0 |
| 10 | 2 | 44 | -8 | 2.0 | 3.0/8.0 | 15.0 | 5.0 | 5.5 | 27.0 | 4.50 | 19.5+17.5 | 0.00 | 0.085/0.101 | 2.5/1.5/0.0/0.0 | 0.00 | 5.0 |
| 11 | 1 | 63 | +7 | 2.0 | 6.0/8.0 | 15.0 | 5.0 | 6.0 | 27.0 | 3.00 | 20.0+18.0 | 0.00 | 0.057/0.057 | 2.0/2.0/0.0/0.0 | 0.00 | 6.0 |
| 12 | 1 | 54 | -9 | 3.0 | 3.0/9.0 | 17.0 | 5.0 | 6.0 | 31.0 | 6.00 | 19.0+16.0 | 3.00 | 0.188/0.188 | 2.0/2.0/0.0/0.0 | 1.00 | 6.0 |
| 13 | 1 | 48 | -6 | 3.0 | 3.0/9.0 | 17.0 | 5.0 | 6.0 | 29.0 | 6.00 | 18.0+16.0 | 0.00 | 0.153/0.153 | 2.0/2.0/0.0/0.0 | 1.00 | 6.0 |
| 14 | 1 | 53 | +5 | 3.0 | 2.0/9.0 | 17.0 | 5.0 | 6.0 | 29.0 | 6.00 | 18.0+14.0 | 2.00 | 0.173/0.173 | 2.0/2.0/0.0/0.0 | 1.00 | 6.0 |
| 15 | 1 | 31 | -22 | 3.0 | 0.0/9.0 | 17.0 | 5.0 | 6.0 | 31.0 | 7.00 | 20.0+17.0 | 3.00 | 0.226/0.226 | 0.0/4.0/0.0/0.0 | 1.00 | 6.0 |

### D 极限闪避 / 叠加压测 × hard

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 56 | +38 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 13.0 | 0.00 | 13.0+0.0 | 0.00 | 0.096/0.097 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |
| 2 | 5 | 51 | -5 | 2.0 | 3.4/4.0 | 6.0 | 1.0 | 1.0 | 15.0 | 0.60 | 12.8+0.0 | 0.60 | 0.419/1.000 | 0.6/0.2/0.0/0.2 | 0.00 | 0.0 |
| 3 | 3 | 42 | -15 | 2.0 | 5.0/6.0 | 10.0 | 1.0 | 1.0 | 11.0 | 1.00 | 6.7+0.0 | 1.67 | 1.000/1.000 | 0.0/0.3/0.0/0.7 | 0.00 | 0.0 |

### D 极限闪避 / 叠加压测 × lunatic

| 日 | n | 废料(日末) | 日净废料 | 奉纳玉(日末) | 船体/上限 | 列数 | 舱数 | 船员 | 夜间灾害 | 破洞 | 修补(船长+同伴) | 跳闸 | 峰值水占比 均值/最大 | 泵: OK/无电/超载/跳闸 | 黎明损伤 | 羁绊数 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 5 | 39 | +23 | 1.0 | 3.0/3.0 | 4.0 | 1.0 | 1.0 | 16.4 | 0.00 | 14.2+0.0 | 1.00 | 1.000/1.000 | 0.0/0.0/0.0/0.0 | 0.00 | 0.0 |

#### T8 逐航程日志（主矩阵 80 段）

| 流派 | 难度 | 种子 | 存活夜数 | 结局 | 船长修补/夜(均) | 终局日 | 终局列数/层数/舱 | 船员 | 专武 | 终局羁绊 | 墙钟 s | 退出码 | SCRIPT ERROR |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A | easy | 0 | 9 | game_over / capsized | 7.4 | 10 | 13/1/1 | 1 | 0 |  | 207 | 0 | 0 |
| A | easy | 1 | 3 | game_over / capsized | 7.2 | 4 | 12/1/1 | 1 | 0 |  | 55 | 0 | 0 |
| A | easy | 2 | 2 | game_over / capsized | 6.3 | 3 | 10/1/1 | 1 | 0 |  | 32 | 0 | 0 |
| A | easy | 3 | 4 | game_over / capsized | 7.0 | 5 | 13/1/1 | 1 | 0 |  | 79 | 0 | 0 |
| A | easy | 4 | 5 | game_over / capsized | 8.0 | 6 | 13/1/1 | 1 | 0 |  | 116 | 0 | 0 |
| A | normal | 0 | 4 | game_over / capsized | 9.8 | 5 | 13/1/1 | 1 | 0 |  | 99 | 0 | 0 |
| A | normal | 1 | 3 | game_over / capsized | 10.0 | 4 | 12/1/1 | 1 | 0 |  | 67 | 0 | 0 |
| A | normal | 2 | 2 | game_over / capsized | 8.3 | 3 | 10/1/1 | 1 | 0 |  | 36 | 0 | 0 |
| A | normal | 3 | 2 | game_over / capsized | 8.3 | 3 | 10/1/1 | 1 | 0 |  | 36 | 0 | 0 |
| A | normal | 4 | 1 | game_over / capsized | 10.5 | 2 | 6/1/1 | 1 | 0 |  | 25 | 0 | 0 |
| A | hard | 0 | 2 | game_over / capsized | 10.3 | 3 | 10/1/1 | 1 | 0 |  | 39 | 0 | 0 |
| A | hard | 1 | 1 | game_over / capsized | 10.5 | 2 | 6/1/1 | 1 | 0 |  | 24 | 0 | 0 |
| A | hard | 2 | 2 | game_over / capsized | 10.3 | 3 | 10/1/1 | 1 | 0 |  | 38 | 0 | 0 |
| A | hard | 3 | 2 | game_over / capsized | 10.7 | 3 | 10/1/1 | 1 | 0 |  | 37 | 0 | 0 |
| A | hard | 4 | 1 | game_over / capsized | 11.5 | 2 | 6/1/1 | 1 | 0 |  | 26 | 0 | 0 |
| A | lunatic | 0 | 0 | game_over / capsized | 14.0 | 1 | 4/1/1 | 1 | 0 |  | 9 | 0 | 0 |
| A | lunatic | 1 | 0 | game_over / capsized | 14.0 | 1 | 4/1/1 | 1 | 0 |  | 8 | 0 | 0 |
| A | lunatic | 2 | 0 | game_over / capsized | 13.0 | 1 | 4/1/1 | 1 | 0 |  | 9 | 0 | 0 |
| A | lunatic | 3 | 0 | game_over / capsized | 14.0 | 1 | 4/1/1 | 1 | 0 |  | 10 | 0 | 0 |
| A | lunatic | 4 | 0 | game_over / capsized | 13.0 | 1 | 4/1/1 | 1 | 0 |  | 9 | 0 | 0 |
| B | easy | 0 | 15 | running / - | 6.7 | 15 | 21/4/4 | 3 | 22 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 338 | 0 | 0 |
| B | easy | 1 | 15 | running / - | 11.5 | 15 | 37/4/4 | 3 | 25 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 226 | 0 | 0 |
| B | easy | 2 | 15 | running / - | 10.2 | 15 | 30/4/4 | 3 | 26 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 229 | 0 | 0 |
| B | easy | 3 | 15 | running / - | 8.7 | 15 | 20/4/4 | 3 | 34 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 312 | 0 | 0 |
| B | easy | 4 | 15 | running / - | 7.8 | 15 | 23/4/4 | 3 | 27 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 256 | 0 | 0 |
| B | normal | 0 | 4 | game_over / hull_destroyed | 9.8 | 5 | 12/4/4 | 2 | 10 | pair_reimari, tag_playable_cast, tag_scarlet_mist | 41 | 0 | 0 |
| B | normal | 1 | 4 | game_over / capsized | 11.0 | 5 | 11/3/3 | 1 | 10 |  | 22 | 0 | 0 |
| B | normal | 2 | 7 | game_over / hull_destroyed | 11.9 | 8 | 12/4/4 | 3 | 12 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 88 | 0 | 0 |
| B | normal | 3 | 13 | game_over / hull_destroyed | 17.7 | 14 | 13/4/4 | 3 | 18 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 208 | 0 | 0 |
| B | normal | 4 | 9 | game_over / hull_destroyed | 12.5 | 10 | 15/4/4 | 3 | 16 | pair_reimari, tag_playable_cast, tag_scarlet_mist, tag_shrine_miko | 202 | 0 | 0 |
| B | hard | 0 | 4 | game_over / hull_destroyed | 14.2 | 5 | 11/3/3 | 2 | 9 | pair_reimari, tag_playable_cast, tag_scarlet_mist | 33 | 0 | 0 |
| B | hard | 1 | 1 | game_over / capsized | 12.0 | 2 | 6/1/1 | 1 | 3 |  | 4 | 0 | 0 |
| B | hard | 2 | 2 | game_over / capsized | 12.3 | 3 | 10/2/2 | 1 | 7 |  | 8 | 0 | 0 |
| B | hard | 3 | 2 | game_over / capsized | 12.3 | 3 | 10/2/2 | 1 | 7 |  | 8 | 0 | 0 |
| B | hard | 4 | 1 | game_over / capsized | 11.5 | 2 | 6/1/1 | 1 | 3 |  | 4 | 0 | 0 |
| B | lunatic | 0 | 0 | game_over / capsized | 15.0 | 1 | 4/1/1 | 1 | 1 |  | 1 | 0 | 0 |
| B | lunatic | 1 | 0 | game_over / capsized | 15.0 | 1 | 4/1/1 | 1 | 1 |  | 1 | 0 | 0 |
| B | lunatic | 2 | 0 | game_over / capsized | 14.0 | 1 | 4/1/1 | 1 | 1 |  | 1 | 0 | 0 |
| B | lunatic | 3 | 0 | game_over / capsized | 13.0 | 1 | 4/1/1 | 1 | 1 |  | 1 | 0 | 0 |
| B | lunatic | 4 | 0 | game_over / capsized | 14.0 | 1 | 4/1/1 | 1 | 1 |  | 2 | 0 | 0 |
| C | easy | 0 | 15 | running / - | 8.7 | 15 | 22/4/5 | 8 | 23 | pair_meisaku, pair_patchyalice, tag_playable_cast, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 820 | 0 | 0 |
| C | easy | 1 | 15 | running / - | 11.5 | 15 | 21/4/5 | 8 | 24 | pair_meisaku, pair_patchyalice, tag_playable_cast, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 781 | 0 | 0 |
| C | easy | 2 | 15 | running / - | 9.6 | 15 | 25/4/5 | 8 | 27 | pair_meisaku, pair_patchyalice, tag_playable_cast, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 798 | 0 | 0 |
| C | easy | 3 | 15 | running / - | 10.6 | 15 | 29/4/5 | 8 | 31 | pair_meisaku, pair_patchyalice, tag_playable_cast, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 1030 | 0 | 0 |
| C | easy | 4 | 15 | running / - | 10.9 | 15 | 24/4/5 | 8 | 27 | pair_meisaku, pair_patchyalice, tag_playable_cast, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 733 | 0 | 0 |
| C | normal | 0 | 8 | game_over / hull_destroyed | 15.0 | 9 | 18/4/5 | 6 | 15 | pair_patchyalice, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 211 | 0 | 0 |
| C | normal | 1 | 15 | running / - | 18.2 | 15 | 20/4/5 | 8 | 24 | pair_meisaku, pair_patchyalice, tag_playable_cast, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 770 | 0 | 0 |
| C | normal | 2 | 3 | game_over / capsized | 9.8 | 4 | 11/1/1 | 1 | 9 |  | 14 | 0 | 0 |
| C | normal | 3 | 8 | game_over / hull_destroyed | 18.8 | 9 | 17/4/5 | 6 | 20 | pair_patchyalice, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 148 | 0 | 0 |
| C | normal | 4 | 2 | game_over / capsized | 11.7 | 3 | 9/1/1 | 1 | 7 |  | 10 | 0 | 0 |
| C | hard | 0 | 8 | game_over / hull_destroyed | 18.1 | 9 | 18/4/5 | 6 | 15 | pair_patchyalice, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 171 | 0 | 0 |
| C | hard | 1 | 3 | game_over / capsized | 14.8 | 4 | 12/1/2 | 1 | 10 |  | 15 | 0 | 0 |
| C | hard | 2 | 7 | game_over / hull_destroyed | 17.8 | 8 | 17/4/5 | 6 | 15 | pair_meisaku, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 144 | 0 | 0 |
| C | hard | 3 | 14 | game_over / hull_destroyed | 28.1 | 15 | 17/4/5 | 8 | 18 | pair_meisaku, pair_patchyalice, tag_playable_cast, tag_scarlet_library, tag_scarlet_mansion, tag_scarlet_mist, tag_three_witches | 447 | 0 | 0 |
| C | hard | 4 | 2 | game_over / capsized | 14.3 | 3 | 9/1/1 | 1 | 7 |  | 10 | 0 | 0 |
| C | lunatic | 0 | 3 | game_over / capsized | 14.8 | 4 | 11/1/1 | 1 | 8 |  | 14 | 0 | 0 |
| C | lunatic | 1 | 1 | game_over / capsized | 14.0 | 2 | 6/1/1 | 1 | 3 |  | 6 | 0 | 0 |
| C | lunatic | 2 | 2 | game_over / capsized | 15.7 | 3 | 9/1/1 | 1 | 6 |  | 9 | 0 | 0 |
| C | lunatic | 3 | 2 | game_over / capsized | 14.7 | 3 | 9/1/1 | 1 | 6 |  | 9 | 0 | 0 |
| C | lunatic | 4 | 1 | game_over / capsized | 14.0 | 2 | 6/1/1 | 1 | 3 |  | 6 | 0 | 0 |
| D | easy | 0 | 15 | running / - | 9.3 | 15 | 26/4/5 | 6 | 28 | pair_reimuseija, pair_reisentei, tag_eientei, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 559 | 0 | 0 |
| D | easy | 1 | 15 | running / - | 13.3 | 15 | 25/4/5 | 6 | 22 | pair_reimuseija, pair_reisentei, tag_eientei, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 421 | 0 | 0 |
| D | easy | 2 | 15 | running / - | 11.2 | 15 | 30/4/5 | 6 | 23 | pair_reimuseija, pair_reisentei, tag_eientei, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 497 | 0 | 0 |
| D | easy | 3 | 15 | running / - | 12.9 | 15 | 26/4/5 | 6 | 24 | pair_reimuseija, pair_reisentei, tag_eientei, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 472 | 0 | 0 |
| D | easy | 4 | 15 | running / - | 12.5 | 15 | 33/4/5 | 6 | 22 | pair_reimuseija, pair_reisentei, tag_eientei, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 357 | 0 | 0 |
| D | normal | 0 | 14 | game_over / hull_destroyed | 16.9 | 15 | 17/4/5 | 6 | 15 | pair_reimuseija, pair_reisentei, tag_eientei, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 429 | 0 | 0 |
| D | normal | 1 | 9 | game_over / hull_destroyed | 17.3 | 10 | 15/4/5 | 5 | 15 | pair_reimuseija, tag_playable_cast, tag_scarlet_mansion, tag_scarlet_mist | 180 | 0 | 0 |
| D | normal | 2 | 2 | game_over / capsized | 8.3 | 3 | 10/1/1 | 1 | 7 |  | 8 | 0 | 0 |
| D | normal | 3 | 2 | game_over / capsized | 8.7 | 3 | 10/1/1 | 1 | 7 |  | 8 | 0 | 0 |
| D | normal | 4 | 2 | game_over / capsized | 9.7 | 3 | 10/1/1 | 1 | 6 |  | 11 | 0 | 0 |
| D | hard | 0 | 2 | game_over / capsized | 12.0 | 3 | 10/1/1 | 1 | 7 |  | 10 | 0 | 0 |
| D | hard | 1 | 1 | game_over / capsized | 12.0 | 2 | 6/1/1 | 1 | 3 |  | 5 | 0 | 0 |
| D | hard | 2 | 2 | game_over / capsized | 11.0 | 3 | 10/1/1 | 1 | 7 |  | 10 | 0 | 0 |
| D | hard | 3 | 2 | game_over / capsized | 11.0 | 3 | 10/1/1 | 1 | 7 |  | 9 | 0 | 0 |
| D | hard | 4 | 1 | game_over / capsized | 11.5 | 2 | 6/1/1 | 1 | 3 |  | 5 | 0 | 0 |
| D | lunatic | 0 | 0 | game_over / capsized | 15.0 | 1 | 4/1/1 | 1 | 1 |  | 2 | 0 | 0 |
| D | lunatic | 1 | 0 | game_over / capsized | 15.0 | 1 | 4/1/1 | 1 | 1 |  | 2 | 0 | 0 |
| D | lunatic | 2 | 0 | game_over / capsized | 14.0 | 1 | 4/1/1 | 1 | 1 |  | 2 | 0 | 0 |
| D | lunatic | 3 | 0 | game_over / capsized | 13.0 | 1 | 4/1/1 | 1 | 1 |  | 1 | 0 | 0 |
| D | lunatic | 4 | 0 | game_over / capsized | 14.0 | 1 | 4/1/1 | 1 | 1 |  | 2 | 0 | 0 |

异常日志：无

#### T9 A 流派对照实验（A2 列数封顶 7 / A3 萌新 + 防撞箱）

| 组 | 难度 | n | 存活夜数均值 | 逐种子存活夜数 | 单夜最大破洞 | 最大峰值水 | 终局列数 | 死亡夜天气 | 终局船体/上限 |
|---|---|---|---|---|---|---|---|---|---|
| A（基线：13 列 / 0 箱） | easy | 5 | 4.6 | 2 / 3 / 4 / 5 / 9 | 0 | 1.00 | 12.2 | rogue_wave×4, reef_scrape×1 | 6.8/7 |
| A（基线：13 列 / 0 箱） | normal | 5 | 2.4 | 1 / 2 / 2 / 3 / 4 | 1 | 1.00 | 10.2 | rogue_wave×4, thunderstorm×1 | 5.8/7 |
| A（基线：13 列 / 0 箱） | hard | 5 | 1.6 | 1 / 1 / 2 / 2 / 2 | 1 | 1.00 | 8.4 | rogue_wave×4, reef_scrape×1 | 5.0/4 |
| A（基线：13 列 / 0 箱） | lunatic | 5 | 0.0 | 0 / 0 / 0 / 0 / 0 | 0 | 1.00 | 4.0 | calm_swell×5 | 3.0/3 |
| A2（`--cols=7`：慢扩建） | easy | 5 | 12.0 | 8 / 11 / 11 / 15 / 15 | 0 | 1.00 | 7.0 | rogue_wave×3 | 4.0/4 |
| A2（`--cols=7`：慢扩建） | normal | 5 | 3.6 | 1 / 2 / 3 / 4 / 8 | 0 | 1.00 | 6.8 | rogue_wave×4, reef_scrape×1 | 4.0/4 |
| A2（`--cols=7`：慢扩建） | hard | 5 | 2.2 | 1 / 1 / 2 / 2 / 5 | 1 | 1.00 | 6.6 | rogue_wave×4, thunderstorm×1 | 3.8/4 |
| A2（`--cols=7`：慢扩建） | lunatic | 5 | 0.0 | 0 / 0 / 0 / 0 / 0 | 0 | 1.00 | 4.0 | calm_swell×5 | 3.0/3 |
| A3（`--crates=2`：萌新 + 防撞箱） | easy | 5 | 7.4 | 3 / 4 / 5 / 11 / 14 | 1 | 1.00 | 12.6 | thunderstorm×3, rogue_wave×2 | 6.4/7 |
| A3（`--crates=2`：萌新 + 防撞箱） | normal | 5 | 2.8 | 2 / 2 / 3 / 3 / 4 | 1 | 1.00 | 10.6 | rogue_wave×3, thunderstorm×2 | 5.4/6 |
| A3（`--crates=2`：萌新 + 防撞箱） | hard | 5 | 1.8 | 1 / 1 / 2 / 2 / 3 | 2 | 1.00 | 8.2 | rogue_wave×4, calm_swell×1 | 3.6/5 |
| A3（`--crates=2`：萌新 + 防撞箱） | lunatic | 5 | 0.0 | 0 / 0 / 0 / 0 / 0 | 0 | 1.00 | 4.0 | calm_swell×5 | 3.0/3 |

说明：三组均为同一个新船长 Bot、同一批 5 个种子（`SEED_BASE + i × SEED_STRIDE`）、15 天、dt = 0.1；A2 仅把 A 的扩建上限从 13 列压到 7 列，A3 仅给 A 打开防撞箱补货（每窗 2 只上限，实际每窗最多 1 格可放）。A 组数据取自主矩阵。