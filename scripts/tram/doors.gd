class_name Doors
extends Node3D
## Toggle the platform-side panels without animating their hinges.
signal opened
signal closed
signal rejected(reason: String)

var tram: TramDriver
var in_station := false
var platform_sign := -1
var panels: Array = []
var _open := false


## Keep the original panel transforms and remember which side each pair belongs to.
func register_car(car: Node3D) -> void:
	for first in car.find_children("*", "Node3D", true, false):
		if first.has_meta("fold_partner"):
			var second := first.get_node(first.get_meta("fold_partner"))
			panels.append({"pair": [first, second], "side": first.get_meta("platform_side")})


## Accept one toggle per O press, ignoring automatic key repeats.
func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O:
		toggle()


func is_open() -> bool:
	return _open


## Closing is always allowed. Opening needs a stationary car at a platform.
func toggle() -> void:
	if not _open and tram.speed > 0:
		rejected.emit("moving")
		return
	if not _open and not in_station:
		rejected.emit("not_in_station")
		return
	_open = not _open
	tram.traction_enabled = not _open
	for door in panels:
		for leaf in door.pair:
			leaf.visible = not _open or door.side != platform_sign
	if _open:
		opened.emit()
	else:
		closed.emit()
