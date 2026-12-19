extends SceneTree
## Drive the real Raml points at controlled speeds, independently of user input.

var failures := 0


func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	await physics_frame
	var audio = game.get_node("TramAudio")
	var d: TramDriver = game.driver
	var doors: Doors = game.doors
	d.set_physics_process(false)
	audio.set_physics_process(false)
	check(not audio.motor.playing and not audio.rolling.playing, "Motion audio at rest")
	doors.toggle()
	check(audio.door_air.stream == audio.OPEN and audio.door_air.playing, "Missing opening air")
	doors._process(0.4)
	doors.toggle()
	check(audio.door_air.stream == audio.CLOSE, "Reversal did not change sound")
	doors._process(1.0)
	check(audio.door_stop.stream == audio.LATCH, "Missing latch")
	doors.toggle()
	doors._process(1.0)
	check(not audio.door_stop.playing, "Unexpected impact at full opening")
	doors.toggle()
	doors._process(1.0)
	var key := InputEventKey.new()
	key.keycode = KEY_B
	key.pressed = true
	audio._unhandled_input(key)
	check(audio.bell.playing, "Missing bell")
	d.speed = 5.0
	d.power_applied = true
	audio._physics_process(0.1)
	var low: float = audio.motor.pitch_scale
	d.speed = 13.0
	for tick in 80:
		d.advance(0.1)
		audio._physics_process(0.1 / d.speed)
	check(audio.motor.pitch_scale > low and audio.rolling.playing, "Speed response")
	var full: float = audio.motor.volume_db
	d.power_applied = false
	audio._physics_process(0.2)
	check(audio.motor.volume_db < full, "Coasting volume")
	d.speed = 10.0
	audio._physics_process(0.1)
	check(audio.brakes.playing, "Missing brakes")
	for direction in [1, -1]:
		var hits := {}
		for tick in 180:
			d.advance(direction * 0.5)
			audio._physics_process(0.05)
			for i in 6:
				if audio.wheels[i].stream == (audio.POINTS if i % 2 == 0 else audio.POINTS_ALT):
					hits[i] = true
					audio.wheels[i].stream = null
		check(hits.size() == 6, "Expected six bogies over points")
	d.speed = 0
	for tick in 60:
		audio._physics_process(1.0 / 60)
	check(not audio.motor.playing and not audio.rolling.playing and not audio.brakes.playing, "Stop fade")
	print("Tram audio failures ", failures)
	# Let the mixer release pending door sounds before engine shutdown.
	await create_timer(2.2, true, false, true).timeout
	game.queue_free()
	await create_timer(0.15, true, false, true).timeout
	quit(1 if failures else 0)
