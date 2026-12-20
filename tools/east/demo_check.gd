extends SceneTree
## Exercise both Azarita exits through the actual station sensors and door controls.
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func _initialize() -> void:
	run.call_deferred()


func command(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	current_scene._unhandled_input(event)


func run() -> void:
	for choice in ["straight", "right", "miss"]:
		change_scene_to_file("res://scenes/main.tscn")
		for frame in 5:
			await process_frame
		var game = current_scene
		var driver: TramDriver = game.driver
		check(paused, "Menu must pause driving")
		game.get_node("DepartureMenu").start()
		for frame in 5:
			await physics_frame
		command(KEY_2)
		check(game._chase_cam.current, "Chase camera")
		command(KEY_1)
		check(game._cab_cam.current, "Cab camera")
		if choice == "miss":
			driver.advance(65)
			for frame in 6:
				await physics_frame
			check(paused and game.rules.finished and game.rules.next_stop == 0, "Missed Raml")
			continue
		if choice == "right":
			command(KEY_E)
		for stop in 3:
			# Advance in short sections, allowing the sensors to register exits and entries.
			while driver.distance_m < game.targets[stop] - .01 and not paused:
				driver.advance(minf(8.0, game.targets[stop] - driver.distance_m))
				for car in driver.cars:
					for truck in ["Bogie0", "Bogie1"]:
						check(car.get_node("BlueRamlTram/" + truck).basis.is_equal_approx(Basis.IDENTITY), "Fixed bogie")
				await physics_frame
			for frame in 5:
				await physics_frame
			check(game.station == stop, "%s platform %d got %d" % [choice, stop, game.station])
			game.doors.toggle()
			check(not driver.traction_enabled, "Door traction lock")
			check(game.doors.is_open() and not game.doors.panels.is_empty(), "Instant opening")
			for door in game.doors.panels:
				for leaf in door.pair:
					check(leaf.visible == (door.side != game.doors.platform_sign), "Platform panels")
			var sound = game.get_node("TramAudio")
			check(sound.door_air.stream == sound.OPEN and sound.door_air.playing, "Open sound")
			check(game.rules.next_stop == stop + 1, "Boarding " + choice)
			if stop != 2:
				game.doors.toggle()
				check(not game.doors.is_open() and driver.traction_enabled, "Instant closing")
				check(sound.door_air.stream == sound.CLOSE and sound.door_air.playing, "Close sound")
				for door in game.doors.panels:
					check(door.pair[0].visible and door.pair[1].visible, "Closed panels")
				await process_frame
		check(paused and game.rules.finished, "Trip result")
		check(driver.committed and driver.requested == (choice == "right"), "Exit selection")
		check(game.doors.platform_sign == (1 if choice == "right" else -1), "Door side")
		driver.choose_exit(choice != "right")
		check(driver.requested == (choice == "right"), "Choice locked")
		check(game.has_node("TripResult"), "Result screen")
		print(choice, " final position ", driver.distance_m)
	if failures == 0:
		print("Demo checks passed")
	quit(1 if failures else 0)
