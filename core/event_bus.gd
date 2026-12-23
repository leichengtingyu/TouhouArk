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

## 以当前占格对象为键，供独立的家具表现同步开合。
signal portal_states_changed(states: Dictionary)
signal portal_crossed(grid: GridModel, entrance: Vector2i, exit: Vector2i)

## 结构建造实际扣费并落地后派发。
signal structure_built

## 一个方块成功占格。block_id 对应 blocks_data.json 里的 id。
signal block_placed(block_id: StringName, origin: Vector2i, occupant_id: int)

## 一个方块被移除，占格已释放。
signal block_removed(block_id: StringName, origin: Vector2i, occupant_id: int)

## 放置被拒绝。reason 取值见 GridModel.REASON_* 常量。
signal placement_rejected(reason: StringName, origin: Vector2i, size: Vector2i)

## 当前选中的建造方块发生变化（白昼建造交互）。
signal block_selection_changed(block_id: StringName)

## 请求切换当前选中的建造方块（HUD 工具栏 → 建造交互）。
signal block_selection_requested(block_id: StringName)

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

## —— M2 废料经济与建造模式 ——

## 废料余额变化。delta 为本次增减量，reason 说明来源。
signal scrap_changed(current_scrap: int, delta: int, reason: StringName)

## 建造工具模式切换（白昼工具栏）。取值见 BuildController.BuildMode。
signal build_mode_changed(mode: int)

## 建造悬停预览状态变化（白昼）。state 取值见 BuildController.PreviewState；
## reason 为拦截原因（合法时为 &"ok"），detail 为更具体的提示码（没有时为 &""）。
signal build_preview_changed(state: int, cell: Vector2i, reason: StringName, detail: StringName)

## 建造悬停预览的可达性预警（不阻断建造；空串表示无预警）。
signal build_preview_warning_changed(text: String)

## 建造 / 拆除被拒时的补充提示码（没有补充信息时不发）。
## detail 取值见 M2DeckOps.DETAIL_*。
signal placement_rejected_detail(reason: StringName, origin: Vector2i, detail: StringName)

## 船体扩建完成（M2）。cells 为新增的甲板格，kind 见 M2DeckOps 的 KIND_*。
signal hull_expanded(cells: Array[Vector2i], kind: StringName)

## 主角所在格变化（M2）。建造系统据此禁止把地面实体盖在角色脚下。
signal player_cell_changed(cell: Vector2i)

## 低级家具被危机挤毁（M2）。视觉层据此销毁对应节点。
signal furniture_crushed(occupant_id: int, cell: Vector2i)

## —— M2 Step 2 水电（积水 / 分舱 / 总电闸）——

## 积水数据发生变化（涨水 / 排水 / 瞬时灌水 / 黎明结算）。
## max_level 为全船最高分舱水位（%），tripped 为当前是否跳闸。
signal flood_updated(max_level: float, tripped: bool)

## 水密分舱拓扑重新划分完成。compartment_count 为当前分舱数量。
signal compartment_topology_changed(compartment_count: int)

## 全船总电闸跳闸：抽水泵断电、室内照明变暗。
signal breaker_tripped

## 塞钱箱长按 E 合闸成功：全船恢复供电并进入过载保护缓冲。
signal breaker_reset

## 过载保护缓冲剩余秒数变化（整秒变化或归零时触发）。
signal overload_buffer_updated(seconds_left: float)

## —— M2 Step 3a 视角控制（CameraRig）——

## 视角模式切换（&"overview" / &"follow"）。
signal camera_mode_changed(mode_name: StringName)

## 镜头当前缩放倍率变化（用于 HUD 倍率展示同步）。
signal camera_zoom_changed(zoom_value: float)

## HUD 点击视角胶囊请求切换模式。
signal camera_mode_toggle_requested

## 右键原地轻点（< 拖拽阈值）请求取消当前建造/删除工具，切回无工具态。
signal build_tool_cancel_requested

## 右键原地轻点（白昼空手态）请求直接拆除光标下的可拆设施/家具/结构。
## screen_pos 为松手时的屏幕坐标。
signal build_context_remove_requested(screen_pos: Vector2)

## 第 19 棒：[M] 搬移工具状态提示（当前锁定对象名 / 拿起提示 / 取消提示；空串表示不在搬移态）。
signal move_hint_changed(text: String)

## —— M2 Step 3b 多角色协同（数据驱动船员系统）——

## 新同伴通过里程碑/规则招募入队。card_id 对应 crew_cards.json 的 id。
signal companion_recruited(card_id: StringName, display_name: String)

## 全局船员协同指令切换（&"auto" / &"repair" / &"bail"）。
signal crew_stance_changed(stance_name: StringName)

## HUD 点击指令胶囊请求循环切换船员协同指令。
signal crew_stance_cycle_requested

## 单同伴独立职责覆写变更（M2 Step 4b）。
signal crew_member_override_changed(card_id: StringName, override_stance: String)

## HUD 船员卡被点击/选中（仅用于表现层：空闲船员的待命气泡与提示）。
signal crew_member_selected(card_id: StringName)

## —— M2 Step 3c 词条芯片与黎明协作战报 ——

## 船员触发确定性深水打滑硬直。
signal crew_slip_triggered(card_id: StringName, cell: Vector2i, slip_count: int)

## 黎明结算时生成同伴当夜协作贡献战报文本（空串表示当夜无同伴战绩）。
signal dawn_crew_report_ready(summary_text: String)

## —— M3 夜间灾害天气卡带 ——

## 白昼抽取或更新今晚天气预告。card_data 为只读卡带摘要字典。
signal weather_forecast_changed(card_id: StringName, card_data: Dictionary)

## 夜间天气状态变更（入夜激活 / 黎明停用清理）。
signal weather_state_changed(active: bool, card_id: StringName, card_data: Dictionary)

## 天气周期性芯片提前派发预警文案（由 HUD 安全区横幅展示）。
signal weather_warning(warning_text: String, card_id: StringName, duration_sec: float)

## —— M3 Step 2a 双货币（奉纳玉）与通用事件弹窗 ——

## 奉纳玉余额变化（第二货币）。delta 为本次增减量，reason 说明来源。
signal spirit_jade_changed(current_jade: int, delta: int, reason: StringName)

## 事件系统抽取并触发一张事件卡。
signal event_triggered(event_id: StringName, card_data: Dictionary)

## 独立 P 社事件弹窗打开。card_data 包含已求值的选项解锁状态与文案。
signal event_modal_opened(event_id: StringName, card_data: Dictionary)

## 独立 P 社事件弹窗关闭。option_id 为选择的选项 id（&"" 表示无选项关闭）。
signal event_modal_closed(event_id: StringName, option_id: StringName)

## 事件选项完成结算。
signal event_option_resolved(event_id: StringName, option_id: StringName, card_data: Dictionary)

## 声明式 emit_toast 效果芯片发出的轻提示。
signal event_toast(message: String, event_id: StringName)
