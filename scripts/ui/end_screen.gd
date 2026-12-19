class_name EndScreen
extends CanvasLayer
signal continued


@export var loss_title := "YOU LOSE"
@export var recovery_title := "LOW SCORE"
@export var loss_color := Color("ff8a80")


## Pause play and configure the overlay for a win, scheduled loss or free-drive recovery.
func show_result(won: bool, reason: String, score: int, free_drive := false) -> void:
	if not has_node("ResultCenter"):
		preload("res://scripts/procedural/ui_builder.gd").result(self)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var panel := $ResultCenter/ResultPanel
	var title := panel.get_node("Outcome") as Label
	if not won:
		title.text = recovery_title if free_drive else loss_title
		title.add_theme_color_override("font_color", loss_color)
	var info := panel.get_node("ScoreSummary") as Label
	if free_drive:
		info.text = reason + "\nScore reset to 0"
	else:
		info.text = info.text.format({"reason": reason, "score": score})
	var resume := panel.get_node("KeepDriving") as Button
	# A scheduled defeat requires a restart. A win or free-drive incident allows continuation.
	resume.visible = won or free_drive
	resume.pressed.connect(_on_continue, CONNECT_ONE_SHOT)
	var restart := panel.get_node("PlayAgain") as Button
	restart.pressed.connect(_on_restart)
	(resume if resume.visible else restart).grab_focus()


## Return control to Main and remove this overlay while preserving the loaded train and route.
func _on_continue() -> void:
	hide()
	continued.emit()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()


## Unpause before reloading so the new departure menu controls the next session.
func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
