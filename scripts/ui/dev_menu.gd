class_name DevMenu
extends CanvasLayer
## [F10] developer menu: jump straight to a named point in the exercise for
## testing, bypassing the normal lead-up.
##
## F9 was already taken - InteractionRay uses it to dump a probe of whatever
## the ray is looking at to user://interaction_probe.txt. This is F10 to
## stay out of its way.
##
## Built in code and spawned by main.gd, like PauseMenu and the rest of the
## runtime UI - see main.gd for why nothing here is authored into main.tscn.
##
## Debug builds only. This reaches straight into SimState/Casualty
## and skips every gate the real exercise enforces - exactly what a shipped
## build must never let a trainee do.

const UI_NAME := &"dev_menu"
const TOGGLE_KEY := KEY_F10
## Clean-frame curtain. See set_hud_hidden().
const HUD_KEY := KEY_F11

## A jump target. `label` is what shows on the button; `run` is called with
## no arguments and does whatever it takes to land in that state. Add more
## entries here as more stages need a quick way in - nothing else about
## this menu needs to change.
var _stages: Array[Dictionary] = []

var _root: Control
## The clean-frame entry, kept so its label can say which way it will go.
var _hud_button: Button = null


func _ready() -> void:
	set_process(false)
	if not OS.is_debug_build():
		# Still built so a debug export can use it, but inert in anything
		# that reaches a trainee.
		set_process_unhandled_input(false)
		return
	set_process(true)

	layer = 95  # Above the HUD (5), below the fail screen (100).
	process_mode = Node.PROCESS_MODE_ALWAYS

	_stages = [
		{
			"label": "Primary survey (casualty on the floor, treatment pointers next)",
			"run": _warp_to_primary_survey,
		},
		{
			"label": "CPR: airway open (breathing check next)",
			"run": _warp_to_airway_open,
		},
		{
			"label": "CPR: shock delivered — final compressions (randomized run)",
			"run": _warp_to_final_compressions,
		},
		{
			"label": "Free camera (fly) — WASD, Space/Ctrl, Shift fast, wheel speed",
			"run": _toggle_free_camera,
		},
		{
			"label": "Hide all HUD (pills, prompts, objective arrow) — [F11]",
			"run": _toggle_hud,
			"id": &"hud",
		},
	]

	_build()
	_root.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	# The curtain is worth a key of its own: its whole use is looking at the
	# room with nothing over it, and opening a menu to lift it puts the largest
	# piece of UI in the project on the frame you were trying to see.
	if key.keycode == HUD_KEY:
		get_viewport().set_input_as_handled()
		_toggle_hud()
		return

	if key.keycode != TOGGLE_KEY:
		return

	get_viewport().set_input_as_handled()
	if is_open():
		close()
	else:
		open()


func is_open() -> bool:
	return _root != null and _root.visible


func open() -> void:
	if is_open():
		return
	_root.visible = true
	Events.open_ui(UI_NAME)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not is_open():
		return
	_root.visible = false
	Events.close_ui(UI_NAME)


# =============================================================================
# Stages
# =============================================================================
func _run_stage(entry: Dictionary) -> void:
	close()
	(entry["run"] as Callable).call()


## The state the exercise starts in once the brief is dismissed: casualty laid
## out on the floor, clock running, primary survey open. Closes the brief if it
## is still up. Idempotent - laying out and entering the phase both are.
func _warp_to_primary_survey() -> Casualty:
	_force_close_blocking_screens()
	var casualty := _find_casualty()
	if casualty == null:
		push_warning("DevMenu: no Casualty in the scene; cannot warp.")
		return null
	casualty.lay_out_for_cpr()
	if SimState.is_preamble():
		SimState.begin_exercise()
	await _wait_frames(3)
	Events.center_message_requested.emit(
		"Dev warp: primary survey.", Tokens.WARNING, 2.0
	)
	return casualty


