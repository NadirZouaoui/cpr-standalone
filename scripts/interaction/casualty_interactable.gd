class_name CasualtyInteractable
extends Interactable
## The click target on the casualty's body.
##
## Opens the treatment menu (the body pointers in casualty_action_menu.gd).
## The one thing it never does is silently protect the trainee from a wrong
## choice: the order of the treatment is theirs, and the debrief is where they
## find out how it went.

@export var casualty: Casualty


func _ready_impl() -> void:
	if casualty == null:
		casualty = _find_casualty()
	if casualty == null:
		push_error("CasualtyInteractable '%s' has no Casualty" % name)


func _find_casualty() -> Casualty:
	var node := get_parent()
	for _i in 4:
		if node == null:
			break
		if node is Casualty:
			return node
		node = node.get_parent()
	return get_tree().get_first_node_in_group(&"casualty") as Casualty


## The name main.tscn gives the treatment-pointer controller
## (scripts/ui/casualty_action_menu.gd). Resolved by name at call time, not
## cached.
const TREATMENT_NODE_NAME := "CasualtyActions"


func prompt_text() -> String:
	if casualty == null:
		return ""
	# Nothing to offer while the trainee is already treating: the body pointers
	# are the instruction now, and a tooltip repeating "treat the casualty" over
	# the top of them is noise.
	if _treatment_open() or _cpr_in_progress() or _call_pending():
		return ""
	return "Interact with casualty"


## Deliberately asks whether a pointer is actually DRAWN, not whether the
## sequence is nominally open. A sequence with no pill on screen - the trainee
## walked back from the radio and the body anchors are out of frame - used to
## silence this prompt as well, which left them nothing to click at all.
func _treatment_open() -> bool:
	var node := get_tree().current_scene.get_node_or_null(TREATMENT_NODE_NAME)
	if node == null:
		return false
	if node.has_method("has_visible_pointer"):
		return node.has_visible_pointer()
	return node.has_method("is_open") and node.is_open()


## Whether the compression minigame is live on this casualty.
##
## Playtest: "remove 'treat casualty' when we're...treating the casualty." The
## prompt was drawn over the ghost hands, mid-set, with the count on the card
## beside it - three directions at once, and the one at the crosshair was the
## only one that was wrong.
##
## _treatment_open() does not catch it: that asks whether a body POINTER is on
## screen, and the pointers are stood down the moment the set starts because the
## minigame owns the casualty from there. `compressions_armed` is CprStation's
## own record of exactly that hand-over - not the state, which arrives off the
## breathing check before the trainee has agreed to anything, but the flag set
## when the "Start compressions" pill is taken and cleared by the shock.
##
## Deliberately narrow. Between the sets, and at every anchored beat that is not
## a running set, the prompt is still the way back into the treatment menu after
## standing up, and silencing it there is what left a trainee with nothing to
## click at all - see _treatment_open().
func _cpr_in_progress() -> bool:
	var station := CprStation.get_current()
	return station != null and station.compressions_armed


## True between answering "call for help" and placing the call on the radio.
func _call_pending() -> bool:
	var node := get_tree().current_scene.get_node_or_null(TREATMENT_NODE_NAME)
	return node != null and node.get("call_hold") == true


func can_interact() -> bool:
	return enabled and casualty != null and not _call_pending()


func _on_interact(_from_position: Vector3) -> void:
	if casualty == null or _cpr_in_progress():
		return
	Events.casualty_actions_requested.emit(casualty)
