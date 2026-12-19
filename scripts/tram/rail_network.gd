extends RefCounted
# Each block refers to a length of an authored rail. A minus prefix means
# traversing that block against the direction in which its curve was drawn.
const FRONT := 8.25
const TAIL := 42.45
# The coupler reaches 8.36 + 0.37/2 m from the centre of a cab car.
const COUPLER := 8.545
const BUFFER_FACE := 1.05 + .12
# Blocks describe reusable track geometry. Spans record the route actually taken by this
# train.
var blocks := {}
var exits := {}
var names := {}
var occupied := {}
var departure := "bay1"
var spans: Array = []
# Front car centre in metres. FRONT and TAIL extend this coordinate to both ends of the
# train.
var s := 0.0
var failure := ""
var stopped := false
var pending := 0
var main_length: float
var east_start: float
var diamond := Curve3D.new()
var raml_left := Curve3D.new()


## Reverse a directed block ID while retaining the underlying physical curve.
func flip(id: String) -> String:
	return id.substr(1) if id.begins_with("-") else "-" + id


## Register a curve interval in metres and its origin on the reference route.
func add(id: String, path: Path3D, start: float, end: float, origin: float) -> void:
	blocks[id] = {"path": path, "start": start, "length": end - start, "origin": origin}


## Connect two blocks straight through and create the reciprocal path for reverse travel.
func link(a: String, b: String):
	exits[a] = [b, "", ""]
	exits[flip(b)] = [flip(a), "", ""]


## Store exits in the same order as TramDriver.Turn. An empty string marks an unavailable exit.
func turnout(id: String, label: String, straight: String, left := "", right := ""):
	names[id] = label
	exits[id] = [straight, left, right]


## Build the three sections in order so each can link to the previous section's exits.
func setup(graph: TrackGraphManager, route: Array, lengths: Array, qibly: Array) -> void:
	main_length = lengths[0]
	east_start = main_length + lengths[1]
	_setup_raml(graph, graph.get_edge(route[0]), qibly[0])
	_setup_mosque(graph, graph.get_edge(route[1]), qibly[1])
	_setup_azarita(graph.get_edge(route[2]), qibly[2])


## Connect the terminal bays, city approaches and the two curved Raml crossovers.
func _setup_raml(graph: TrackGraphManager, bahri: Path3D, qibly: Path3D) -> void:
	var bay: Path3D = graph.get_edge("seg_00_raml_terminus__raml_stub_bay_2")
	var siding: Path3D = graph.get_edge("seg_00_raml_terminus__raml_stub_bay_3")
	var city: Path3D = graph.get_edge("seg_00_raml_terminus__city_tram_west_bahri")
	var throat: Path3D = graph.get_edge("seg_00_raml_terminus__city_tram_throat_qibly")
	var west: Path3D = graph.get_edge("seg_00_raml_terminus__city_tram_west_qibly")
	# Split the terminal rails at switch positions so each approach can choose its own exit.
	add("bay1", bahri, 0, 86, 0)
	add("diamond", bahri, 86, 136, 86)
	add("bay2", bay, 0, 110, 0)
	add("bay3", siding, 0, siding.curve.get_baked_length(), 0)
	add("south", bay, 110, bay.curve.get_baked_length(), 110)
	add("north", bahri, 136, main_length, 136)
	add("out", qibly, 0, qibly.curve.get_baked_length(), 136)
	add("city", city, 0, city.curve.get_baked_length(), 136 - city.curve.get_baked_length())
	add("west", west, 0, west.curve.get_baked_length(), -west.curve.get_baked_length())
	# Join the city throat tangentially before the Qibly points.
	var split := throat.curve.get_baked_length() - 14
	add("throat", throat, 0, split, 122 - split)
	add("merge", throat, split, throat.curve.get_baked_length(), 122)
	var entry := sample("diamond", 0)
	var exit_point := sample("merge", 0)
	diamond.add_point(entry, Vector3.ZERO, (sample("diamond", 1) - entry) * 14)
	diamond.add_point(exit_point, (sample("throat", split - 1) - exit_point) * 12, Vector3.ZERO)
	add("bend", null, 0, diamond.get_baked_length(), 86)
	# Rails 2 and 3 share the same tangent at the end of the siding.
	# Cross to Rail 1 on the embedded section before the Bahri exit.
	var siding_end := sample("south", 0)
	var finish := sample("north", 0)
	raml_left.add_point(siding_end, Vector3.ZERO, (sample("south", 1) - siding_end) * 9)
	raml_left.add_point(finish, (sample("diamond", 49) - finish) * 9, Vector3.ZERO)
	add("raml_left", null, 0, raml_left.get_baked_length(), 110)
	# Set straight connections first. Named turnouts replace only the approaches with choices.
	link("west", "throat")
	link("bay1", "diamond")
	link("diamond", "north")
	link("bay2", "south")
	link("south", "out")
	link("throat", "merge")
	turnout("bay1", "Raml diamond", "diamond", "", "bend")
	exits["bend"] = ["merge", "", ""]
	exits["-bend"] = ["-bay1", "", ""]
	turnout("-merge", "Raml diamond", "-throat", "-bend")
	turnout("-north", "Raml Bahri", "-diamond", "-raml_left", "-city")
	turnout("-out", "Raml Qibly", "-south", "", "-merge")
	turnout("-south", "Raml siding", "-bay2", "-bay3")
	exits["city"] = ["north", "", ""]
	for bay_id in ["bay2", "bay3"]:
		turnout(bay_id, "Raml crossover", "south", "raml_left")
	exits["raml_left"] = ["north", "", ""]
	turnout("-raml_left", "Raml siding", "-bay2", "-bay3")
	exits["merge"] = ["out", "", ""]


