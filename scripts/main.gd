extends Node3D
## Root scene controller for Alexandria Line.
## Mounts AlexandriaWorld and provides Cab, Chase (SpringArm3D on Layer 5 CameraBlocker),
## and Orbit preview cameras plus Day/Evening time-of-day cycling.

enum CameraMode {
	CAB,
	CHASE,
	ORBIT,
}

@onready var _world: Node3D = $AlexandriaWorld
@onready var _preview_rig: Node3D = $PreviewRig
@onready var _cab_cam: Camera3D = $PreviewRig/CabCamera
@onready var _chase_cam: Camera3D = $PreviewRig/ChasePivot/ChaseSpringArm/ChaseCamera
@onready var _orbit_cam: Camera3D = $PreviewRig/OrbitCamera
@onready var _tram_model: Node3D = get_node_or_null("PreviewRig/BlueRamlTram") as Node3D

var _camera_mode: CameraMode = CameraMode.CAB
var _track_graph: TrackGraphManager = null
var _active_edge_id: String = "seg_00_raml_terminus__bahri_main_trunk"
var _edge_offset_m: float = 28.0
var _speed_mps: float = 0.0


func _ready() -> void:
	if _world != null:
		_track_graph = _world.get_node_or_null("TrackGraphManager") as TrackGraphManager
	if _track_graph != null:
		_track_graph.rebuild_index()
	TimeOfDayBus.apply_preset("day")
	_update_preview_pose()
	_apply_camera_mode()


func _process(delta: float) -> void:
	if absf(_speed_mps) > 0.01:
		_edge_offset_m += _speed_mps * delta
		_update_preview_pose()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return
	match key_ev.keycode:
		KEY_C:
			_camera_mode = ((int(_camera_mode) + 1) % 3) as CameraMode
			_apply_camera_mode()
		KEY_1:
			_camera_mode = CameraMode.CAB
			_apply_camera_mode()
		KEY_2:
			_camera_mode = CameraMode.CHASE
			_apply_camera_mode()
		KEY_3:
			_camera_mode = CameraMode.ORBIT
			_apply_camera_mode()
		KEY_T:
			var next_preset: String = "evening" if TimeOfDayBus.night_factor < 0.3 else "day"
			TimeOfDayBus.apply_preset(next_preset)
		KEY_W, KEY_UP:
			_speed_mps = clampf(_speed_mps + 3.0, -10.0, 16.0)
		KEY_S, KEY_DOWN:
			_speed_mps = clampf(_speed_mps - 3.0, -10.0, 16.0)
		KEY_SPACE:
			_speed_mps = 0.0
		KEY_F1:
			_jump_to_edge("seg_00_raml_terminus__bahri_main_trunk", 28.0)
		KEY_F2:
			_jump_to_edge("seg_01_raml_to_qaed_ibrahim__bahri_main_trunk", 90.0)
		KEY_F3:
			_jump_to_edge("seg_02_qaed_ibrahim_to_azarita__bahri_main_trunk", 150.0)


func _jump_to_edge(edge_id: String, offset_m: float) -> void:
	_active_edge_id = edge_id
	_edge_offset_m = offset_m
	_speed_mps = 0.0
	_update_preview_pose()


func _update_preview_pose() -> void:
	if _track_graph == null:
		return
	var sample: Dictionary = _track_graph.sample_bogie_transforms(_active_edge_id, _edge_offset_m, 9.2)
	if not bool(sample.get("valid", false)):
		return
	var edge_len: float = float(sample.get("edge_length_m", 0.0))
	_edge_offset_m = clampf(_edge_offset_m, 0.0, edge_len)
	var center_xf: Transform3D = sample["center"] as Transform3D
	_preview_rig.global_transform = center_xf
	_cab_cam.position = Vector3(0.0, 2.35, 0.0)
	_cab_cam.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	_orbit_cam.position = Vector3(18.0, 14.0, -24.0)
	_orbit_cam.look_at(_preview_rig.global_position + Vector3(0.0, 2.5, 0.0), Vector3.UP)


func _apply_camera_mode() -> void:
	_cab_cam.current = (_camera_mode == CameraMode.CAB)
	_chase_cam.current = (_camera_mode == CameraMode.CHASE)
	_orbit_cam.current = (_camera_mode == CameraMode.ORBIT)
	if _tram_model != null:
		_tram_model.visible = (_camera_mode != CameraMode.CAB)
