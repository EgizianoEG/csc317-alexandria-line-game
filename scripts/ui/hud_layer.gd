class_name HudLayer
extends CanvasLayer
# الـ HUD: كلام صغير في الركن الشمال فوق + رسالة مؤقتة

var label: Label
var msg: Label
var msg_time := 0.0


func _ready():
	label = Label.new()
	label.position = Vector2(10, 6)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)

	# رسالة التقييم تحت الكلام الصغير
	msg = Label.new()
	msg.position = Vector2(10, 70)
	msg.add_theme_font_size_override("font_size", 18)
	msg.add_theme_color_override("font_color", Color("ffe08a"))
	msg.add_theme_color_override("font_outline_color", Color.BLACK)
	msg.add_theme_constant_override("outline_size", 5)
	add_child(msg)


func _process(delta):
	if msg_time > 0.0:
		msg_time -= delta
		if msg_time <= 0.0:
			msg.text = ""


func show_message(text: String, seconds: float = 3.0):
	msg.text = text
	msg_time = seconds


func show_status(speed: float, tram_z: float):
	var txt = "%d km/h\n" % int(speed * 3.6)
	var next_idx = -1
	for i in range(GameWorld.STATION_Z.size()):
		if GameWorld.STATION_Z[i] < tram_z - 1.0:
			next_idx = i
			break
	if next_idx >= 0:
		txt += "Next: %s  %d m\n" % [GameWorld.STATION_NAMES[next_idx], int(tram_z - GameWorld.STATION_Z[next_idx])]
	else:
		txt += "End of line\n"
	txt += "W/S drive  C cam  P proj"
	label.text = txt
