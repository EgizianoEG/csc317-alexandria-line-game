class_name EnvironmentRig
extends Node3D
## Owns the single DirectionalLight3D and WorldEnvironment for fixed daylight rendering.

const HDRI_DAY_PATH: String = "res://assets/hdris/alexandria_day.exr"
const DAY_HOURS: float = 15.5

## Daytime key sunlight color (warm Mediterranean afternoon).
@export var day_sun_color: Color = Color(1.0, 0.95, 0.86, 1.0)

var _sun_light: DirectionalLight3D = null
var _world_environment: WorldEnvironment = null
var _environment: Environment = null
var _panorama_sky: PanoramaSkyMaterial = null
var _procedural_sky: ProceduralSkyMaterial = null


## Initialize one fixed-daylight rig for the corridor.
func _ready() -> void:
	# Keep the standalone Raml editor sun out of the assembled world.
	var preview := get_node_or_null("../CorridorStreamer/Seg00RamlTerminus/RamlPrecinct/DirectionalLight3D")
	if preview is DirectionalLight3D:
		preview.queue_free()
	_ensure_nodes()
	_configure_static_rendering_constraints()
	_apply_daylight()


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
		_environment.sky = Sky.new()

	if _environment.sky.sky_material is PanoramaSkyMaterial:
		_panorama_sky = _environment.sky.sky_material as PanoramaSkyMaterial
	elif _environment.sky.sky_material is ProceduralSkyMaterial:
		_procedural_sky = _environment.sky.sky_material as ProceduralSkyMaterial


## Set the shadow range, sky lighting and rendering options.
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
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.35
	_environment.glow_hdr_threshold = 1.15
	_environment.volumetric_fog_enabled = false
	_environment.adjustment_enabled = true
	_environment.adjustment_saturation = 1.05
	_environment.sdfgi_enabled = false
	_environment.ssr_enabled = false
	_environment.ssil_enabled = false


## Apply fixed Mediterranean afternoon sunlight, sky, ambient fill and fog.
func _apply_daylight() -> void:
	if _sun_light == null or _environment == null or _environment.sky == null:
		return

	var solar_angle: float = ((DAY_HOURS - 6.0) / 14.0) * PI
	var sun_dir: Vector3 = Vector3(cos(solar_angle), sin(solar_angle) * 0.85, sin(solar_angle) * 0.45).normalized()
	_sun_light.look_at_from_position(sun_dir * 40.0, Vector3.ZERO, Vector3.UP)
	_sun_light.light_color = day_sun_color
	_sun_light.light_energy = 0.94

	if ResourceLoader.exists(HDRI_DAY_PATH):
		var hdri_tex: Texture2D = load(HDRI_DAY_PATH) as Texture2D
		if hdri_tex != null:
			if _panorama_sky == null:
				_panorama_sky = PanoramaSkyMaterial.new()
			_panorama_sky.panorama = hdri_tex
			_panorama_sky.energy_multiplier = 1.0
			if _environment.sky.sky_material != _panorama_sky:
				_environment.sky.sky_material = _panorama_sky
		else:
			_apply_procedural_sky_fallback()
	else:
		_apply_procedural_sky_fallback()

	_environment.ambient_light_energy = 0.82
	_environment.fog_light_color = Color(0.76, 0.84, 0.90, 1.0)


## Build a daytime gradient sky if the panorama cannot load.
func _apply_procedural_sky_fallback() -> void:
	if _procedural_sky == null:
		_procedural_sky = ProceduralSkyMaterial.new()
	if _environment.sky.sky_material != _procedural_sky:
		_environment.sky.sky_material = _procedural_sky

	_procedural_sky.sky_top_color = Color(0.24, 0.49, 0.78, 1.0)
	_procedural_sky.sky_horizon_color = Color(0.69, 0.79, 0.88, 1.0)
	_procedural_sky.ground_horizon_color = Color(0.69, 0.79, 0.88, 1.0).darkened(0.22)
	_procedural_sky.ground_bottom_color = Color(0.12, 0.11, 0.10, 1.0)
	_procedural_sky.energy_multiplier = 1.0
