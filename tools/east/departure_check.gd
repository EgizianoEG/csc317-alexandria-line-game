extends SceneTree
var failures := 0


func verify(ok: bool, reason: String):
	if not ok:
		failures += 1
		push_error(reason)


func _initialize():
	for bay in range(1, 4):
		change_scene_to_file("res://scenes/main.tscn")
		for i in 4:
			await process_frame
		var m = current_scene
		var menu = m.get_node("DepartureMenu")
		var pick = menu.find_child("Bay%d" % bay, true, false)
		pick.button_pressed = true
		pick.pressed.emit()
		verify(paused and menu.selected_bay == bay, "Selection failed")
		menu.start()
		for i in 5:
			await physics_frame
		var d = m.driver
		var n = d.network
		verify(not paused and not m.has_node("DepartureMenu"), "Menu remained")
		verify(m._inside == 0 and m.doors.in_station, "Outside Raml")
		for b in range(1, 4):
			verify(n.occupied.has("bay%d" % b) == (b != bay), "Occupancy")
			verify(m.has_node("ParkedBay%d" % b) == (b != bay), "Parked visuals")
		verify(n.spans.front().key == "bay%d" % bay, "Spawn rail")
		verify(m.doors.platform_sign == (1 if bay == 2 else -1), "Platform side")
		m.doors.toggle()
		m.doors._process(1)
		verify(m._boarded[0], "Boarding")
		m.doors.toggle()
		m.doors._process(1)
		d.advance(150)
		verify(not d.lost and d.edge_index == 1, "Departure")
		print("Rail ", bay, " departed on ", n.spans.back().key)
		if bay == 1:
			continue
		verify(n.spans.back().key == "inland", "Unselected switch did not stay straight")
		d.jump(d.START)
		var query := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.6, 4.3, 16.5)
		query.shape = box
		query.collision_mask = 1
		for back in [false, true]:
			d.reverse = back
			var used := false
			for step in 300:
				if (
					step == 20
					or (back and bay == 3 and n.spans.front().key == "raml_left" and d.pending == 0)
				):
					var key := InputEventKey.new()
					key.keycode = KEY_Q
					key.pressed = true
					m._unhandled_input(key)
				var previous: Vector3 = d.rig.position
				d.advance(-.5 if back else .5)
				verify(previous.distance_to(d.rig.position) < .55, "Discontinuous crossover")
				if n.boundary(back).key == "raml_left":
					used = true
					var car: Node3D = d.cars[2 if back else 0]
					query.transform = car.global_transform
					query.transform.origin.y += 2.27
					for hit in m.get_world_3d().direct_space_state.intersect_shape(query):
						verify(false, "Raml crossover hits " + str(hit.collider.get_path()))
			verify(used and not d.lost and d.pending == 0, "Raml crossover not taken")
			verify(
				n.spans.back().key == ("bay%d" % bay if back else "approach"),
				"Wrong track after crossover"
			)
	print("Departure failures ", failures)
	# Let the mixer release pending door sounds before engine shutdown.
	current_scene.queue_free()
	await create_timer(0.15, true, false, true).timeout
	quit(1 if failures else 0)
