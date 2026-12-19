extends RefCounted
# Each block refers to a length of an authored rail. A minus prefix means
# traversing that block against the direction in which its curve was drawn.
const FRONT := 8.25
const TAIL := 42.45
# The coupler reaches 8.36 + 0.37/2 m from the centre of a cab car.
const COUPLER := 8.545
const BUFFER_FACE := 1.05 + .12
var blocks := {}
var exits := {}
var names := {}
var occupied := {}
var departure := "bay1"
var spans: Array = []
var s := 0.0
var failure := ""
var stopped := false
var pending := 0
var main_length: float
var east_start: float
var diamond := Curve3D.new()
var raml_left := Curve3D.new()


func flip(id: String) -> String:
	return id.substr(1) if id.begins_with("-") else "-" + id


func add(id: String, path: Path3D, a: float, b: float, origin: float, length := -1.0):
	blocks[id] = {
		"path": path, "a": a, "b": b, "length": b - a if length < 0 else length, "origin": origin
	}


func link(a: String, b: String):
	exits[a] = [b, "", ""]
	exits[flip(b)] = [flip(a), "", ""]


func turnout(id: String, label: String, straight: String, left := "", right := ""):
	names[id] = label
	exits[id] = [straight, left, right]


func setup(g: TrackGraphManager, route: Array, lengths: Array, q: Array):
	var b: Path3D = g.get_edge(route[0])
	var w: Path3D = g.get_edge(route[1])
	var e: Path3D = g.get_edge(route[2])
	var bay: Path3D = g.get_edge("seg_00_raml_terminus__raml_stub_bay_2")
	var siding: Path3D = g.get_edge("seg_00_raml_terminus__raml_stub_bay_3")
	var city: Path3D = g.get_edge("seg_00_raml_terminus__city_tram_west_bahri")
	var throat: Path3D = g.get_edge("seg_00_raml_terminus__city_tram_throat_qibly")
	var west: Path3D = g.get_edge("seg_00_raml_terminus__city_tram_west_qibly")
	var loop: Path3D = g.get_edge("seg_01_raml_to_qaed_ibrahim__qaed_ibrahim_loop")
	main_length = lengths[0]
	east_start = main_length + lengths[1]
	add("bay1", b, 0, 86, 0)
	add("diamond", b, 86, 136, 86)
	add("bay2", bay, 0, 110, 0)
	add("bay3", siding, 0, siding.curve.get_baked_length(), 0)
	add("south", bay, 110, bay.curve.get_baked_length(), 110)
	add("north", b, 136, main_length, 136)
	add("out", q[0], 0, q[0].curve.get_baked_length(), 136)
	add("city", city, 0, city.curve.get_baked_length(), 136 - city.curve.get_baked_length())
	add("west", west, 0, west.curve.get_baked_length(), -west.curve.get_baked_length())
	# Join the city throat tangentially before the Qibly points.
	var split := throat.curve.get_baked_length() - 14
	add("throat", throat, 0, split, 122 - split)
	add("merge", throat, split, throat.curve.get_baked_length(), 122)
	var a := sample("diamond", 0)
	var z := sample("merge", 0)
	diamond.add_point(a, Vector3.ZERO, (sample("diamond", 1) - a) * 14)
	diamond.add_point(z, (sample("throat", split - 1) - z) * 12, Vector3.ZERO)
	add("bend", null, 0, diamond.get_baked_length(), 86)
	# Rails 2 and 3 share the same tangent at the end of the siding.
	# Cross to Rail 1 on the embedded section before the Bahri exit.
	var siding_end := sample("south", 0)
	var finish := sample("north", 0)
	raml_left.add_point(siding_end, Vector3.ZERO, (sample("south", 1) - siding_end) * 9)
	raml_left.add_point(finish, (sample("diamond", 49) - finish) * 9, Vector3.ZERO)
	add("raml_left", null, 0, raml_left.get_baked_length(), 110)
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

	add("approach", w, 0, 66.78, main_length)
	add("mosque", w, 66.78, 130.25, main_length + 66.78)
	add("beyond", w, 130.25, lengths[1], main_length + 130.25)
	add("inland", q[1], 0, 71.65, main_length)
	add("college", q[1], 71.65, q[1].curve.get_baked_length(), main_length + 71.65)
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

	for side in 2:
		var key := "q" if side else "b"
		var edge: Path3D = q[2] if side else e
		var cuts := [0, 28, 64, 69, 105, lengths[2]]
		for i in 5:
			add(key + str(i), edge, cuts[i], cuts[i + 1], east_start + cuts[i])
			if i:
				link(key + str(i - 1), key + str(i))
		link("college" if side else "beyond", key + "0")
		turnout(key + "0", "Azarita west", key + "1", "", "" if side else "cross1")
		turnout(key + "2", "Azarita east", key + "3", "cross2" if side else "")
		turnout("-" + key + "4", "Azarita east", "-" + key + "3", "" if side else "-cross2")
		turnout("-" + key + "2", "Azarita west", "-" + key + "1", "", "-cross1" if side else "")
	for n in [1, 2]:
		var key := "cross" + str(n)
		var start := 28 if n == 1 else 69
		add(key, e, start, start + 36, east_start + start)
		exits[key] = ["q2" if n == 1 else "b4", "", ""]
		exits["-" + key] = ["-b0" if n == 1 else "-q2", "", ""]