## Lands where the breathing check is the next thing the trainee does, skipping
## the fire check, the response check and the radio.
##
## It used to expose the chest to get here, because `chest_exposed` was what
## started the CPR spine. The 3 Sep reorder moved the shirt to between the two
## compression sets (client item 5), so exposing it now would be an out-of-order
## step that also robs EXPOSE_CHEST of its only exit — the station skips the
## state when the shirt is already open, which is correct but makes this warp
## silently miss the beat it exists to reach.
##
## What actually gates the breathing pill now is a completed response check plus
## an open airway, with the spine still at STATE_PRIMARY_SURVEY, so that is what
## this sets up. `send_for_help` goes with them: it is `airway_opened`'s
## prerequisite, and leaving it open would mark a warp-created run out of order
## on a step the trainee never saw.
func _warp_to_airway_open() -> void:
	var casualty := await _warp_to_primary_survey()
	if casualty == null:
		return

	casualty.check_response()
	Assessment.complete(&"send_for_help")
	Assessment.complete(&"call_for_aed")
	casualty.open_airway()

	Events.center_message_requested.emit(
		"Dev warp: airway open, breathing check next.", Tokens.WARNING, 2.5
	)


## Lands in COMPRESSIONS_2 — the last compression set, right after the AED
## shock — with every earlier checklist step completed in a randomized order,
## so the debrief that closes the run shows a different mix of out-of-order,
## late and missed marks each time. Deliver the final set (10 reps, or the
## debug fast-forward) and the debrief screen appears.
##
## The CPR spine is driven by emitting the same Events facts a real
## playthrough produces, in order — the same route cpr_headless_test.gd takes
## — so the station, panel, camera and voice all move exactly as they would
## have. The checklist steps, by contrast, are completed directly through
## Assessment: their order (and occasional absence) is the randomness being
## tested. compressions_armed is left off after the shock, exactly as a real
## run leaves it: the post-shock pills — "Start compressions" beside the
## signs-of-life gotcha — are the beat this warp is most often used to look at.
func _warp_to_final_compressions() -> void:
	var casualty := await _warp_to_primary_survey()
	if casualty == null:
		return

	var station := CprStation.get_current()
	if station == null:
		push_warning("DevMenu: no CprStation; cannot drive the CPR spine.")
		return

	await _randomize_checklist()

	station.enter_cpr_phase()  # idempotent; covers a lost phase_changed race
	# The spine's idle is STATE_PRIMARY_SURVEY now, not EXPOSE_CHEST — that
	# state moved to after the first set. Testing for the old one meant the
	# breathing check never started and the warp stalled before it began.
	if station.current_state == CprStation.STATE_PRIMARY_SURVEY:
		station.begin_breathing_check()
	Events.breathing_checked.emit(false)
	await _wait_frames(5)

	# The two new assessment beats (client items 6 and 7) sit between the
	# breathing check and the first set, and each owns a checklist step. Driven
	# here rather than left to _randomize_checklist(), so the spine walks the
	# real route and the debrief reports them as performed in order.
	station.begin_airway_inspect()
	await _wait_frames(5)
	station.finish_airway_inspect()
	station.complete_pulse_check()
	await _wait_frames(5)

	station.begin_compressions_early()
	await _emit_fake_set(30)

	# The shirt now comes off BETWEEN the sets, not before the phase. This is
	# the beat the whole reorder exists for, and it is the spine's only exit
	# from EXPOSE_CHEST: expose_chest() completes `chest_exposed`, and the
	# station moves on when the step lands.
	await _wait_frames(5)
	casualty.expose_chest()
	await _wait_frames(5)

	Events.aed_picked_up.emit()
	await _wait_frames(5)
	Events.aed_placed.emit()
	await _wait_frames(5)
	for slot in 2:
		var correct := randf() < 0.75
		var site := "PadSite_Correct_Upper" if slot == 0 else "PadSite_Correct_Lower"
		if not correct:
			site = "PadSite_Wrong_0%d" % randi_range(1, 3)
		Events.aed_pad_placed.emit(slot, correct, site)
		await _wait_frames(5)
	await _wait_frames(10)
	Events.aed_shock_delivered.emit()

	Events.center_message_requested.emit(
		"Dev warp: shock delivered — final set, then recovery, injuries, handover.",
		Tokens.WARNING, 3.5
	)


