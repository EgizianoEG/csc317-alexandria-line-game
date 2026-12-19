class_name GameRules
extends Node
# Timetable, score and win/lose. It knows nothing about the world,
# so it works in the small test project and in the real city.

signal score_changed(score: int)
signal message(text: String)
signal game_over(won: bool, reason: String)

var SCHEDULE: Array = [30.0, 65.0, 100.0]   # seconds from the start for each station
const EXTRA_TIME := 40.0          # extra time after the last station
const WIN_SCORE := 140            # max is 240 (3 stations x 80)
const STOP_POINTS := {"Perfect": 50, "Good": 30, "Okay": 10}
const ONTIME_POINTS := 30         # loses 1 point per second late
const PENALTIES := {
	"pedestrian": 50,
	"car": 30,
	"red_signal": 40,
	"doors_moving": 20,
	"missed_station": 20,
}
const MAX_PEDESTRIAN_HITS := 3

var elapsed := 0.0
var score := 0
var finished := false
var free_drive := false
var resolved: Array = []
var pedestrian_hits := 0


func _ready():
	resolved.resize(SCHEDULE.size())
	resolved.fill(false)


func _process(delta):
	if finished:
		return
	elapsed += delta
	if not free_drive and elapsed > SCHEDULE[SCHEDULE.size() - 1] + EXTRA_TIME:
		_finish(false, "Out of time")


# Use a different timetable (seconds for each station)
func configure(new_schedule: Array) -> void:
	SCHEDULE = new_schedule.duplicate()
	resolved.resize(SCHEDULE.size())
	resolved.fill(false)
	elapsed = 0.0


# Mark a station as done without points (for example the start station)
func skip(index: int) -> void:
	if index >= 0 and index < resolved.size():
		resolved[index] = true


# Call when the tram has stopped at a station. error_m = distance from the perfect spot.
func station_stopped(index: int, error_m: float) -> void:
	if finished or index < 0 or index >= resolved.size() or resolved[index]:
		return
	resolved[index] = true
	var rating := _rate(error_m)
	var late := maxf(0.0, elapsed - SCHEDULE[index])
	var time_pts := maxi(0, ONTIME_POINTS - int(late))
	var pts := int(STOP_POINTS[rating]) + time_pts
	var when := "on time" if late <= 0.0 else "%ds late" % int(late)
	_add(pts)
	message.emit("Station %d: %s  +%d  (%s)" % [index + 1, rating, pts, when])
	_check_end()


# Call when the tram drove past a station without stopping.
func station_missed(index: int) -> void:
	if finished or index < 0 or index >= resolved.size() or resolved[index]:
		return
	resolved[index] = true
	_add(-int(PENALTIES["missed_station"]))
	message.emit("Station %d missed!  -%d" % [index + 1, int(PENALTIES["missed_station"])])
	_check_end()


# Call for any penalty: "pedestrian", "car", "red_signal", "doors_moving"
func penalty(kind: String) -> void:
	if finished or not PENALTIES.has(kind):
		return
	_add(-int(PENALTIES[kind]))
	message.emit("Penalty: %s  -%d" % [kind, int(PENALTIES[kind])])
	if kind == "pedestrian":
		pedestrian_hits += 1
		if pedestrian_hits >= MAX_PEDESTRIAN_HITS:
			_finish(false, "Too many pedestrian hits")


# Extra points, for example when passengers board
func bonus(pts: int, text: String) -> void:
	if finished:
		return
	_add(pts)
	message.emit("%s  +%d" % [text, pts])


# Index of the next station not done yet, or -1 when all are done
func next_station_index() -> int:
	for i in range(resolved.size()):
		if not resolved[i]:
			return i
	return -1


# Seconds left until the deadline of station idx (negative = late)
func time_to_deadline(idx: int) -> float:
	return SCHEDULE[idx] - elapsed


func _rate(d: float) -> String:
	if d <= 1.0:
		return "Perfect"
	elif d <= 3.0:
		return "Good"
	return "Okay"


func _add(pts: int) -> void:
	score += pts
	score_changed.emit(score)
	if score < 0:
		_finish(false, "Score fell below zero")


func _check_end() -> void:
	if finished:
		return
	if next_station_index() == -1:
		if score >= WIN_SCORE:
			_finish(true, "All stations completed")
		else:
			_finish(false, "Score too low (need %d)" % WIN_SCORE)


func continue_driving() -> void:
	if not finished:
		return
	free_drive = true
	finished = false
	pedestrian_hits = 0


func derail(reason: String) -> void:
	if not finished:
		_finish(false,reason)


func _finish(won: bool, reason: String) -> void:
	if finished:
		return
	finished = true
	if free_drive and not won:
		score = 0
		score_changed.emit(score)
	game_over.emit(won, reason)
