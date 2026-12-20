extends CanvasLayer

signal departed
func _ready() -> void:
	var choices := $DeparturePanel/Choices
	choices.get_node("StartDriving").pressed.connect(start)
	choices.get_node("Quit").pressed.connect(get_tree().quit)
	choices.get_node("StartDriving").grab_focus()


## Resume the game before handing control to the driver.
func start() -> void:
	get_tree().paused = false
	departed.emit()
	queue_free()
