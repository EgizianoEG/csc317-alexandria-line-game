extends "res://scripts/world/east/street_check.gd"


## Exercise the compact scene that actually opens on F5.
func run() -> void:
	var start := Time.get_ticks_msec()
	var main := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	await physics_frame
	await physics_frame
	print(
		"Loaded in ",
		Time.get_ticks_msec() - start,
		" ms, ",
		get_node_count(),
		" nodes, ",
		OS.get_static_memory_usage() / 1048576,
		" MiB engine static memory"
	)
	var graph := main.get_node("AlexandriaWorld/TrackGraphManager") as TrackGraphManager
	var paths := get_nodes_in_group("track_edges")
	check(paths.size() == 12, "Missing paths")
	check(graph.get_spawn_points().size() == 5, "Missing spawns")
	for edge: Path3D in paths:
		check(graph.get_edge(edge.name) == edge, "Missing " + str(edge.name))
		if not str(edge.name).begins_with("seg_00"):
			sweep(edge, main.get_world_3d().direct_space_state)
	var rig := main.get_node("FrontCar") as Node3D
	var d: TramDriver = main.driver
	check(d.cars.size() == 3 and main.doors.leaves.size() == 36, "Missing cars or doors")
	check(main.has_node("ParkedBay2") and main.has_node("ParkedBay3"), "Raml sets missing")
	var expected := [d.Turn.RIGHT, d.Turn.LEFT, d.Turn.STRAIGHT]
	for key in [KEY_R, KEY_R, KEY_E, KEY_Q, KEY_Q, KEY_O]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		if key == KEY_O:
			main.doors._unhandled_input(event)
		else:
			main._unhandled_input(event)
		if key == KEY_R:
			var car := d.cars[2 if d.reverse else 0]
			check(main._cab_cam.get_parent() == car.get_node("BlueRamlTram"), "Cab switch failed")
		if key in [KEY_E, KEY_Q]:
			check(d.pending == expected.pop_front(), "Switch selection failed")
	check(d.pending == d.Turn.STRAIGHT, "Toggle did not cancel")
	for j in range(0, main.doors.leaves.size(), 2):
		var a: Dictionary = main.doors.leaves[j]
		var b: Dictionary = main.doors.leaves[j + 1]
		check(
			a.pair.size() == 2 and b.pair.size() == 2 and a.z == b.z and a.dir == -b.dir,
			"Four door panels required"
		)
	main.doors._process(.5)
	for door in main.doors.leaves:
		if door.side == -1:
			var outer: Node3D = door.pair[0]
			var inner: Node3D = door.pair[1]
			var edge := Vector3(0, 0, .175 * door.dir)
			check(
				absf(outer.rotation.y) > .5 and absf(outer.rotation.y + inner.rotation.y) < .001,
				"Panels not folding"
			)
			check(
				(outer.transform * (-edge)).distance_to(inner.transform * edge) < .001,
				"Hinge separation"
			)
	main.doors._process(.5)
	main._process(.1)
	for door in main.doors.leaves:
		for leaf in door.pair:
			if door.side == -1:
				check(absf(leaf.position.z - door.z) > .6, "Opening obstructed")
			else:
				check(leaf.rotation.y == 0, "Wrong side opened")
	check(not d.traction_enabled and main._boarded[0], "Boarding interlock")
	main.doors.toggle()
	main.doors._process(1)
	main._process(.1)
	check(d.traction_enabled, "Departure blocked")
	for i in 2:
		var end := float(d._lengths[0]) + (float(d._lengths[1]) if i else 0.0)
		d.advance(end - .25 - d.route_s())
		d.advance(.75)
		check(d.edge_index == i + 1 and absf(d.offset - .5) < .001, "Forward join lost distance")
		d.advance(-.75)
		check(
			d.edge_index == i and absf(d.route_s() - end + .25) < .001, "Reverse join lost distance"
		)
	d.jump(d.START)
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.60, 4.3, 16.5)
	query.shape = box
	query.collision_mask = 1
	for mode in 3:
		d.jump(d.START)
		for direction in [1, -1]:
			d.reverse = direction < 0
			if d.reverse and mode == 2:
				d.toggle_turn(d.Turn.LEFT)
			var seen := {}
			for tick in 1500:
				if (
					mode != 0
					and direction == 1
					and d.upcoming() == 0
					and d.pending == d.Turn.STRAIGHT
				):
					d.toggle_turn(d.Turn.RIGHT)
				if (
					mode == 2
					and direction == 1
					and d.upcoming() == 1
					and d.pending == d.Turn.STRAIGHT
				):
					d.toggle_turn(d.Turn.LEFT)
				if d.reverse and mode != 0 and d.upcoming() == 0 and d.pending == d.Turn.STRAIGHT:
					d.toggle_turn(d.Turn.RIGHT)
				var previous := rig.position
				d.advance(.5 if direction == 1 else maxf(-.5, d.START - d.route_s()))
				seen[d.edge_index] = true
				check(previous.distance_to(rig.position) < .53, "Jump in consist")
				for car in d.cars:
					check(
						(
							absf(car.position.y - 4.255) < .0001
							and car.basis.y.is_equal_approx(Vector3.UP)
						),
						"Cab height changed"
					)
				if direction == 1 and mode > 0 and d.edge_index == 2 and d.offset < 138:
					query.transform = rig.global_transform
					query.transform.origin.y += 2.27
					for hit in main.get_world_3d().direct_space_state.intersect_shape(query):
						check(false, "Crossover hits " + str(hit.collider.get_path()))
				if d.edge_index == 2 and absf(d.offset - 145) < .26:
					var other := d.parallel.to_global(d.parallel.curve.sample_baked(d.offset))
					check(
						(rig.position.distance_to(other) < .25) == (mode == 1), "Wrong exit track"
					)
				if (
					(direction == 1 and d.route_s() >= d.total_length() - 8.251)
					or (direction == -1 and d.route_s() <= d.START + .01)
				):
					break
			check(seen.size() == 3 and not d.lost, "Incomplete through run")
			check(d.pending == d.Turn.STRAIGHT, "Turn not consumed")
		d.reverse = false
	for side in [true, false]:
		d.jump(d._entry(0, false) - 10)
		if side:
			d.toggle_turn(d.Turn.RIGHT)
		d.advance(
			(
				d.total_length()
				- d._lengths[2]
				+ (162.504 if side else 235.272)
				+ d.PITCH
				- d.route_s()
			)
		)
		main._process(.01)
		for frame in 4:
			await physics_frame
		check(main._inside == 2, "Azarita sensor failed " + str(side))
		d.reverse = true
		if side:
			d.advance(d._entry(1, true) - d.route_s() - 1)
			d.toggle_turn(d.Turn.RIGHT)
		d.jump(d.START)
		d.reverse = false
		for frame in 4:
			await physics_frame
	print("Compact preview ", samples, " body positions, ", errors.size(), " failures")
	quit(0 if errors.is_empty() else 1)
