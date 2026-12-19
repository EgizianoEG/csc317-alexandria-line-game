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
var reverse := false
var cars: Array[Node3D] = []
const PITCH := 17.1
const START := 42.6
const SWITCHES := [28.0, 69.0]
const RUN := 36.0
# Switch centres at 46 and 87 m clear the existing overhead line supports.
var use_link := [false, false]
var right_requested := false
var parallel: Path3D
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
	parallel = graph.get_edge(ROUTE[2].replace("bahri", "qibly"))
	_build_links()
	_pose()


func _physics_process(delta):
	if graph == null or rig == null or _lengths.is_empty():
		return

	# Speed control
	if Input.is_key_pressed(KEY_SPACE):
		speed = 0
	elif (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) and traction_enabled:
		speed += ACCEL * delta
	elif Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		speed -= BRAKE * delta
	else:
		speed -= DRAG * delta
	speed = clampf(speed, 0.0, MAX_SPEED)

	advance(speed * delta * (-1 if reverse else 1))


func switch_distance() -> float:
	return SWITCHES[1 if use_link[0] else 0] - 8.25 - offset


func advance(distance: float) -> void:
	var end := total_length() - 8.25
	var next := clampf(route_s() + distance, START, end)
	var local := next - float(_lengths[0]) - float(_lengths[1])
	# Commit before the nose enters. Each bogie uses the same decision even in reverse.
	for i in 2:
		if local + 8.25 < SWITCHES[i]:
			use_link[i] = false
		elif edge_index < 2 or offset + 8.25 < SWITCHES[i]:
			use_link[i] = right_requested if i == 0 else use_link[0] and not right_requested
	offset = next
	edge_index = 0
	while edge_index < 2 and offset > _lengths[edge_index]:
		offset -= _lengths[edge_index]
		edge_index += 1
	if next <= START or next >= end:
		speed = 0.0
	if next >= end and not _finished:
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


func _link(s: float, i: int, active: bool) -> Vector3:
	var edge: Path3D = graph.get_edge(ROUTE[2])
	var a := edge.to_global(edge.curve.sample_baked(s))
	var b := parallel.to_global(parallel.curve.sample_baked(s))
	var t := smoothstep(SWITCHES[i], SWITCHES[i] + RUN, s) if active else 0.0
	return a.lerp(b, t if i == 0 else 1.0 - t)


func point(s: float) -> Vector3:
	for i in 2:
		if s <= _lengths[i]:
			var e: Path3D = graph.get_edge(ROUTE[i])
			return e.to_global(e.curve.sample_baked(s))
		s -= _lengths[i]
	if use_link[0] and s >= SWITCHES[1]:
		return _link(s, 1, use_link[1])
	return _link(s, 0, use_link[0])


func _pose() -> void:
	for i in cars.size():
		var s := route_s() - i * PITCH
		var a := point(s + BOGIE_SPACING / 2)
		var b := point(s - BOGIE_SPACING / 2)
		var center := (a + b) / 2
		center.y = 4.255
		var dir := a - b
		dir.y = 0
		cars[i].global_transform = Transform3D(Basis.looking_at(dir.normalized()), center)
		for j in 2:
			var bogie := cars[i].get_node("BlueRamlTram/Bogie%d" % j) as Node3D
			var d := s + (0.5 - j) * BOGIE_SPACING
			bogie.global_position = a if j == 0 else b
			bogie.look_at(bogie.global_position + (point(d + .5) - point(d - .5)) * Vector3(1,0,1))


func _build_links() -> void:
	var rails := MultiMesh.new()
	rails.transform_format = MultiMesh.TRANSFORM_3D
	rails.mesh = BoxMesh.new()
	rails.instance_count = 2 * 80 * 3
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("918e88")
	rails.mesh.material = metal
	for i in 2:
		for k in 80:
			var s: float = SWITCHES[i] + k * RUN / 80
			var a := _link(s, i, true)
			var b := _link(s + RUN / 80, i, true)
			var basis := Basis.looking_at((b-a).normalized())
			for j in 3:
				var size := Vector3(.07,.09,a.distance_to(b)+.004)
				var shift := Vector3((j-1)*.7175,-.045,0)
				if j == 1:
					size = Vector3(2.45,.08,.19)
					shift.y = -.13
				rails.set_instance_transform((i*80+k)*3+j,Transform3D(basis*Basis.from_scale(size),(a+b)/2+basis*shift))
	var links := MultiMeshInstance3D.new()
	links.name = "AzaritaCrossovers"
	links.multimesh = rails
	graph.add_child(links)
	links.global_transform = Transform3D.IDENTITY