## Shuffles every still-open checklist step (the CPR spine owns four of them
## and completes them itself) and closes most of them in that random order,
## with gaps so the timestamps differ. Randomly drops the odd step entirely.
func _randomize_checklist() -> void:
	const SPINE_STEPS: Array[StringName] = [
		&"chest_exposed", &"breathing_checked", &"cpr_performed", &"aed_used",
		# The 3 Sep reorder gave the spine two more of its own: the airway
		# inspection and the pulse check are driven by the warp itself, above.
		&"airway_inspected", &"pulse_checked",
		# And Task 6 gave it four that come AFTER this warp lands. Randomly
		# completing them here would mark the recovery beats done before the
		# trainee reaches them, and pre-completing `recovery_position` in
		# particular would make a refused roll look like a successful one.
		&"signs_of_life", &"recovery_position", &"injuries_checked", &"handover",
	]
	var pending: Array[StringName] = []
	for id in Assessment.order:
		if Assessment.is_resolved(id) or SPINE_STEPS.has(id):
			continue
		pending.append(id)
	pending.shuffle()
	for id in pending:
		if randf() < 0.15:
			continue
		Assessment.complete(id)
		await get_tree().create_timer(randf_range(0.1, 0.6)).timeout


## One compression set's worth of reps at randomized quality — roughly three
## in four in spec — so the debrief's depth/rate percentages have something
## non-trivial to show. Spaced a few frames apart like real reps rather than
## dumped in one tick, so the panel's counter animates.
func _emit_fake_set(count: int) -> void:
	for i in count:
		var depth := randf_range(0.75, 0.95) if randf() < 0.75 else randf_range(0.40, 0.74)
		var rate := randf_range(100.0, 120.0) if randf() < 0.75 else randf_range(80.0, 99.0)
		Events.compression_delivered.emit(depth, rate, i)
		await _wait_frames(2)
	Events.compression_set_completed.emit(count, false)


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Not a stage jump — a view toggle that leaves the exercise's state alone.
## Sits in the same list because this menu is already the one place a tester
## reaches for, and a second keybind for one debug tool is not worth it.
##
## Re-open F10 and pick it again to come back; the camera hands the view back
## to whatever held it, including a CPR anchor.
# =============================================================================
# Clean-frame mode
# =============================================================================
## Everything the trainee is shown ON TOP of the room, off in one keystroke -
## the objective pill and timer, the interaction prompt and reticle, the body
## pointers, the CPR key hints and hands. For screenshots, for video, and for looking at the room
## itself without the exercise drawn over it.
##
## Deliberately NOT a gameplay switch. Nothing here changes what is armed or
## what is assessed: the pointers are still solving, the prompts still fire,
## the pills a click would have landed on are still under the cursor. It is a
## curtain over the frame, so a run made behind it is still a valid run - it
## is just one where the trainee cannot see what they are being asked to do.
##
## Layer 10 and below is the whole of the overlay HUD. The blocking screens
## (brief 20, pause 90, this menu 95, debrief 99, fail 100)
## are above it and stay: hiding those would strand the run behind an invisible
## full-rect control that still eats every click.
const HUD_LAYER_CEILING := 10

## Rescan interval, seconds. The HUD is not one static set - pointers, key
## hints and the centre card are built the moment the beat that needs them
## starts, and several nodes recompute their own `visible` from their own
## state. So the curtain is re-applied on a timer rather than once, and
## anything that comes up while it is drawn goes straight back down.
const HUD_RESCAN := 0.25

var _hud_hidden: bool = false
var _hud_rescan_due: float = 0.0
## What we turned off, so nothing we did NOT turn off gets turned back on.
var _hud_hidden_nodes: Array[Node] = []


func _toggle_hud() -> void:
	set_hud_hidden(not _hud_hidden)


