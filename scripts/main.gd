extends Node3D
# Root controller for Alexandria Line: world, tram, rules, doors, HUD and cameras.

const FleetBuilder = preload("res://scripts/procedural/fleet_builder.gd")
const CrossoverMesh = preload("res://scripts/procedural/crossover_mesh.gd")

@export_group("Editable scenes")
@export var tram_scene: PackedScene
@export var departure_scene: PackedScene
@export var hud_scene: PackedScene
@export var result_scene: PackedScene
## Generate the cars for this run while preserving the saved assembly.
@export var procedural_tram := false
## Use the default menu, HUD and result layouts for this run.
@export var procedural_ui := false

enum CameraMode { CAB, CHASE, ORBIT }

## The same index selects the station name, timetable entry and boarding history.
const STATION_IDS := ["raml_station", "qaed_ibrahim", "azarita"]
const STATION_NAMES := ["Mahatet El Raml", "El Qaed Ibrahim", "El Azarita"]
const QAED_PLATFORM_LENGTH := 41.4
const AZARITA_QIBLY_OFFSET := 162.504
const SENSOR_HEIGHT := 1.445
const START_OFFSET_M := TramDriver.START  # start parked on the Raml platform

@onready var _world: Node3D = $AlexandriaWorld
@onready var _rig: Node3D = $FrontCar
@onready var _cab_cam: Camera3D = $FrontCar/CabCamera
@onready var _chase_cam: Camera3D = $FrontCar/ChasePivot/ChaseSpringArm/ChaseCamera
@onready var _orbit_cam: Camera3D = $FrontCar/OrbitCamera
var _camera_mode: CameraMode = CameraMode.CAB
var _graph: TrackGraphManager
var driver: TramDriver
var body: TramBody
var rules: GameRules
var doors: Doors
var hud: HudLayer
var _station_distances: Array[float] = []
var _stopped: Array[bool] = []
var last_boarding := {}
const BOARDING_INTERVAL := 20.0
var _boarded: Array[bool] = []
var _last_announced := -1
var _headlights: Array = []
var _inside := -1
var departure_bay := 1
var _time_preset := "day"
var _manual_time := false
var _ortho := false
var _yaw := 0.0
var _pitch := -13.0
var bahri_position: Vector3
var bahri_stop: float
var qibly := false


## Initialize the route, train and station sensors before giving the player control.
func _ready() -> void:
	_graph = _world.get_node_or_null("TrackGraphManager") as TrackGraphManager
	# Track paths must be indexed before the driver can measure curves or resolve switches.
	_graph.rebuild_index()
	TimeOfDayBus.apply_preset("day")

	_setup_train()
	_setup_rules_and_hud()
	_setup_doors()
	_setup_stations()
	_setup_audio()
	_add_headlights()
	_cab_cam.position = Vector3(-.33, 2.265, -6.84)
	_center_cab_view()
	_orbit_cam.position = Vector3(17.0, 9.5, -16.0)
	_apply_camera_mode(_camera_mode)
	# A normal F5 launch opens the menu. Tests embedding Main can drive the scene directly.
	if get_tree().current_scene == self:
		_show_menu()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Build the active train before parking its copies and registering occupied tracks.
func _setup_train() -> void:
	body = TramBody.new()
	body.name = "StationDetector"

	driver = TramDriver.new()
	driver.name = "TramDriver"
	driver.graph = _graph
	driver.rig = _rig
	driver.body = body
	add_child(driver)
	FleetBuilder.assemble(self, driver, _rig, null if procedural_tram else tram_scene)
	# The middle car carries the detector so the platform measures the centre of the train.
	driver.cars[1].add_child(body)
	driver.start(START_OFFSET_M)
	CrossoverMesh.build(_graph, driver.network)
	FleetBuilder.park(self, driver)


