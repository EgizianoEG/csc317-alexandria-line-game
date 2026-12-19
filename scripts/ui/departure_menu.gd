extends CanvasLayer

signal departed
var selected_bay := 1
var fleet := [174, 180, 183]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	layer = 10
	var background := ColorRect.new()
	background.name = "Backdrop"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color("071a363f")
	add_child(background)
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
	add_child(panel)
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
		pick.pressed.connect(func(): selected_bay = bay)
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
		if title == "Start driving":
			button.pressed.connect(start)
			button.grab_focus()
		else:
			button.pressed.connect(get_tree().quit)


func start() -> void:
	get_tree().paused = false
	departed.emit()
	queue_free()
