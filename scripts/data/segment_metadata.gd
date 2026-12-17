class_name SegmentMetadata
extends Resource
## Metadata resource describing one streamable corridor segment and its longitudinal extent.

## Unique segment identifier (e.g., `"seg_00_raml_terminus"`).
@export var segment_id: String = ""
## Zero-based corridor ordering index from west (Raml) to east.
@export var order_index: int = 0
## Minimum longitudinal spine coordinate `s` in meters.
@export var s_min_m: float = 0.0
## Maximum longitudinal spine coordinate `s` in meters.
@export var s_max_m: float = 0.0
## Architectural district profile identifier from `tram_standards.json`.
@export var district: String = ""
