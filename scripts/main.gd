extends Node3D
# Root controller for Alexandria Line: world, tram, rules, doors, HUD and cameras.

enum CameraMode { CAB, CHASE, ORBIT }

const STATION_IDS := ["raml_station", "qaed_ibrahim", "azarita"]
const STATION_NAMES := ["Mahatet El Raml", "El Qaed Ibrahim", "El Azarita"]
const SCHEDULE := [0.0, 75.0, 140.0]   # seconds. Station 0 is the start, so no deadline.
const START_OFFSET_M := 25.0           # start parked on the Raml platform

@onready var _world: Node3D = $AlexandriaWorld
@onready var _rig: Node3D = $PreviewRig
@onready var _cab_cam: Camera3D = $PreviewRig/CabCamera
@onready var _chase_cam: Camera3D = $PreviewRig/ChasePivot/ChaseSpringArm/ChaseCamera
@onready var _orbit_cam: Camera3D = $PreviewRig/OrbitCamera
@onready var _tram_model: Node3D = get_node_or_null("PreviewRig/BlueRamlTram") as Node3D

var _camera_mode: CameraMode = CameraMode.CAB
var _graph: TrackGraphManager
var driver: TramDriver
var body: TramBody
var rules: GameRules
var doors: Doors
var hud: HudLayer
var _station_s: Array = []
var _stopped: Array = []
var _boarded: Array = []
var _announced: Array = []
var _headlights: Array = []
var _inside := -1
var _time_preset := "day"
var _ortho := false
var _yaw := 0.0
var _pitch := -4.0

func _ready() -> void:
	_graph = _world.get_node_or_null("TrackGraphManager") as TrackGraphManager
	_graph.rebuild_index()
	TimeOfDayBus.apply_preset("day")

	# Physics body, so the station platforms can detect the tram
	body = TramBody.new()
	_rig.add_child(body)

	# Driving along the track
	driver = TramDriver.new()
	driver.graph = _graph
	driver.rig = _rig
	driver.body = body
	add_child(driver)
	driver.start(START_OFFSET_M)

	hud = HudLayer.new()
	add_child(hud)

	rules = GameRules.new()
	add_child(rules)
	rules.configure(SCHEDULE)
	rules.skip(0)
	rules.message.connect(func(t): hud.show_message(t, 4.0))
	rules.game_over.connect(_on_game_over)

	doors = Doors.new()
	doors.build_leaves = true
	doors.tram = driver
	_rig.add_child(doors)
	doors.opened.connect(_on_doors_opened)
	doors.rejected.connect(_on_doors_rejected)

	_stopped.resize(STATION_IDS.size())
	_stopped.fill(false)
	_stopped[0] = true
	_boarded.resize(STATION_IDS.size())
	_boarded.fill(false)
	_announced.resize(STATION_IDS.size())
	_announced.fill(false)
	_inside = 0   # we start parked on the first platform
	_connect_stations()
	_add_headlights()
	add_child(Horn.new())
	_cab_cam.position = Vector3(0.0, 2.35, 0.0)
	_cab_cam.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	_orbit_cam.position = Vector3(18.0, 14.0, -24.0)
	_apply_camera_mode()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _connect_stations() -> void:
	for i in STATION_IDS.size():
		var zone: StationZone = _graph.get_station(STATION_IDS[i])
		if zone == null:
			push_warning("Station zone not found: " + STATION_IDS[i])
			_station_s.append(0.0)
			continue
		_station_s.append(driver.route_s_of(zone.global_position))
		_add_sign(zone, STATION_NAMES[i])
		zone.tram_entered_station.connect(_on_enter.bind(i))
		zone.tram_stopped_at_platform.connect(_on_platform_stop.bind(i))
		zone.tram_departed_station.connect(_on_leave.bind(i))


func _add_headlights() -> void:
	for x in [-0.8, 0.8]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(x, 1.2, -7.3)
		sl.rotation_degrees = Vector3(-3.0, 0.0, 0.0)
		sl.spot_range = 70.0
		sl.spot_angle = 30.0
		sl.light_energy = 8.0
		sl.light_color = Color("fff2c0")
		sl.visible = false
		_rig.add_child(sl)
		_headlights.append(sl)
	driver.traction_enabled = (not doors.is_open()) and _boarded[0]

