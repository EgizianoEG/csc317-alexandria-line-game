class_name ManualSwitchLever
extends Node3D
## Ground-level manual point lever operated by the tram driver or a switchman NPC.
## Alexandria tramways use manual point throws rather than automated rail red/green signals.

## Emitted whenever the lever successfully throws its target TrackSwitch.
signal lever_thrown(switch_id: String, new_aspect: int, actor_name: String)

## Identifier of the TrackSwitch controlled by this lever.
@export var switch_id: String = ""
## Optional explicit NodePath to the target TrackSwitch node.
@export var target_switch_path: NodePath = NodePath()
## Angular throw excursion in degrees (`-throw_angle_deg` for STRAIGHT, `+throw_angle_deg` for DIVERGING).
@export var throw_angle_deg: float = 28.0
## Duration in seconds for the lever arm visual throw animation.
@export var throw_duration_sec: float = 0.25

var _target_switch: TrackSwitch = null
var _lever_arm: Node3D = null
var _throw_tween: Tween = null


func _ready() -> void:
	add_to_group("switch_levers")
	_lever_arm = get_node_or_null("LeverArm") as Node3D
	_resolve_target_switch()
	sync_lever_visual(true)


## Assigns the target TrackSwitch programmatically and synchronizes the lever arm angle.
func set_target_switch(target_switch: TrackSwitch) -> void:
	_target_switch = target_switch
	if _target_switch != null and switch_id.is_empty():
		switch_id = _target_switch.switch_id
	sync_lever_visual(true)


## Returns the resolved TrackSwitch controlled by this lever, or `null` if unavailable.
func get_target_switch() -> TrackSwitch:
	return _resolve_target_switch()


## Pulls the manual lever on behalf of `actor_name` (`"driver"` or `"switchman"`).
## Returns `false` if no target switch exists or the switch is currently locked by a tram.
func pull_lever(actor_name: String = "driver") -> bool:
	var target_switch: TrackSwitch = _resolve_target_switch()
	if target_switch == null:
		push_warning("ManualSwitchLever '%s': No target TrackSwitch found." % switch_id)
		return false
	if not target_switch.toggle_aspect():
		return false

	sync_lever_visual(false)
	var resolved_id: String = switch_id if not switch_id.is_empty() else target_switch.switch_id
	lever_thrown.emit(resolved_id, int(target_switch.current_aspect), actor_name)
	return true


## Updates the child `LeverArm` rotation to match the current TrackSwitch aspect.
func sync_lever_visual(immediate: bool = false) -> void:
	if _lever_arm == null:
		_lever_arm = get_node_or_null("LeverArm") as Node3D
	if _lever_arm == null:
		return

	var target_switch: TrackSwitch = _resolve_target_switch()
	var is_diverging: bool = (
		target_switch != null
		and target_switch.current_aspect == TrackSwitch.SwitchAspect.DIVERGING
	)
	var target_deg: float = throw_angle_deg if is_diverging else -throw_angle_deg

	if _throw_tween != null and _throw_tween.is_valid():
		_throw_tween.kill()

	if immediate or not is_inside_tree() or throw_duration_sec <= 0.0:
		_lever_arm.rotation_degrees.z = target_deg
		return

	_throw_tween = create_tween()
	_throw_tween.tween_property(_lever_arm, "rotation_degrees:z", target_deg, throw_duration_sec)


func _resolve_target_switch() -> TrackSwitch:
	if _target_switch != null and is_instance_valid(_target_switch):
		return _target_switch
	if not target_switch_path.is_empty():
		var candidate: Node = get_node_or_null(target_switch_path)
		if candidate is TrackSwitch:
			_target_switch = candidate as TrackSwitch
			return _target_switch
	if switch_id.is_empty() or not is_inside_tree():
		return null

	var root: Node = get_tree().current_scene
	if root == null:
		root = get_tree().root
	_target_switch = _find_switch_by_id(root, switch_id)
	return _target_switch


func _find_switch_by_id(node: Node, target_id: String) -> TrackSwitch:
	if node is TrackSwitch:
		var ts: TrackSwitch = node as TrackSwitch
		if ts.switch_id == target_id:
			return ts
	for child: Node in node.get_children():
		var found: TrackSwitch = _find_switch_by_id(child, target_id)
		if found != null:
			return found
	return null
