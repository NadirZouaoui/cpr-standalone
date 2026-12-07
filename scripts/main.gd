extends Node3D
## Entry script for the standalone CPR exercise.
##
## The exercise starts with the casualty already unresponsive on the floor and
## clear of any hazard: this lays him out, shows the opening brief, and - once
## the trainee begins - hands the scene to the CPR spine with the camera
## already on the casualty.

## Spawned rather than authored into main.tscn: the room is rebuilt on every
## .blend reimport and the editor has dropped properties out of that file
## before, so anything the exercise cannot run without is created in code.
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")
const DevMenuScript := preload("res://scripts/ui/dev_menu.gd")
const MeshProbeScript := preload("res://scripts/debug/mesh_probe.gd")
const FreeCameraScript := preload("res://scripts/debug/free_camera.gd")
const DebriefScreenScript := preload("res://scripts/ui/debrief_screen.gd")
const ChoiceCardScript := preload("res://scripts/ui/choice_card_3d.gd")
const HelpGuideScript := preload("res://scripts/ui/help_guide.gd")
const EdgeIndicatorsScript := preload("res://scripts/ui/edge_indicators.gd")
const CasualtyPillScript := preload("res://scripts/ui/casualty_pill.gd")
const CprBriefScript := preload("res://scripts/ui/cpr_brief.gd")

## CPR phase integration: the seams the CPR spine needs from its host. The
## station is instanced once here; entering the phase is deferred to the moment
## the trainee dismisses the brief (see _on_phase_changed).
var _cpr_station: CprStation = null

## The clothed casualty, as the .blend names it. `Casualty_CPR_Posed` is the
## shirt-open overlay.
const WORKER_MESH := "Boots1_002"


func _ready() -> void:
	# Before anything draws: the checklist tick and the debrief marks have no
	# glyph in the engine's own face, and only the web export shows it.
	Tokens.install_symbol_fallback()
	_spawn_pause_menu()
	_spawn_dev_menu()
	_spawn_mesh_probe()
	_spawn_free_camera()
	_spawn_debrief_screen()
	_spawn_help_card()
	_spawn_cpr_station()
	_spawn_edge_indicators()
	_spawn_casualty_pill()
	_spawn_help_guide()
	_repair_casualty_mesh()
	_lay_out_casualty.call_deferred()
	_spawn_cpr_brief()


## Puts the casualty on the floor before the brief is dismissed. Deferred so the
## imported room has finished settling; the brief covers the screen meanwhile.
func _lay_out_casualty() -> void:
	# Two frames: the room's subtree and the CasualtyRig's own deferred build
	# have both run by then.
	await get_tree().process_frame
	await get_tree().process_frame
	var casualty := get_tree().get_first_node_in_group(&"casualty") as Casualty
	if casualty == null:
		push_error("Main: no Casualty in the scene; nothing to treat.")
		return
	casualty.lay_out_for_cpr()

	# Another two frames so the CPR rig's anchors have followed the body, then
	# put the camera on the head anchor BEFORE the brief is revealed: the shot
	# behind the card is the anchored one, and nothing flies in on Begin.
	await get_tree().process_frame
	await get_tree().process_frame
	var menu := get_node_or_null("CasualtyActions")
	if menu != null and menu.has_method("preview_camera"):
		menu.preview_camera(casualty)
	var brief := get_node_or_null("CprBrief")
	if brief != null and brief.has_method("reveal"):
		brief.reveal()


func _spawn_cpr_brief() -> void:
	if has_node("CprBrief"):
		return
	var brief := CanvasLayer.new()
	brief.name = "CprBrief"
	brief.set_script(CprBriefScript)
	add_child(brief)
	brief.owner = null


## The casualty carries mesh defects that only show in the engine: coincident
## duplicate faces (one on each body's Teeth surface, which z-fights into the
## dark spot on the open mouth) and vertex normals on the body that light the
## shoulders as dark smudges. The clothing's shading is a separate problem,
## fixed at import in scripts/import/casualty_clothing_shading.gd.
##
## casualty_cpr.gd already carried the geometry half of this, but only ran it
## when the compressions phase built it - so every earlier beat of the exercise
## showed the broken mesh, and the casualty is in plain sight from the moment
## the trainee turns round. Running it here means what is on screen is the
## repaired mesh from the first frame; casualty_cpr.gd calling it again later
## finds the work already done.
##
## tools/check_casualty_geometry.tscn is the regression check.
func _repair_casualty_mesh() -> void:
	var posed := CprGhost.find_node(self, CasualtyCpr.CASUALTY_CPR_MESH) as MeshInstance3D
	if posed == null:
		push_error("Main: no node named '%s'; casualty mesh not repaired." % CasualtyCpr.CASUALTY_CPR_MESH)
	else:
		CasualtyCpr.repair_mesh(posed)

	# The clothed worker - the body the trainee watches collapse and drags clear
	# - is a second mesh carrying the same defects: the metal clothing that puts
	# the black patch under each arm, two doubled faces on its teeth, and a
	# handful of inverted normals. It is skinned and animated, so it is repaired
	# in place rather than split: nothing here touches positions or weights.
	var worker := CprGhost.find_node(self, WORKER_MESH) as MeshInstance3D
	if worker == null:
		push_error("Main: no node named '%s'; worker mesh not repaired." % WORKER_MESH)
		return
	CasualtyMeshRepair.repair(worker)


