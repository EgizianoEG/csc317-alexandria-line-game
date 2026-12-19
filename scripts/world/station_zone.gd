class_name StationZone
extends Area3D
## Platform sensor volume on physics layer 3 (`TramSensors`) that detects tram arrivals, stops, and departures.

## Emitted when a tram body enters this station platform zone.
signal tram_entered_station(station_id: String, tram: Node)
## Emitted when a tram inside the station slows below the stop threshold.
signal tram_stopped_at_platform(station_id: String, stop_error_m: float, doors_side: String)
## Emitted when a tracked tram exits the station platform zone.
signal tram_departed_station(station_id: String)

## Unique station identifier matching `StationData.station_id`.
@export var station_id: String = ""
## English station display name.
@export var station_name_en: String = ""
## Arabic station display name.
@export var station_name_ar: String = ""
## Platform boarding edge length in meters.
@export var platform_length_m: float = 48.0
## Boarding side identifier (`"BAHRI"`, `"QIBLY"`, or `"ISLAND"`).
@export var platform_side: String = "BAHRI"
## Speed threshold in m/s below which an occupying tram is considered stopped at the platform.
@export var stop_speed_threshold_mps: float = 0.15

var _occupying_trams: Array[Node3D] = []
var _stopped_trams: Dictionary = {}
var _tram_lengths_m: Dictionary = {}


## Configure the platform area to observe tram bodies and subscribe to entry and exit once.
func _ready() -> void:
	add_to_group("station_zones")
	# Layer 3 (TramSensors = bit 2 -> 4), scanning Layer 2 (TramBody = bit 1 -> 2).
	collision_layer = 4
	collision_mask = 2
	monitoring = true
	monitorable = false
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


## Track valid occupants and emit one stop per transition below the speed threshold.
func _physics_process(_delta: float) -> void:
	if _occupying_trams.is_empty():
		return

	var valid_trams: Array[Node3D] = []
	for tram: Node3D in _occupying_trams:
		if not is_instance_valid(tram):
			continue
		valid_trams.append(tram)
		var speed_mps: float = _read_tram_speed_mps(tram)
		var tram_key: int = tram.get_instance_id()
		if speed_mps <= stop_speed_threshold_mps:
			if not bool(_stopped_trams.get(tram_key, false)):
				_stopped_trams[tram_key] = true
				var stop_error: float = evaluate_stop_error_m(tram)
				tram_stopped_at_platform.emit(station_id, stop_error, platform_side)
		# Rearm only above twice the threshold so small speed fluctuations cannot repeat a stop.
		elif speed_mps > stop_speed_threshold_mps * 2.0:
			_stopped_trams[tram_key] = false
	_occupying_trams = valid_trams


## Return the nonnegative stopping error in metres along the local platform axis.
## Takes dynamically queried `TramSpec.get_total_length_m()` into account when available.
func evaluate_stop_error_m(tram: Node3D) -> float:
	if tram == null or not is_instance_valid(tram):
		return 0.0
	var local_pos: Vector3 = to_local(tram.global_position)
	var tram_len: float = _get_cached_tram_length_m(tram)
	# Half the spare platform length is allowed on each side of centre. Short platforms give no
	# slack.
	var slack_m: float = maxf(0.0, (platform_length_m - tram_len) * 0.5)
	var raw_offset_m: float = absf(local_pos.z)
	return maxf(0.0, raw_offset_m - slack_m)


## Returns the currently tracked tram nodes inside the platform sensor volume.
func get_occupying_trams() -> Array[Node3D]:
	return _occupying_trams.duplicate()


## Read the full train length from its specification, falling back to zero when unavailable.
func _read_tram_length_m(tram: Node) -> float:
	var spec: Variant = null
	if tram.has_method("get_tram_spec"):
		spec = tram.call("get_tram_spec")
	elif "tram_spec" in tram:
		spec = tram.get("tram_spec")

	if spec is TramSpec:
		return (spec as TramSpec).get_total_length_m()
	if spec != null and spec is Object and (spec as Object).has_method("get_total_length_m"):
		return float((spec as Object).call("get_total_length_m"))
	return 0.0


## Cache length by body instance for the duration of its stay at this station.
func _get_cached_tram_length_m(tram: Node3D) -> float:
	var key: int = tram.get_instance_id()
	if _tram_lengths_m.has(key):
		return float(_tram_lengths_m[key])
	var measured: float = _read_tram_length_m(tram)
	_tram_lengths_m[key] = measured
	return measured


## Read unsigned speed from the driver's published value or a supported physics body.
func _read_tram_speed_mps(tram: Node3D) -> float:
	if tram.has_method("get_speed_mps"):
		return absf(float(tram.call("get_speed_mps")))
	if "current_speed_mps" in tram:
		return absf(float(tram.get("current_speed_mps")))
	if "current_speed" in tram:
		return absf(float(tram.get("current_speed")))
	if tram is RigidBody3D:
		return (tram as RigidBody3D).linear_velocity.length()
	if tram is CharacterBody3D:
		return (tram as CharacterBody3D).velocity.length()
	return 0.0


## Register one visit and cache the train length before notifying Main.
func _on_body_entered(body: Node3D) -> void:
	if body == null or _occupying_trams.has(body):
		return
	_occupying_trams.append(body)
	var key: int = body.get_instance_id()
	_stopped_trams[key] = false
	_tram_lengths_m[key] = _read_tram_length_m(body)
	tram_entered_station.emit(station_id, body)


## Clear the visit's stop and length caches before reporting departure.
func _on_body_exited(body: Node3D) -> void:
	if body == null:
		return
	var idx: int = _occupying_trams.find(body)
	if idx != -1:
		_occupying_trams.remove_at(idx)
	var key: int = body.get_instance_id()
	_stopped_trams.erase(key)
	_tram_lengths_m.erase(key)
	tram_departed_station.emit(station_id)
