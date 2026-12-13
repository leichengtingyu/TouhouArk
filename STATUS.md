# STATUS.md · TouhouArk 交接

## 当前里程碑
- M4-3b 大船交通闭环完成，基线 c7c6d86（m4-step3-clean）。改动留在工作区待锁档。

## 核心文件
- `data/blocks/general/gap_portal_1x1.json`、BlockCatalog、PortalNetwork 接入通用 `portal_link`、墙挂配对及存档重建。
- CrewNavigator、CrewSystem 与 Player 接入带权捷径、E 键优先级、角色冷却和失效路径回退。
- PortalOverlay 与 FurnitureOrnament 接入悬停预览、开合状态和穿越微光。协议见 ARCHITECTURE.md。

## 自检与待验
- Godot 4.7.2 无头导入与全部 22 套 .tscn 退出码均为 0。3805 passed，0 failed，0 SCRIPT ERROR，0 ERROR。净增 80 项，全部来自 M4-3b 专项。
- 30 列船跨三层抢修实测步行 11.00 模拟秒，经隙间 4.70 模拟秒。人工实机试玩待验。

## 下一步
- 人工试玩确认大船上的连线可读性、提示与传送节奏，再锁档。
