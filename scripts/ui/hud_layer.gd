class_name HudLayer
extends CanvasLayer
# HUD: speed and next station (top-left), score and timer (top-right), temporary message

var status_format: String
var score_format: String
var label: Label
var stats: Label
var msg: Label
var msg_time := 0.0


## Cache the authored label formats before clearing editor preview text.
func _ready():
	if not has_node("SpeedAndRoute"):
		preload("res://scripts/procedural/ui_builder.gd").hud(self)
	label = $SpeedAndRoute
	stats = $ScoreAndTime
	msg = $Notification
	status_format = label.text
	score_format = stats.text
	msg.text = ""
	label.text = ""
	stats.text = ""


## Count down the current notification and clear it on the frame it expires.
func _process(delta):
	if msg_time > 0.0:
		msg_time -= delta
		if msg_time <= 0.0:
			msg.text = ""


## Replace the current notification and restart its display time in seconds.
func show_message(text: String, seconds: float = 3.0):
	msg.text = text
	msg_time = seconds


## Format the score with a countdown, lateness or completion message for the current trip.
func show_stats(score: int, secs_left: float, next_name: String):
	var t := ""
	if next_name == "":
		t += "All stations done"
	elif secs_left >= 0.0:
		t += "%s in %d s" % [next_name, int(secs_left)]
	else:
		t += "%s  LATE %d s" % [next_name, int(-secs_left)]
	stats.text = score_format.format({"score": score, "schedule": t})


## Convert metres per second to km/h and fill the live speed, frame rate and route fields.
func show_status(speed: float, next_text: String):
	label.text = status_format.format({
		"speed": roundi(speed * 3.6),
		"fps": Engine.get_frames_per_second(),
		"route": next_text
	})
