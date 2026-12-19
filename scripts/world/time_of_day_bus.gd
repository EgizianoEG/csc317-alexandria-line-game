extends Node
## Global time-of-day event bus and shader parameter broadcaster for Alexandria Line.

## Emitted whenever the simulated time-of-day or derived night factor updates.
signal time_changed(time_hours: float, night_factor: float)
## Emitted when a named lighting preset (`"day"`, `"evening"`, `"night"`) is applied.
signal preset_applied(preset_name: String)

## Named time-of-day presets mapped to 24-hour clock values.
const PRESET_HOURS: Dictionary = {
	"day": 15.5,
	"evening": 19.0,
	"night": 21.5,
}

## Current local Alexandria solar time in hours (`0.0` to `24.0`).
var time_hours: float = 15.5
## Smooth transition factor from full daylight (`0.0`) to full night (`1.0`).
var night_factor: float = 0.0
## Normalized unit vector pointing toward the sun in Godot world space.
var sun_direction: Vector3 = Vector3(0.4, 0.7, 0.5).normalized()


## Publish the initial solar state when the autoload starts.
func _ready() -> void:
	set_time_hours(time_hours)


## Sets the current time of day in hours, updates shader globals, and notifies listeners.
func set_time_hours(hours: float) -> void:
	time_hours = fposmod(hours, 24.0)
	night_factor = _compute_night_factor(time_hours)
	sun_direction = _compute_sun_direction(time_hours)
	_sync_shader_globals()
	time_changed.emit(time_hours, night_factor)


## Applies one of the named presets (`"day"`, `"evening"`, `"night"`).
func apply_preset(preset_name: String) -> void:
	var key: String = preset_name.strip_edges().to_lower()
	if not PRESET_HOURS.has(key):
		push_warning("TimeOfDayBus: Unknown preset '%s'." % preset_name)
		return
	var target_hours: float = float(PRESET_HOURS[key])
	set_time_hours(target_hours)
	preset_applied.emit(key)


## Ease from daylight to darkness at dusk and reverse the transition at dawn.
func _compute_night_factor(hours: float) -> float:
	if hours >= 17.5 and hours <= 20.5:
		return smoothstep(17.5, 20.5, hours)
	if hours > 20.5 or hours < 5.0:
		return 1.0
	if hours >= 5.0 and hours <= 7.0:
		return 1.0 - smoothstep(5.0, 7.0, hours)
	return 0.0


## Approximate the solar arc with a normalized direction for lights and water reflections.
func _compute_sun_direction(hours: float) -> Vector3:
	# Map 06:00 -> 20:00 across an east-to-west Mediterranean solar arc.
	var solar_angle: float = ((hours - 6.0) / 14.0) * PI
	var sun_x: float = cos(solar_angle)
	var sun_y: float = sin(solar_angle) * 0.85
	var sun_z: float = sin(solar_angle) * 0.45
	var candidate: Vector3 = Vector3(sun_x, sun_y, sun_z)
	if candidate.length_squared() < 0.0001:
		return Vector3(0.4, 0.7, 0.5).normalized()
	return candidate.normalized()


## Send shared lighting values to the renderer when the project defines those uniforms.
func _sync_shader_globals() -> void:
	if ProjectSettings.has_setting("shader_globals/tod_night_factor"):
		RenderingServer.global_shader_parameter_set("tod_night_factor", night_factor)
	if ProjectSettings.has_setting("shader_globals/tod_sun_dir"):
		RenderingServer.global_shader_parameter_set("tod_sun_dir", sun_direction)
