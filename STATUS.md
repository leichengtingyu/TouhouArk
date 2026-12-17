# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒与第4.5A棒已封板（水体水盆/溢流/唯一角标总线、结构欠支外挂徽章、四档难度、`placement_zone` 与平台/竹梯通行等均未改动）。
- 第4.5B 棒完成：
  - 船长默认立绘按 `CompanionActor` 同口径归一化（消除晚归船员巨大化）；主控/船员新增通用 `visual_scale_mult`（0.5~2.0，默认 1.0，脚底锚点不浮空、气泡抬升），接入 `captain_scale_mult` 带天数状态效果与存读档。
  - 白昼手动移动脚底支撑与 `CrewNavigator.is_walkable_support` 统一：可平稳横走拆板位/挑高区平台，按 S 单向速降、无梯不可上爬。
  - 避雷风向桅 `weight_class=light`；外挂槽外移至圆舷窗外侧（初始 `(2,7)/(9,7)`，随 Q 扩建外移，持卡高亮合法空槽）；摆放域拦截文案按 `placement_zone` 动态生成；挑台仅允许 2F 及以上外墙外悬空空域（1F 两侧、屋顶/低层屋顶上方拦截）。
  - 视觉抛光：顶甲板护栏连续木板带落地、仅在连续段两端立柱；左船尾弧形木壳内收 4px 压进 1F 最左外墙立柱背后；海上漂浮物缩放降至原约 0.58~0.65×。
- 第4.5B 热修二（夹层离梯异常）：
  - 移除 `entities/player/player.gd` 的跨整格向上吸附（`LADDER_STEP_UP_SNAP_ROWS` / `_find_ladder_step_up_snap`），A/D 仅在 0.45 格容差内吸附同行/邻近支撑，严禁斜向穿楼；保留合法松梯下落、按 S 单向速降与无梯不可向上穿板。
- 第4.5B 热修三（平台规则统一）：
  - `core/m2_deck_ops.gd` 的 `is_walkable_platform()` 废除“封顶中线平台按置物架禁站”及“必须上层实心楼板 + 紧邻梯井”特判：凡建于合法舱列的拆板位平台、挑高区平台或层内中线平台，无论正上方是露天屋顶还是已建成上层舱室，也无论是否紧邻梯井，一律为可站立、可横向通行的合法支撑面。
  - 同步清理冲突旧断言：`tests/test_baton4_selfcheck.gd`（封顶中线平台改为可站立）、`tests/test_baton2_selfcheck.gd`（平台可作为交互站立面）、`tests/test_m2_step3_selfcheck.gd`（楼板闭合/补回后中线平台均可站立）。
  - `tests/test_baton4_selfcheck.gd` 新增 `_test_open_roof_and_far_midline_platform_support`：仅 1F + 露天屋顶时从梯井按 A/D 稳站左右中线平台不坠落；连续横走远离梯井 2 格（x=7，梯井 x=5）的中线平台保持像素级稳定不坠落。

## 自检与待验
- `Godot 4.7.2 --headless --import` exit=0 / 0 error lines；全量 28 个 `tests/*.tscn` 退出码 0，**5987 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR**（`test_baton4_selfcheck` 1203 项，其余场景均 0 failed）。
- 同步最小更新：`tests/test_ux4_furniture_atmosphere_selfcheck.gd`（新外挂槽 `(2,7)`、右侧按合法槽动态选取、动态拦截文案）。
- 未做窗口人工目测；待 F5 实机确认船长与同伴身高统一、外挂槽/圆舷窗观感、挑台边界与顶甲板栏杆。

## 下一步
- F5 实机目测上述视觉与交互收口；4.5A 只读保护项与 Wave 3A/3B、早期船员贴图动画保持不动。