func sample(id: String, d: float) -> Vector3:
	var block: Dictionary = blocks[id]
	var at: float = block.a + d
	if id == "raml_left":
		return raml_left.sample_baked(d)
	if id == "bend":
		return diamond.sample_baked(d)
	var edge: Path3D = block.path
	var p := edge.to_global(edge.curve.sample_baked(at))
	if id.begins_with("cross"):
		var other: Path3D = blocks.q0.path
		var t := smoothstep(0, 36, d)
		p = p.lerp(other.to_global(other.curve.sample_baked(at)), t if id == "cross1" else 1 - t)
	return p


func span(id: String, start: float) -> Dictionary:
	var key := id.trim_prefix("-")
	return {"id": id, "key": key, "start": start, "end": start + blocks[key].length}


func reset(at: float):
	failure = ""
	pending = 0
	s = at
	spans = [span(departure, 0)]
	move_to(at)


func boundary(back: bool) -> Dictionary:
	return spans.front() if back else spans.back()


func upcoming(back: bool) -> Dictionary:
	var part := boundary(back)
	var id: String = flip(part.id) if back else part.id
	var distance: float = s - TAIL - part.start if back else part.end - s - FRONT
	while exits.has(id):
		if names.has(id):
			return {"name": names[id], "distance": distance, "choices": exits[id]}
		id = exits[id][0]
		distance += blocks[id.trim_prefix("-")].length
	return {}


func move_to(target: float):
	stopped = false
	var back := target < s
	while true:
		var part := boundary(back)
		var id: String = flip(part.id) if back else part.id
		var limit: float = part.start + TAIL if back else part.end - FRONT
		var impact := ""
		if occupied.has(part.key) and id.begins_with("-"):
			var obstacle: float = occupied[part.key]
			var at: float = part.start + obstacle if part.id == part.key else part.end - obstacle
			limit = at + TAIL + (COUPLER - FRONT) if back else at - COUPLER
			impact = "Collision with a parked tram"
		elif id in ["-bay1", "-bay2", "-bay3"]:
			var gap := BUFFER_FACE + COUPLER - FRONT
			limit += gap if back else -gap
			impact = "Collision with the Raml buffers"
		if (back and target > limit) or (not back and target < limit):
			break
		if impact != "" or not exits.has(id):
			stopped = true
			failure = impact
			target = limit
			break
		var choice := 0
		if names.has(id):
			choice = pending
			pending = 0
		var branch: String = exits[id][choice]
		if branch == "":
			failure = (
				"Derailment - no %s turnout at %s" % ["left" if choice == 1 else "right", names[id]]
			)
			stopped = true
			target = limit
			break
		if back:
			spans.push_front(
				span(flip(branch), part.start - blocks[branch.trim_prefix("-")].length)
			)
		else:
			spans.append(span(branch, part.end))
	s = target
	while spans.size() > 1 and spans.front().end < s - TAIL:
		spans.pop_front()
	while spans.size() > 1 and spans.back().start > s + FRONT:
		spans.pop_back()


func local_d(part: Dictionary, at: float) -> float:
	return at - part.start if part.id == part.key else part.end - at


func point(at: float) -> Vector3:
	for part in spans:
		if at <= part.end + .00001:
			return sample(part.key, local_d(part, at))
	return sample(spans.back().key, local_d(spans.back(), at))


func progress() -> float:
	for part in spans:
		if s <= part.end:
			var d := local_d(part, s)
			if part.key == "loop":
				return main_length + lerpf(130.25, 66.78, d / 113.19)
			return blocks[part.key].origin + d
	return s
