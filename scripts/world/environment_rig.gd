class_name EnvironmentRig
extends Node3D
## Owns the single DirectionalLight3D and WorldEnvironment (Forward+ renderer).

const HDRI_DAY_PATH: String = "res://assets/hdris/alexandria_day.exr"
const HDRI_GOLDEN_HOUR_PATH: String = "res://assets/hdris/alexandria_golden_hour.exr"

## Daytime key sunlight color (warm Mediterranean afternoon).
@export var day_sun_color: Color = Color(1.0, 0.95, 0.86, 1.0)
## Golden-hour evening key sunlight color.
@export var evening_sun_color: Color = Color(1.0, 0.72, 0.48, 1.0)
## Subtle coastal moonlight color used after sunset.
@export var night_moon_color: Color = Color(0.55, 0.66, 0.88, 1.0)

var _sun_light: DirectionalLight3D = null
var _world_environment: WorldEnvironment = null
var _environment: Environment = null
var _panorama_sky: PanoramaSkyMaterial = null
var _procedural_sky: ProceduralSkyMaterial = null
var _hdri_cache: Dictionary = {}


## Initialize one lighting rig for the corridor and apply the current time immediately.
func _ready() -> void:
	# Keep the standalone Raml editor sun out of the assembled world.
	var preview := get_node_or_null("../CorridorStreamer/Seg00RamlTerminus/RamlPrecinct/DirectionalLight3D")
	if preview is DirectionalLight3D:
		preview.queue_free()
	_ensure_nodes()
	_configure_static_rendering_constraints()
	var bus: Node = get_node_or_null("/root/TimeOfDayBus")
	if bus != null:
		if not bus.is_connected("time_changed", _on_time_of_day_bus_time_changed):
			bus.connect("time_changed", _on_time_of_day_bus_time_changed)
		var initial_hours: float = float(bus.get("time_hours"))
		var initial_night: float = float(bus.get("night_factor"))
		_apply_lighting_for_time(initial_hours, initial_night)
	else:
		_apply_lighting_for_time(15.5, 0.0)


## Returns the owned DirectionalLight3D instance.
func get_sun_light() -> DirectionalLight3D:
	return _sun_light


## Returns the owned WorldEnvironment instance.
func get_world_environment() -> WorldEnvironment:
	return _world_environment


## Reuse the scene's light and environment where available and create missing resources.
func _ensure_nodes() -> void:
	for child: Node in get_children():
		if child is DirectionalLight3D and _sun_light == null:
			_sun_light = child as DirectionalLight3D
		elif child is WorldEnvironment and _world_environment == null:
			_world_environment = child as WorldEnvironment

	if _sun_light == null:
		_sun_light = DirectionalLight3D.new()
		_sun_light.name = "SunLight"
		add_child(_sun_light)

	if _world_environment == null:
		_world_environment = WorldEnvironment.new()
		_world_environment.name = "WorldEnvironment"
		add_child(_world_environment)

	if _world_environment.environment == null:
		_environment = Environment.new()
		_world_environment.environment = _environment
	else:
		_environment = _world_environment.environment

	if _environment.sky == null:
		var sky: Sky = Sky.new()
		_environment.sky = sky

	if _environment.sky.sky_material is PanoramaSkyMaterial:
		_panorama_sky = _environment.sky.sky_material as PanoramaSkyMaterial
	elif _environment.sky.sky_material is ProceduralSkyMaterial:
		_procedural_sky = _environment.sky.sky_material as ProceduralSkyMaterial


## Set the shadow range, sky lighting and rendering options shared by all times of day.
func _configure_static_rendering_constraints() -> void:
	# Two shadow splits distribute detail over the first 100 metres.
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun_light.directional_shadow_max_distance = 100.0
	_sun_light.directional_shadow_blend_splits = true
	_sun_light.shadow_bias = 0.03
	_sun_light.shadow_normal_bias = 1.2

	_environment.background_mode = Environment.BG_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	_environment.tonemap_exposure = 0.88
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_sky_contribution = 0.32
	_environment.ambient_light_color = Color(0.87, 0.89, 0.95)
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_depth_begin = 180.0
	_environment.fog_depth_end = 1300.0
	_environment.fog_density = 0.06
	_environment.fog_sky_affect = 0.0

	_environment.ssao_enabled = false
	_environment.ssao_radius = 1.4
	_environment.ssao_intensity = 1.8
	_environment.ssao_power = 1.5
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.35
	_environment.glow_hdr_threshold = 1.15
	_environment.volumetric_fog_enabled = false
	_environment.volumetric_fog_density = 0.0010
	_environment.volumetric_fog_length = 120.0
	_environment.volumetric_fog_sky_affect = 0.0
	_environment.adjustment_enabled = true
	_environment.adjustment_saturation = 1.05
	_environment.sdfgi_enabled = false
	_environment.ssr_enabled = false
	_environment.ssil_enabled = false


