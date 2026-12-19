extends Node
## Playback only. The offline renderer lives in tools/audio/render_tram.py.

const ROLL := preload("res://assets/audio/tram/rolling.wav")
const MOTOR := preload("res://assets/audio/tram/traction.wav")
const BRAKE := preload("res://assets/audio/tram/brake.wav")
const POINTS := preload("res://assets/audio/tram/points.wav")
const POINTS_ALT := preload("res://assets/audio/tram/points_alt.wav")
const OPEN := preload("res://assets/audio/tram/open.wav")
const CLOSE := preload("res://assets/audio/tram/close.wav")
const LATCH := preload("res://assets/audio/tram/latch.wav")
const BELL := preload("res://assets/audio/tram/bell.wav")

var driver: TramDriver
var rolling: AudioStreamPlayer
var motor: AudioStreamPlayer
var brakes: AudioStreamPlayer
var door_air: AudioStreamPlayer
var door_stop: AudioStreamPlayer
var bell: AudioStreamPlayer
var wheels: Array[AudioStreamPlayer3D] = []
var previous_s: float
var previous_speed := 0.0
var rng := RandomNumberGenerator.new()


## Connect door events and attach a positional impact source to each of the six bogies.
func setup(tram: TramDriver, doors: Doors) -> void:
	driver = tram
	previous_s = driver.network.s
	rolling = _loop("Rolling", ROLL)
	motor = _loop("Traction", MOTOR)
	brakes = _loop("BrakeShoes", BRAKE)
	door_air = _player("DoorActuator", -10)
	door_stop = _player("DoorStop", -11)
	bell = _player("Bell", -10)
	bell.stream = BELL
	doors.motion_started.connect(_move_doors)
	doors.motion_finished.connect(_seat_doors)
	for i in driver.cars.size():
		var car := driver.cars[i].get_node("BlueRamlTram")
		for j in 2:
			wheels.append(_source(car.get_node("Bogie%d" % j), "RailImpact", Vector3.UP * 0.35))


## Create a non-spatial player for sounds mixed directly into the driver's audio.
func _player(label: String, db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = label
	player.volume_db = db
	add_child(player)
	return player


## Configure a looping WAV with a nearly silent starting volume for the first fade-in.
func _loop(label: String, sample: AudioStreamWAV) -> AudioStreamPlayer:
	var player := _player(label, -80)
	sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sample.loop_end = roundi(sample.get_length() * sample.mix_rate)
	player.stream = sample
	return player


## Attach a spatial player at a local offset so it follows its bogie around curves.
func _source(mount: Node, label: String, pos: Vector3) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	player.position = pos
	player.unit_size = 8.0
	player.max_db = -10
	player.panning_strength = 0.55
	mount.add_child(player)
	return player


## Sound the bell once per B press.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
		bell.play()


## Cancel any previous latch sound and select the recording for the new direction.
func _move_doors(opening: bool) -> void:
	door_stop.stop()
	door_air.stream = OPEN if opening else CLOSE
	door_air.play()


## Stop the actuator at either endpoint and play the latch only after full closure.
func _seat_doors(opened: bool) -> void:
	door_air.stop()
	if opened:
		return
	door_stop.stream = LATCH
	door_stop.play()


## Smooth linear gain, apply pitch and stop inaudible loops to release mixer work.
func _mix(player: AudioStreamPlayer, gain: float, pitch: float, delta: float) -> void:
	# Interpolate amplitude before converting back to decibels. The exponential accounts for
	# tick length.
	var volume := lerpf(db_to_linear(player.volume_db), gain, 1.0 - exp(-15.0 * delta))
	if volume < 0.0005 and gain == 0:
		player.stop()
		return
	player.volume_db = linear_to_db(volume)
	player.pitch_scale = pitch
	if not player.playing:
		player.play()


## Mix continuous motion layers and check for junction crossings during this physics step.
func _physics_process(delta: float) -> void:
	var speed := driver.speed
	var ratio := speed / TramDriver.MAX_SPEED
	var moving := smoothstep(0.0, 1.3, speed)
	var powered := driver.power_applied
	# The threshold lies between coasting drag and service braking, in metres per second
	# squared.
	var braking := speed < previous_speed - delta * 0.8
	var camera := get_viewport().get_camera_3d()
	var cab := camera != null and camera.name == &"CabCamera"
	var level := 1.0 if cab else 0.72
	_mix(rolling, level * moving * (0.20 + 0.37 * ratio), 0.59 + 0.84 * ratio, delta)
	# Throttle sets loudness. Speed scales the recorded motor tone from roughly 205 to 384 Hz.
	var load_gain := 0.36 if powered else 0.065
	_mix(motor, level * moving * load_gain, lerpf(205.0, 384.0, ratio) / 384.0, delta)
	_mix(brakes, level * moving * (0.28 if braking else 0.0), 0.85 + ratio * 0.26, delta)
	var now: float = driver.network.s
	# Exclude debug jumps, menu selection and recovery repositioning.
	if speed > 0 and absf(now - previous_s) <= TramDriver.MAX_SPEED * delta + 0.01:
		_track_sounds(previous_s, now)
	previous_s = now
	previous_speed = speed


## Play one bogie impact with a small pitch variation to reduce audible repetition.
func _strike(source: AudioStreamPlayer3D, sample: AudioStream, db: float) -> void:
	source.stream = sample
	source.volume_db = db
	source.pitch_scale = rng.randf_range(0.93, 1.07)
	source.play()


## Compare each bogie's previous and current distances against occupied switch boundaries.
func _track_sounds(before: float, now: float) -> void:
	var net := driver.network
	var strength := linear_to_db(clampf(driver.speed / 7.0, 0.3, 1.0))
	for i in wheels.size():
		# Every pair of sources shares one car. Even and odd indices select its forward and rear
		# bogies.
		var offset := (i >> 1) * TramDriver.PITCH + (i % 2 - 0.5) * TramDriver.BOGIE_SPACING
		var a := before - offset
		var b := now - offset
		var points := false
		for j in range(1, net.spans.size()):
			var left: Dictionary = net.spans[j - 1]
			var right: Dictionary = net.spans[j]
			# Use a half-open interval so a bogie exactly on the boundary triggers only once.
			if minf(a, b) < right.start and maxf(a, b) >= right.start:
				if net.names.has(left.id) or net.names.has(net.flip(right.id)):
					points = true
					break
		if points:
			_strike(wheels[i], POINTS if i % 2 == 0 else POINTS_ALT, -8 + strength)
