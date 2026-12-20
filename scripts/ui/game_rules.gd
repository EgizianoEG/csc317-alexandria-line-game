class_name GameRules
extends Node
## Board at each platform exactly once. There is no clock on the demo branch.
signal game_over(won: bool, reason: String)
var next_stop := 0
var finished := false


func board(station: int) -> void:
	if finished or station != next_stop:
		return
	next_stop += 1
	if next_stop == 3:
		finished = true
		game_over.emit(true, "All three stations served")


func miss() -> void:
	if not finished:
		finished = true
		game_over.emit(false, "A platform was missed")
