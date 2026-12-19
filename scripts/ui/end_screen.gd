class_name EndScreen
extends CanvasLayer
# Win / lose screen with a play again button

func show_result(won: bool, reason: String, score: int) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keeps working while the game is paused
	layer = 10
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.7)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.text = "YOU WIN" if won else "YOU LOSE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("9be29b") if won else Color("ff8a80"))
	box.add_child(title)

	var info := Label.new()
	info.text = "%s\nFinal score: %d" % [reason, score]
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 20)
	box.add_child(info)

	var btn := Button.new()
	btn.text = "Play again"
	btn.custom_minimum_size = Vector2(180, 44)
	btn.pressed.connect(_on_restart)
	box.add_child(btn)
	btn.grab_focus()


func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
