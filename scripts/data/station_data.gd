class_name StationData
extends Resource
## Metadata resource describing a tram station stop along the Alexandria corridor.

## Unique station identifier matching `route_manifest.json` and `StationZone.station_id`.
@export var station_id: String = ""
## English station display name.
@export var name_en: String = ""
## Arabic station display name.
@export var name_ar: String = ""
## Owning corridor segment identifier (e.g., `"seg_00_raml_terminus"`).
@export var segment_id: String = ""
## Nominal boarding platform length in meters.
@export var platform_length_m: float = 48.0
## Zero-based stop sequence index along the corridor route.
@export var stop_index: int = 0
