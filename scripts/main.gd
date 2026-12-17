extends Node3D
# المتحكم الرئيسي: بيظبط الإضاءة وبيعمل العالم والترام والـ HUD ونظام الوقوف

var tram: Tram
var hud: HudLayer
var stops: StationStop


func _ready():
	_tune_light()

	var old_cam = get_node_or_null("Camera3D")
	if old_cam:
		old_cam.queue_free()

	add_child(GameWorld.new())
	tram = Tram.new()
	add_child(tram)
	hud = HudLayer.new()
	add_child(hud)

	stops = StationStop.new()
	stops.tram = tram
	add_child(stops)
	stops.stopped_at.connect(_on_stopped)
	stops.missed.connect(_on_missed)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta):
	hud.show_status(tram.speed, tram.position.z)


func _on_stopped(index: int, offset: float, rating: String):
	hud.show_message("%s: %s (%.1f m)" % [GameWorld.STATION_NAMES[index], rating, abs(offset)])


func _on_missed(index: int):
	hud.show_message("Missed %s!" % GameWorld.STATION_NAMES[index])


func _tune_light():
	var sun = get_node_or_null("DirectionalLight3D")
	if sun:
		sun.light_energy = 0.8
		sun.shadow_enabled = true

	var we = get_node_or_null("WorldEnvironment")
	if we and we.environment:
		var env = we.environment
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.55, 0.6)
		env.ambient_light_energy = 0.6
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