## Connect the score and result events before the first station can report a stop.
func _setup_rules_and_hud() -> void:
	hud = HudLayer.new() if procedural_ui or not hud_scene else hud_scene.instantiate()
	hud.name = "DrivingHUD"
	add_child(hud)

	rules = GameRules.new()
	rules.name = "GameRules"
	add_child(rules)
	rules.message.connect(func(t): hud.show_message(t, 4.0))
	rules.game_over.connect(_on_game_over)
	driver.derailed.connect(rules.derail)


## Bind the active car panels and let the door controller handle animation.
func _setup_doors() -> void:
	doors = Doors.new()
	doors.name = "FoldingDoors"
	doors.tram = driver
	_rig.add_child(doors)
	for mount in driver.cars:
		doors.register_car(mount.get_node("BlueRamlTram"))
	doors.opened.connect(_on_doors_opened)
	doors.rejected.connect(_on_doors_rejected)


## Align the mosque detector and initialize per-station state for a departure at Raml.
func _setup_stations() -> void:
	# Match the gameplay sensor to the extended platform. Copy the shape before resizing it.
	var qaed := _graph.get_station("qaed_ibrahim")
	qaed.platform_length_m = QAED_PLATFORM_LENGTH
	# The platform centre is 90.7 m along the segment. The mosque block starts at 66.78 m.
	qaed.global_position = driver.network.sample("mosque", 90.7 - 66.78) + Vector3.UP * SENSOR_HEIGHT
	for shape in qaed.get_children():
		if shape is CollisionShape3D and shape.shape is BoxShape3D:
			shape.shape = shape.shape.duplicate()
			shape.shape.size.z = QAED_PLATFORM_LENGTH

	_stopped.resize(STATION_IDS.size())
	_stopped[0] = true
	_boarded.resize(STATION_IDS.size())
	_inside = 0
	doors.in_station = true  # we start parked on the first platform
	_connect_stations()
	bahri_position = _graph.get_station("azarita").global_position
	bahri_stop = _station_distances[2]


## Attach sound sources after the driver, moving parts and door signals exist.
func _setup_audio() -> void:
	var horn := Horn.new()
	horn.name = "TramHorn"
	add_child(horn)
	var sound := preload("res://scripts/tram/tram_audio.gd").new()
	sound.name = "TramAudio"
	add_child(sound)
	sound.setup(driver, doors)