## The curtain, as a plain setter so a test or another dev tool can drive it.
func set_hud_hidden(hidden: bool) -> void:
	_hud_hidden = hidden
	if hidden:
		_hud_rescan_due = 0.0
		_apply_hud_curtain()
	else:
		for node in _hud_hidden_nodes:
			if is_instance_valid(node):
				node.set("visible", true)
		_hud_hidden_nodes.clear()
	_refresh_hud_button()


func _process(delta: float) -> void:
	if not _hud_hidden:
		return
	_hud_rescan_due -= delta
	if _hud_rescan_due <= 0.0:
		_hud_rescan_due = HUD_RESCAN
		_apply_hud_curtain()


func _apply_hud_curtain() -> void:
	var root := get_tree().root
	for node in root.find_children("*", "CanvasLayer", true, false):
		var canvas := node as CanvasLayer
		if canvas == self or canvas.layer > HUD_LAYER_CEILING:
			continue
		_hide_for_curtain(canvas)


func _hide_for_curtain(node: Node) -> void:
	if not bool(node.get("visible")):
		return
	node.set("visible", false)
	if not _hud_hidden_nodes.has(node):
		_hud_hidden_nodes.append(node)


## The menu is built once, so the entry says which way it will go next.
func _refresh_hud_button() -> void:
	if _hud_button == null:
		return
	_hud_button.text = "Show all HUD again — [F11]" if _hud_hidden 		else "Hide all HUD (pills, prompts, objective arrow) — [F11]"


func _toggle_free_camera() -> void:
	var cam := get_parent().get_node_or_null(^"FreeCamera")
	if cam == null:
		push_warning("DevMenu: no FreeCamera node in the scene.")
		return
	cam.toggle()


func _find_casualty() -> Casualty:
	return get_tree().get_first_node_in_group(&"casualty") as Casualty


## CasualtyActions manages its own child screens' visibility
## internally and do not listen for Events.close_ui, so closing the UI
## bookkeeping alone would leave a stale panel on screen. Each one's own
## CanvasLayer.visible is the single switch that overrides all of that at
## once, the same way _ready() and _show()/_hide() already use it.
func _force_close_blocking_screens() -> void:
	for ui_name in Events.open_uis.keys():
		Events.close_ui(ui_name)
	var brief := get_parent().get_node_or_null(^"CprBrief") as CanvasLayer
	if brief != null:
		brief.visible = false

	for node_name in [^"CasualtyActions"]:
		var n := get_parent().get_node_or_null(node_name) as CanvasLayer
		if n == null:
			continue
		if n.has_method("force_close_screens"):
			n.force_close_screens()
		n.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# =============================================================================
# Construction
# =============================================================================
func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Tokens.OVERLAY_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	panel.add_theme_stylebox_override("panel", Tokens.glass_panel())
	centre.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var title := Label.new()
	title.text = "DEV: JUMP TO STAGE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Tokens.FONT_LG)
	title.add_theme_color_override("font_color", Tokens.INK)
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Debug build only. Skips the normal lead-up - do not use this to grade a run."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", Tokens.FONT_SM)
	subtitle.add_theme_color_override("font_color", Tokens.WARNING)
	column.add_child(subtitle)

	column.add_child(HSeparator.new())

	for entry in _stages:
		var b := Button.new()
		b.text = entry["label"]
		b.custom_minimum_size = Vector2(0, 40)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", Tokens.FONT_MD)
		Tokens.style_button(b, &"neutral")
		b.pressed.connect(_run_stage.bind(entry))
		column.add_child(b)
		if entry.get("id", &"") == &"hud":
			_hud_button = b

	column.add_child(HSeparator.new())

	var close_button := Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(0, 40)
	close_button.add_theme_font_size_override("font_size", Tokens.FONT_MD)
	Tokens.style_button(close_button, &"dark")
	close_button.pressed.connect(close)
	column.add_child(close_button)

	var hint := Label.new()
	hint.text = "[F10] to close"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", Tokens.FONT_SM)
	hint.add_theme_color_override("font_color", Tokens.INK_MUTED)
	column.add_child(hint)
