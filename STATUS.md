# STATUS.md · TouhouArk 交接

## 当前里程碑
- M4-2 基于 ed674f9（m4-step1-clean），标准与无尽共用 30×4 可建画布。旧档保留已有第五层，禁止继续向该层加盖。

## 核心文件
- data/ship_physics_config.json、core/ship_physics.gd、m2_deck_ops.gd、flood_system.gd 负责画布、按层报价、全船外缘压力与底舱吃水修饰器。
- scenes/m2_sandbox.gd、build_controller.gd、hud.gd、ship_readout.gd、debug_panel.gd 接入实付费用、HUD 与 F1 读数。协议见 ARCHITECTURE.md。

## 自检与待验
- Godot 4.7.2 无头导入与 16 套场景均退出 0，3213 项通过，0 failed、0 SCRIPT ERROR、0 ERROR。
- 旧 15 套实测 3158 项（原记录 3137），更新 M2 镜头和 M3 家具叠加预期。新增 test_ship_physics_selfcheck 净增 55 项。
- 待 F5 检查满宽拖看、建造报价可读性和重载、深吃水时的移动与抢修手感。

## 下一步
- 实机验收并校准 JSON 参数后由人类锁档。
