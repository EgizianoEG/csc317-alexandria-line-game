extends Node3D
# Root controller for Alexandria Line: world, tram, rules, doors, HUD and cameras.

enum CameraMode { CAB, CHASE, ORBIT }

const STATION_IDS := ["raml_station", "qaed_ibrahim", "azarita"]
const STATION_NAMES := ["Mahatet El Raml", "El Qaed Ibrahim", "El Azarita"]
const SCHEDULE := [0.0, 75.0, 140.0]   # seconds. Station 0 is the start, so no deadline.
const START_OFFSET_M := TramDriver.START # start parked on the Raml platform

@onready var _world: Node3D = $AlexandriaWorld
@onready var _rig: Node3D = $PreviewRig
@onready var _cab_cam: Camera3D = $PreviewRig/CabCamera
@onready var _chase_cam: Camera3D = $PreviewRig/ChasePivot/ChaseSpringArm/ChaseCamera
@onready var _orbit_cam: Camera3D = $PreviewRig/OrbitCamera
var _camera_mode: CameraMode = CameraMode.CAB
var _graph: TrackGraphManager
var driver: TramDriver
var body: TramBody
var rules: GameRules
var doors: Doors
var hud: HudLayer
var _station_s: Array = []
var _stopped: Array = []
var last_boarding := {}
const BOARDING_INTERVAL := 20.0
var _boarded: Array = []
var _announced: Array = []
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

