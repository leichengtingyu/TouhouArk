# STATUS.md · TouhouArk 交接

## 第 9D 棒 · 同伴性能与数值护栏
- 同伴调度采用曼哈顿距离前三候选、不可达顺延、本轮路径复用与 0.75 秒周期重评。生成灾害、任务失效、跳闸和可工作的空闲同伴保留即时调度。白昼最多抽查 4 个站位。
- 巨浪第 4 夜进入天气池。瞬时破窗灌水在 6 列以上继续随舱宽稀释，复电后下游泵享 4 秒宽限。13 列双窗夹具由 58% 升至 70.31%。
- 招募按实际列数 0／9／15／24／32／42／54 解锁，早期 HUD 保持双排计格。核对 21 张专武卡，8 张降 1 玉。爱丽丝工坊架注明同层分舱造泵要求。
- 水电、船体、船员作业和废料消费点已接入护栏。基础泵速 2.0、DD 上限 2.6。9D 极简补丁将 `scrap_daily_bonus` 上限调至 12，先钳制再乘产出倍率，小恶魔书推车完整发放 +6。第 10 棒可调用只读的 `ModifierStack.entries_for()`。
- 主风洞每组 5 个同号种子，15 天，dt 0.1 s。已验证风洞 APPDATA 隔离，真实存档哈希前后一致。

| 9D 改前 → 改后 | 平均存活夜数 | 平均专武 | 自然最大船员 | 满编第 15 夜 AI ms |
|---|---:|---:|---:|---:|
| A / easy | 4.6 → 6.6 | 0 → 0 | 1 → 1 | — |
| A / normal | 2.4 → 3.6 | 0 → 0 | 1 → 1 | — |
| B / normal | 7.4 → 8.8 | 1.6 → 1.4 | 3 → 3 | — |
| C / easy | 15.0 → 13.8 | 3.0 → 2.2 | 未测 → 5（另跑 3 个自然样本） | 110,723 → 3,803（4 个满编样本） |

- C/easy 自然对照 3/3 完成 15 夜，船员峰值 4／5／4 人。5 人样本第 12 天达到 24 列并解锁第 4 个同伴槽。跨层选址补测的三种子分别建成 5／2／3 件，存活 15／9／15 夜。4～6 件已在一例实机达到，原策略均值仍为 2.2 件。
- 35 场串行回归及受影响场景复验完成，共 8,060 passed，0 failed，0 SCRIPT ERROR，0 运行时 ERROR，0 leaks。两场触发初始时限的界面自检均已用较宽时限复验通过。0 次无头导入，未提交。26 段风洞均从独立 APPDATA 正常结束，无截断，期间两份真实存档文件的 SHA-256 前后一致。
- 核查覆盖天气自然准入与强制预报、10／13 列破窗、2.0 基础泵速、首次跳闸和手动／自动复位、同舱泵建造限制、旧存档槽位与祈愿次数、DD 上限及日结倍率。第 10 棒接续船况数值账本。
- 极简补丁验收：Baton 6B／7A／7B 共 508 条断言通过，随后全量 35 场串行通过 8,060 条断言，0 failed、0 SCRIPT ERROR、0 运行时 ERROR、0 leaks。隔离运行前后真实存档哈希一致。0 次无头导入，未提交。

## 当前里程碑
- 第 9C 棒施工完成（待总导演审核封板）：白名单合流 4 张 2× 高清甲板/栏杆/悬挑 PNG；接入高清栏杆平铺与合并悬挑段；圆舷窗托件改暗木；吃水刻度去饱和调细；承重柱欠支权重上调至 2.0；两段式宽船相机取景落地。全量 35 项回归 7984 passed / 0 failed / 0 SCRIPT ERROR / 0 leak；本棒仅执行 1 次 `--import`（4 张重导，exit 0），未执行 git commit。

