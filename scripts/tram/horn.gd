class_name Horn
extends AudioStreamPlayer
# Tram horn: click the left mouse button. The sound is generated in code.


func _ready():
	stream = _make_tone()
	volume_db = -4.0


func _unhandled_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		play()


# Two notes mixed together (392 Hz and 523 Hz) with a short fade in and out
func _make_tone() -> AudioStreamWAV:
	var rate := 22050
	var seconds := 0.7
	var count := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / rate
		var fade := minf(1.0, t * 20.0) * minf(1.0, (seconds - t) * 10.0)
		var v := (sin(TAU * 392.0 * t) + sin(TAU * 523.0 * t)) * 0.5 * fade
		data.encode_s16(i * 2, int(v * 20000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
