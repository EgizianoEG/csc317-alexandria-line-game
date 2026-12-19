extends SceneTree
## Exercise editor overrides and procedural fallback through the normal game setup.

var failures := 0


## Start the test after the root viewport is ready.
func _initialize() -> void:
	run.call_deferred()


## Collect failures so one run can report multiple regressions.
func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


## Repack temporary seat and HUD edits in memory, then exercise both loading modes.
func run() -> void:
	for procedural in [false, true]:
		var game = load("res://scenes/main.tscn").instantiate()
		game.procedural_tram = procedural
		game.procedural_ui = procedural
		if not procedural:
			var train: Node = game.tram_scene.instantiate()
			var seat: Node3D = train.get_node("FrontCar/DriverCab/DriverSeat")
			check(seat.get_node("Cushion") is MeshInstance3D, "Missing editable seat")
			var cushion := seat.get_node("Cushion") as MeshInstance3D
			check(not cushion.transform.is_equal_approx(Transform3D.IDENTITY), "Missing seat transform")
			train.set_editable_instance(train.get_node("FrontCar"), true)
			seat.position.x = .123
			game.tram_scene = PackedScene.new()
			check(game.tram_scene.pack(train) == OK, "Cannot pack edited consist")
			train.free()
			var hud: Node = game.hud_scene.instantiate()
			hud.get_node("SpeedAndRoute").text = "Test {speed}"
			game.hud_scene = PackedScene.new()
			check(game.hud_scene.pack(hud) == OK, "Cannot pack edited HUD")
			hud.free()
		root.add_child(game)
		await physics_frame
		await physics_frame
		game.hud.show_status(10, "Raml")
		if not procedural:
			for path in ["FrontCar/BlueRamlTram", "ParkedBay2/FrontCar"]:
				var seat := game.get_node(path + "/DriverCab/DriverSeat") as Node3D
				check(is_equal_approx(seat.position.x, .123), "Seat override lost on " + path)
			check(game.hud.label.text == "Test 36", "HUD override lost")
		else:
			check(game.hud.label.text.begins_with("36 km/h"), "Generated HUD missing")
		for mount in game.driver.cars:
			var car: Node = mount.get_node("BlueRamlTram")
			check(car.has_node("Bogie0") and car.has_node("Bogie1"), "Missing bogie")
		check(game.doors.leaves.size() == 36, "Door binding count")
		var leaf: Node3D = game.doors.leaves[0].pair[0]
		var rest := leaf.transform
		game.doors.toggle()
		game.doors._process(1)
		check(not leaf.transform.is_equal_approx(rest), "Door did not open")
		game.doors.toggle()
		game.doors._process(1)
		check(leaf.transform.is_equal_approx(rest), "Door lost closed transform")
		game._show_menu()
		game.get_node("DepartureMenu/DeparturePanel/Choices/StartDriving").pressed.emit()
		check(not paused, "Start button failed")
		game.rules.score = 160
		game._on_game_over(true, "Test")
		var panel: Node = game.get_node("TripResult/ResultCenter/ResultPanel")
		check(panel.get_node("ScoreSummary").text.contains("160"), "Result missing score")
		panel.get_node("KeepDriving").pressed.emit()
		check(not paused, "Continue button failed")
		game.queue_free()
		await create_timer(.3).timeout
	print("Editable scene failures ", failures)
	quit(1 if failures else 0)
