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


## Store each pair's closed transforms so animation preserves edits to the panel positions.
func register_car(car: Node3D) -> void:
	# Generated cars supply direct node references. Saved cars store relative hinge paths.
	if car.get_script() == preload("res://scripts/procedural/blue_car.gd"):
		for door in car.leaves:
			door.rest = [door.pair[0].transform, door.pair[1].transform]
			leaves.append(door)
		return
	for first in car.find_children("*", "Node3D", true, false):
		if not first.has_meta("fold_partner"):
			continue
		var second := first.get_node(first.get_meta("fold_partner")) as Node3D
		leaves.append({
			"pair": [first, second],
			"rest": [first.transform, second.transform],
			"dir": first.get_meta("fold_direction"),
			"side": first.get_meta("platform_side"),
			"x": first.get_parent().position.x,
			"z": 0.0
		})


## Accept one toggle per O press, ignoring automatic key repeats.
func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O:
		toggle()


## Reverse an open or opening door immediately. Starting to open requires a stationary tram at a
## platform.
func toggle():
	if target > 0.5:  # open or opening -> close
		target = 0.0
		motion_started.emit(false)
		# A reversal before the first animation frame is already at its endpoint.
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


## Keep traction locked from the initial opening request until the last panel finishes closing.
func is_open() -> bool:
	return target > 0.0 or amount > 0.0


## Move the opening fraction toward its target and signal each completed transition once.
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


## Fold the two leaves of each pair inward while keeping the opposite side closed.
func _update_leaves():
	for door in leaves:
		# Smoothstep eases both ends of the stroke. The maximum fold is about 84 degrees.
		var angle := smoothstep(0, 1, amount) * 1.46 if door.side == platform_sign else 0.0
		var inward := -signf(door.x)
		for i in 2:
			var leaf: Node3D = door.pair[i]
			# Half the 0.35 m panel width sets the inward arc. Each centre retracts as the pair folds.
			var offset := Vector3(inward * .175 * sin(angle), 0, 0)
			offset.z = door.dir * (i + .5) * .35 * (1.0 - cos(angle))
			# Opposite rotations keep the two leaves hinged. Compose each rotation with the saved pose.
			var turn: float = -inward * door.dir * angle * (1 if i == 0 else -1)
			var rest: Transform3D = door.rest[i]
			leaf.transform = Transform3D(Basis(Vector3.UP, turn) * rest.basis, rest.origin + offset)
