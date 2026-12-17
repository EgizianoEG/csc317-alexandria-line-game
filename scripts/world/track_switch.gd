class_name TrackSwitch
extends Node3D
## Represents a physical rail turnout (point switch) between straight and diverging track edges.

## Emitted when the switch aspect changes (`0 = STRAIGHT`, `1 = DIVERGING`).
signal aspect_changed(switch_id: String, aspect: int)
## Emitted when a tram acquires or releases an exclusive movement lock on this switch.
signal lock_changed(switch_id: String, locked: bool, owner_id: String)

## Possible point alignments for a two-way turnout.
enum SwitchAspect {
	STRAIGHT,
	DIVERGING,
}

## Unique switch identifier matching `route_manifest.json`.
@export var switch_id: String = ""
## OpenStreetMap node ID of the junction point.
@export var osm_node_id: int = 0
## Track edge ID followed when aligned to `SwitchAspect.STRAIGHT`.
@export var straight_edge_id: String = ""
## Track edge ID followed when aligned to `SwitchAspect.DIVERGING`.
@export var diverging_edge_id: String = ""
## Currently selected point alignment.
@export var current_aspect: SwitchAspect = SwitchAspect.STRAIGHT

var _is_locked: bool = false
var _lock_owner_id: String = ""


## Sets the switch alignment if unlocked. Returns `false` if locked by a tram.
func set_aspect(aspect: SwitchAspect) -> bool:
	if _is_locked:
		return false
	if current_aspect == aspect:
		return true
	current_aspect = aspect
	aspect_changed.emit(switch_id, int(current_aspect))
	return true


## Toggles between `STRAIGHT` and `DIVERGING` if unlocked. Returns `false` if locked.
func toggle_aspect() -> bool:
	var next_aspect: SwitchAspect = (
		SwitchAspect.DIVERGING
		if current_aspect == SwitchAspect.STRAIGHT
		else SwitchAspect.STRAIGHT
	)
	return set_aspect(next_aspect)


## Locks the switch for the specified tram while traversing the turnout.
func lock_for_tram(tram_id: String) -> bool:
	if tram_id.is_empty():
		return false
	if _is_locked and _lock_owner_id != tram_id:
		return false
	var was_locked: bool = _is_locked
	_is_locked = true
	_lock_owner_id = tram_id
	if not was_locked:
		lock_changed.emit(switch_id, true, _lock_owner_id)
	return true


## Releases the switch lock if held by `tram_id` (or forcefully if `tram_id` is empty).
func unlock(tram_id: String) -> void:
	if not _is_locked:
		return
	if not tram_id.is_empty() and _lock_owner_id != tram_id:
		return
	_is_locked = false
	_lock_owner_id = ""
	lock_changed.emit(switch_id, false, "")


## Returns `true` when a tram currently holds the traversal lock on this switch.
func is_locked() -> bool:
	return _is_locked


## Returns the tram identifier holding the current lock, or `""` if unlocked.
func get_lock_owner_id() -> String:
	return _lock_owner_id


## Returns the edge identifier corresponding to `current_aspect`.
func get_active_edge_id() -> String:
	if current_aspect == SwitchAspect.DIVERGING:
		return diverging_edge_id
	return straight_edge_id
