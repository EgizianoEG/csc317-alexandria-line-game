class_name Horn
extends AudioStreamPlayer
# Tram horn: click the left mouse button. Play both recorded pulses with one click.


## Load the recorded double horn and set its playback level in decibels.
func _ready():
	stream = preload("res://assets/audio/tram/horn.wav")
	volume_db = -8.0


## Trigger one recording when the player presses the left mouse button.
func _unhandled_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		play()
