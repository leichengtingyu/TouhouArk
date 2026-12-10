
extends Node2D
## M1 白盒测试场景：两层船舱网格 + 白昼建造交互 + 顶部 HUD。
##
## 运行：编辑器按 F5（project.godot 已把本场景设为 run/main_scene）。
## 命令行冒烟：
##     godot --headless --path E:\TouhouArk res://scenes/sandbox_mvp.tscn --quit-after 120
##
## 本轮范围：只做白盒可视化与白昼建造；玩家控制与黑夜危机留到后续轮次。

func _ready() -> void:
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	var catalog: Dictionary = BlockCatalog.load_all()
	var grid: GridModel = GridModel.from_config(config)
	DeckLayout.build(grid)

	var view: GridView = GridView.new()
	view.name = "GridView"
	add_child(view)
	view.setup(grid)

	var cycle: GameCycle = GameCycle.new()
	cycle.name = "GameCycle"
	add_child(cycle)
	cycle.setup(config)

	var controller: BuildController = BuildController.new()
	controller.name = "BuildController"
	add_child(controller)
	controller.setup(grid, view, catalog)
	controller.set_phase(cycle.phase)

	var hud: SandboxHud = SandboxHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(catalog, cycle)

	cycle.start()