func _spawn_pause_menu() -> void:
	if has_node("PauseMenu"):
		return
	var menu := CanvasLayer.new()
	menu.name = "PauseMenu"
	menu.set_script(PauseMenuScript)
	add_child(menu)


# --- The help decision -------------------------------------------------------
## The one choice card of the run: the casualty has been found unresponsive,
## and the trainee must say what comes first. This is the gotcha that replaces
## the radio's old repeating nag - the card is the only thing that ever points
## at the radio, and picking "Perform CPR" is recorded, never blocked. The
## radio stays usable whatever they pick, and `send_for_help` is graded
## whenever the call actually goes out.
## Playtest: "we're told 'the casualty is not breathing' before we do breath
## check, should be 'casualty unresponsive'." The card fires on `check_response`
## completing, which is exactly one finding earlier than the old wording claimed
## - the airway has not been opened and the look-listen-feel hold has not been
## held, so the game was announcing a result the trainee is about to be asked to
## find. Unresponsiveness is what they have actually established at this point,
## and it is on its own enough to make the call.
const HELP_HEADING := "The casualty is unresponsive. What do you do first?"
const HELP_CHOICES: PackedStringArray = ["Call for help", "Perform CPR"]

## Fires once per run. Moot once the call has gone out: a trainee who used the
## radio before the response check never sees the question.
var _help_card: Node3D = null
var _help_card_spent: bool = false


func _spawn_help_card() -> void:
	if has_node("HelpCard"):
		return
	_help_card = ChoiceCardScript.new()
	_help_card.name = "HelpCard"
	add_child(_help_card)
	_help_card.choice_made.connect(_on_help_choice)
	Events.step_completed.connect(_on_help_card_trigger)


func _on_help_card_trigger(step_id: StringName, _elapsed: float) -> void:
	if _help_card == null:
		return

	# The radio answered while the card was up: the question is over either way.
	#
	# This runs BEFORE the `_help_card_spent` guard, and that ordering is the
	# whole point. Opening the card sets `spent`, so while this branch sat under
	# the guard it could never fire on the case its own comment describes - the
	# card would still be on screen with `choice_hold` still raised, which stands
	# every casualty pill down. A trainee who answered "call for help" by walking
	# to the radio and using it, instead of by clicking the pill that only points
	# at the radio, was left with the question hanging and no body pointer to
	# open the airway, start compressions or roll the casualty over: a stuck run,
	# entered by doing the right thing. Reproduced in game.
	if step_id == &"send_for_help":
		_help_card_spent = true
		if _help_card.is_open:
			_help_card.close()
		# Unconditional: the hold is this function's to release, and leaving it
		# raised is the failure above. Lowering one that was never raised is free.
		_set_choice_hold(false)
		return

	if _help_card_spent:
		return
	if step_id != &"check_response":
		return
	if Assessment.is_complete(&"send_for_help"):
		return
	_help_card_spent = true
	_set_choice_hold(true)
	_help_card.open_in_view(HELP_HEADING, HELP_CHOICES)


## The card scores nothing of its own. It used to complete a `prioritised_help`
## step, which put a second row in the debrief saying the same thing as
## "Send for help - call 000" five seconds later - the decision and the call
## graded twice over. `send_for_help` already carries the whole weight of this,
## including its 10 s limit, so the right answer here just points at the radio
## and the wrong one is recorded against the step it actually harms.
func _on_help_choice(index: int, _label: String) -> void:
	if index == 0:
		# Choosing "call for help" does not place the call - the radio does.
		# Take every pill off the casualty and let the help guide point at the
		# bench, until send_for_help completes. The call hold goes up before the
		# choice hold comes down so the pills never flash back in between.
		var menu := get_node_or_null("CasualtyActions")
		if menu != null and menu.has_method("begin_call_hold"):
			menu.begin_call_hold()
		_set_choice_hold(false)
		Events.center_message_requested.emit(
			"Walk to the bench and use the two-way radio.",
			Tokens.ATTENTION, 4.0)
		return
	_set_choice_hold(false)
	Assessment.record_violation(&"send_for_help", "CPR started before help was called")
	Events.log_action(&"primary_survey", "Chose to perform CPR first", &"warning",
		"The call for help goes out first - one rescuer cannot run the resuscitation alone.")


