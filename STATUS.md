# STATUS.md · TouhouArk 交接

## 当前里程碑
- M4-UX4 完成，M4-UX 阶段收口。基线 c01a850（m4-ux3-clean），未提交、未打新标签。

## 核心文件
- BlockCatalog 扫描 data/blocks/general/ 的 4 张新卡。furniture_space、grid_model、m2_deck_ops、build_controller、flood_system、ship_physics 处理空间、供电、退款与吃水。
- art_manifest、furniture_ornament、hud、dawn_report、night_feedback 接入进阶抽屉、木刻占位与战报。sea_visual_config、ukiyoe_sea_backdrop、sea_ecology、ship_hull_ornament 负责海面与舷窗。协议见 ARCHITECTURE.md。

## 自检与待验
- Godot 4.7.2 无头导入与全部 20 套场景退出码均为 0。3577 passed，0 failed、0 SCRIPT ERROR、0 ERROR。既有 3489 项保留，test_ux4_furniture_atmosphere_selfcheck 新增 88 项。
- 已复核 1280×720 OpenGL 初始、抽屉、四件家具、雷暴、黎明与 F1 截图。四件新家具使用程序化图案，PNG 为可选项。

## 下一步
- 人工试玩评估进阶家具造价与重载曲线、连续雨浪和战报阅读时间，确认后由人类锁档。M4-3 尚未开始。
