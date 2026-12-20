class_name TramDriver
extends Node
# Drives the tram along a chain of track edges (Path3D) with W/S control.

signal missed_end
signal switched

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

const PITCH := 17.1
const BODY_HEIGHT := 4.255
const START := 45.5
const SWITCH_START := 28.0
const SWITCH_END := 64.0
const NOSE := 8.25

var cars: Array[Node3D] = []
var rails: Array[Path3D] = []
var parallel: Path3D
var body: TramBody
var speed := 0.0
var power_applied := false
var traction_enabled := true
var distance_m := START
var east_start := 0.0
var route_end := 0.0
var requested := false
var committed := false


## Measure the two segment boundaries once. Only Azarita has a choice of rail.
func start(graph: TrackGraphManager) -> void:
	for id in ROUTE:
		rails.append(graph.get_edge(id))
	parallel = graph.get_edge(ROUTE[2].replace("bahri", "qibly"))
	east_start = rails[0].curve.get_baked_length() + rails[1].curve.get_baked_length()
	route_end = east_start + rails[2].curve.get_baked_length()
	_pose()


## Apply acceleration in metres per second squared.
func _physics_process(delta: float) -> void:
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
	speed = clampf(speed, 0.0, MAX_SPEED)
	advance(speed * delta)


## E selects the crossover. Q restores the straight route until the nose reaches the points.
func choose_exit(right: bool) -> void:
	if not committed:
		requested = right


## Lock the choice at the front of the train so all six bogies use the same path.
func advance(step: float) -> void:
	distance_m += step
	if not committed and distance_m + NOSE >= east_start + SWITCH_START:
		committed = true
		if requested:
			switched.emit()
	if distance_m + NOSE >= route_end:
		speed = 0
		missed_end.emit()
	body.current_speed_mps = speed
	_pose()


## Use the same smooth curve for the visible diagonal and each wheel truck.
func crossover(at: float) -> Vector3:
	var bahri := rails[2].to_global(rails[2].curve.sample_baked(at))
	var qibly := parallel.to_global(parallel.curve.sample_baked(at))
	return bahri.lerp(qibly, smoothstep(SWITCH_START, SWITCH_END, at))


## Convert total distance to a position on one of the three local track curves.
func point(at: float) -> Vector3:
	if committed and requested and at >= east_start + SWITCH_START:
		return crossover(at - east_start)
	for rail in rails:
		var length := rail.curve.get_baked_length()
		if at <= length:
			return rail.to_global(rail.curve.sample_baked(at))
		at -= length
	return rails[2].to_global(rails[2].curve.sample_baked(rails[2].curve.get_baked_length()))


## Place each rigid car between its two bogies and steer each bogie along its local tangent.
func _pose() -> void:
	for i in cars.size():
		# Each car follows the same path, one car spacing behind the previous one.
		var distance := distance_m - i * PITCH
		var front_distance := distance + BOGIE_SPACING / 2
		var rear_distance := distance - BOGIE_SPACING / 2
		var front := point(front_distance)
		var rear := point(rear_distance)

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
	var tangent := point(distance + .5) - point(distance - .5)
	tangent.y = 0
	bogie.global_position = position_on_rail
	bogie.look_at(position_on_rail + tangent)