## Connect the turnaround to the mosque approach and the inland track.
func _setup_mosque(graph: TrackGraphManager, bahri: Path3D, qibly: Path3D) -> void:
	var loop := graph.get_edge("seg_01_raml_to_qaed_ibrahim__qaed_ibrahim_loop")
	# The mosque platform is on Bahri. The loop can return toward the platform or exit onto
	# Qibly.
	add("approach", bahri, 0, 66.78, main_length)
	add("mosque", bahri, 66.78, 130.25, main_length + 66.78)
	add("beyond", bahri, 130.25, bahri.curve.get_baked_length(), main_length + 130.25)
	add("inland", qibly, 0, 71.65, main_length)
	add("college", qibly, 71.65, qibly.curve.get_baked_length(), main_length + 71.65)
	add("loop", loop, 0, 113.19, main_length + 130.25)
	add("exit", loop, 113.19, loop.curve.get_baked_length(), main_length + 66.78)
	link("north", "approach")
	link("approach", "mosque")
	link("mosque", "beyond")
	link("out", "inland")
	link("inland", "college")
	link("loop", "exit")
	turnout("-beyond", "Qaed east", "-mosque", "", "loop")
	turnout("-mosque", "Qaed west", "-approach", "", "-loop")
	turnout("-college", "Qaed Qibly", "-inland", "", "-exit")
	turnout("loop", "Qaed west", "exit", "mosque")
	exits["-loop"] = ["beyond", "", ""]
	exits["exit"] = ["college", "", ""]


## Split the parallel tracks at matching distances and list legal turns for each direction.
func _setup_azarita(bahri: Path3D, qibly: Path3D) -> void:
	# Each crossover spans 36 metres. Five metres separate the two diagonals.
	# b0..b4 follow Bahri and q0..q4 follow Qibly. Both use the same cut points in metres.
	var cuts := [0, 28, 64, 69, 105, bahri.curve.get_baked_length()]
	for prefix in ["b", "q"]:
		var track := bahri if prefix == "b" else qibly
		for i in range(cuts.size() - 1):
			var id := str(prefix, i)
			add(id, track, cuts[i], cuts[i + 1], east_start + cuts[i])
			if i > 0:
				link(str(prefix, i - 1), id)
	link("beyond", "b0")
	link("college", "q0")

	# Forward approaches. A named switch with only a straight exit rejects either turn.
	turnout("b0", "Azarita west", "b1", "", "cross1")
	turnout("q0", "Azarita west", "q1")
	turnout("b2", "Azarita east", "b3")
	turnout("q2", "Azarita east", "q3", "cross2")

	# Reverse approaches use the driver's left and right in the opposite cab.
	turnout("-b4", "Azarita east", "-b3", "-cross2")
	turnout("-q4", "Azarita east", "-q3")
	turnout("-b2", "Azarita west", "-b1")
	turnout("-q2", "Azarita west", "-q1", "", "-cross1")

	add("cross1", bahri, cuts[1], cuts[2], east_start + cuts[1])
	add("cross2", bahri, cuts[3], cuts[4], east_start + cuts[3])
	exits["cross1"] = ["q2", "", ""]
	exits["-cross1"] = ["-b0", "", ""]
	exits["cross2"] = ["b4", "", ""]
	exits["-cross2"] = ["-q2", "", ""]


