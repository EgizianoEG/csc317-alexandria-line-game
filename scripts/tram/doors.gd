class_name Doors
extends Node3D
# Sliding tram doors. Press O to open or close.
# Opening is only allowed when the tram is stopped inside a station.

signal opened
signal closed
signal rejected(reason: String)   # "moving" or "not_in_station"

const OPEN_TIME := 1.0       # seconds to open fully
const STOP_SPEED := 0.3      # below this speed the tram counts as stopped
var tram: Node = null        # set by main, we read its speed
var in_station := false      # set by main every frame
var amount := 0.0            # 0 = closed, 1 = fully open
var target := 0.0
var leaves: Array = []
var _was_open := false
var platform_sign := -1


func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O:
		toggle()


func toggle():
	if target > 0.5:          # open or opening -> close
		target = 0.0
		return
	var speed := float(tram.get("speed"))
	if speed > STOP_SPEED:
		rejected.emit("moving")
	elif not in_station:
		rejected.emit("not_in_station")
	else:
		target = 1.0


# True while the doors are open or moving (the tram cannot drive then)
func is_open() -> bool:
	return target > 0.0 or amount > 0.0


func _process(delta):
	amount = move_toward(amount, target, delta / OPEN_TIME)
	_update_leaves()
	if amount >= 1.0 and not _was_open:
		_was_open = true
		opened.emit()
	elif amount <= 0.0 and _was_open:
		_was_open = false
		closed.emit()


func _update_leaves():

	for l in leaves:
		var m: Node3D = l["node"]
		var opening := amount if signf(m.position.x) == platform_sign else 0.0
		m.position.z = float(l["base_z"]) + float(l["dir"]) * opening * 0.42
		# Scale: the leaf folds shorter as it opens
		m.scale = Vector3(1.0, 1.0, lerpf(1.0, 0.4, opening))
