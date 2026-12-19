class_name GameRules
extends Node
## Own the timetable and score. Main connects station events and displays the result.

signal score_changed(score: int)
signal message(text: String)
signal game_over(won: bool, reason: String)

# Seconds from departure. Raml is the starting platform and only earns boarding points.
const SCHEDULE := [0.0, 75.0, 140.0]
const EXTRA_TIME := 40.0  # extra time after the last station
const WIN_SCORE := 140  # Required when both scheduled stops are resolved.
const STOP_POINTS := {"Perfect": 50, "Good": 30, "Okay": 10}
const ONTIME_POINTS := 30  # loses 1 point per second late
const PENALTIES := {"doors_moving": 20, "missed_station": 20}

var elapsed := 0.0
var score := 0
var finished := false
var free_drive := false
var resolved: Array[bool] = []


## Begin with Raml resolved so the first timed target is Qaed Ibrahim.
func _ready() -> void:
	resolved.resize(SCHEDULE.size())
	resolved[0] = true


## Advance the trip clock for deadlines and boarding cooldowns. Free drive has no time limit.
func _process(delta: float) -> void:
	if finished:
		return
	elapsed += delta
	if not free_drive and elapsed > SCHEDULE.back() + EXTRA_TIME:
		_finish(false, "Out of time")


## Combine accuracy and punctuality once per scheduled stop using the sensor error in metres.
func station_stopped(index: int, error_m: float) -> void:
	if finished or index < 0 or index >= resolved.size() or resolved[index]:
		return
	resolved[index] = true
	var rating := _rate(error_m)
	# Each full second late costs one point until the time bonus reaches zero.
	var late := maxf(0.0, -time_to_deadline(index))
	var time_points := maxi(0, ONTIME_POINTS - int(late))
	var points := int(STOP_POINTS[rating]) + time_points
	var when := "on time" if late <= 0.0 else "%ds late" % int(late)
	_add(points)
	message.emit("Station %d: %s  +%d  (%s)" % [index + 1, rating, points, when])
	# The last stop can end the scheduled run before a later door-opening event.
	_check_end()


## Resolve a missed stop, deduct its penalty and check whether that completes the trip.
func station_missed(index: int) -> void:
	if finished or index < 0 or index >= resolved.size() or resolved[index]:
		return
	resolved[index] = true
	var cost: int = PENALTIES["missed_station"]
	_add(-cost)
	message.emit("Station %d missed!  -%d" % [index + 1, cost])
	_check_end()


## Apply a known violation and notify the HUD. Unknown penalty keys are ignored.
func penalty(kind: String) -> void:
	if finished or not PENALTIES.has(kind):
		return
	var cost: int = PENALTIES[kind]
	_add(-cost)
	message.emit("Penalty: %s  -%d" % [kind, cost])


## Add a reward and describe it to the driver while the trip is active.
func bonus(points: int, text: String) -> void:
	if finished:
		return
	_add(points)
	message.emit("%s  +%d" % [text, points])


## Find the earliest unresolved station or return -1 after the final stop.
func next_station_index() -> int:
	return resolved.find(false)


## Return seconds until the target. Negative values tell the HUD how late the tram is.
func time_to_deadline(idx: int) -> float:
	return SCHEDULE[idx] - elapsed


## Classify absolute stop error in metres using inclusive one- and three-metre limits.
func _rate(error_m: float) -> String:
	if error_m <= 1.0:
		return "Perfect"
	elif error_m <= 3.0:
		return "Good"
	return "Okay"


## Publish the changed score and trigger a failure as soon as it becomes negative.
func _add(points: int) -> void:
	score += points
	score_changed.emit(score)
	if score < 0:
		_finish(false, "Score fell below zero")


## Compare the final score with the win threshold once every scheduled stop is resolved.
func _check_end() -> void:
	if finished:
		return
	if next_station_index() != -1:
		return
	if score >= WIN_SCORE:
		_finish(true, "All stations completed")
	else:
		_finish(false, "Score too low (need %d)" % WIN_SCORE)


## Resume a completed session in free drive while retaining the current route and score.
func continue_driving() -> void:
	if not finished:
		return
	free_drive = true
	finished = false


## End an active trip with the specific collision or invalid-turn message from the driver.
func derail(reason: String) -> void:
	_finish(false, reason)


## Emit one result per incident. A free-drive failure clears points before showing the overlay.
func _finish(won: bool, reason: String) -> void:
	if finished:
		return
	finished = true
	if free_drive and not won:
		score = 0
		score_changed.emit(score)
	game_over.emit(won, reason)
