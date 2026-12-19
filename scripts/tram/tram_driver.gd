class_name TramDriver
extends Node
# Drives the tram along a chain of track edges (Path3D) with W/S control.

signal route_finished

const MAX_SPEED := 16.6        # m/s
const ACCEL := 1.5             # m/s^2 while W is held
const BRAKE := 2.0             # m/s^2 while S is held
const DRAG := 0.15             # m/s^2 when coasting
const BOGIE_SPACING := 9.2     # distance between the two bogies, in metres

# Track edge ids in driving order. The end of one edge is the start of the next.
const ROUTE := [
	"seg_00_raml_terminus__bahri_main_trunk",
	"seg_01_raml_to_qaed_ibrahim__bahri_main_trunk",
	"seg_02_qaed_ibrahim_to_azarita__bahri_main_trunk",
]

var graph: TrackGraphManager
var rig: Node3D                 # node that holds the tram model and the cameras
var body: TramBody
var speed := 0.0
var traction_enabled := true    # main turns this off while the doors are open
var edge_index := 0
var offset := 0.0               # metres along the current edge
var _basis := Basis.IDENTITY
var _finished := false
var _lengths: Array = []


func start(start_offset: float) -> void:
	_lengths.clear()
	for id in ROUTE:
		var e: Path3D = graph.get_edge(id)
		if e != null and e.curve != null:
			_lengths.append(e.curve.get_baked_length())
		else:
			_lengths.append(0.0)
	edge_index = 0
	offset = start_offset
	_pose()


func _physics_process(delta):
	if graph == null or rig == null or _lengths.is_empty():
		return

	# Speed control
	if Input.is_key_pressed(KEY_W) and traction_enabled:
		speed += ACCEL * delta
	elif Input.is_key_pressed(KEY_S):
		speed -= BRAKE * delta
	else:
		speed -= DRAG * delta
	speed = clampf(speed, 0.0, MAX_SPEED)

	# Move forward along the track, and continue on the next edge at the end of this one
	offset += speed * delta
	while offset > _lengths[edge_index] and edge_index < ROUTE.size() - 1:
		offset -= _lengths[edge_index]
		edge_index += 1
	if edge_index == ROUTE.size() - 1 and offset >= _lengths[edge_index]:
		offset = _lengths[edge_index]
		speed = 0.0
		if not _finished:
			_finished = true
			route_finished.emit()

	body.current_speed_mps = speed
	_pose()


# Distance travelled from the start of the route, in metres
func route_s() -> float:
	var s := offset
	for i in edge_index:
		s += _lengths[i]
	return s


func total_length() -> float:
	var t := 0.0
	for l in _lengths:
		t += l
	return t


# Distance along the route of the track point closest to a world position
func route_s_of(world_pos: Vector3) -> float:
	var best_d := INF
	var best_s := 0.0
	var acc := 0.0
	for i in ROUTE.size():
		var edge: Path3D = graph.get_edge(ROUTE[i])
		if edge != null and edge.curve != null:
			var local := edge.to_local(world_pos)
			var off := edge.curve.get_closest_offset(local)
			var d := local.distance_to(edge.curve.sample_baked(off))
			if d < best_d:
				best_d = d
				best_s = acc + off
		acc += _lengths[i]
	return best_s


# Place the tram on the track and turn it to face the direction of travel
func _pose() -> void:
	var s: Dictionary = graph.sample_bogie_transforms(ROUTE[edge_index], offset, BOGIE_SPACING)
	if not bool(s.get("valid", false)):
		return
	var center: Transform3D = s["center"]
	var front: Transform3D = s["front"]
	var rear: Transform3D = s["rear"]
	var fwd: Vector3 = front.origin - rear.origin
	if fwd.length() > 0.5:
		_basis = Basis.looking_at(fwd.normalized(), Vector3.UP)
	rig.global_transform = Transform3D(_basis, center.origin)
