# AGENT.md — 《TouhouArk》 工程协作规范（M4-3）

## M4-3 扩展约定

- 角色的 `tags` 与 `role_tags` 分开。羁绊卡放在 `data/synergies/`，只读镜像为 `wave2_pool/data/synergies/`。SynergySystem 按 tag 或 crew_pair 取最高达成档。未知成员使彩蛋休眠。来源按卡 ID 清除后重建，禁止将派生效果再写入存档。
- 通用动态特质走 CrewTraits。repair_streak_haste 用模拟秒计时并保存层数，crisis_surge 按分舱水位或倾覆判定生效，power_guardian 的跳闸加成只随持有者所在舱移动。参数、作用域和单位见 ARCHITECTURE.md。
- `data/voyage_config.json → crew_slots.unlock_deck_thresholds` 每项一个同伴槽，默认共 7 槽，加船长为 8 人。legacy_cell_slots 保留早期双排计格口径，扩展槽按实际甲板列数。新 UI 在 1280×720 验证满编、徽章、抽屉和建造条互不遮挡。
- 墙挂联锁盘由 `data/blocks/general/` 扫描。wall_mounted 使用独立挂槽，interlock_reset_scope 为 ship 时由可用盘或故障电源启动全船复位。整次联锁只发一次 breaker_reset。缺图走 FurnitureOrnament，禁止修改 GridView。
- 吃水浮力、档位与颜色取自 `data/ship_physics_config.json`，读数及悬停提示同源。专项为 `tests/test_m4_step3_synergy_roster_selfcheck.tscn`，仍须先导入再逐场执行全部自检。

## 1. M2 历史任务目标（破板扩建、积水跳闸、多角色协同）
在**继承 M1 封板底座（`m1-gate1`）且不破坏现有 291 项自动化自检**的前提下，在白盒阶段完成三大核心玩法扩展，跑通“开局一块破板 → 白天打捞扩建 → 黑夜多角色协作抗灾”的完整玩法骨架：

1. **“开局一块破板”动态船体扩建与废料经济**：
   - 将固定两层满配沙盒演进为可成长船体：第 1 天仅激活画布底部中央的一小块破旧初始平台（如 `4×2` 破纸箱/木板，其余区域为 `VOID` 海面）。
   - 引入基础资源 **废料（Scrap）**：黑夜修复危机与度过夜晚可获得废料；白昼建造模式支持消耗废料将相邻 `VOID` 扩建为新甲板（`FLOOR`）、架设跨层梯子（`LADDER`），并支持拆除回收部分废料。
   - **舷窗动态外推**：随着船体向外/向上扩建，船体左右外侧边缘的舷窗（`WINDOW`）自动同步外推或允许在当前船体左右外缘布设（同时保留 `GridModel` 默认接口向后兼容，确保 M1 核心自检不挂）。
2. **舱室积水与水电连锁跳闸（`FloodSystem`）**：
   - 未及时修补的破洞漏水（`hazard_leak`）会持续向所在楼层/舱室注入积水，按格或按舱室累积水位（`0.0 ~ 1.0`）。
   - **涉水惩罚**：积水达到阈值后，角色经过积水格触发额外移动减速；玩家可通过手动舀水或建造抽水设施排水。
   - **水电连锁跳闸**：新增带电功能方块（如应急灯、自动抽水泵），当积水漫过带电方块或电路危机爆发时，触发全局或局部**跳闸断电（Power Outage）**——带电设施停摆、画面进入断电暗化提示，需修复电箱/排除积水后方可恢复供电。
3. **东方多角色切换与轻量自动救火 AI**：
   - 接入 3 名东方白盒角色（参数配置于 `data/characters_data.json`，视觉仍用不同颜色与名称标签的纯色占位块）：
     - **博丽灵梦**：贴符封洞专精（修复破洞/撞窗速度显著提升）。
     - **雾雨魔理沙**：高机动与电路专精（基础移速更快，修复电路/跳闸更快）。
     - **河城荷取**：工程与水战专精（免疫积水减速，扩建甲板/修复设施消耗降低或效率提升）。
   - **自由切换与轻量协同**：黑夜阶段按 `Tab` 键（或点击角色头像/快捷键）无缝切换当前主控角色；未被玩家直接操控的其余角色运行轻量状态机 AI——自动寻路前往可达的最近危机并执行修复（受 `GridModel` 阻挡与梯子连通性约束，不穿墙、不瞬移）。