## The casualty pill menu stands down while the card owns the screen, so there
## is exactly one live direction at a time.
func _set_choice_hold(on: bool) -> void:
	var menu := get_node_or_null("CasualtyActions")
	if menu != null and menu.has_method("set_choice_hold"):
		menu.set_choice_hold(on)


## The success half of the ending. Spawned here, ahead of CprStation, because
## it listens for `cpr_completed`.
func _spawn_debrief_screen() -> void:
	if has_node("DebriefScreen"):
		return
	var screen := CanvasLayer.new()
	screen.name = "DebriefScreen"
	screen.set_script(DebriefScreenScript)
	add_child(screen)


## [F10] jump-to-stage menu. Debug builds only - see DevMenu for the gate.
func _spawn_dev_menu() -> void:
	if has_node("DevMenu"):
		return
	var menu := CanvasLayer.new()
	menu.name = "DevMenu"
	menu.set_script(DevMenuScript)
	add_child(menu)

## [F8] reports the render triangle under the crosshair, and whether anything
## is z-fighting with it. Debug builds only - see MeshProbe for the gate.
func _spawn_mesh_probe() -> void:
	if has_node("MeshProbe"):
		return
	var probe := Node.new()
	probe.name = "MeshProbe"
	probe.set_script(MeshProbeScript)
	add_child(probe)


## Fly-through inspection camera, toggled from the [F10] menu. Debug builds
## only - see FreeCamera for the gate.
func _spawn_free_camera() -> void:
	if has_node("FreeCamera"):
		return
	var cam := Node.new()
	cam.name = "FreeCamera"
	cam.set_script(FreeCameraScript)
	add_child(cam)


## Screen-edge arrows to the yellow beacons and the live pills when they are
## out of view. See edge_indicators.gd.
func _spawn_edge_indicators() -> void:
	if has_node("EdgeIndicators"):
		return
	var layer := CanvasLayer.new()
	layer.name = "EdgeIndicators"
	layer.set_script(EdgeIndicatorsScript)
	add_child(layer)
	layer.owner = null


## The "Interact with casualty" pill. See casualty_pill.gd.
func _spawn_casualty_pill() -> void:
	if has_node("CasualtyPill"):
		return
	var pill := Node.new()
	pill.name = "CasualtyPill"
	pill.set_script(CasualtyPillScript)
	add_child(pill)
	pill.owner = null


## [H] Help: the standing chip, the what-to-do-now card and the guide arrow,
## plus the idle nudge. Client feedback 23 Sep 2026 - a tester stalled after the
## drag with the only live direction off screen. See help_guide.gd.
func _spawn_help_guide() -> void:
	if has_node("HelpGuide"):
		return
	var guide := CanvasLayer.new()
	guide.name = "HelpGuide"
	guide.set_script(HelpGuideScript)
	add_child(guide)
	guide.owner = null


## Seam 1 (CPR_CONTRACT.md section 9): instance CprStation once. Entering the
## phase itself is deferred to Events.phase_changed reaching PRIMARY_SURVEY
## (see _on_phase_changed) rather than happening here — the station has to
## exist before that phase arrives, but must not start the spine before it.
func _spawn_cpr_station() -> void:
	if has_node("CprStation"):
		return
	_cpr_station = CprStation.new()
	_cpr_station.name = "CprStation"
	add_child(_cpr_station)
	Events.phase_changed.connect(_on_phase_changed)
	Events.step_completed.connect(_on_step_completed)
	Events.breathing_checked.connect(_on_breathing_checked)
	Events.cpr_completed.connect(_on_cpr_completed)


## Seam 1's other half: the brief's Begin button moves the phase to
## PRIMARY_SURVEY, which is what starts the CPR spine. enter_cpr_phase() is
## idempotent, so a re-entrant phase_changed cannot restart it.
##
## The trainee then starts already at the casualty: the treatment menu is
## opened for them, which takes the CPR camera onto the head anchor with the
## body pointers up - exactly what clicking the casualty would have done.
func _on_phase_changed(_previous: int, current: int) -> void:
	if current != SimState.Phase.PRIMARY_SURVEY or _cpr_station == null:
		return
	_cpr_station.enter_cpr_phase()
	_open_treatment_view()


