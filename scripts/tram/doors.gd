class_name Doors
extends Node3D
# Sliding tram doors. Press O to open or close.
# Opening is only allowed when the tram is stopped inside a station.

signal opened
signal closed
signal rejected(reason: String)   # "moving" or "not_in_station"

const OPEN_TIME := 1.0       # seconds to open fully
const STOP_SPEED := 0.3      # below this speed the tram counts as stopped
const DOOR_Z := [-7.0, -3.0, 3.0, 7.0]   # four door openings along the 22.5 m tram
const SIDE_X := 1.28                      # just outside the 2.52 m wide body
const LEAF_W := 0.7
const LEAF_H := 2.0
const LEAF_Y := 1.9
const LEAF_COLOR := Color("e6eef7")       # light grey so it shows on the blue body

var tram: Node = null        # set by main, we read its speed
var in_station := false      # set by main every frame
var amount := 0.0            # 0 = closed, 1 = fully open
var target := 0.0
var leaves: Array = []
var build_leaves := true     # false only if the tram model has its own animated doors
var _was_open := false


func _ready():
	if not build_leaves:
		return
	# Each opening has 2 leaves (one each way) on each side of the tram
	for z in DOOR_Z:
		for x in [-SIDE_X, SIDE_X]:
			for dir in [-1.0, 1.0]:
				var base_z: float = z + dir * LEAF_W * 0.5
				var m = Shapes.add_box(self, Vector3(0.06, LEAF_H, LEAF_W), Vector3(x, LEAF_Y, base_z), LEAF_COLOR)
				leaves.append({"node": m, "base_z": base_z, "dir": dir})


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
	return amount > 0.0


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
	var s := lerpf(1.0, 0.4, amount)
	for l in leaves:
		var m: MeshInstance3D = l["node"]
		# Translate: the leaf slides along the tram
		m.position.z = float(l["base_z"]) + float(l["dir"]) * amount * 0.55
		# Scale: the leaf folds shorter as it opens
		m.scale = Vector3(1.0, 1.0, s)
