extends RefCounted
## Defaults for procedural mode and the optional scene exporter.


## Build the paused departure panel with one selectable button per rail and two actions.
static func menu(root: CanvasLayer, fleet: Array) -> void:
	root.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	root.layer = 10
	var background := ColorRect.new()
	background.name = "Backdrop"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color("071a363f")
	root.add_child(background)
	var panel := PanelContainer.new()
	panel.name = "DeparturePanel"
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.offset_left = 38
	panel.offset_right = 38
	panel.offset_top = -199
	panel.offset_bottom = -199
	var style := StyleBoxFlat.new()
	style.bg_color = Color("081d35f5")
	style.border_color = Color("e8b553")
	style.border_width_top = 4
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.name = "Choices"
	panel.add_child(box)
	box.add_theme_constant_override("separation", 10)
	for row in [
		["RAML    /    BLUE LINE", 14, "efc269"],
		["Alexandria Line", 34, "fff5df"],
		["Raml   -   Qaed Ibrahim   -   Azarita", 16, "bdd8ed"],
		[
			"W / S    Drive and brake      O    Doors\nQ / E    Toggle turn             R    Change cab\nC           Camera                    Mouse    Look",
			14,
			"dce7ee"
		]
	]:
		var label := Label.new()
		label.name = ["Line", "Title", "Stations", "Controls"][box.get_child_count()]
		label.text = row[0]
		label.add_theme_font_size_override("font_size", row[1])
		label.add_theme_color_override("font_color", Color(row[2]))
		box.add_child(label)
	var options := HBoxContainer.new()
	options.name = "DepartureRails"
	box.add_child(options)
	var group := ButtonGroup.new()
	# Keep the radio-button selection local to each instance of the departure menu.
	group.resource_local_to_scene = true
	for bay in range(1, 4):
		var pick := Button.new()
		pick.name = "Bay%d" % bay
		pick.text = "Rail %d\nTram %d" % [bay, fleet[bay - 1]]
		pick.toggle_mode = true
		pick.button_group = group
		pick.button_pressed = bay == 1
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.custom_minimum_size.y = 54
		pick.add_theme_font_size_override("font_size", 14)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var stylebox := StyleBoxFlat.new()
			stylebox.bg_color = Color(
				"193550" if state == "normal" else "27649a" if state == "hover" else "efc269"
			)
			pick.add_theme_stylebox_override(state, stylebox)
		pick.add_theme_color_override("font_pressed_color", Color("081d35"))
		pick.add_theme_color_override("font_hover_pressed_color", Color("081d35"))
		options.add_child(pick)
	for title in ["Start driving", "Quit"]:
		var button := Button.new()
		button.name = "StartDriving" if title == "Start driving" else "Quit"
		button.text = title
		button.custom_minimum_size.y = 40
		box.add_child(button)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("2168ac" if title == "Start driving" else "193550")
		button.add_theme_stylebox_override("normal", fill)


## Create the three live labels and their editor-visible formatting templates.
static func hud(root: CanvasLayer) -> void:
	var label := Label.new()
	label.name = "SpeedAndRoute"
	label.position = Vector2(10, 6)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	root.add_child(label)

	var stats := Label.new()
	stats.name = "ScoreAndTime"
	stats.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	stats.offset_left = -200
	stats.offset_right = -10
	stats.offset_top = 6
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats.add_theme_font_size_override("font_size", 14)
	stats.add_theme_color_override("font_outline_color", Color.BLACK)
	stats.add_theme_constant_override("outline_size", 4)
	root.add_child(stats)

	var msg := Label.new()
	msg.name = "Notification"
	msg.position = Vector2(10, 102)
	msg.add_theme_font_size_override("font_size", 18)
	msg.add_theme_color_override("font_color", Color("ffe08a"))
	msg.add_theme_color_override("font_outline_color", Color.BLACK)
	msg.add_theme_constant_override("outline_size", 5)
	root.add_child(msg)
	root.get_node("SpeedAndRoute").text = "{speed} km/h    {fps} FPS\n{route}\nW/S drive   O doors   R cab   C camera   Q/E toggle turn"
	root.get_node("ScoreAndTime").text = "Score: {score}\n{schedule}"
	root.get_node("Notification").text = "Boarding"


## Construct the result overlay with both buttons so the controller can choose the valid actions.
static func result(root: CanvasLayer) -> void:
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.layer = 10
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = Color(0, 0, 0, 0.7)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var center := CenterContainer.new()
	center.name = "ResultCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var box := VBoxContainer.new()
	box.name = "ResultPanel"
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.name = "Outcome"
	title.text = "YOU WIN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("9be29b"))
	box.add_child(title)

	var info := Label.new()
	info.name = "ScoreSummary"
	info.text = "{reason}\nFinal score: {score}"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 20)
	box.add_child(info)

	var resume := Button.new()
	resume.name = "KeepDriving"
	resume.text = "Keep driving"
	resume.custom_minimum_size = Vector2(220, 48)
	box.add_child(resume)

	var btn := Button.new()
	btn.name = "PlayAgain"
	btn.text = "Play again"
	btn.custom_minimum_size = Vector2(180, 44)
	box.add_child(btn)
