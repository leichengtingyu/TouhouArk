# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒、第4.5A/4.5B 棒封板内容保持：水盆/溢流/唯一角标总线、四档难度、船长与同伴身高归一化及 `captain_scale_mult`、`placement_zone`、平台通行规则、避雷风向桅与视觉收口均未改动。
- 第5.1A 棒完成（后端数据/逻辑/存读档/测试），并已合入 5.1A 小补丁单：
  - 新增 `data/artworks/artwork_cards.json`（6 张启用示范卡，三分类各 2 张，真实 `.webp` 路径、无占位符、`reveal_sfx=artwork_reveal`）。
  - 装饰框升格为 `data/blocks/general/art_frame_2x1.json`（2×1/passable/light/indoor/max_per_ship=3，5.1B 纠偏后 traits=["art_frame","no_ladder_overlap","no_floor_support_required","no_furniture_overlap"] + `allows_platform_pass=true`，保持 `floor_solid` 槽位）；旧 1×1 装饰框卡已删除，通用家具总数保持 7；`data/art_manifest.json` 键替换为 `art_frame_2x1`。
  - `core/m2_deck_ops.gd` 通用 `traits`（`no_ladder_overlap` / `no_platform_overlap` / `no_floor_support_required` / `no_furniture_overlap`）驱动的双向防重叠与室内纯壁挂规则，`scenes/build_controller.gd` 预览与点击建造共用同一校验，`core/furniture_space.gd` 补充中文拒绝文案。
  - 新增 `core/artwork_card_registry.gd`、`core/art_gallery_store.gd`（原子写/备份/降级/未知 ID 保留）、`core/artwork_modifier_bridge.gd`、`core/artwork_system.gd`（15% 掉落、4 失必出、不重复、校验先于卸载、唯一挂载、撤销防泄漏、导出/导入）。
  - `scenes/m2_sandbox.gd` 接入隔离图鉴路径、打捞事件掉落（不改原奖励/AP）、网格/撤销/拓扑同步、双存档；`core/build_undo_stack.gd` 最小补发 `undo_completed`。