**严格范围边界（M2 不做）**：
- 不要提前替换正式美术立绘、AI 拼贴贴图或复杂动画帧（M3 再做）。
- 不要提前写复杂水面波纹 Shader、实时光照投影或全套音效/BGM（M3 再做）。
- 不要引入复杂剧情对话树、多周目存档系统、局外天赋树或数值膨胀系统。

---

## 2. 核心架构铁律：游戏机主板与游戏卡带分离（Head First 数据驱动原则）
全项目所有新增与演进系统（包括但不限于：自机与同伴、弹窗事件、家具设施、灾害天气、词条与道具）必须严格遵守以下永久工程宪章：

### 2.1 游戏卡（主板 / 卡带 / 芯片）分离四铁律
1. **主板零内容硬编码**：底层系统脚本（如 `core/*`、`entities/crew/*`）只面向统一接口与数据 Schema 编程，严禁出现具体角色名/事件名/家具名的 `if id == "xxx"` 业务逻辑；默认自机、可招募名单与属性倍率一律由数据卡与读卡器提供。
2. **内容即数据卡**：新增角色、事件、设施、词条等内容一律通过 `data/*.json` 标准数据卡定义注入，扩展内容无需修改底层引擎代码。
3. **特殊效果参数化芯片化**：特色玩法与差异化能力抽象为可复用、带参数的通用行为模块（如 `traits` 行为芯片），由数据卡组合挂载，禁止为单个内容写死特化分支。
4. **虚拟测试卡验收**：任何新增数据驱动系统都必须在无头自检中动态注入虚构测试卡（例如虚构角色卡 `test_fairy` / `test_kappa_witch`），验证在**零代码改动**前提下即可完整跑通招募/调度/执行/渲染全流程。

### 2.2 全项目 6 条底层开发原则
1. **单文件防膨胀（存量冻结，增量拆层）**：单脚本超过 ~1000 行后禁止继续塞入新子系统（如 `core/grid_view.gd` 存量冻结）；新视觉与新逻辑模块一律拆为独立子节点或独立类挂载，旧文件仅作最薄协调。
2. **统一属性修正管线（Modifier Stack）**：禁止直接覆写数据卡基础值或散落手写 `*= /=`；一切增减益统一通过带 `source_id`、运算类型（`ADD` / `MULT` / `OVERRIDE`）与生命周期的 `ModifierStack` 注册并纯函数确定性重算。
3. **统一模拟时钟 + 输入优先级栈**：后续新增弹窗与系统统一遵守中枢 `sim_dt` 冻结契约，输入严格按 `模态弹窗 > HUD 按钮 > 镜头 > 世界交互` 逐层截断。
4. **声明式条件与原子效果（Trigger → Condition → Effect）**：未来弹窗事件、家具被动与环境效果一律采用通用条件积木与原子效果积木在 JSON 数据卡中拼装，禁止写死 `if event_id == "xxx"`。
5. **全域可播种确定性随机（Seeded RNG）**：严禁在 `core/` 与 `entities/` 中裸调全局 `randf()` / `randi()`；后续随机内容一律走按域隔离的 `RandomNumberGenerator` 流。
6. **纯数据状态真源 + 版本化快照契约**：持久状态严禁藏在视觉节点中，核心状态对象统一提供 `export_state()` / `import_state()`，仅引用卡片 `id` 而非硬拷贝静态表。

### 2.3 防过度设计 3 条刹车线
1. **不为整洁而停产大重构稳固旧文件**：坚持“存量冻结、增量隔离”，绝不为了代码洁癖去推翻已通过回归测试的稳固存量代码。
2. **坚持 `JSON + Registry Schema 校验`**：保持无头测试与热调参的简洁性，不强迁 `.tres` Custom Resource。
3. **克制底层复杂度**：在白盒与核心机制阶段不过早引入 ECS、重型对象池或多线程优化。

