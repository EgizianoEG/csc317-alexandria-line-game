extends CanvasLayer

signal departed
var selected_bay := 1
var fleet := [174, 180, 183]


## Bind saved or generated buttons to rail selection and the two menu actions.
func _ready() -> void:
	if not has_node("DeparturePanel"):
		preload("res://scripts/procedural/ui_builder.gd").menu(self, fleet)
	var choices := $DeparturePanel/Choices
	for bay in range(1, 4):
		var pick := choices.get_node("DepartureRails/Bay%d" % bay) as Button
		# Respect the initial selection saved in the editor before the first button press.
		if pick.button_pressed:
			selected_bay = bay
		pick.pressed.connect(func(): selected_bay = bay)
	choices.get_node("StartDriving").pressed.connect(start)
	choices.get_node("Quit").pressed.connect(get_tree().quit)
	choices.get_node("StartDriving").grab_focus()


## Unpause the clock and emit the choice while Main can still read the selected bay.
func start() -> void:
	get_tree().paused = false
	departed.emit()
	queue_free()
