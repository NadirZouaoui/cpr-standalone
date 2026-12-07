extends Node
## Coarse phase machine for the standalone CPR exercise.
##
## Deliberately coarse: fine-grained ordering lives in Assessment as
## ProcedureStep prerequisites, not as branches here. This tracks only
## "what part of the exercise are we in", for HUD, waypoints and audio.
##
## The exercise now begins with the casualty already clear of any hazard, so
## there is no kit check, hazard assessment or extraction to model. The run
## starts in PRIMARY_SURVEY and the clock starts when the trainee dismisses
## the opening brief (see begin_exercise()).

enum Phase {
	BRIEFING,       ## Opening brief up. Untimed, nothing gradeable happening.
	PRIMARY_SURVEY, ## Response, breathing, send for help, call for the AED.
	RESUSCITATION,  ## Compressions, pads, analyse, shock, resume, swap.
	RECOVERY,       ## Signs of life. Recovery position, AED left attached.
	DEBRIEF,        ## Results screen. Terminal.
}

## Everything up to and including BRIEFING is preamble: no clock, nothing
## gradeable. Anything that needs to know "has the exercise actually started"
## should compare against this rather than a specific phase.
const LAST_PREAMBLE_PHASE := Phase.BRIEFING

var phase: Phase = Phase.BRIEFING:
	set = _set_phase

## Wall-clock seconds since the exercise proper began (leaving the preamble).
var elapsed: float = 0.0

var _running: bool = false


func _process(delta: float) -> void:
	if _running:
		elapsed += delta


func _set_phase(next: Phase) -> void:
	if next == phase:
		return
	var previous := phase
	phase = next

	# The brief is untimed - the trainee is being told the scenario, not
	# assessed. Written as a crossing of the preamble boundary so that anything
	# that jumps straight past BRIEFING still starts the clock.
	if previous <= LAST_PREAMBLE_PHASE and next > LAST_PREAMBLE_PHASE:
		_running = true
		elapsed = 0.0
		Events.simulation_started.emit()

	if next == Phase.DEBRIEF:
		_running = false

	Events.phase_changed.emit(previous, next)


## Advance one phase. Ignores calls past DEBRIEF.
func advance() -> void:
	if phase < Phase.DEBRIEF:
		self.phase = (phase + 1) as Phase


## Leave the preamble and start the clock. Called once, by the opening brief.
## Lands in PRIMARY_SURVEY, which is what hands control to the CPR spine
## (main.gd enters it on this phase change).
func begin_exercise() -> void:
	if phase <= LAST_PREAMBLE_PHASE:
		self.phase = Phase.PRIMARY_SURVEY


## True while the brief is up and the clock is not running.
func is_preamble() -> bool:
	return phase <= LAST_PREAMBLE_PHASE


func is_at_least(p: Phase) -> bool:
	return phase >= p


func phase_name() -> String:
	return String(Phase.keys()[phase]).capitalize()


func reset() -> void:
	_running = false
	elapsed = 0.0
	phase = Phase.BRIEFING
