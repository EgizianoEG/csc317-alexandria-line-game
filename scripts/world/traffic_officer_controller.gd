class_name TrafficOfficerController
extends Node3D
## Controls a street crossing traffic officer who directs road vehicles ONLY.
## Tram movement is NEVER locked or interlocked by signals; trams proceed at driver discretion.

## Emitted when the officer changes the road traffic crossing directive.
signal directive_changed(crossing_id: String, directive: int)

## Crossing right-of-way gestures issued to road automobiles at street intersections.
enum CrossingDirective {
	HOLD_CARS_TRAM_GO,
	CARS_FLOW_TRAM_WAIT,
}

## Unique crossing identifier matching `route_manifest.json`.
@export var crossing_id: String = ""
## English crossing name shown in route prompts.
@export var crossing_name_en: String = ""
## Arabic crossing name shown in route prompts.
@export var crossing_name_ar: String = ""
## Interval in seconds between automatic officer hand-signal phase toggles.
@export var cycle_interval_sec: float = 14.0
## Enables automatic cycling between holding road cars and letting road cars flow.
@export var auto_cycle_enabled: bool = true
## Current road-traffic directive (controls road stop-bars only, never locks tram physics).
@export var current_directive: CrossingDirective = CrossingDirective.HOLD_CARS_TRAM_GO

var _cycle_timer_sec: float = 0.0
var _officer_arms: Node3D = null


func _ready() -> void:
	add_to_group("traffic_officers")
	_officer_arms = get_node_or_null("OfficerArms") as Node3D
	_sync_officer_pose(1.0)


func _process(delta: float) -> void:
	if auto_cycle_enabled and cycle_interval_sec > 0.0:
		_cycle_timer_sec += delta
		if _cycle_timer_sec >= cycle_interval_sec:
			_cycle_timer_sec = fmod(_cycle_timer_sec, cycle_interval_sec)
			toggle_directive()
	_sync_officer_pose(clampf(delta * 6.0, 0.0, 1.0))


## Sets the officer's road-traffic directive (`HOLD_CARS_TRAM_GO` or `CARS_FLOW_TRAM_WAIT`).
## Note: Only road cars obey this stop-bar; tram motion remains strictly under driver control.
func set_directive(directive: CrossingDirective) -> void:
	if current_directive == directive:
		return
	current_directive = directive
	_cycle_timer_sec = 0.0
	directive_changed.emit(crossing_id, int(current_directive))


## Alternates the crossing directive between holding road cars and allowing road flow.
func toggle_directive() -> void:
	var next_dir: CrossingDirective = (
		CrossingDirective.CARS_FLOW_TRAM_WAIT
		if current_directive == CrossingDirective.HOLD_CARS_TRAM_GO
		else CrossingDirective.HOLD_CARS_TRAM_GO
	)
	set_directive(next_dir)


## Returns `true` when road vehicles must yield at the crossing stop-bar.
func should_road_cars_yield() -> bool:
	return current_directive == CrossingDirective.HOLD_CARS_TRAM_GO


func _sync_officer_pose(blend_weight: float) -> void:
	if _officer_arms == null:
		return
	var target_yaw_deg: float = 0.0 if should_road_cars_yield() else 90.0
	var target_pitch_deg: float = -35.0 if should_road_cars_yield() else 12.0
	_officer_arms.rotation_degrees.y = lerpf(_officer_arms.rotation_degrees.y, target_yaw_deg, blend_weight)
	_officer_arms.rotation_degrees.x = lerpf(_officer_arms.rotation_degrees.x, target_pitch_deg, blend_weight)
