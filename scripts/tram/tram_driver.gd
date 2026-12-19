class_name TramDriver
extends Node
# Drives the tram along a chain of track edges (Path3D) with W/S control.

signal route_finished
signal derailed(reason: String)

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
const START := 45.5
const SWITCHES := [28.0, 69.0]
const RUN := 36.0
# Switch centres at 46 and 87 m clear the existing overhead line supports.
var network := preload("res://scripts/tram/rail_network.gd").new()
enum Turn { STRAIGHT, LEFT, RIGHT }
var pending: int:
	get: return network.pending
	set(value): network.pending = value
var lost := false
var serving_qibly := false
var qibly_edges: Array[Path3D] = []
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
	qibly_edges.clear()
	for id in ROUTE:
		qibly_edges.append(graph.get_edge(id.replace("bahri", "qibly")))
	parallel = qibly_edges[2]
	network.setup(graph,ROUTE,_lengths,qibly_edges)
	network.reset(start_offset)
	_build_links()
	_pose()


func _physics_process(delta):
	if lost or graph == null or rig == null or _lengths.is_empty():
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


func _entry(i: int, backwards: bool) -> float:
	var nose := RUN + 2 * PITCH + 8.25 if backwards else -8.25
	return float(_lengths[0]) + float(_lengths[1]) + SWITCHES[i] + nose


func upcoming() -> int:
	var event := network.upcoming(reverse)
	if event.is_empty():
		return -1
	return ["Azarita west","Azarita east"].find(event.name) if event.name.begins_with("Azarita") else 2


func toggle_turn(turn: Turn) -> void:
	if upcoming() >= 0 and not lost:
		pending = Turn.STRAIGHT if turn == pending else turn


func switch_hint() -> String:
	var event := network.upcoming(reverse)
	if event.is_empty():
		return ""
	var options := "Straight"
	if event.choices[1]:
		options += " or Q left"
	if event.choices[2]:
		options += " or E right"
	return "%s  %d m  |  %s  |  Queued: %s" % [event.name,ceili(event.distance),options,["Straight","Q left","E right"][pending]]


func resume_drive() -> void:
	speed = 0.0
	body.current_speed_mps = 0.0
	pending = Turn.STRAIGHT
	if lost:
		# Leave room to choose again without immediately hitting the same limit.
		lost = false
		network.failure = ""
		advance(2.0 if reverse else -2.0)


func jump(dest:float) -> void:
	network.reset(dest)
	advance(0)


func advance(distance: float) -> void:
	if lost:
		return
	network.move_to(network.s+distance)
	var lead: String = network.spans.back().key
	serving_qibly = lead.begins_with("q") or lead in ["cross1","college"]
	offset = network.progress()
	edge_index = 0
	while edge_index < 2 and offset > _lengths[edge_index]:
		offset -= _lengths[edge_index]
		edge_index += 1
	if network.stopped:
		speed = 0
	lost = not network.failure.is_empty()
	body.current_speed_mps = speed
	_pose()
	if lost:
		derailed.emit(network.failure)
	elif network.stopped and not _finished:
		_finished = true
		route_finished.emit()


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


func _pose() -> void:
	for i in cars.size():
		var s := network.s - i * PITCH
		var a := network.point(s + BOGIE_SPACING / 2)
		var b := network.point(s - BOGIE_SPACING / 2)
		var center := (a + b) / 2
		center.y = 4.255
		var dir := a - b
		dir.y = 0
		cars[i].global_transform = Transform3D(Basis.looking_at(dir.normalized()), center)
		for j in 2:
			var bogie := cars[i].get_node("BlueRamlTram/Bogie%d" % j) as Node3D
			var d := s + (0.5 - j) * BOGIE_SPACING
			bogie.global_position = a if j == 0 else b
			bogie.look_at(bogie.global_position + (network.point(d + .5) - network.point(d - .5)) * Vector3(1,0,1))


func _build_links() -> void:
	var rails := MultiMesh.new()
	rails.transform_format = MultiMesh.TRANSFORM_3D
	rails.mesh = BoxMesh.new()
	var bends: Array[Curve3D] = [network.diamond,network.raml_left]
	var pieces := 2 * 80 * 3
	for bend in bends:
		pieces += 2*ceili(bend.get_baked_length()/.45)
	rails.instance_count = pieces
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
	var first := 2*80*3
	for bend in bends:
		var length := bend.get_baked_length()
		var count := ceili(length/.45)
		for k in count:
			var a := bend.sample_baked(length*k/count)
			var b := bend.sample_baked(length*(k+1)/count)
			var basis := Basis.looking_at((b-a).normalized())
			for j in 2:
				var shift := Vector3((j-.5)*1.507,-.045,0)
				var size := Vector3(.072,.09,a.distance_to(b)+.004)
				rails.set_instance_transform(first+k*2+j,Transform3D(basis*Basis.from_scale(size),(a+b)/2+basis*shift))
		first += count*2
	var links := MultiMeshInstance3D.new()
	links.name = "TramCrossovers"
	links.multimesh = rails
	graph.add_child(links)
	links.global_transform = Transform3D.IDENTITY
