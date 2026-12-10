extends Node
## 全局信号总线（Autoload 单例名：EventBus）。
##
## 约定：
## - 模块之间只通过这里的信号通信，不跨层直接改别人的内部状态。
## - 本文件只声明信号，不放业务逻辑，也不缓存任何状态。
## - phase 取值见 GameCycle.Phase；reason 取值见 GridModel.REASON_* 常量。
## - 危机相关信号等黑夜危机真正落地时再补，本轮不提前占位。

## —— 网格与方块 ——

## 格子类型或占格数据发生变化（放置/移除方块、改格子类型）。
signal grid_changed

## 一个方块成功占格。block_id 对应 blocks_data.json 里的 id。
signal block_placed(block_id: StringName, origin: Vector2i, occupant_id: int)

## 一个方块被移除，占格已释放。
signal block_removed(block_id: StringName, origin: Vector2i, occupant_id: int)

## 放置被拒绝。reason 取值见 GridModel.REASON_* 常量。
signal placement_rejected(reason: StringName, origin: Vector2i, size: Vector2i)

## 当前选中的建造方块发生变化（白昼建造交互）。
signal block_selection_changed(block_id: StringName)

## —— 昼夜循环 ——

## 阶段切换。首次 start() 时 previous_phase 与 new_phase 相同。
signal phase_changed(new_phase: int, previous_phase: int)

## 进入白昼 / 黑夜 / 结算。day_index 从 1 开始。
signal day_started(day_index: int)
signal night_started(day_index: int)
signal summary_started(day_index: int)

## 倒计时整秒变化时触发（不是每帧触发）。
signal countdown_tick(phase: int, seconds_left: int)

## —— 黑夜危机 ——

## 一个危机生成。hazard_kind 见 Interactable.get_kind()。
signal hazard_spawned(hazard_kind: StringName, cell: Vector2i)

## 危机修复进度变化（0.0 ~ 1.0）。
signal hazard_repair_progress(hazard_kind: StringName, cell: Vector2i, progress: float)

## 一个危机结束。outcome：&"repaired"（修好）或 &"breached"（爆发）。
signal hazard_resolved(hazard_kind: StringName, cell: Vector2i, outcome: StringName)

## 船体完整度变化。
signal hull_changed(hull: int, hull_max: int)

## 一夜结束的战报：修复数量与是否存活。
signal night_report(repairs: int, survived: bool)
