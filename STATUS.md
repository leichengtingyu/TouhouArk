# STATUS.md · TouhouArk 交接

## 当前里程碑
- M4-UX1 宽屏与核心 UI，基线 681d8a7（m4-step2-clean），待人类锁档。

## 核心文件
- project.godot、core/camera_rig.gd、scenes/ 下 HUD、读数、行动区、同伴条、导航与 F1 适配 1280×720。
- special_build_drawer.gd、blueprint_unlock_modal.gd、m2_sandbox.gd 接入抽屉及登船队列。BlockCatalog / BlockDefinition 和家具 JSON 新增 hide_from_build_bar、unlock_quote。
- core/event_system.gd 与 scenes/event_modal.gd 展示未满足条件。协议详见 ARCHITECTURE.md。

## 自检与待验
- Godot 4.7.2 无头导入及 17 套场景均退出 0，3347 passed，0 failed、0 SCRIPT ERROR、0 ERROR。
- 旧 16 套 3213 项，布局断言适配逻辑视口与抽屉。新增 test_ux1_layout_selfcheck 净增 134 项。

## 下一步
- F5 目视确认全屏、缩窗、左右面板与招募弹窗交互，再由人类锁档。
