# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第4棒完成：T 平台透水栈桥、1×1 轻量家具、`allows_platform_pass`、平台/竹梯共存；白昼船长寻路与同伴协作；露天顶甲板/外挂槽/悬挑挑台接入 `placement_zone`；四档难度纯倍率配置（Normal 1.00× 零偏移）。
- 第4.5A 棒完成：
  - 水体结算升级为「液面连通水盆 Basin + 高位溢流 + 唯一真实流动事件」确定性守恒体系；`CabinWaterFX` 按水盆签名渲染分组并消费真实洞口事件续期水柱；`GridView` 唯一角标总线按显示组唯一归属百分比与过载缓冲。
  - 4.5A 热修补丁完成：
    - `StructuralSupportOverlay` 脱离室内水盆角标行，按真实欠支楼层独立绘制（每层最多 1 个 `结构欠支 ×1.45`），固定锚定在各自楼层船体主外墙最右侧外沿 +8px、纵向楼层居中；水盆排空/上下连通后仍停留 3F/4F 外侧，绝不进入室内或迁移到 1F/2F。
    - `GridView` 室内角标行只保留 `[百分比] 6px [过载缓冲]`，移除结构欠支归属耦合，并将室内行右边界限制在该层船体室内右外沿内，保证与外侧结构欠支徽章 Rect 严格零相交。
    - `FloodSystem` 重力下泄改为「单一主承接盆」：按水平横移最少（正下方直落）→ 路径最短确定性选盆，整股水只交给最近单个低洼盆，严禁跨干燥中转层向 V-Edge 另一侧均分瞬移；仅当左盆灌满至 100% 后多余水量经阶段 2/3 既有上层漫溢与溢流逻辑落入右盆，并记录右洞口 `overflow` 事件供 `CabinWaterFX` 播放倾泻水柱；全船总水量严格守恒，倒 U 防翻水与单洞口回填保持。
    - 多层纯干燥连通组（局部 2F~4F 打通/全船打通）显示组归并、视野内最左上角稳定唯一 `0%`、重复刷新无重复无残影，已加入自检断言。

## 核心文件
- 难度/外延：`data/difficulty_config.json`、`core/difficulty.gd`、`core/m2_deck_ops.gd`、`grid_model.gd`、`grid_view.gd`、`scenes/exterior_deck_view.gd` 等（同 4.5A 记录未改动）。
- 4.5A 热修：`scenes/structural_support_overlay.gd`（按真实欠支楼层与船体外沿独立定位）、`core/grid_view.gd`（室内角标行去耦合 + 船体室内右沿限位）、`core/flood_system.gd`（单一主承接盆下泄、主目标选择辅助、残留复核同规则）、`tests/test_baton3_selfcheck.gd`（新增 3 组专项断言并更新旧排版断言）。

## 自检与待验
- Godot 4.7.2 `--headless --import` 退出码 0。
- 全部 28 个 `tests/*.tscn` 退出码 0，4935 passed / 0 failed / 0 SCRIPT ERROR / 0 ERROR（`test_baton3_selfcheck` 592 项、`test_m2_step2_selfcheck` 381 项、`test_baton4_selfcheck` 151 项）。
- 未做窗口人工目测；待 F5 实机确认 3F/4F 外侧结构欠支徽章位置、双低洼盆地右洞口倾泻水柱观感与多层干燥组 0% 排版。

## 下一步
- F5 实机目测并微调外侧结构欠支徽章位置、双盆地溢流水柱与角标排版；其余外延视觉、平台竹梯手感与难度倍率保持待验。