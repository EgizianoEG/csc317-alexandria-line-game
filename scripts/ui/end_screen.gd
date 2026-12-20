class_name EndScreen
extends CanvasLayer


@export var loss_title := "YOU LOSE"
@export var loss_color := Color("ff8a80")


## Pause play and configure the overlay for a win or missed platform.
func show_result(won: bool, reason: String, served: int) -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var panel := $ResultCenter/ResultPanel
	var title := panel.get_node("Outcome") as Label
	if not won:
		title.text = loss_title
		title.add_theme_color_override("font_color", loss_color)
	var info := panel.get_node("TripSummary") as Label
	info.text = info.text.format({"reason": reason, "served": served})
	var restart := panel.get_node("PlayAgain") as Button
	restart.pressed.connect(_on_restart)
	restart.grab_focus()


## Unpause before reloading so the new departure menu controls the next session.
func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