func _open_treatment_view() -> void:
	# The camera is already on the anchor (see _lay_out_casualty); this adds the
	# body pointers. open_instant() falls back to a cut if the preview never ran.
	var casualty := get_tree().get_first_node_in_group(&"casualty") as Casualty
	var menu := get_node_or_null("CasualtyActions")
	if casualty != null and menu != null and menu.has_method("open_instant"):
		menu.open_instant(casualty)
	elif casualty != null:
		Events.casualty_actions_requested.emit(casualty)


## Seam 2, halved — and re-pointed. This is the backstop that guarantees the CPR
## phase has started even if the PRIMARY_SURVEY `phase_changed` landed before
## _spawn_cpr_station() ran; losing that race left current_state at -1 and the
## CPR camera never engaged (ARCHITECTURE.md §2). enter_cpr_phase() is idempotent,
## so a second call is free.
##
## It used to hang off `chest_exposed`. That step now happens AFTER the first
## compression set (the client asked for compressions with the shirt on, then the
## shirt open for the pads), which is far too late to be a safety net for a phase
## whose first beat is the breathing check — and firing enter_cpr_phase() that
## late, on a run where the phase somehow had not started, would have reset the
## metrics mid-procedure. Re-pointed at `breathing_checked` rather than deleted,
## because the phase_changed hook is the one that loses the race and something
## has to cover it.
##
## The real fix for that race is in CprStation.begin_breathing_check(), which now
## arms the phase itself if nothing else has: the "Check for breathing" body
## pointer is the door into the spine, so it is the honest place for the guard.
## This hook is the belt to that pair of braces.
##
## What it does not do is start the breathing check. That used to fire off
## `chest_exposed`, which forced the trainee to open the shirt before the airway
## could be assessed — the wrong way round for DRSABCD. The "Check for breathing"
## body pointer (scripts/ui/casualty_action_menu.gd) owns that trigger.
func _on_step_completed(step_id: StringName, _elapsed: float) -> void:
	if step_id == &"breathing_checked" and _cpr_station != null:
		_cpr_station.enter_cpr_phase()


## CPR_CONTRACT.md section 5: `breathing_checked` scores full/zero on its own
## and fires long before `cpr_completed` does (BREATHING_CHECK is the second
## CPR state; cpr_completed is the last), so it is graded straight off
## Events.breathing_checked rather than waiting for the whole spine to
## finish. An aborted hold re-prompts without emitting (CPR_CONTRACT.md
## §4.1), so every real emission earns the step.
func _on_breathing_checked(_breathing: bool) -> void:
	Assessment.complete(&"breathing_checked")


## CPR_CONTRACT.md section 5's other two steps, both graded once the whole
## spine finishes, and both now scored the way that section actually asks for:
## `cpr_performed` scaled by `pct_in_depth`, `aed_used` halved per incorrect
## pad site. Assessment.complete() takes a quality factor for exactly this.
##
## Before that existed the pair could only be marked done or failed, so the
## real performance went to the transcript and the score saw none of it - a
## set of forty compressions at 0% in depth scored the same fifteen points as
## forty good ones, which is the one thing a CPR trainer must not do. The
## transcript lines below are unchanged; they now explain a number the score
## already reflects rather than standing in for it.
func _on_cpr_completed(metrics: Dictionary) -> void:
	var pct_in_depth: float = metrics.get("pct_in_depth", 0.0)
	Assessment.complete(&"cpr_performed", pct_in_depth)
	Events.log_action(&"resuscitation",
		"Compression quality",
		&"ok" if pct_in_depth >= 0.75 else &"warning",
		"%.0f%% of compressions in depth, %.0f%% in rate over %d rep(s).%s" % [
			pct_in_depth * 100.0,
			metrics.get("pct_in_rate", 0.0) * 100.0,
			metrics.get("total_compressions", 0),
			" Fast-forward was used." if metrics.get("assisted", false) else "",
		]
	)

	# "Halved per incorrect pad site" (CPR_CONTRACT.md section 5), which lands
	# on zero at two wrong pads - the case the contract calls out explicitly.
	# Completed rather than failed even then: the AED was deployed and the
	# shock was delivered, so the step happened and satisfies what follows it.
	# It just earns nothing, and the contract is equally explicit that this is
	# never a fatal violation - that is reserved for the rescuer dying.
	var pad_errors: int = metrics.get("pad_errors", 0)
	Assessment.complete(&"aed_used", pow(0.5, float(pad_errors)) if pad_errors < 2 else 0.0)
	Events.log_action(&"resuscitation",
		"Pad placement",
		&"ok" if pad_errors == 0 else &"warning",
		"%d of 2 pads placed correctly." % int(metrics.get("pads_correct", 0))
	)


# Escape used to toggle the pointer lock here so an editor run was escapable.
# The pause menu owns that key now and releases the pointer itself by opening
# a blocking UI, so the two must not both answer it.