## Pause the trip clock while the departure camera and rail selector own the screen.
func _show_menu() -> void:
	var menu = (
		preload("res://scripts/ui/departure_menu.gd").new()
		if procedural_ui or not departure_scene
		else departure_scene.instantiate()
	)
	menu.name = "DepartureMenu"
	var view := Camera3D.new()
	view.name = "DepartureCamera"
	_rig.add_child(view)
	view.position = Vector3(10, 6, -15)
	view.look_at(_rig.to_global(Vector3(2, 1.5, 13)))
	view.current = true
	hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	# Read the selection before the menu frees itself and return control to the driving camera.
	menu.departed.connect(
		func():
			_take_departure(menu.selected_bay, menu.fleet)
			view.queue_free()
			_apply_camera_mode(_camera_mode)
			hud.show()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	add_child(menu)


## Exchange the active train with the selected parked set while keeping the driver and cameras
## alive.
func _take_departure(bay: int, fleet: Array) -> void:
	if bay == 1:
		return
	departure_bay = bay
	var net := driver.network
	var key := "bay%d" % bay
	var parked := get_node("ParkedBay%d" % bay) as Node3D
	parked.name = "ParkedBay1"
	for i in 3:
		var active := driver.cars[i].get_node("BlueRamlTram") as Node3D
		var static_car := parked.get_child(i) as Node3D
		static_car.global_transform = active.global_transform
		for j in 2:
			static_car.get_node("Bogie%d" % j).global_transform = (
				active.get_node("Bogie%d" % j).global_transform
			)
		_number_car(static_car, fleet[0] + i)
		_number_car(active, fleet[bay - 1] + i)
	# The old departure is now blocked. Release the selected bay before rebuilding the route.
	net.occupied["bay1"] = net.occupied[key]
	net.occupied.erase(key)
	net.departure = key
	driver.jump(START_OFFSET_M)
	var zone := _graph.get_station("raml_station")
	# Shift the Raml sensor by the lateral gap between tracks at the same distance along each
	# rail.
	zone.global_position += net.sample(key, 25) - net.sample("bay1", 25)
	doors.platform_sign = 1 if bay == 2 else -1
	hud.show_message("Tram %d   /   Rail %d" % [fleet[bay - 1], bay], 3)


## Update numeric fleet plates on both ends without changing the destination or side lettering.
func _number_car(car: Node3D, number: int) -> void:
	for item in car.get_children():
		if item is Label3D and item.text.is_valid_int():
			item.text = str(number)


## Cache each stopping target and bind its timetable index to the three platform signals.
func _connect_stations() -> void:
	for i in STATION_IDS.size():
		var zone: StationZone = _graph.get_station(STATION_IDS[i])
		if zone == null:
			push_warning("Station zone not found: " + STATION_IDS[i])
			_station_distances.append(0.0)
			continue
		_station_distances.append(driver.route_s_of(zone.global_position))
		_add_sign(zone, STATION_NAMES[i])
		zone.tram_entered_station.connect(_on_enter.bind(i))
		zone.tram_stopped_at_platform.connect(_on_platform_stop.bind(i))
		zone.tram_departed_station.connect(_on_leave.bind(i))


## Mount paired spotlights in cab coordinates and listen for lighting changes.
func _add_headlights() -> void:
	for x in [-0.8, 0.8]:
		var lamp := SpotLight3D.new()
		lamp.name = "LeftHeadlight" if x < 0 else "RightHeadlight"
		lamp.position = Vector3(x, 1.2, -8.34)
		lamp.rotation_degrees = Vector3(-3.0, 0.0, 0.0)
		lamp.spot_range = 70.0
		lamp.spot_angle = 30.0
		lamp.light_energy = 8.0
		lamp.light_color = Color("fff2c0")
		lamp.visible = false
		_rig.add_child(lamp)
		_headlights.append(lamp)
	TimeOfDayBus.time_changed.connect(_on_time_changed)


## Refresh the platform before displaying the driver's next stopping target.
func _process(_delta: float) -> void:
	_update_platform()
	_update_hud()
	if not _manual_time:
		_update_lighting()
	_orbit_cam.look_at(driver.cars[1].global_position + Vector3(0.0, 2.5, 0.0), Vector3.UP)


## Move Azarita's detector and stopping target together when the route changes tracks.
func _update_platform() -> void:
	if qibly != driver.serving_qibly:
		qibly = driver.serving_qibly
		var zone := _graph.get_station("azarita")
		if qibly:
			zone.platform_side = "QIBLY"
			var point := driver.parallel.curve.sample_baked(AZARITA_QIBLY_OFFSET)
			zone.global_position = driver.parallel.to_global(point) + Vector3.UP * SENSOR_HEIGHT
			_station_distances[2] = driver.network.east_start + AZARITA_QIBLY_OFFSET
		else:
			zone.platform_side = "BAHRI"
			zone.global_position = bahri_position
			_station_distances[2] = bahri_stop

	# Only Raml Rail 2 and the Qibly stop at Azarita use the right-hand doors.
	var right_platform := (_inside == 0 and departure_bay == 2) or (_inside == 2 and qibly)
	doors.platform_sign = 1 if right_platform else -1
	doors.in_station = _inside >= 0
	# The panels still block traction while closing.
	driver.traction_enabled = not doors.is_open()


## Show station distance, timetable and switch choices using the same route state.
func _update_hud() -> void:
	var station_index := rules.next_station_index()
	var next_text := (
		"Free drive   /   R to change cab when stopped" if rules.free_drive else "End of line"
	)
	if station_index >= 0:
		# Route progress follows the front car. Add one car spacing to align the middle detector.
		var target := _station_distances[station_index] + TramDriver.PITCH
		var distance := maxf(0.0, target - driver.route_s())
		next_text = "Next: %s  %d m" % [STATION_NAMES[station_index], int(distance)]

		if distance < 80.0 and station_index != _last_announced:
			_last_announced = station_index
			hud.show_message("Approaching: " + STATION_NAMES[station_index], 3.0)

		hud.show_stats(rules.score, rules.time_to_deadline(station_index), STATION_NAMES[station_index])
	else:
		hud.show_stats(rules.score, 0.0, "")

	if not _boarded[0] and _inside == 0:
		next_text = "Open doors (O) to board passengers"
	var hint := driver.switch_hint()
	if not hint.is_empty():
		next_text += "\n" + hint
	hud.show_status(driver.speed, ("REV  " if driver.reverse else "") + next_text)


## Change the lighting at one third and two thirds of the route unless T overrides it.
func _update_lighting() -> void:
	var progress := driver.route_s() / maxf(1.0, driver.total_length())
	var preset := "day"
	if progress > 0.66:
		preset = "night"
	elif progress > 0.33:
		preset = "evening"
	if preset != _time_preset:
		_time_preset = preset
		TimeOfDayBus.apply_preset(preset)


## Remember which station can accept boarding and allow another stop on a free-drive revisit.
func _on_enter(_id: String, _tram: Node, i: int) -> void:
	_inside = i
	if rules.free_drive:
		_stopped[i] = false


## Forward the first detected stop to the rules with its alignment error in metres.
func _on_platform_stop(_id: String, error_m: float, _side: String, i: int) -> void:
	if _stopped[i]:
		return
	_stopped[i] = true
	rules.station_stopped(i, error_m)


## Count a pass through the sensor as a miss if the driver never stopped there.
func _on_leave(_id: String, i: int) -> void:
	if _inside == i:
		_inside = -1
	if not _stopped[i]:
		_stopped[i] = true
		if rules.free_drive:
			rules.penalty("missed_station")
		else:
			rules.station_missed(i)


## Award boarding points once per station per cooldown, measured on the trip clock.
func _on_doors_opened() -> void:
	if _inside < 0:
		return
	# A first visit is immediately eligible for boarding.
	var previous: float = last_boarding.get(_inside, -BOARDING_INTERVAL)
	var remaining := BOARDING_INTERVAL - (rules.elapsed - previous)
	if remaining > 0:
		hud.show_message("Boarding available in %d s" % ceili(remaining), 2)
		return
	last_boarding[_inside] = rules.elapsed
	_boarded[_inside] = true
	rules.bonus(10, "Passengers boarded")


## Penalize an opening attempt in motion or explain why the stationary tram cannot board.
func _on_doors_rejected(reason: String) -> void:
	if reason == "moving":
		rules.penalty("doors_moving")
	else:
		hud.show_message("Doors open only inside a station", 3.0)


## Switch both cab lights together when the shared night factor crosses the threshold.
func _on_time_changed(_hours: float, night: float) -> void:
	for l in _headlights:
		l.visible = night > 0.3


## Connect the result overlay to recovery before displaying the final score.
func _on_game_over(won: bool, reason: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var end: EndScreen = (
		EndScreen.new() if procedural_ui or not result_scene else result_scene.instantiate()
	)
	end.name = "TripResult"
	add_child(end)
	end.continued.connect(_continue_driving)
	end.show_result(won, reason, rules.score, rules.free_drive)


## Resume at rest with the timetable disabled and the same world loaded.
func _continue_driving() -> void:
	rules.continue_driving()
	driver.resume_drive()
	hud.show_message("Free drive   /   No timetable", 3)


## Handle individual commands. TramDriver polls held driving keys on physics ticks.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _camera_mode == CameraMode.CAB and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mouse_delta: Vector2 = event.relative
			_yaw = clampf(_yaw - mouse_delta.x * 0.1, -100.0, 100.0)
			_pitch = clampf(_pitch - mouse_delta.y * 0.1, -60.0, 40.0)
			_cab_cam.rotation_degrees = Vector3(_pitch, _yaw, 0.0)
		return
	if not (event is InputEventKey):
		return
	var key: Key = event.keycode
	# Discard releases and key repeats so holding Q cannot repeatedly cancel the request.
	if not event.pressed or event.echo:
		return
	match key:
		KEY_RIGHT, KEY_LEFT, KEY_Q, KEY_E:
			if driver.upcoming() < 0:
				hud.show_message("No junction ahead", 2)
			elif key in [KEY_RIGHT, KEY_E]:
				driver.toggle_turn(TramDriver.Turn.RIGHT)
			else:
				driver.toggle_turn(TramDriver.Turn.LEFT)
		KEY_R:
			if driver.speed == 0 and not doors.is_open():
				_select_cab(not driver.reverse)
			else:
				hud.show_message("Stop and close doors to switch cabs", 2)
		KEY_HOME:
			_center_cab_view()
		# Debug jumps start at Raml or a segment boundary with the forward cab selected.
		KEY_F1, KEY_F2, KEY_F3:
			driver.speed = 0
			_select_cab(false)
			driver.pending = 0
			var dest := START_OFFSET_M if key == KEY_F1 else float(driver._lengths[0])
			if key == KEY_F3:
				dest += driver._lengths[1]
			driver.jump(dest)
		KEY_C:
			var next_mode := (int(_camera_mode) + 1) % CameraMode.size()
			_apply_camera_mode(next_mode as CameraMode)
		KEY_1:
			_apply_camera_mode(CameraMode.CAB)
		KEY_2:
			_apply_camera_mode(CameraMode.CHASE)
		KEY_3:
			_apply_camera_mode(CameraMode.ORBIT)
		KEY_T:
			_manual_time = true
			var next_preset: String = "evening" if TimeOfDayBus.night_factor < 0.3 else "day"
			TimeOfDayBus.apply_preset(next_preset)
		KEY_P:
			_toggle_projection()
		KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Change all three lenses together so a camera change preserves the selected projection.
func _toggle_projection() -> void:
	_ortho = not _ortho
	# Orthographic size controls visible world extent. Exterior views need room for several
	# cars.
	var sizes := {_cab_cam: 8.0, _chase_cam: 25.0, _orbit_cam: 40.0}
	for cam in sizes:
		if _ortho:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = sizes[cam]
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE


## Make the camera selected by the player the active viewport camera.
func _apply_camera_mode(mode: CameraMode) -> void:
	_camera_mode = mode
	_cab_cam.current = (_camera_mode == CameraMode.CAB)
	_chase_cam.current = (_camera_mode == CameraMode.CHASE)
	_orbit_cam.current = (_camera_mode == CameraMode.ORBIT)


## Attach a camera-facing name to the sensor so it follows any platform relocation.
func _add_sign(zone: Node3D, text: String) -> void:
	var l := Label3D.new()
	l.name = "StationSign"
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


## Transfer the driver's viewpoint and lights to the chosen end and clear the previous turn.
func _select_cab(rear: bool) -> void:
	driver.reverse = rear
	driver.pending = TramDriver.Turn.STRAIGHT
	var car := driver.cars[2 if rear else 0].get_node("BlueRamlTram")
	# Keep local transforms. The rear car's half-turn supplies the opposite viewing direction.
	_cab_cam.reparent(car, false)
	for lamp in _headlights:
		lamp.reparent(car, false)
	_center_cab_view()
	_apply_camera_mode(CameraMode.CAB)
	hud.show_message("Rear cab" if rear else "Front cab", 2)


## Restore the driver's seated eye position and a slight downward view of the instruments.
func _center_cab_view() -> void:
	_yaw = 0
	_pitch = -13
	_cab_cam.rotation_degrees = Vector3(_pitch, _yaw, 0)
	_cab_cam.position.x = -.33
