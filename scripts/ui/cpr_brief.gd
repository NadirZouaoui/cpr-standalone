extends CanvasLayer
## The opening brief: the scenario in a few lines, the controls, and a Begin
## button that starts the exercise clock.
##
## Everything the trainee needs before the run and nothing the run is about to
## assess - it names the situation and the controls, not the procedure.
##
## Built in code like the rest of the UI so the layout stays reviewable in diff
## form. A pure view: it never grades and never touches Assessment. Pressing
## Begin calls SimState.begin_exercise(), which main.gd is listening for.

const BRIEF_UI := &"cpr_brief"
const PICTURE := preload("res://textures/UI/brief_cpr.png")
const PICTURE_ASPECT := 1383.0 / 868.0
const PICTURE_HEIGHT := 150
const PANEL_WIDTH := 760
const KEY_COLUMN_WIDTH := 190
const TEXT_COLUMN_WIDTH := 500
const SCREEN_MARGIN := 32

## The scenario. Says out loud that the area is safe, so there is no
## hazard-shaped question hanging over the first move, and that the run is
## timed and graded on order with nothing stopping a wrong move.
@export_multiline var scenario: String = \
	"A worker has collapsed after an electric shock. The supply is isolated " \
	+ "and the area is safe - he is lying on the floor in front of you, " \
	+ "unresponsive. You are the first responder on scene. Assess him and " \
	+ "carry out resuscitation, including the defibrillator."

@export_multiline var assessment_note: String = \
	"You are timed and assessed on the order you work in. Nothing stops you " \
	+ "making a mistake - you read about it in the debrief."

var _root: Control
var _card_holder: Control
var _cover: ColorRect
var _scroll: ScrollContainer
var _begin_button: Button


func _ready() -> void:
	layer = 20
	visible = false
	_build()
	# One frame of slack so the Player has finished _ready and is listening for
	# ui_opened before the freeze goes out.
	_open.call_deferred()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_cover = ColorRect.new()
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Opaque until main.gd has put the CPR camera on the anchor and calls reveal():
	# the trainee never sees the room from the start position, only the anchored
	# shot with the card over it.
	_cover.color = Color.BLACK
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cover)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, SCREEN_MARGIN)
	_root.add_child(margin)
	_card_holder = margin
	_card_holder.visible = false

	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	panel.add_theme_stylebox_override("panel", Tokens.glass_panel())
	centre.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)

	# Everything but the Begin button scrolls, so a short window can never push
	# the button off the bottom of the screen.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(PANEL_WIDTH, 300)
	outer.add_child(_scroll)

	var column := VBoxContainer.new()
	column.custom_minimum_size.x = PANEL_WIDTH - 48
	column.add_theme_constant_override("separation", 12)
	_scroll.add_child(column)

	var picture := TextureRect.new()
	picture.texture = PICTURE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(PICTURE_HEIGHT * PICTURE_ASPECT, PICTURE_HEIGHT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(picture)

	column.add_child(_label("CPR with an AED", Tokens.FONT_XL, Tokens.INK))
	column.add_child(_label(scenario, Tokens.FONT_MD, Tokens.INK))
	column.add_child(_label(assessment_note, Tokens.FONT_MD, Tokens.INK_MUTED))

	column.add_child(HSeparator.new())
	column.add_child(_label("Controls", Tokens.FONT_LG, Tokens.INK))
	column.add_child(_controls_grid())

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	outer.add_child(footer)

	_begin_button = Button.new()
	_begin_button.text = "Begin"
	_begin_button.focus_mode = Control.FOCUS_ALL
	_begin_button.add_theme_font_size_override("font_size", Tokens.FONT_MD)
	Tokens.style_button(_begin_button, &"primary")
	_begin_button.pressed.connect(_close)
	footer.add_child(_begin_button)


## Two columns: what to press, what it does. Key names are read from the
## InputMap so a rebound key is never misreported.
func _controls_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)

	var rows: Array[Array] = [
		["Mouse", "Look around"],
		["W A S D", "Walk"],
		[CprStation.key_name_for(&"interact"), "Use whatever the dot is aimed at; click the labels on the casualty"],
		[CprStation.key_name_for(&"compress") + " / Left Click", "Compressions: press to push down, release to let the chest recoil"],
		[CprStation.key_name_for(&"crouch"), "Kneel at the casualty / stand up"],
		[CprStation.key_name_for(&"toggle_checklist"), "Show or hide the checklist"],
		["H", "Help: what to do next"],
		["Esc", "Pause"],
	]
	# An autowrapping Label inside a GridContainer reports a minimum width of
	# nothing, so without an explicit width the columns collapse and the text
	# wraps one letter per line.
	for row in rows:
		var key := _label(row[0], Tokens.FONT_MD, Tokens.INK)
		key.custom_minimum_size.x = KEY_COLUMN_WIDTH
		grid.add_child(key)
		var what := _label(row[1], Tokens.FONT_MD, Tokens.INK_MUTED)
		what.custom_minimum_size.x = TEXT_COLUMN_WIDTH
		grid.add_child(what)
	return grid


func _label(text: String, size: int, colour: Color) -> Label:
	var l := Tokens.make_label(text, size, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Called by main.gd once the camera is on the anchor. Also the safety net's
## target, so a failed hand-off cannot leave the screen black.
func reveal() -> void:
	if _card_holder == null or _card_holder.visible or is_queued_for_deletion():
		return
	_cover.color = Tokens.OVERLAY_DIM
	_card_holder.visible = true
	_begin_button.grab_focus()


func _open() -> void:
	# Fit the scrolling part to the window, leaving room for the Begin button.
	var avail := get_viewport().get_visible_rect().size.y - 2.0 * SCREEN_MARGIN - 120.0
	_scroll.custom_minimum_size.y = clampf(avail, 300.0, 760.0)
	visible = true
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Events.open_ui(BRIEF_UI)
	# If the hand-off from main.gd never arrives, show the card anyway.
	get_tree().create_timer(3.0).timeout.connect(reveal)


func _close() -> void:
	visible = false
	Events.close_ui(BRIEF_UI)
	# Starts the exercise clock and enters the primary survey; main.gd adds the
	# body pointers to the camera that is already on the anchor.
	SimState.begin_exercise()
	queue_free()
