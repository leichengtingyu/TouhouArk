# STATUS.md · TouhouArk 交接

## 当前里程碑
- M4-UX3 动态海面与船体外饰，基线 78bf289（m4-ux2-clean），未提交、未打新标签。

## 核心文件
- m2_sandbox 挂载 ukiyoe_sea_backdrop.gd、ukiyoe_sea.gdshader 和 ship_hull_ornament.gd。sea_visual_config.json 管理天色、天气芯片、浪带与吃水，art_manifest.json 预留两端 PNG。
- camera_rig.gd 总览容纳船首船尾，night_feedback.gd 战报动态避开结算横幅和 F1。AGENT.md、ARCHITECTURE.md 同步 wave2_pool/ 只读约定。

## 自检与待验
- Godot 4.7.2 无头导入及 19 套场景退出码均为 0。3489 passed，0 failed、0 SCRIPT ERROR、0 ERROR。既有 3418 项保留，test_ux3_sea_hull_selfcheck 净增 71 项。
- 已检查白昼、雷暴、深吃水和黎明战报截图。OpenGL 预览正常，Vulkan 可出图但本机缺 WeGame、Epic 覆盖层 JSON。

## 下一步
- 人工复核连续动画与海况过渡后锁档。M4-UX4 的通用家具扫描和 M4-3 留待后续。
