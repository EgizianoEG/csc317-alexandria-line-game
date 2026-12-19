class_name TramDriver
extends Node
# Drives the tram along a chain of track edges (Path3D) with W/S control.

signal route_finished
signal derailed(reason: String)

const MAX_SPEED := 16.6  # m/s
const ACCEL := 1.5  # m/s^2 while W is held
const BRAKE := 2.0  # m/s^2 while S is held
const DRAG := 0.15  # m/s^2 when coasting
const BOGIE_SPACING := 9.2  # distance between the two bogies, in metres

# Track edge ids in driving order. The end of one edge is the start of the next.
const ROUTE := [
	"seg_00_raml_terminus__bahri_main_trunk",
	"seg_01_raml_to_qaed_ibrahim__bahri_main_trunk",
	"seg_02_qaed_ibrahim_to_azarita__bahri_main_trunk",
]

var graph: TrackGraphManager
var rig: Node3D  # node that holds the tram model and the cameras
var body: TramBody
var speed := 0.0
var power_applied := false
var traction_enabled := true  # main turns this off while the doors are open
var edge_index := 0
var offset := 0.0  # metres along the current edge
var reverse := false
var cars: Array[Node3D] = []
const PITCH := 17.1  # Centre-to-centre car spacing in metres.
const BODY_HEIGHT := 4.255
const START := 45.5
var network := preload("res://scripts/tram/rail_network.gd").new()
enum Turn { STRAIGHT, LEFT, RIGHT }
var pending: int:
	get:
		return network.pending
	set(value):
		network.pending = value
var lost := false
var serving_qibly := false
var parallel: Path3D
var _finished := false
var _lengths: Array = []


## Measure the Bahri reference route, find the parallel rails and place the train at its starting
## offset.
func start(start_offset: float) -> void:
	_lengths.clear()
	var qibly_edges: Array[Path3D] = []
	for id in ROUTE:
		var edge := graph.get_edge(id)
		if edge and edge.curve:
			_lengths.append(edge.curve.get_baked_length())
		else:
			_lengths.append(0.0)
		qibly_edges.append(graph.get_edge(id.replace("bahri", "qibly")))
	edge_index = 0
	offset = start_offset
	parallel = qibly_edges[2]
	network.setup(graph, ROUTE, _lengths, qibly_edges)
	network.reset(start_offset)
	_pose()


## Integrate speed in metres per second and pass a signed travel distance to the rail network.
func _physics_process(delta):
	if lost or graph == null or rig == null or _lengths.is_empty():
		return

	# Space has priority. Power requires closed doors, while braking is always available.
	power_applied = false
	if Input.is_key_pressed(KEY_SPACE):
		speed = 0
	elif (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) and traction_enabled:
		power_applied = true
		speed += ACCEL * delta
	elif Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		speed -= BRAKE * delta
	else:
		speed -= DRAG * delta
	# Speed is a magnitude. The selected cab supplies the sign of the displacement below.
	speed = clampf(speed, 0.0, MAX_SPEED)

	# Speed times the physics step gives metres travelled. Reversing changes the sign.
	advance(speed * delta * (-1 if reverse else 1))


## Compute the reference distance where the leading end reaches an Azarita crossover.
func _entry(i: int, backwards: bool) -> float:
	# Going forward, the nose reaches the near end first. In reverse, the tail reaches the far end.
	var crossing: Dictionary = network.blocks["cross1" if i == 0 else "cross2"]
	if backwards:
		return crossing.origin + crossing.length + network.TAIL
	return crossing.origin - network.FRONT


## Return 0 or 1 for the Azarita switches, 2 for another junction and -1 when none remains.
func upcoming() -> int:
	var event := network.upcoming(reverse)
	if event.is_empty():
		return -1
	match event.name:
		"Azarita west":
			return 0
		"Azarita east":
			return 1
		_:
			return 2


## Queue the next manoeuvre or cancel it by requesting the same direction again.
func toggle_turn(turn: Turn) -> void:
	if lost or upcoming() < 0:
		return
	if pending == turn:
		pending = Turn.STRAIGHT
	else:
		pending = turn


