class_name Doors
extends Node3D
# Inward folding tram doors. Press O to open or close.
# Opening is only allowed when the tram is stopped inside a station.

signal motion_started(opening: bool)
signal motion_finished(fully_open: bool)
signal opened
signal closed
signal rejected(reason: String)  # "moving" or "not_in_station"

const OPEN_TIME := 1.0  # seconds to open fully
const STOP_SPEED := 0.0  # below this speed the tram counts as stopped
var tram: Node = null  # set by main, we read its speed
var in_station := false  # set by main every frame
var amount := 0.0  # 0 = closed, 1 = fully open
var target := 0.0
var leaves: Array = []
var _was_open := false
var platform_sign := -1


func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O:
		toggle()


func toggle():
	if target > 0.5:  # open or opening -> close
		target = 0.0
		motion_started.emit(false)
		if amount == 0.0:
			motion_finished.emit(false)
		return
	var speed := float(tram.get("speed"))
	if speed > STOP_SPEED:
		rejected.emit("moving")
	elif not in_station:
		rejected.emit("not_in_station")
	else:
		tram.traction_enabled = false
		target = 1.0
		motion_started.emit(true)
		if amount == 1.0:
			motion_finished.emit(true)


# True while the doors are open or moving (the tram cannot drive then)
func is_open() -> bool:
	return target > 0.0 or amount > 0.0


func _process(delta):
	if amount == target:
		return
	amount = move_toward(amount, target, delta / OPEN_TIME)
	_update_leaves()
	if amount == target:
		motion_finished.emit(amount == 1.0)
	if amount >= 1.0 and not _was_open:
		_was_open = true
		opened.emit()
	elif amount <= 0.0 and _was_open:
		_was_open = false
		closed.emit()


func _update_leaves():
	for door in leaves:
		var angle := smoothstep(0, 1, amount) * 1.46 if door.side == platform_sign else 0.0
		var inward := -signf(door.x)
		for i in 2:
			var leaf: Node3D = door.pair[i]
			leaf.position.x = door.x + inward * .175 * sin(angle)
			leaf.position.z = door.z + door.dir * (.7 - (i + .5) * .35 * cos(angle))
			leaf.rotation.y = -inward * door.dir * angle * (1 if i == 0 else -1)
