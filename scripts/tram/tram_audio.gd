extends Node
## Playback only. The offline renderer lives in tools/audio/render_tram.py.

const ROLL := preload("res://assets/audio/tram/rolling.wav")
const MOTOR := preload("res://assets/audio/tram/traction.wav")
const BRAKE := preload("res://assets/audio/tram/brake.wav")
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
var previous_speed := 0.0


## Connect the continuous sounds and door cues once at departure.
func setup(tram: TramDriver, doors: Doors) -> void:
	driver = tram
	rolling = _loop("Rolling", ROLL)
	motor = _loop("Traction", MOTOR)
	brakes = _loop("BrakeShoes", BRAKE)
	door_air = _player("DoorActuator", -10)
	door_stop = _player("DoorStop", -11)
	bell = _player("Bell", -10)
	bell.stream = BELL
	# Let the final boarding sound finish even when the result screen pauses play.
	door_air.process_mode = Node.PROCESS_MODE_ALWAYS
	door_stop.process_mode = Node.PROCESS_MODE_ALWAYS
	doors.opened.connect(_move_doors.bind(true))
	doors.closed.connect(_move_doors.bind(false))
	door_air.finished.connect(_seat_doors)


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


## Sound the bell once per B press.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
		bell.play()


## Cancel any previous latch sound and select the recording for the new direction.
func _move_doors(opening: bool) -> void:
	door_stop.stop()
	door_air.stream = OPEN if opening else CLOSE
	door_air.play()


## Play the latch after the closing recording finishes.
func _seat_doors() -> void:
	if door_air.stream != CLOSE:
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


## Mix continuous motion layers during this physics step.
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
	previous_speed = speed