- 第5.1B 棒完成（前端展示层：挂画渲染 / 舱内点击 / 通用鉴赏组件 / 统一弹窗宿主 / 永久图鉴 / HUD·导航·沙盒接线 / 测试）：
  - `scenes/artwork_frame_overlay.gd`：挂 `GridView`（`_view`）子节点，`OVERLAY_Z = FURNITURE(10)+1 = 11`，严格低于 `CREW(15)/OUTAGE(17)/COMPARTMENT_WATER(18)`；2×1 矩形按 `cell_size` 计算；无专用语义贴图时程序绘制空框（语义键 `furniture.art_frame.empty/border` 保留、缺文件不报错）；按 `image` 路径缓存 `Texture2D`（同一路径仅加载一次，卸下后缓存保留）；`fit_rect` 等比完整适配、居中、不拉伸。
  - `scenes/artwork_interaction.gd`：无工具（`BuildMode.NONE`）且处于白昼/夜间时点击装饰框 → `frame_clicked` → 统一弹窗宿主；建造/拆除等工具模式放行给 `BuildController`，不抢点击；`probe_frame_at` 提供命中查询。
  - `scenes/artwork_detail_view.gd`：通用鉴赏组件（标题 / 分类 / 题记 / 美术词条中文描述 / 出处折叠 `[ 查看原作与致敬 ]`→`[ 收起原作与致敬 ]` / 只读概念图）；全屏预览支持 1.0×–4.0× 缩放、拖动平移边界钳位、双击复位。
  - `scenes/artwork_gallery_view.gd`：永久图鉴视图（`Stage{LIST,DETAIL,PREVIEW}` 三层，返回栈 `gallery`/`gallery_detail`/`preview`）；三分类页签「古典名作 / 电影与电视 / 电子游戏」；未解锁项统一剪影占位「？/未发现/尚未打捞 · 占位」、不可点击、无 tooltip/metadata、不泄露 id/标题/题记/出处/资源路径；进度「已解锁 n / N」随存储变化实时刷新；`show_detail` 对未解锁项拒绝。
  - `scenes/artwork_modal.gd`：统一弹窗宿主（`Mode{CLOSED,WONDER,FRAME,PREVIEW,GALLERY}`）。奇观演出：标题「巨作重现」、点击幕布任意位置或 Esc 跳过、每次打开新建 Tween 且关闭后彻底终止并复位缩放/透明度、缺失音效静默跳过不阻断时间线、出处按钮响应鼠标其余区域穿透供点击跳过；装饰框面板：换画/卸下/全屏鉴赏（返回栈 frame→preview 退回 frame）、夜间锁定提示「夜间航行中，装饰框暂时锁定。可鉴赏巨作，白昼后可免费更换。」仅鉴赏不换画；`close_all` 清空全部状态。
  - 接线：`scenes/hud.gd` 顶栏新增「巨作图鉴」按钮（`ArtworkGalleryButton`，位于计时按钮与主按钮之间）+ 非首获 Toast「打捞到巨作《…》，可在白昼挂入舱内装饰框」（超时自动隐藏并清空）；`scenes/navigation_overlay.gd` 新增 `Page.GALLERY`，标题页 `TitleGallery` / 菜单页 `MenuGallery` 入口，Esc 逐层退栈后仅返回来源页（标题/菜单），不误关导航；`scenes/m2_sandbox.gd` 挂载 overlay/interaction/modal，奇观队列（事件弹窗或蓝图解锁模态占用时入队，过渡态 `_presentation_transition` 纳入 `is_event_modal_open()` 且 `sim_dt==0`，延迟帧打开、不被同一记 Esc 误关，蓝图模态隐藏后补开），夜间暂停快照 `_artwork_pause_snapshot`（模态打开期间冻结进水/船员/倒计时/危机，关闭后精确还原 2x 倍速与手动暂停态），模态期间全局输入锁（WASD / X / Q / C / E / Space / F / Ctrl+Z / 滚轮 / 画面点击均被吞）。
  - 数据：`data/sfx_manifest.json` 新增 `sounds.artwork_reveal`（`dawn_bell.wav`，-8dB，`min_interval_ms=900`）。
  - 测试：`tests/test_baton5_artwork_selfcheck.gd` 新增 B01–B44 四组共 141 条断言（B01–B12 挂画渲染/缓存/拆除/撤销/点击/面板；B13–B23 奇观、Toast、事件与蓝图阻塞、Esc 不误关、缺失音效降级、出处折叠与复位、装饰框面板换画与全屏鉴赏、图鉴层；B24–B36 模态冻结与输入锁、2x/手动暂停精确还原；B37–B44 图鉴标题页/菜单/HUD 三入口、三分类、占位不泄露、分层返回与 Esc 退栈）。`tests/test_ux2_feedback_selfcheck.gd` 音效清单计数 8→9（因新增 `artwork_reveal`）。
  - 5.1B 纠偏 + 纯壁挂单（恢复梯子全段防重叠；将装饰框改为「室内纯壁挂」）：
    - 梯子全段防重叠：`grid.ladders` 仅登记每层竖梯的头格键（`window_row` 梯钩格），脚格（`floor_row` 梯脚格）为同把梯子下段；`core/m2_deck_ops.gd` 的 `_is_ladder_overlapping(p)` 覆盖 `is_ladder(p)`（头格键/旧式 LADDER 格型）与 `ladders.has(p + UP)`（脚格），正向摆放逐格检测 `size` 内任一段存在即拒绝 `no_ladder_overlap`；`check_build_ladder` 反向对 `[head, foot]` 两格探测 `no_ladder_overlap` 占位（任一段有禁梯家具即拒），并保留跨楼板无接触判定（2F 梯子不拦截自身无梯段的 1F 上半格）。
    - 室内纯壁挂（通用 traits 驱动，无 ID 硬编码）：`art_frame_2x1` 保持 `slot_layer=floor_solid`（不设 `wall_mounted`，避免 `BlockCatalog` 强制转 wall_mount 放开与地面家具同格重叠或压缩 `BlockVisual` 绘制矩形）；新增 `no_floor_support_required` 在 `core/furniture_space.gd` 免除脚底甲板/平台支撑要求，但仍逐格 `is_built_column_at` 强制 2×1 两格处于已建成室内舱室背景墙内（船外空气 `blocked_cell`、露天屋顶 `wrong_zone` 拒绝）；新增 `no_furniture_overlap` 双向严格独占任意槽位家具（重型/轻型/壁挂均不可叠格，`occupied`）；`passable=true` 允许船长/船员通行。
    - 拆舱清理与撤销：`core/m2_deck_ops.gd` 拆甲板承重检查放行 `no_floor_support_required` 家具，`apply_remove_at` 将跨列整件壁挂家具移入 `detached_occupants`；`scenes/build_controller.gd` 在 `_try_remove_m2` 中清理其 BlockVisual 并发 `block_removed`；`ArtworkFrameOverlay`（`Z=11`）与挂画 Buff 随 `grid_changed`/`reconcile_frames` 同步清理，`Ctrl+Z` 撤销由网格快照 + `undo_restored` 恢复画框、渲染矩形与 Buff。
    - 测试：`tests/test_baton5_artwork_selfcheck.gd` A30 更新 traits/slot 断言；A55–A59 重写为平台允许/双向梯子拦截/通行/中文提示；新增 A62–A69（2F 完整竖梯头/脚格正向拒绝；1F 上半格正上方有梯且无平台纯壁挂成功与 Overlay 矩形对齐/Z=11；1F 同格反向禁建梯、正上方 2F 跨楼板补梯成功；2F 空白墙面纯壁挂；船外/屋顶拒绝；与重型/轻型/壁挂家具双向禁叠格；拆框+`Ctrl+Z` 清理与恢复；拆最外侧舱壁同步清理跨列画框与 +15% 泵效 Buff、`Ctrl+Z` 恢复；船员/船长穿过 2 格）。

