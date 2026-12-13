# STATUS.md · TouhouArk 交接

## 当前里程碑
- M4-3 核心玩法完成，基线 29c6477（m4-ux4-clean），未提交、未打新标签。

## 核心文件
- data/crew、data/synergies、core/synergy_system、crew_system、crew_traits 和 entities/player/player 接入 9 个羁绊与 3 个备用特质。现役 8 人仅调整 tags。
- data/voyage_config、ship_physics_config、scenes/ship_readout、hud_crew_strip、synergy_badges、navigation_overlay、event_modal 接入 8 人上限、吃水百分比和标签。
- data/blocks/general、art_manifest、entities/blocks、core/flood_system、scenes/power_overlay_view 与 m2_sandbox 接入墙挂联锁、战报和危机判定。协议见 ARCHITECTURE.md。

## 自检与待验
- Godot 4.7.2 无头导入与 21 套 .tscn 退出码均为 0。3725 passed，0 failed，0 SCRIPT ERROR，0 ERROR。
- 净增 134 项（M4-3 专项 133，天气 1）。旧记录漏计 UX4 的 14 项，实际 102 项。已验 1280×720 满编边界与正式槽，未人工试玩。

## 下一步
- 人工评估双排计格过渡到大船按列计格的节奏、9 日局羁绊强度和联锁造价，再由人类锁档。未开展 M4-3b、M4-4 或第二批资产合入。
