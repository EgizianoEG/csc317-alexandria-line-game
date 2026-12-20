class_name HudLayer
extends CanvasLayer
# HUD: speed and next station (top-left), stations served (top-right), temporary message

var status_format: String
var label: Label
var stats: Label
var msg: Label
var msg_time := 0.0


## Cache the authored label formats before clearing editor preview text.
func _ready():
	label = $SpeedAndRoute
	stats = $StationsServed
	msg = $Notification
	status_format = label.text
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


## Convert metres per second to km/h and fill the live speed, frame rate and route fields.
func show_status(speed: float, next_text: String):
	label.text = status_format.format({
		"speed": roundi(speed * 3.6),
		"fps": Engine.get_frames_per_second(),
		"route": next_text
	})
