extends Node3D
# Root controller for Alexandria Line: world, tram, rules, doors, HUD and cameras.

const FleetBuilder = preload("res://scripts/procedural/fleet_builder.gd")
const CrossoverMesh = preload("res://scripts/procedural/crossover_mesh.gd")

@export_group("Editable scenes")
@export var tram_scene: PackedScene
@export var departure_scene: PackedScene
@export var hud_scene: PackedScene
@export var result_scene: PackedScene

## The same index selects the station name, HUD target and boarding order.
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
var _graph: TrackGraphManager
var driver: TramDriver
var body: TramBody
var rules: GameRules
var doors: Doors
var hud: HudLayer
var targets: Array[float] = []
var station := 0
var _yaw := 0.0
var _pitch := -13.0


## Initialize the route, train and station sensors before giving the player control.
func _ready() -> void:
	_graph = _world.get_node_or_null("TrackGraphManager") as TrackGraphManager
	# Track paths must be indexed before the driver can measure curves or resolve switches.
	_graph.rebuild_index()
	TimeOfDayBus.apply_preset("day")

	_setup_train()
	hud = hud_scene.instantiate()
	add_child(hud)
	rules = GameRules.new()
	rules.name = "GameRules"
	add_child(rules)
	rules.game_over.connect(_on_game_over)
	driver.missed_end.connect(rules.miss)
	driver.switched.connect(_switch_platform)
	_setup_doors()
	_setup_stations()
	_setup_audio()
	_cab_cam.position = Vector3(-.33, 2.265, -6.84)
	_center_cab_view()
	_show_menu()


## The middle car carries the platform detector.
func _setup_train() -> void:
	body = TramBody.new()
	body.name = "StationDetector"

	driver = TramDriver.new()
	driver.name = "TramDriver"
	driver.body = body
	add_child(driver)
	FleetBuilder.assemble(self, driver, _rig, tram_scene)
	# The middle car carries the detector so the platform measures the centre of the train.
	driver.cars[1].add_child(body)
	driver.start(_graph)
	CrossoverMesh.build(_graph, driver)


## Bind the active car panels and let the door controller handle animation.
func _setup_doors() -> void:
	doors = Doors.new()
	doors.name = "FoldingDoors"
	doors.tram = driver
	_rig.add_child(doors)
	for mount in driver.cars:
		doors.register_car(mount.get_node("BlueRamlTram"))
	doors.opened.connect(_board)
	doors.rejected.connect(func(_reason): hud.show_message("Stop at a platform before opening"))
	doors.in_station = true


## Align the mosque detector and initialize per-station state for a departure at Raml.
func _setup_stations() -> void:
	# Match the gameplay sensor to the extended platform. Copy the shape before resizing it.
	var qaed := _graph.get_station("qaed_ibrahim")
	qaed.platform_length_m = QAED_PLATFORM_LENGTH
	# The detector follows the middle car, one pitch behind the lead car.
	var mosque_center := driver.rails[0].curve.get_baked_length() + 90.7
	qaed.global_position = driver.point(mosque_center) + Vector3.UP * SENSOR_HEIGHT
	for shape in qaed.get_children():
		if shape is CollisionShape3D and shape.shape is BoxShape3D:
			shape.shape = shape.shape.duplicate()
			shape.shape.size.z = QAED_PLATFORM_LENGTH

	targets = [START_OFFSET_M, mosque_center + TramDriver.PITCH,
		driver.east_start + 235.272 + TramDriver.PITCH]
	for i in STATION_IDS.size():
		var zone := _graph.get_station(STATION_IDS[i])
		_add_sign(zone, STATION_NAMES[i])
		zone.tram_entered_station.connect(_enter.bind(i))
		zone.tram_departed_station.connect(_leave.bind(i))


## Move the Azarita trigger and door side together when the train takes the right exit.
func _switch_platform() -> void:
	var zone := _graph.get_station("azarita")
	var rail := driver.parallel
	zone.global_position = rail.to_global(rail.curve.sample_baked(AZARITA_QIBLY_OFFSET)) + Vector3.UP * SENSOR_HEIGHT
	zone.platform_side = "QIBLY"
	targets[2] = driver.east_start + AZARITA_QIBLY_OFFSET + TramDriver.PITCH
	doors.platform_sign = 1


