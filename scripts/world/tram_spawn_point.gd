class_name TramSpawnPoint
extends Marker3D
## Designates a track-bound spawn origin for player or AI tram consists.

## Unique identifier for this spawn point (e.g., `"raml_bay_1"`).
@export var spawn_id: String = ""
## Route identifier served from this spawn point (e.g., `"raml_san_stefano"`).
@export var route_id: String = ""
## Track `Path3D` edge identifier on which the consist spawns.
@export var edge_id: String = ""
## Initial baked curve offset in meters along `edge_id`.
@export var start_offset_m: float = 0.0
## Travel direction along the curve (`1` = forward along curve, `-1` = reverse).
@export var direction: int = 1
## Rolling-stock service family (`"RAML"` or `"MADINA"`).
@export var line_type: String = "RAML"


func _ready() -> void:
	add_to_group("tram_spawn_points")
