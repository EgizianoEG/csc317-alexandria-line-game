extends SceneTree
## Check turnout commands at speed, including the actual end screen.
var failures := 0


func _initialize():
	run.call_deferred()


func verify(ok: bool, why: String):
	if not ok:
		push_error(why)
		failures += 1


func press(main: Node, code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	main._unhandled_input(event)


func run():
	for test in ["left", "right", "straight_only", "cancel", "return", "reverse"]:
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		var d: TramDriver = main.driver
		d.advance(d._entry(0, false) - d.route_s() - 2)
		d.speed = 10
		if test == "left":
			press(main, KEY_Q)
		elif test != "straight_only":
			press(main, KEY_E)
		if test == "cancel":
			press(main, KEY_E)
		verify(not d.lost, "Lost before reaching points")
		for n in 3:
			d._physics_process(.1)
		verify(d.pending == d.Turn.STRAIGHT, "Turn carried over")
		if test != "left":
			verify(
				not d.lost and d.serving_qibly == (test not in ["cancel", "straight_only"]),
				"First turnout " + test
			)
			if test == "right":
				press(main, KEY_E)
			if test in ["straight_only", "return"]:
				press(main, KEY_Q)
			for n in 50:
				d._physics_process(.1)
			if test == "reverse":
				d.advance(120)
				d.reverse = true
				d.advance(-300)
				verify(d.network.spans.front().key == "college", "Straight reverse left Qibly")
		if test in ["left", "right", "straight_only"]:
			verify(
				d.lost and d.speed == 0 and paused and main.rules.finished, "Missing defeat " + test
			)
			verify(
				absf(d.route_s() - d._entry(0 if test == "left" else 1, false)) < .001,
				"Wrong loss position"
			)
			var shown := false
			for item in main.find_children("*", "Label", true, false):
				if item.text == "YOU LOSE":
					shown = true
			verify(shown, "No loss screen")
		else:
			verify(not d.lost and not paused, "Unexpected loss " + test)
			if test == "return":
				verify(d.network.spans.back().key == "cross2", "Failed to return")
		paused = false
		main.free()
	print("Turnout checks: ", failures, " failures")
	quit(1 if failures else 0)