## List valid exits, distance from the leading end and the driver's pending choice.
func switch_hint() -> String:
	var event := network.upcoming(reverse)
	if event.is_empty():
		return ""
	var options := "Straight"
	if event.choices[1]:
		options += " or Q left"
	if event.choices[2]:
		options += " or E right"
	return (
		"%s  %d m  |  %s  |  Queued: %s"
		% [event.name, ceili(event.distance), options, ["Straight", "Q left", "E right"][pending]]
	)


## Clear motion and back away two metres after an impact so the driver can choose again.
func resume_drive() -> void:
	speed = 0.0
	body.current_speed_mps = 0.0
	pending = Turn.STRAIGHT
	if lost:
		# Leave room to choose again without immediately hitting the same limit.
		lost = false
		network.failure = ""
		advance(2.0 if reverse else -2.0)


## Rebuild the occupied route from the departure bay and refresh the pose without an extra travel
## step.
func jump(dest: float) -> void:
	network.reset(dest)
	advance(0)


## Resolve signed travel, synchronize the station sensor and report failures or a normal track end.
func advance(distance: float) -> void:
	if lost:
		return
	network.move_to(network.s + distance)
	# The occupied block identifies which of Azarita's separated platforms the train will serve.
	var lead: String = network.spans.back().key
	serving_qibly = lead.begins_with("q") or lead in ["cross1", "college"]
	# Convert network progress to a segment index and residual distance for the HUD.
	offset = network.progress()
	edge_index = 0
	while edge_index < 2 and offset > _lengths[edge_index]:
		offset -= _lengths[edge_index]
		edge_index += 1
	if network.stopped:
		speed = 0
	lost = not network.failure.is_empty()
	# StationZone reads this value after any collision has forced speed to zero.
	body.current_speed_mps = speed
	_pose()
	if lost:
		derailed.emit(network.failure)
	elif network.stopped and not _finished:
		_finished = true
		route_finished.emit()


## Return progress in metres along the reference route, including all preceding segments.
func route_s() -> float:
	var distance := offset
	for i in edge_index:
		distance += _lengths[i]
	return distance


## Sum the three reference lengths used to normalize route progress for lighting.
func total_length() -> float:
	var total := 0.0
	for length in _lengths:
		total += length
	return total


## Project a world position onto the nearest reference curve and return its route distance.
func route_s_of(world_pos: Vector3) -> float:
	var nearest_distance := INF
	var nearest_offset := 0.0
	var segment_start := 0.0
	for i in ROUTE.size():
		var edge: Path3D = graph.get_edge(ROUTE[i])
		if edge != null and edge.curve != null:
			# Curve3D works in the Path3D's local frame. Compare the projected point in that same frame.
			var local := edge.to_local(world_pos)
			var local_offset := edge.curve.get_closest_offset(local)
			var distance := local.distance_to(edge.curve.sample_baked(local_offset))
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_offset = segment_start + local_offset
		segment_start += _lengths[i]
	return nearest_offset


## Place each rigid car between its two bogies and steer each bogie along its local tangent.
func _pose() -> void:
	for i in cars.size():
		# Each car follows the same path, one car spacing behind the previous one.
		var distance := network.s - i * PITCH
		var front_distance := distance + BOGIE_SPACING / 2
		var rear_distance := distance - BOGIE_SPACING / 2
		var front := network.point(front_distance)
		var rear := network.point(rear_distance)

		# The midpoint places the body. A horizontal heading keeps it level at crossings.
		var center := (front + rear) / 2
		center.y = BODY_HEIGHT
		var heading := front - rear
		heading.y = 0
		cars[i].global_transform = Transform3D(Basis.looking_at(heading.normalized()), center)

		_place_bogie(cars[i].get_node("BlueRamlTram/Bogie0"), front, front_distance)
		_place_bogie(cars[i].get_node("BlueRamlTram/Bogie1"), rear, rear_distance)


## The track tangent at each wheel assembly can differ from the car's overall heading.
func _place_bogie(bogie: Node3D, position_on_rail: Vector3, distance: float) -> void:
	var tangent := network.point(distance + .5) - network.point(distance - .5)
	tangent.y = 0
	bogie.global_position = position_on_rail
	bogie.look_at(position_on_rail + tangent)
