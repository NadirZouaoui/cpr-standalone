class_name RoomProps
extends Node
## Binds the one interactive prop the exercise needs from the imported room.
##
## The room is an imported .blend, so its node tree is rebuilt wholesale on
## every reimport - anything wired in the editor would be lost, and any
## exported NodePath into it would go stale. So the binding is done in code at
## startup instead, keyed on the Blender object name. Renaming "Radio1" in
## Blender silently breaks it; _ready pushes a warning so a rename shows up on
## the first run rather than in a play test.
##
## Everything else in the room (the bench, the breaker board, the tools) is
## scenery now and is left exactly as the .blend has it.

## The imported room. NodePath rather than a Node export, because a
## hand-written .tscn needs `node_paths=PackedStringArray(...)` for Node
## references and silently drops them otherwise.
@export var room_path: NodePath = ^"../ControlRoom"

## Blender object carrying the emergency-call interaction.
const RADIO_NODE := "Radio1"
## preload rather than the class_name: a freshly added script is not in the
## global class cache until the editor rescans, and this must work from a
## headless run too.
const EMERGENCY_RADIO := preload("res://scripts/interaction/emergency_radio.gd")


func _ready() -> void:
	var room := get_node_or_null(room_path)
	if room == null:
		push_error("RoomProps: no room at '%s'." % room_path)
		return
	_bind_radio(room)


## The radio is the "send for help" step: using it places the 000 call and
## dispatches someone for the AED (see emergency_radio.gd).
func _bind_radio(room: Node) -> void:
	var mesh := room.get_node_or_null(NodePath(RADIO_NODE)) as Node3D
	if mesh == null:
		push_warning("RoomProps: no '%s' in the room - the trainee cannot call for help." % RADIO_NODE)
		return
	var radio := EMERGENCY_RADIO.new()
	radio.name = "Interact"
	# Set before add_child: Interactable._ready() warns on a missing id, and
	# _ready_impl() runs after that check.
	radio.id = &"emergency_radio"
	radio.display_name = "Two-way Radio"
	mesh.add_child(radio)
	for body in _bodies(mesh):
		body.collision_layer |= 2


func _bodies(root: Node) -> Array[CollisionObject3D]:
	var out: Array[CollisionObject3D] = []
	if root is CollisionObject3D:
		out.append(root)
	for child in root.get_children():
		out.append_array(_bodies(child))
	return out
