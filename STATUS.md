# STATUS.md · TouhouArk 交接

## 当前里程碑

- M4-1 基于 7103af5 完成全员自选船长、开局物资加成协议和动态招募。8 位正式船长使用同一套初始物资和甲板。

## 模块与内容

- CrewCardRegistry、CrewSystem、Player 与 CaptainFormView 装配所选船长的数据、特质、姿态和专武资格。
- NavigationOverlay、VoyageSession、SaveManager 与 F1 同步船长选择、正式存档及指定种子重开。
- 复用 milestone_recruit_reimu，登记并使用灵梦登船图 v3。选中的船长由在船条件排除出招募池。

## 验证与交接

- M4-1 自检覆盖全部船长、768×640 滚动布局、虚构卡带加成、非灵梦开局招募、F1 重开及新旧存档。
- Godot 4.7.2 无头导入退出 0。15 套自检，3137 通过（净增 74），0 失败、0 SCRIPT ERROR、0 ERROR。
- 待人工验收并锁档。