func _process(_delta: float) -> void:
	doors.in_station = _inside >= 0
	driver.traction_enabled = not doors.is_open()

	var idx := rules.next_station_index()
	var next_text := "End of line"
	if idx >= 0:
		var dist := maxf(0.0, _station_s[idx] - driver.route_s())
		next_text = "Next: %s  %d m" % [STATION_NAMES[idx], int(dist)]
		
		if dist < 80.0 and not _announced[idx]:
			_announced[idx] = true
			hud.show_message("Approaching: " + STATION_NAMES[idx], 3.0)
		
		hud.show_stats(rules.score, rules.time_to_deadline(idx), STATION_NAMES[idx])
	else:
		hud.show_stats(rules.score, 0.0, "")
		
	if not _boarded[0]:
		next_text = "Open doors (O) to board passengers"
	hud.show_status(driver.speed, next_text)

	# The trip goes from day to evening to night
	var frac := driver.route_s() / maxf(1.0, driver.total_length())
	var want := "day"
	if frac > 0.66:
		want = "night"
	elif frac > 0.33:
		want = "evening"
	if want != _time_preset:
		_time_preset = want
		TimeOfDayBus.apply_preset(want)

	_orbit_cam.look_at(_rig.global_position + Vector3(0.0, 2.5, 0.0), Vector3.UP)


func _on_enter(_id: String, _tram: Node, i: int) -> void:
	_inside = i


func _on_platform_stop(_id: String, error_m: float, _side: String, i: int) -> void:
	if _stopped[i]:
		return
	_stopped[i] = true
	rules.station_stopped(i, error_m)


func _on_leave(_id: String, i: int) -> void:
	if _inside == i:
		_inside = -1
	if not _stopped[i]:
		_stopped[i] = true
		rules.station_missed(i)


func _on_doors_opened() -> void:
	if _inside >= 0 and not _boarded[_inside]:
		_boarded[_inside] = true
		rules.bonus(10, "Passengers boarded")


func _on_doors_rejected(reason: String) -> void:
	if reason == "moving":
		rules.penalty("doors_moving")
	else:
		hud.show_message("Doors open only inside a station", 3.0)


func _on_time_changed(_hours: float, night: float) -> void:
	for l in _headlights:
		l.visible = night > 0.3


func _on_game_over(won: bool, reason: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var end := EndScreen.new()
	add_child(end)
	end.show_result(won, reason, rules.score)


func _unhandled_input(event: InputEvent) -> void:
	# Mouse look in the cab camera (translation of the mouse into rotation)
	if event is InputEventMouseMotion:
		if _camera_mode == CameraMode.CAB and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm := event as InputEventMouseMotion
			_yaw = clampf(_yaw - mm.relative.x * 0.1, -100.0, 100.0)
			_pitch = clampf(_pitch - mm.relative.y * 0.1, -60.0, 40.0)
			_cab_cam.rotation_degrees = Vector3(_pitch, _yaw, 0.0)
		return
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
		KEY_P:
			_toggle_projection()
		KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# Switch all cameras between perspective and orthographic projection
# Switch all cameras between perspective and orthographic projection.
# In orthographic mode "size" is how many metres the view covers (no perspective).
func _toggle_projection() -> void:
	_ortho = not _ortho
	var sizes := {_cab_cam: 8.0, _chase_cam: 25.0, _orbit_cam: 40.0}
	for cam in sizes:
		if _ortho:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = sizes[cam]
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
func _apply_camera_mode() -> void:
	_cab_cam.current = (_camera_mode == CameraMode.CAB)
	_chase_cam.current = (_camera_mode == CameraMode.CHASE)
	_orbit_cam.current = (_camera_mode == CameraMode.ORBIT)
	if doors != null:
		doors.visible = (_camera_mode != CameraMode.CAB)
	if _tram_model != null:
		_tram_model.visible = (_camera_mode != CameraMode.CAB)
	
# A yellow name sign floating above the station, so it is easy to see from far away
func _add_sign(zone: Node3D, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = Vector3(0.0, 9.0, 0.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 96
	l.pixel_size = 0.02
	l.outline_size = 24
	l.modulate = Color("ffd23f")
	l.outline_modulate = Color.BLACK
	l.no_depth_test = true
	zone.add_child(l)
