
extends Node2D
## M1 白盒测试场景：两层船舱网格 + 白昼建造 + 黑夜危机救火 + 顶部 HUD。
##
## 运行：编辑器按 F5（project.godot 已把本场景设为 run/main_scene）。
## 命令行冒烟：
##     godot --headless --path E:\TouhouArk res://scenes/sandbox_mvp.tscn --quit-after 300
##
## 阶段闭环：DAY（建造）-> NIGHT（危机 + 玩家救火）-> SUMMARY（战报）-> 下一轮 DAY（清场）。

## 玩家出生点（上层甲板地面行的左侧）。
const SPAWN_COLUMN: int = 2

var _player: Player = null
var _hazards: HazardManager = null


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

	_hazards = HazardManager.new()
	_hazards.name = "HazardManager"
	add_child(_hazards)
	_hazards.setup(config, grid)

	_player = Player.new()
	_player.name = "Player"
	add_child(_player)
	var ground_rows: Array[int] = DeckLayout.get_ground_rows(grid)
	_player.setup(grid, Vector2i(SPAWN_COLUMN, ground_rows[0]))

	var controller: BuildController = BuildController.new()
	controller.name = "BuildController"
	add_child(controller)
	controller.setup(grid, view, catalog)
	controller.set_phase(cycle.phase)

	var hud: SandboxHud = SandboxHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(catalog, cycle)
	# HUD 比建造交互晚创建，这里补一次默认选中方块的显示。
	hud.set_selected_block(controller.get_selected_id())

	_player.repair_held.connect(_on_player_repair_held)
	EventBus.phase_changed.connect(_on_phase_changed)

	cycle.start()


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	if _player == null:
		return
	_player.set_active(new_phase == GameCycle.Phase.NIGHT)
	if new_phase == GameCycle.Phase.DAY:
		_player.reset_to_spawn()


func _on_player_repair_held(delta: float) -> void:
	if _hazards == null or _player == null:
		return
	_hazards.repair_near(_player.get_grid_cell(), delta)