## Return a world position d metres into a block in its authored direction.
func sample(id: String, d: float) -> Vector3:
	var block: Dictionary = blocks[id]
	var at: float = block.start + d
	# The two Raml connectors were constructed in world coordinates during setup.
	if id == "raml_left":
		return raml_left.sample_baked(d)
	if id == "bend":
		return diamond.sample_baked(d)
	var edge: Path3D = block.path
	var p := edge.to_global(edge.curve.sample_baked(at))
	if id.begins_with("cross"):
		var other: Path3D = blocks.q0.path
		# Zero slope at both ends makes the lateral shift tangent to the parallel tracks.
		var t := smoothstep(0, block.length, d)
		p = p.lerp(other.to_global(other.curve.sample_baked(at)), t if id == "cross1" else 1 - t)
	return p


## Place one directed traversal on the continuous distance axis shared by all cars.
func span(id: String, start: float) -> Dictionary:
	var key := id.trim_prefix("-")
	return {"id": id, "key": key, "start": start, "end": start + blocks[key].length}


## Discard old route history and rebuild the spans needed at the requested starting distance.
func reset(at: float):
	failure = ""
	pending = 0
	s = at
	spans = [span(departure, 0)]
	move_to(at)


## Return the occupied span at the leading end for the current direction of travel.
func boundary(back: bool) -> Dictionary:
	return spans.front() if back else spans.back()


## Follow straight links to the next named decision and measure from the leading end.
func upcoming(back: bool) -> Dictionary:
	var part := boundary(back)
	var id: String = flip(part.id) if back else part.id
	# The active cab reaches the switch before the train's reference point does.
	var distance: float = s - TAIL - part.start if back else part.end - s - FRONT
	while exits.has(id):
		if names.has(id):
			return {"name": names[id], "distance": distance, "choices": exits[id]}
		id = exits[id][0]
		distance += blocks[id.trim_prefix("-")].length
	return {}


## Advance to an absolute distance while resolving every crossed boundary, including reverse moves.
func move_to(target: float):
	stopped = false
	var back := target < s
	while true:
		var part := boundary(back)
		var id: String = flip(part.id) if back else part.id
		# Stop at the first boundary reached by the nose or tail, even across a long physics step.
		var limit: float = part.start + TAIL if back else part.end - FRONT
		var impact := ""
		# Use the parked coupler's track coordinate to limit travel into an occupied bay.
		if occupied.has(part.key) and id.begins_with("-"):
			var obstacle: float = occupied[part.key]
			var at: float = part.start + obstacle if part.id == part.key else part.end - obstacle
			limit = at + TAIL + (COUPLER - FRONT) if back else at - COUPLER
			impact = "Collision with a parked tram"
		# On an empty bay the buffer face sets the stopping limit for the coupler.
		elif id in ["-bay1", "-bay2", "-bay3"]:
			var gap := BUFFER_FACE + COUPLER - FRONT
			limit += gap if back else -gap
			impact = "Collision with the Raml buffers"
		if (back and target > limit) or (not back and target < limit):
			break
		# An ordinary end of track stops motion with an empty failure reason.
		if impact != "" or not exits.has(id):
			stopped = true
			failure = impact
			target = limit
			break
		# A queued turn survives plain joins and is consumed once at a named switch.
		# The three exit slots are straight, left and right relative to the active cab.
		var choice := 0
		if names.has(id):
			choice = pending
			pending = 0
		var branch: String = exits[id][choice]
		# An impossible request stops the tram at the points and supplies the loss message.
		if branch == "":
			failure = (
				"Derailment - no %s turnout at %s" % ["left" if choice == 1 else "right", names[id]]
			)
			stopped = true
			target = limit
			break
		if back:
			# Keep spans ordered by increasing distance even when the rear cab leads.
			spans.push_front(
				span(flip(branch), part.start - blocks[branch.trim_prefix("-")].length)
			)
		else:
			spans.append(span(branch, part.end))
	s = target
	# Release a block only after the last car clears it. Trailing bogies still need the chosen
	# path.
	while spans.size() > 1 and spans.front().end < s - TAIL:
		spans.pop_front()
	while spans.size() > 1 and spans.back().start > s + FRONT:
		spans.pop_back()


## Convert a train-path coordinate into an offset measured along the original curve.
func local_d(part: Dictionary, at: float) -> float:
	return at - part.start if part.id == part.key else part.end - at


## Find the occupied span for a car or bogie and sample its position in world space.
func point(at: float) -> Vector3:
	for part in spans:
		if at <= part.end + .00001:
			return sample(part.key, local_d(part, at))
	return sample(spans.back().key, local_d(spans.back(), at))


## Map the front car onto the shared timetable distance even when the chosen route bends back.
func progress() -> float:
	for part in spans:
		if s <= part.end:
			var d := local_d(part, s)
			# The return curve advances along its own length while its reference distance decreases.
			if part.key == "loop":
				return main_length + lerpf(130.25, 66.78, d / 113.19)
			return blocks[part.key].origin + d
	return s