### 2.4 内容资产分层与防膨胀规范（M3+ 硬纪律）
1. **单文件防膨胀红线**：单个 JSON 卡包严格控制在 **500 行以内（约 5–15 张卡）**；禁止把同类型卡无限塞入单个巨型 JSON 文件。
2. **事件卡三层结构**：采用 `data/events/<pool>/<theme_pack>.json`（L1 事件总仓 → L2 触发池 `salvage / day_start / milestone` → L3 主题包），全部卡包统一包裹为 `{ "version": 1, "cards": [ ... ] }`，经 `core/card_loader.gd` 按相对路径字典序确定性加载并拦截跨文件重复 `id`。
3. **后续扩量分仓路径**：家具扩量切 `data/blocks/<category>.json`，角色扩量切 `data/crew/<card_id>.json`（允许单卡对象 `{ "id": "..." }`），统一经 `core/card_loader.gd` 读入。
4. **美术目录域分层（严禁 `batch4+`）**：`assets/sprites/batch1~3/` 历史存量只读冻结、禁止修改或挪动；严禁新建 `batch4 / batch5` 等按时间批次命名的目录，新美术一律按业务域分层（如 `assets/sprites/events/{generic,special,weather}/`、`assets/sprites/blocks/{utility,milestone}/`、`assets/sprites/crew/<card_id>/`）。
5. **跨轨合入备忘（只读）**：第二批资产镜像位于 `E:\TouhouArk_ArtStaging\wave2_pool\`，目录与主工程 `data/` 和 `assets/` 对应。暂存区 `milestone_recruit_<id>.json` 合入时映射为 `data/events/milestone/crew_unlock/<id>.json`。`data/blocks/general/` 已由 `entities/blocks/block_catalog.gd` 自动扫描。本备忘不触发合入或加载。
6. **海面和船体外饰**：M4-UX3 通过独立节点接入 `data/sea_visual_config.json`。船首、船尾 PNG 路径仅登记在 `data/art_manifest.json` 的 `hull_ornaments` 中，缺图自动绘制木刻轮廓。保持 `core/grid_view.gd` 冻结，详见 ARCHITECTURE.md。

---

## 3. 风格与设计原则（《Head First》+ 荒诞拼贴）
1. **封装变化点**：将扩建费用、废料产出、积水上涨速率、跳闸阈值、角色移动/修复倍率等参数全部抽离到 `data/*.json`（如 `m2_config.json`、`characters_data.json`、`blocks_data.json`），严禁硬编码散落。
2. **多用组合，少用深层继承**：设备能力（如“耗电工作 `PoweredComponent`”、“自动排水 `DrainComponent`”、“阻挡/减速”）与角色行为（“玩家输入驱动” vs “轻量 AI 决策驱动”）必须通过组件/策略组合实现，禁止写深层角色继承树。
3. **针对接口编程 & 信号解耦**：所有跨模块状态同步一律走 `EventBus` 信号（如 `scrap_changed`、`hull_expanded`、`water_level_changed`、`power_state_changed`、`active_character_changed`），禁止跨层硬编码节点路径。
4. **视觉与逻辑严格分离（为 M3 荒诞拼贴留接口）**：水位高度、断电状态、角色朝向/动作状态均由数据层维护；视觉层只做纯色块/遮罩/标签渲染，保证 M3 替换“不遮丑的 AI 拼贴图”时零逻辑改动。
5. **保持荒诞恶搞的弹性**：方块命名、状态提示与测试数据可保留东方恶搞幽默感（如“野生鱼奶破纸箱”“塞钱箱发电机”“阴阳玉堵漏符”），但代码结构必须克制、清晰、可单测。

---

## 3. 技术栈与工程约定（继承 M1 底座，严禁破坏兼容性）
- **引擎**：Godot 4.7.2.stable（2D 节点体系，GDScript）。
- **已封板 M1 核心底座（必须复用，修改需保持向后兼容）**：
  - `EventBus`（`core/event_bus.gd`）：Autoload 全局信号总线，脚本内**禁止**声明 `class_name`。
  - `ConfigLoader`（`core/config_loader.gd`）：统一加载与校验 JSON 配置。
  - `GridModel`（`core/grid_model.gd`）：唯一空间真源（原点左上、y 轴向下）。**兼容性红线**：M1 核心自检包含“禁止在非最外圈设置 `WINDOW`”的负向用例，扩展动态船体边缘舷窗时，必须通过新增开关或独立方法实现，不得破坏现有默认 `set_cell_type` 校验逻辑。
  - `GameCycle`（`core/game_cycle.gd`）：`DAY` / `NIGHT` / `SUMMARY` 状态机。
  - `GridView`（`core/grid_view.gd`）& `DeckLayout`（`core/deck_layout.gd`）：纯只读网格渲染与船体结构辅助查询。
  - `HazardManager`（`entities/hazards/hazard_manager.gd`）& `Interactable`（`entities/hazards/interactable.gd`）：危机生成、修复契约与夜间战报。
- **脚本与场景规范**：
  - 强类型注解（`Vector2i`、`float`、`Array[...]`），所有寻路与扩展操作必须做越界与可达性保护。
  - 新建 `.tscn` 场景时**严禁手写伪造 `uid://` 字符串**，交由 Godot 导入时自动生成。
- **推荐目录结构**：

    res://
    ├── core/       # GridModel, GridView, DeckLayout, GameCycle, EventBus, ConfigLoader, FloodSystem
    ├── entities/
    │   ├── blocks/     # BlockDefinition, BlockCatalog, BlockVisual, 功能组件(供电/排水)
    │   ├── player/     # 角色实体、角色目录、主控输入策略与轻量救火 AI 策略
    │   └── hazards/    # Interactable, 漏水/撞窗/电路危机, HazardManager
    ├── data/       # m1_config.json, m2_config.json, blocks_data.json, characters_data.json
    ├── scenes/     # sandbox_mvp.tscn, build_controller.gd, hud.gd
    └── tests/      # M1 回归自检(4套) + M2 增量自检

---

## 4. 状态交接规范（STATUS.md）
- **开工前**：先读取根目录的 `STATUS.md`，确认当前里程碑与子步骤与已知事项，避免重复修改已跑通的模块。
- **收工前**：每次完成本轮编码后，主动更新根目录的 `STATUS.md`（严格控制在 20 行以内，防止膨胀），只保留四项：
  1. 当前所处里程碑与子步骤（如 `M2 Step 1`）
  2. 已创建/修改的核心文件清单
  3. 当前已知报错或待在 Godot 编辑器手动验证的事项
  4. 下一步明确动作

---

## 5. 回归自检约定（291 项 M1 基线 + M2 增量自检）
- **本地 Godot 控制台路径**：`D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
- **运行约束**：所有自检必须通过加载 `.tscn` 场景运行，**禁止使用 `--script` 模式**（该模式不会加载 Autoload `EventBus`，会导致编译失败）。
- **硬性验收**：无头导入退出码必须为 0。逐场完整捕获 stdout 与 stderr，全部 `tests/*.tscn` 必须同时满足 `exit code == 0`、`0 failed`、0 条 `SCRIPT ERROR`、0 条运行时 `ERROR:`。缺失结果行或任一条件不满足均不得通过，禁止仅凭断言统计验收。
- **改完必跑全量回归**：每次新增或修改脚本后，必须按顺序执行无头导入检查与全部回归自检场景：
  1. `D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe --headless --path E:\TouhouArk --import`
  2. `D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe --headless --path E:\TouhouArk res://tests/test_core_selfcheck.tscn`（期望 `61 passed, 0 failed`）
  3. `D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe --headless --path E:\TouhouArk res://tests/test_build_selfcheck.tscn`（期望 `38 passed, 0 failed`）
  4. `D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe --headless --path E:\TouhouArk res://tests/test_night_selfcheck.tscn`（期望 `44 passed, 0 failed`）
  5. `D:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe --headless --path E:\TouhouArk res://tests/test_m1_e2e_smoke.tscn`（期望 `148 passed, 0 failed`）
  6. 逐套运行其余全部 `res://tests/*.tscn` 自检场景，确认全部 `0 failed` 且无解析报错后，再更新 `STATUS.md` 并交付。
