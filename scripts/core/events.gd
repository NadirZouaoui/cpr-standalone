extends Node
## Global signal bus.
##
## Nothing in this project should reach across the tree with
## get_tree().current_scene.find_child() or has_method() probing.
## Emit here, connect here.

# --- Interaction ---------------------------------------------------------
## Raycast started/stopped pointing at something interactable.
signal focus_changed(interactable: Node)
## Player activated whatever they were looking at.
signal interacted(interactable: Node, from_position: Vector3)
## Something wants a line of text on the reticle prompt. "" clears it.
signal prompt_requested(text: String)

# --- Simulation phase ----------------------------------------------------
signal phase_changed(previous: int, current: int)

# --- Procedure / assessment ---------------------------------------------
## A checklist step was satisfied. `step_id` matches a ProcedureStep.id.
signal step_completed(step_id: StringName, elapsed: float)
## A checklist step was attempted out of order or performed wrongly.
signal step_violated(step_id: StringName, reason: String)
## A checklist step was resolved as failed and will never be completed.
## Distinct from `step_violated`, which is a mark against a step the trainee
## may still finish - this one closes it.
signal step_failed(step_id: StringName, reason: String)
## Any gradable event, correct or not. Assessment logs these verbatim.
signal action_logged(category: StringName, message: String, status: StringName, detail: String)

# --- Casualty ------------------------------------------------------------
signal casualty_state_changed(state: int)
## The rescuer knelt at the casualty; the action menu should open.
signal casualty_actions_requested(casualty: Node)

# --- Session -------------------------------------------------------------
signal simulation_started()
signal simulation_finished(passed: bool, score: int)
## Fatal safety violation - the run is over (see FailScreen).
signal fatal_violation(reason: String)

# --- UI ------------------------------------------------------------------
signal ui_opened(ui_name: StringName)
signal ui_closed(ui_name: StringName)
signal center_message_requested(text: String, color: Color, duration: float)


## Which blocking UIs are currently up. Replaces the substation project's
## habit of scanning CanvasLayer names for "pause"/"intro"/"end".
var open_uis: Dictionary = {}


func open_ui(ui_name: StringName) -> void:
	open_uis[ui_name] = true
	ui_opened.emit(ui_name)


func close_ui(ui_name: StringName) -> void:
	open_uis.erase(ui_name)
	ui_closed.emit(ui_name)


func is_ui_blocking() -> bool:
	return not open_uis.is_empty()


func log_action(category: StringName, message: String, status: StringName = &"info", detail: String = "") -> void:
	action_logged.emit(category, message, status, detail)


signal cpr_phase_entered()
signal breathing_checked(breathing: bool)
signal compression_delivered(depth: float, rate: float, index: int)
signal compression_set_completed(count: int, assisted: bool)
signal aed_picked_up()
signal aed_placed()
signal aed_pad_hovered(site_name: String)
signal aed_pad_placed(slot: int, correct: bool, site_name: String)
signal stand_clear_confirmed()
signal aed_shock_delivered()
signal cpr_state_changed(from: int, to: int)
signal cpr_completed(metrics: Dictionary)