func _ready() -> void:
	_graph = _world.get_node_or_null("TrackGraphManager") as TrackGraphManager
	_graph.rebuild_index()
	TimeOfDayBus.apply_preset("day")

	# Physics body, so the station platforms can detect the tram
	body = TramBody.new()

	# Driving along the track
	driver = TramDriver.new()
	driver.graph = _graph
	driver.rig = _rig
	driver.body = body
	add_child(driver)
	for i in 3:
		var mount := _rig if i == 0 else Node3D.new()
		if i > 0:
			add_child(mount)
		var car := preload("res://scripts/tram/blue_car.gd").new()
		car.name = "BlueRamlTram"
		mount.add_child(car)
		car.build(i)
		driver.cars.append(mount)
	driver.cars[1].add_child(body)
	driver.start(START_OFFSET_M)
	_park_trams()
	var qaed := _graph.get_station("qaed_ibrahim")
	qaed.platform_length_m = 41.4
	qaed.global_position = driver.network.sample("mosque",90.7-66.78)+Vector3.UP*1.445
	for shape in qaed.get_children():
		if shape is CollisionShape3D and shape.shape is BoxShape3D:
			shape.shape = shape.shape.duplicate()
			shape.shape.size.z = 41.4

	hud = HudLayer.new()
	add_child(hud)

	rules = GameRules.new()
	add_child(rules)
	rules.configure(SCHEDULE)
	rules.skip(0)
	rules.message.connect(func(t): hud.show_message(t, 4.0))
	rules.game_over.connect(_on_game_over)
	driver.derailed.connect(rules.derail)

	doors = Doors.new()
	doors.tram = driver
	_rig.add_child(doors)
	for mount in driver.cars:
		doors.leaves.append_array(mount.get_node("BlueRamlTram").leaves)
	doors.opened.connect(_on_doors_opened)
	doors.rejected.connect(_on_doors_rejected)

	_stopped.resize(STATION_IDS.size())
	_stopped.fill(false)
	_stopped[0] = true
	_boarded.resize(STATION_IDS.size())
	_boarded.fill(false)
	_announced.resize(STATION_IDS.size())
	_announced.fill(false)
	_inside = 0
	doors.in_station = true   # we start parked on the first platform
	_connect_stations()
	bahri_position = _graph.get_station('azarita').global_position
	bahri_stop = _station_s[2]
	_add_headlights()
	add_child(Horn.new())
	_cab_cam.position = Vector3(-.33, 2.265, -6.84)
	_cab_cam.rotation_degrees = Vector3(-13.0, 0.0, 0.0)
	_orbit_cam.position = Vector3(17.0, 9.5, -16.0)
	_apply_camera_mode()
	if get_tree().current_scene == self:
		_show_menu()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show_menu() -> void:
	var menu := preload("res://scripts/ui/departure_menu.gd").new()
	menu.name = "DepartureMenu"
	var view := Camera3D.new()
	_rig.add_child(view)
	view.position = Vector3(10,6,-15)
	view.look_at(_rig.to_global(Vector3(2,1.5,13)))
	view.current = true
	hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	menu.departed.connect(func():
		_take_departure(menu.selected_bay,menu.fleet)
		view.queue_free()
		_apply_camera_mode()
		hud.show()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	add_child(menu)


# Called once from the paused departure menu. Keep the moving rig and its
# cameras intact, exchanging the parked representation with the chosen set.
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
			static_car.get_node("Bogie%d"%j).global_transform = active.get_node("Bogie%d"%j).global_transform
		_number_car(static_car,fleet[0]+i)
		_number_car(active,fleet[bay-1]+i)
	net.occupied["bay1"] = net.occupied[key]
	net.occupied.erase(key)
	net.departure = key
	driver.jump(START_OFFSET_M)
	var zone := _graph.get_station("raml_station")
	zone.global_position += net.sample(key,25)-net.sample("bay1",25)
	doors.platform_sign = 1 if bay == 2 else -1
	hud.show_message("Tram %d   /   Rail %d" % [fleet[bay-1],bay],3)


func _number_car(car: Node3D, number: int) -> void:
	for item in car.get_children():
		if item is Label3D and item.text.is_valid_int():
			item.text = str(number)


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
		sl.position = Vector3(x, 1.2, -8.34)
		sl.rotation_degrees = Vector3(-3.0, 0.0, 0.0)
		sl.spot_range = 70.0
		sl.spot_angle = 30.0
		sl.light_energy = 8.0
		sl.light_color = Color("fff2c0")
		sl.visible = false
		_rig.add_child(sl)
		_headlights.append(sl)
	TimeOfDayBus.time_changed.connect(_on_time_changed)

func _process(_delta: float) -> void:
	var serving_right := driver.serving_qibly
	if qibly != serving_right:
		qibly = serving_right
		var zone := _graph.get_station("azarita")
		zone.platform_side = "QIBLY" if qibly else "BAHRI"
		zone.global_position = bahri_position
		_station_s[2] = bahri_stop
		if qibly:
			zone.global_position = driver.parallel.to_global(driver.parallel.curve.sample_baked(162.504)) + Vector3.UP * 1.445
			_station_s[2] = driver.total_length() - driver._lengths[2] + 162.504
	doors.platform_sign = 1 if (_inside == 0 and departure_bay == 2) or (_inside == 2 and qibly) else -1
	doors.in_station = _inside >= 0
	driver.traction_enabled = not doors.is_open()
	var idx := rules.next_station_index()
	var next_text := "Free drive   /   R to change cab when stopped" if rules.free_drive else "End of line"
	if idx >= 0:
		var dist := maxf(0.0, _station_s[idx] + TramDriver.PITCH - driver.route_s())
		next_text = "Next: %s  %d m" % [STATION_NAMES[idx], int(dist)]

		if dist < 80.0 and not _announced[idx]:
			_announced[idx] = true
			hud.show_message("Approaching: " + STATION_NAMES[idx], 3.0)

		hud.show_stats(rules.score, rules.time_to_deadline(idx), STATION_NAMES[idx])
	else:
		hud.show_stats(rules.score, 0.0, "")

	if not _boarded[0] and _inside == 0:
		next_text = "Open doors (O) to board passengers"
	if driver.upcoming() >= 0:
		next_text += "\n" + driver.switch_hint()
	hud.show_status(driver.speed, ("REV  " if driver.reverse else "") + next_text)

	# The trip goes from day to evening to night
	var frac := driver.route_s() / maxf(1.0, driver.total_length())
	var want := "day"
	if frac > 0.66:
		want = "night"
	elif frac > 0.33:
		want = "evening"
	if not _manual_time and want != _time_preset:
		_time_preset = want
		TimeOfDayBus.apply_preset(want)

	_orbit_cam.look_at(driver.cars[1].global_position + Vector3(0.0, 2.5, 0.0), Vector3.UP)


func _on_enter(_id: String, _tram: Node, i: int) -> void:
	_inside = i
	if rules.free_drive:
		_stopped[i] = false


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
		if rules.free_drive:
			rules.penalty("missed_station")
		else:
			rules.station_missed(i)


func _on_doors_opened() -> void:
	if _inside < 0:
		return
	var remaining := BOARDING_INTERVAL - (rules.elapsed - float(last_boarding.get(_inside,-BOARDING_INTERVAL)))
	if remaining > 0:
		hud.show_message("Boarding available in %d s" % ceili(remaining),2)
		return
	last_boarding[_inside] = rules.elapsed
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
	end.continued.connect(_continue_driving)
	end.show_result(won, reason, rules.score, rules.free_drive)


func _continue_driving() -> void:
	rules.continue_driving()
	driver.resume_drive()
	hud.show_message("Free drive   /   No timetable",3)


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
		KEY_RIGHT, KEY_LEFT, KEY_Q, KEY_E:
			driver.toggle_turn(TramDriver.Turn.RIGHT if key_ev.keycode in [KEY_RIGHT,KEY_E] else TramDriver.Turn.LEFT)
			if driver.upcoming() < 0:
				hud.show_message("No junction ahead",2)
		KEY_R:
			if driver.speed == 0 and not doors.is_open():
				_select_cab(not driver.reverse)
			else:
				hud.show_message("Stop and close doors to switch cabs",2)
		KEY_HOME:
			_yaw = 0
			_pitch = -13
			_cab_cam.rotation_degrees = Vector3(-13,0,0)
			_cab_cam.position.x = -.33
		KEY_F1, KEY_F2, KEY_F3:
			driver.speed = 0
			_select_cab(false)
			driver.pending = 0
			var dest := START_OFFSET_M if key_ev.keycode == KEY_F1 else float(driver._lengths[0])
			if key_ev.keycode == KEY_F3:
				dest += driver._lengths[1]
			driver.jump(dest)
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


func _select_cab(rear: bool) -> void:
	driver.reverse = rear
	driver.pending = TramDriver.Turn.STRAIGHT
	var car := driver.cars[2 if rear else 0].get_node("BlueRamlTram")
	_cab_cam.reparent(car,false)
	for lamp in _headlights:
		lamp.reparent(car,false)
	_yaw = 0
	_pitch = -13
	_cab_cam.rotation_degrees = Vector3(_pitch,0,0)
	_camera_mode = CameraMode.CAB
	_apply_camera_mode()
	hud.show_message("Rear cab" if rear else "Front cab",2)


func _park_trams() -> void:
	for bay in [2,3]:
		var track := _graph.get_edge("seg_00_raml_terminus__raml_stub_bay_%d"%bay) as Path3D
		var train := Node3D.new()
		train.name = "ParkedBay%d"%bay
		add_child(train)
		for i in 3:
			var car := driver.cars[i].get_node("BlueRamlTram").duplicate() as Node3D
			train.add_child(car,true)
			var d := TramDriver.START - i*TramDriver.PITCH
			if i==0:
				driver.network.occupied["bay%d"%bay] = d+driver.network.COUPLER
			var a := track.to_global(track.curve.sample_baked(d+4.6))
			var b := track.to_global(track.curve.sample_baked(d-4.6))
			car.global_transform = Transform3D(Basis.looking_at((a-b).normalized()),(a+b)/2)*Transform3D(car.basis,Vector3.ZERO)
			for j in 2:
				var bogie := car.get_node("Bogie%d"%j) as Node3D
				bogie.global_position = a if j==0 else b
			_batch_parked_panels(car)
			for item in car.get_children():
				if item is Label3D and item.text.is_valid_int():
					item.text = str(174+bay*3+i)
				if item is GeometryInstance3D:
					item.visibility_range_end = 240


# Parked doors never move. Combine all instances of each paint finish per car.
func _batch_parked_panels(car: Node3D) -> void:
	var groups := {}
	for node in car.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = node.multimesh
		if not mm.mesh is BoxMesh:
			continue
		var key: Color = mm.mesh.material.albedo_color
		if not groups.has(key):
			groups[key] = [mm.mesh, []]
		var relative: Transform3D = car.global_transform.affine_inverse() * node.global_transform
		for i in mm.instance_count:
			groups[key][1].append(relative * mm.get_instance_transform(i))
		node.free()
	for group in groups.values():
		var batch := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = group[0]
		mm.instance_count = group[1].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i,group[1][i])
		batch.multimesh = mm
		car.add_child(batch)
