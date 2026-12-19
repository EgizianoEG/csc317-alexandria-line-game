extends SceneTree

var failures := 0


func _initialize():
	run.call_deferred()


func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failures += 1


func run():
	for test in [
		"buffers",
		"bay2",
		"bay3",
		"empty2",
		"empty3",
		"city",
		"west",
		"loop",
		"return",
		"diamond",
		"reverse_loop",
		"cooldown"
	]:
		var m = load("res://scenes/main.tscn").instantiate()
		root.add_child(m)
		var d: TramDriver = m.driver
		var n = d.network
		if test == "cooldown":
			m._on_doors_opened()
			m.rules.elapsed = 19.9
			m._on_doors_opened()
			check(m.rules.score == 10, "Boarded early")
			m._inside = 1
			m._on_doors_opened()
			check(m.rules.score == 20, "Cooldown incorrectly shared")
			m._inside = 0
			m.rules.elapsed = 20
			m._on_doors_opened()
			check(m.rules.score == 30, "Still blocked at 20 s")
			m.free()
			continue
		if test.begins_with("empty"):
			n.occupied.clear()
		if test in ["bay2", "bay3", "empty2", "empty3", "west", "diamond", "reverse_loop"]:
			d.toggle_turn(d.Turn.RIGHT)
			d.advance(160 if test != "reverse_loop" else 270)
			check(n.spans.front().key in ["out", "college"], "Diamond failed")
		elif test == "city":
			d.jump(200)
		elif test == "loop" or test == "return":
			d.jump(365)
		d.reverse = true
		d.speed = 7
		if test in ["city", "west", "loop", "return", "diamond", "reverse_loop"]:
			d.toggle_turn(d.Turn.RIGHT)
		var seen := {}
		for tick in 800:
			var prev := d.rig.position
			d.advance(-.5)
			var key: String = n.spans.front().key
			seen[key] = true
			check(prev.distance_to(d.rig.position) < .55, "Jump " + test + " at " + key)
			if test == "diamond" and key == "merge" and d.pending == 0:
				d.toggle_turn(d.Turn.LEFT)
			if test in ["bay3", "empty3"] and key == "south" and d.pending == 0:
				d.toggle_turn(d.Turn.LEFT)
			if test == "return" and key == "loop" and d.pending == 0:
				d.toggle_turn(d.Turn.LEFT)
			if d.lost:
				break
		print(test, " ", seen.keys(), " ", n.failure)
		if test in ["buffers", "bay2", "bay3", "empty2", "empty3", "diamond"]:
			check(
				d.lost and m.rules.finished and paused and d.speed == 0, "Missing collision " + test
			)
			check(
				n.failure.contains("parked" if test.begins_with("bay") else "buffers"),
				"Wrong reason"
			)
			if test.begins_with("bay"):
				check(seen.has(test), "Wrong siding")
		else:
			check(
				(
					not d.lost
					and seen.has(
						{
							"city": "city",
							"west": "west",
							"loop": "college",
							"return": "mosque",
							"reverse_loop": "beyond"
						}[test]
					)
				),
				"Bad route " + test
			)
		paused = false
		m.free()
	print("Network checks: ", failures, " failures")
	quit(1 if failures else 0)
