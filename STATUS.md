# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒与第4.5A棒已封板（水体水盆/溢流/唯一角标总线、结构欠支外挂徽章、四档难度、`placement_zone` 与平台/竹梯通行等均未改动）。
- 第4.5B 棒完成：
  - 船长默认立绘按 `CompanionActor` 同口径归一化（消除晚归船员巨大化）；主控/船员新增通用 `visual_scale_mult`（0.5~2.0，默认 1.0，脚底锚点不浮空、气泡抬升），接入 `captain_scale_mult` 带天数状态效果与存读档。
  - 白昼手动移动脚底支撑与 `CrewNavigator.is_walkable_support` 统一：可平稳横走拆板位/挑高区平台，按 S 单向速降、无梯不可上爬。
  - 避雷风向桅 `weight_class=light`；外挂槽外移至圆舷窗外侧（初始 `(2,7)/(9,7)`，随 Q 扩建外移，持卡高亮合法空槽）；摆放域拦截文案按 `placement_zone` 动态生成；挑台仅允许 2F 及以上外墙外悬空空域（1F 两侧、屋顶/低层屋顶上方拦截）。
  - 视觉抛光：顶甲板护栏连续木板带落地、仅在连续段两端立柱；左船尾弧形木壳内收 4px 压进 1F 最左外墙立柱背后；海上漂浮物缩放降至原约 0.58~0.65×。

## 自检与待验
- Godot 4.7.2 `--headless --import` 退出码 0；全量 28 个 `tests/*.tscn` 退出码 0，**5044 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR**（`test_baton4_selfcheck` 260 项）。
- 同步最小更新：`tests/test_ux4_furniture_atmosphere_selfcheck.gd`（新外挂槽 `(2,7)`、右侧按合法槽动态选取、动态拦截文案）。
- 未做窗口人工目测；待 F5 实机确认船长与同伴身高统一、外挂槽/圆舷窗观感、挑台边界与顶甲板栏杆。

## 下一步
- F5 实机目测上述视觉与交互收口；4.5A 只读保护项与 Wave 3A/3B、早期船员贴图动画保持不动。