extends SceneTree

var errors := 0


func check(ok: bool, reason: String):
	if not ok:
		errors += 1
		push_error(reason)


func resume_screen(m: Node, expected: String):
	var button: Button
	var title := false
	for node in m.get_children():
		if node is EndScreen and not node.is_queued_for_deletion():
			button = node.find_child("KeepDriving", true, false)
			for label in node.find_children("*", "Label", true, false):
				if label.text == expected:
					title = true
	check(paused and title and button != null, expected)
	if button:
		button.pressed.emit()
	check(not paused and not m.rules.finished and not m.driver.lost, "Drive blocked")


func _initialize():
	run.call_deferred()


func run():
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	var d: TramDriver = m.driver
	var r: GameRules = m.rules
	r.station_stopped(1, 0)
	r.station_stopped(2, 0)
	var pos := d.rig.position
	resume_screen(m, "YOU WIN")
	check(r.free_drive and r.score == 160 and d.rig.position == pos, "Winning state changed")
	r._process(300)
	check(not r.finished and r.elapsed >= 300, "Expired timetable")
	r.penalty("doors_moving")
	check(r.score == 140, "Penalty skipped")
	d.reverse = true
	d.advance(-5)
	resume_screen(m, "LOW SCORE")
	check(r.score == 0 and d.speed == 0, "Impact recovery")
	d.reverse = false
	d.toggle_turn(d.Turn.LEFT)
	d.advance(50)
	resume_screen(m, "LOW SCORE")
	d.advance(5)
	check(not d.lost and d.network.spans.back().key == "diamond", "Cannot clear switch")
	r.penalty("doors_moving")
	resume_screen(m, "LOW SCORE")
	print("Free drive failures ", errors)
	quit(1 if errors else 0)
