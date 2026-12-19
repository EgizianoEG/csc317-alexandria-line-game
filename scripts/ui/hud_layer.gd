class_name HudLayer
extends CanvasLayer
# HUD: speed and next station (top-left), score and timer (top-right), temporary message

var label: Label
var stats: Label
var msg: Label
var msg_time := 0.0


func _ready():
	label = Label.new()
	label.name = "SpeedAndRoute"
	label.position = Vector2(10, 6)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)

	stats = Label.new()
	stats.name = "ScoreAndTime"
	stats.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	stats.offset_left = -200
	stats.offset_right = -10
	stats.offset_top = 6
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats.add_theme_font_size_override("font_size", 14)
	stats.add_theme_color_override("font_outline_color", Color.BLACK)
	stats.add_theme_constant_override("outline_size", 4)
	add_child(stats)

	msg = Label.new()
	msg.name = "Notification"
	msg.position = Vector2(10, 102)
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


func show_stats(score: int, secs_left: float, next_name: String):
	var t := "Score: %d\n" % score
	if next_name == "":
		t += "All stations done"
	elif secs_left >= 0.0:
		t += "%s in %d s" % [next_name, int(secs_left)]
	else:
		t += "%s  LATE %d s" % [next_name, int(-secs_left)]
	stats.text = t


func show_status(speed: float, next_text: String):
	label.text = (
		"%d km/h    %d FPS\n%s\nW/S drive   O doors   R cab   C camera   Q/E toggle turn"
		% [roundi(speed * 3.6), Engine.get_frames_per_second(), next_text]
	)