## 本棒核心文件
- 贴图（`assets/sprites/hull/`）：新增 `deck_railing_tile.png`（128×68）、`deck_railing_post.png`（10×68）、`cantilever_deck_1cell.png`（128×159）、`cantilever_deck_2cell.png`（256×159）及 `.import`；`data/art_manifest.json` 新增 `exterior_deck` 区块登记 4 路径。冻结文件 `core/grid_view.gd`、`core/flood_system.gd`、`assets/sprites/batch1~3/` 未触碰，无 `batch4`。
- `scenes/exterior_deck_view.gd`：保留 `ExteriorDeckView` / `GridView` 子节点 / `Z_LAYER.SEAM` / `get_roof_railing_runs()` 契约；`_draw_roof_run()` 按 run 宽平铺 128×68 栏板（64×34/格）、两端画 10×68 端柱，柱脚与栏板底缘均落 `surface_y=(row+1)*cs`，缺图回退程序化；新增 `get_cantilever_segments()` 按母墙侧合并 1/2 格段并记录 `dir=±1`，以母墙外缘为原点、朝左水平镜像，挑板底面落 2F 地面线（448）；斜撑下摆若下方为 `WINDOW` 或低于船底则裁至挑板底缘，保证不遮挡下层圆舷窗、不穿出船底（完整斜撑底 487.5 < 船底 576）。
- `scenes/ship_hull_ornament.gd`：`_draw_sills()` L 形框/斜撑线宽 10/7/2 → 6/4/1，主色改 `_wood.shadow`，橙红漆线改 `shadow` 1.4px 细线，4 圆钉 3.4/1.9 → 2.4/1.2 并压暗；`refresh()` 内同步相机外挂外伸量与 `viewport_edge_margin=8.0`（初始 `O_L=171 / O_R=193`）。
- `core/camera_rig.gd`：`CAMERA_CONFIG` 新增 `ornament_overhang_left/right`、`viewport_edge_margin`（默认 0.0）；`compute_safe_overview_frame()` 两段式缩放与 `center.x = hull_center.x + (O_R-O_L)/2` 包络居中，保留 `z_hull` 首段与 0.55 保底。
- 配置：`data/sea_visual_config.json` draft_marks `6.5/4.0/3.0/1.6`、`draft_white d9c9a4`、`draft_red 9c6a55`（刻度数 9 未动）；`data/ship_physics_config.json` `undersupported_hole_weight 1.45 → 2.0`（核查 tests 无 1.45 硬编码断言，欠支建造/徽章行为未动）。
- 测试：`tests/test_baton4_selfcheck.gd` 新增 9C 高清贴图/悬挑段、768×640 初始缩放严格 1.0、1280×720 下 14/15/16 列外挂完整入屏且缩放 ≥0.55（1203 → 1240）；其余 34 项无回归。`tests/diag_balance_sandbox.gd.uid` 为本次 `--import` 自动补齐副产物。

## 实测与封板
- `--import` 恰好 1 次：仅重导入 4 张新 PNG，exit 0，0 错误；全量 35 项 `tests/test_*.tscn` 逐场 exit 0，合计 7984 passed / 0 failed / 0 SCRIPT ERROR / 0 运行时 ERROR / 0 leak。
- 9C 新单测实测：768×640 初始 4 列船 `z=1.0`；1280×720 下 14 列 `z=1.0`（外挂两端屏 x=[10,1270]）、15 列 `z=0.955`、16 列 `z=0.911`，船尾木舵与船首外端均完整落入视口并保留 ≥8px 边距。

## 已知事项 / 待决（待 F5 实机确认）
- 2F 悬挑正下方为 `WINDOW` 格时，为避免斜撑遮挡圆舷窗，挑板底缘以下斜撑被裁除（仅保留上部栏杆/挑板/壁挂上铁件）；下方为开阔空域时保留完整斜撑，建议 F5 确认观感取舍。
- 建议 F5 目检：高清栏板 4 格平铺无缝与端柱脚落线、左挑台镜像后壁挂铁件贴墙、暗木托件与朱红舷缘观感、吃水刻度去饱和后的辨识度、宽船 14~16 列外挂完整入屏与 30 列满宽 0.55 保底。

## 第 9C 棒热修（悬挑无限外挑 + 简支廊桥）
- 纯代码热修（0 次 `--import`，未执行 `git commit`，未触碰冻结文件）：
  - `core/m2_deck_ops.gd`：修正 `check_build_cantilever()` 的 `run` 回溯逻辑，改为从 `cell` 向支撑侧连续回溯已建挑台格，锁定 2F 与 1F 屋顶错位船型下单侧纯悬挑绝对封顶 `max_cells`（2 格）；新增 `_is_in_bridge_gap()` 与只读 `is_cantilever_bridge(cell)`，支持同层双端实体支撑夹持且跨度 `<= max_cells` 的空档（1 格/2 格）作为简支廊桥建造（非空档低层屋顶格仍被拦截）；`_has_outer_cantilever()` 对廊桥格返回 `false`，拆除不卡 `ERR_CANTILEVER_CHAIN`。
  - `scenes/exterior_deck_view.gd`：`get_cantilever_segments()` / `_build_cantilever_segment()` 标记 `is_bridge` 并强制 `brace_clipped = true`，仅保留挑板与护栏（`0..CANTILEVER_BOARD_BOTTOM_PX`），程序化回退同步省略斜撑。
  - `core/furniture_space.gd`：新增 `&"cantilever_bridge": "廊桥仅限通行，不可放置家具"`，占位包围盒覆盖任意 `ops.is_cantilever_bridge(...)` 格即拒绝放置（不动外侧普通挑台家具域）；确认 `check_build_upper_deck()` 已拦截挑台/廊桥上方加盖，`CrewNavigator.can_stand()` 已支持屋顶↔廊桥↔屋顶连通。
  - `tests/test_baton4_selfcheck.gd`：新增 `_test_baton9c_cantilever_hotfix_and_bridge()`（1240 → 1280），覆盖错位 2 格封顶、1/2 格廊桥建造与寻路、3 格空档拦截、家具/加盖硬锁、无斜撑渲染元数据与无卡锁拆除。
- 实测：全量 35 个 `tests/test_*.tscn` 串行回归通过（`failed_scenes=0`、`script_error_scenes=0`、`leak_scenes=0`）。