## Blend sunlight, sky brightness, ambient fill and fog using the same night factor.
func _apply_lighting_for_time(time_hours: float, night_factor: float) -> void:
	if _sun_light == null or _environment == null or _environment.sky == null:
		return

	var nf: float = clampf(night_factor, 0.0, 1.0)
	# Two overlapping colour transitions pass through the warm evening palette before moonlight.
	var to_evening: float = smoothstep(0.0, 0.5, nf)
	var to_night: float = smoothstep(0.5, 1.0, nf)

	var bus: Node = get_node_or_null("/root/TimeOfDayBus")
	var sun_dir: Vector3 = Vector3(0.4, 0.7, 0.5).normalized()
	if bus != null:
		sun_dir = bus.get("sun_direction") as Vector3
	else:
		var solar_angle: float = ((time_hours - 6.0) / 14.0) * PI
		sun_dir = Vector3(cos(solar_angle), sin(solar_angle) * 0.85, sin(solar_angle) * 0.45).normalized()

	# Keep shadow caster above horizon at night using a subtle moonlight elevation.
	var moon_dir: Vector3 = Vector3(-0.3, 0.58, 0.45).normalized()
	var effective_dir: Vector3 = sun_dir.lerp(moon_dir, smoothstep(0.60, 1.0, nf)).normalized()
	if effective_dir.y < 0.14:
		effective_dir.y = 0.14
		effective_dir = effective_dir.normalized()

	_sun_light.look_at_from_position(effective_dir * 40.0, Vector3.ZERO, Vector3.UP)

	var sun_col: Color = day_sun_color.lerp(evening_sun_color, to_evening).lerp(night_moon_color, to_night)
	_sun_light.light_color = sun_col
	_sun_light.light_energy = lerpf(lerpf(0.94, 0.66, to_evening), 0.18, to_night)

	var sky_energy: float = lerpf(lerpf(1.0, 1.15, to_evening), 0.14, to_night)
	# Select a panorama separately from its energy so the evening sky can dim into night.
	var hdri_path: String = HDRI_DAY_PATH if nf < 0.25 else HDRI_GOLDEN_HOUR_PATH
	if ResourceLoader.exists(hdri_path):
		var hdri_tex: Texture2D = _get_hdri_texture(hdri_path)
		if hdri_tex != null:
			if _panorama_sky == null:
				_panorama_sky = PanoramaSkyMaterial.new()
			_panorama_sky.panorama = hdri_tex
			_panorama_sky.energy_multiplier = sky_energy
			if _environment.sky.sky_material != _panorama_sky:
				_environment.sky.sky_material = _panorama_sky
		else:
			_apply_procedural_sky_fallback(to_evening, to_night, nf, sky_energy)
	else:
		_apply_procedural_sky_fallback(to_evening, to_night, nf, sky_energy)

	_environment.ambient_light_energy = lerpf(lerpf(0.82, 0.44, to_evening), 0.16, to_night)

	var day_fog := Color(0.76, 0.84, 0.90, 1.0)
	var evening_fog := Color(0.55, 0.45, 0.40, 1.0)
	var night_fog := Color(0.05, 0.08, 0.15, 1.0)
	var fog_col: Color = day_fog.lerp(evening_fog, to_evening).lerp(night_fog, to_night)
	_environment.fog_light_color = fog_col
	_environment.volumetric_fog_albedo = fog_col


## Cache each successfully loaded panorama by path for subsequent preset changes.
func _get_hdri_texture(path: String) -> Texture2D:
	if _hdri_cache.has(path):
		return _hdri_cache[path] as Texture2D
	var tex: Texture2D = load(path) as Texture2D
	if tex != null:
		_hdri_cache[path] = tex
	return tex


## Build a gradient sky from the current lighting weights if a panorama cannot load.
func _apply_procedural_sky_fallback(to_evening: float, to_night: float, nf: float, sky_energy: float) -> void:
	if _procedural_sky == null:
		_procedural_sky = ProceduralSkyMaterial.new()
	if _environment.sky.sky_material != _procedural_sky:
		_environment.sky.sky_material = _procedural_sky

	var day_top := Color(0.24, 0.49, 0.78, 1.0)
	var dusk_top := Color(0.11, 0.16, 0.34, 1.0)
	var night_top := Color(0.03, 0.06, 0.14, 1.0)
	var top_col: Color = day_top.lerp(dusk_top, to_evening).lerp(night_top, to_night)

	var day_horizon := Color(0.69, 0.79, 0.88, 1.0)
	var dusk_horizon := Color(0.84, 0.48, 0.30, 1.0)
	var night_horizon := Color(0.09, 0.14, 0.24, 1.0)
	var horizon_col: Color = day_horizon.lerp(dusk_horizon, to_evening).lerp(night_horizon, to_night)

	_procedural_sky.sky_top_color = top_col
	_procedural_sky.sky_horizon_color = horizon_col
	_procedural_sky.ground_horizon_color = horizon_col.darkened(0.22)
	_procedural_sky.ground_bottom_color = Color(0.12, 0.11, 0.10, 1.0).lerp(Color(0.03, 0.04, 0.07, 1.0), nf)
	_procedural_sky.energy_multiplier = sky_energy


## Apply each broadcast to the shared lighting rig.
func _on_time_of_day_bus_time_changed(time_hours: float, night_factor: float) -> void:
	_apply_lighting_for_time(time_hours, night_factor)