## Station zones report when the middle car enters and leaves the boarding area.
func _enter(_id: String, _body: Node, index: int) -> void:
	station = index
	doors.in_station = true


func _leave(_id: String, index: int) -> void:
	if station == index:
		station = -1
		doors.in_station = false
	if index == rules.next_stop:
		rules.miss()


## Ignore repeated openings once this stop has been served.
func _board() -> void:
	if station == rules.next_stop:
		hud.show_message("Boarded at " + STATION_NAMES[station])
		rules.board(station)


## Attach sound sources after the driver, moving parts and door signals exist.
func _setup_audio() -> void:
	var horn := Horn.new()
	horn.name = "TramHorn"
	add_child(horn)
	var sound := preload("res://scripts/tram/tram_audio.gd").new()
	sound.name = "TramAudio"
	add_child(sound)
	sound.setup(driver, doors)


## Starting the game releases the pause and enables mouse look.
func _show_menu() -> void:
	var menu = departure_scene.instantiate()
	add_child(menu)
	hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	menu.departed.connect(_start_trip)


func _start_trip() -> void:
	hud.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Show the next boarding target and the one switch choice.
func _process(_delta: float) -> void:
	driver.traction_enabled = not doors.is_open()
	if rules.finished:
		return
	var next := rules.next_stop
	var remaining := targets[next] - driver.distance_m
	var hint := "%s   %d m" % [STATION_NAMES[next], maxi(0, roundi(remaining))]
	if station == next:
		hint = "Stop and press O to board at " + STATION_NAMES[next]
	elif doors.is_open():
		hint = "Press O to close doors"
	if next == 2:
		hint += "   /   Qibly" if driver.requested else "   /   Bahri"
		if not driver.committed:
			hint += "   Q straight   E right"
	hud.show_status(driver.speed, hint)
	hud.stats.text = "Stations served   %d / 3" % next


func _on_game_over(won: bool, reason: String) -> void:
	var result: EndScreen = result_scene.instantiate()
	add_child(result)
	result.show_result(won, reason, rules.next_stop)


## Handle individual commands. TramDriver polls held driving keys on physics ticks.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _cab_cam.current and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mouse_delta: Vector2 = event.relative
			_yaw = clampf(_yaw - mouse_delta.x * 0.1, -100.0, 100.0)
			_pitch = clampf(_pitch - mouse_delta.y * 0.1, -60.0, 40.0)
			_cab_cam.rotation_degrees = Vector3(_pitch, _yaw, 0.0)
		return
	if not (event is InputEventKey):
		return
	var key: Key = event.keycode
	# Discard releases and key repeats so commands fire once per press.
	if not event.pressed or event.echo:
		return
	match key:
		KEY_Q, KEY_E:
			if driver.committed:
				hud.show_message("Already past the switch")
			else:
				driver.choose_exit(key == KEY_E)
		KEY_HOME:
			_center_cab_view()
		KEY_1, KEY_2, KEY_C:
			var cab := key == KEY_1 or (key == KEY_C and not _cab_cam.current)
			_cab_cam.current = cab
			_chase_cam.current = not cab
		KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Attach a camera-facing name to the sensor so it follows any platform relocation.
func _add_sign(zone: Node3D, text: String) -> void:
	var sign_label := Label3D.new()
	sign_label.name = "StationSign"
	sign_label.text = text
	sign_label.position = Vector3(0.0, 9.0, 0.0)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.font_size = 96
	sign_label.pixel_size = 0.02
	sign_label.outline_size = 24
	sign_label.modulate = Color("ffd23f")
	sign_label.outline_modulate = Color.BLACK
	sign_label.no_depth_test = true
	zone.add_child(sign_label)


## Reset mouse look to the driver's seated viewpoint.
func _center_cab_view() -> void:
	_yaw = 0
	_pitch = -13
	_cab_cam.rotation_degrees = Vector3(_pitch, _yaw, 0)
	_cab_cam.position.x = -.33
