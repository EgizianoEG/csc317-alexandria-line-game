class_name EndScreen
extends CanvasLayer
signal continued


func show_result(won: bool, reason: String, score: int, free_drive := false) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keeps working while the game is paused
	layer = 10
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = Color(0, 0, 0, 0.7)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.name = "ResultCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.name = "ResultPanel"
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.name = "Outcome"
	title.text = "YOU WIN" if won else ("LOW SCORE" if free_drive else "YOU LOSE")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("9be29b") if won else Color("ff8a80"))
	box.add_child(title)

	var info := Label.new()
	info.name = "ScoreSummary"
	info.text = "%s\nFinal score: %d" % [reason, score]
	if free_drive:
		info.text = reason + "\nScore reset to 0"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 20)
	box.add_child(info)

	if won or free_drive:
		var resume := Button.new()
		resume.name = "KeepDriving"
		resume.text = "Keep driving"
		resume.custom_minimum_size = Vector2(220, 48)
		resume.pressed.connect(_on_continue, CONNECT_ONE_SHOT)
		box.add_child(resume)
		resume.grab_focus()

	var btn := Button.new()
	btn.name = "PlayAgain"
	btn.text = "Play again"
	btn.custom_minimum_size = Vector2(180, 44)
	btn.pressed.connect(_on_restart)
	box.add_child(btn)
	if not won and not free_drive:
		btn.grab_focus()


func _on_continue() -> void:
	hide()
	continued.emit()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()


func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