## 自检与待验
- `Godot 4.7.2 --headless --import` exit=0，无 stderr；全量 29 个 `tests/*.tscn` 全部 exit=0，**6386 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR**（`test_baton5_artwork_selfcheck` 394 passed，A 段 253 + B 段 141；`test_ux2_feedback_selfcheck` 71 passed）。
- 红线核对（`git status` / `git diff --name-only`）：冻结区（`core/grid_view.gd`、`scenes/ship_hull_ornament.gd`、`assets/sprites/sea_props/`、`assets/sprites/batch1~3/`、`E:\TouhouArk_ArtStaging\`、48 张 `.webp`）未改动；`user://art_gallery.json` 未被触碰（LastWriteTime 保持 2026-12-18 00:57:42）；无新增 Autoload；未改正式存档顶层 `SCHEMA_VERSION`。
- 本棒改动清单：新增 `scenes/artwork_frame_overlay.gd`、`scenes/artwork_interaction.gd`、`scenes/artwork_detail_view.gd`、`scenes/artwork_gallery_view.gd`、`scenes/artwork_modal.gd`（及 `.uid`）；修改 `scenes/hud.gd`、`scenes/navigation_overlay.gd`、`scenes/m2_sandbox.gd`、`core/m2_deck_ops.gd`（梯子头/脚全段双向防重叠 + 纯壁挂拆舱清理）、`core/furniture_space.gd`（纯壁挂免支撑 + 严格独占防叠格）、`data/blocks/general/art_frame_2x1.json`、`data/sfx_manifest.json`、`tests/test_baton5_artwork_selfcheck.gd`、`tests/test_ux2_feedback_selfcheck.gd`。
- 尚未进行 F5 人工目测（headless 测试不覆盖实际观感与鼠标手感）。

## 下一步
- F5 实机确认 5.1B 表现：装饰框挂画显示（Z=11 位于舱壁前、船员后）、空框/挂画切换、点击开合面板、奇观演出动效与揭示音效、夜间锁定提示、HUD 顶栏与标题/系统菜单的图鉴入口、全屏预览缩放/拖动/双击复位、整体观感。