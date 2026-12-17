class_name TramSpec
extends Resource
## Static specification resource describing a tram rolling-stock consist and its dynamic parameters.

## Unique identifier for the rolling-stock model (matches `.tres` filename).
@export var model_id: String = ""
## Human-readable model name shown in UI and debug inspectors.
@export var display_name: String = ""
## Resource path to the tram `.tscn` scene prefab.
@export var scene_path: String = ""
## Service line family (`"RAML"` or `"MADINA"`).
@export var line_type: String = "RAML"
## Ordered carbody lengths in meters from lead car to tail car.
@export var car_lengths_m: PackedFloat32Array = PackedFloat32Array()
## Bogie pivot center-to-center spacing in meters for each carbody.
@export var bogie_spacings_m: PackedFloat32Array = PackedFloat32Array()
## Nominal carbody exterior width in meters.
@export var carbody_width_m: float = 2.5
## Maximum carbody roof height above top-of-rail in meters.
@export var carbody_height_m: float = 3.45
## Nominal pantograph contact shoe height above top-of-rail in meters.
@export var pantograph_height_m: float = 5.7
## Longitudinal door center offsets in meters relative to carbody center.
@export var door_offsets_m: PackedFloat32Array = PackedFloat32Array()
## Maximum operating speed in meters per second.
@export var max_speed_mps: float = 16.6
## Nominal traction acceleration rate in meters per second squared.
@export var accel_mps2: float = 1.1
## Nominal service braking deceleration rate in meters per second squared.
@export var brake_mps2: float = 1.4


## Returns the total consist length in meters summed across all carbodies.
func get_total_length_m() -> float:
	var total_length: float = 0.0
	for car_len: float in car_lengths_m:
		total_length += car_len
	return total_length
