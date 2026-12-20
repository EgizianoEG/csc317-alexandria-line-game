class_name PropMeshFactory
extends RefCounted
## Builds low-poly, PBR-calibrated ArrayMesh assets for the Alexandria Line modular prop kit.
##
## All meshes follow local coordinate conventions verified against compiled placements:
## +Z is forward tangent, +Y is up, and -X faces the adjacent track/roadway for side-mounted
## poles and corridor streetlamps (while +X projects outward from building walls for awnings).

const PROP_DIR: String = "res://assets/models/world/props/"

const COLOR_STEEL_MAST := Color("#7D8287")
const COLOR_DARK_IRON := Color("#232528")
const COLOR_CONCRETE := Color("#9C978E")
const COLOR_LIMESTONE := Color("#B5A492")
const COLOR_HAZARD_YELLOW := Color("#E0AD2B")
const COLOR_SWITCH_RED := Color("#B83A2D")
const COLOR_COPPER_WIRE := Color("#4C5056")
const COLOR_PALM_BARK := Color("#7A5C43")
const COLOR_PALM_FROND := Color("#3E6833")
const COLOR_SODIUM_GLOW := Color("#F2A83B")
const COLOR_WHITE_UNIFORM := Color("#ECEAE4")
const COLOR_NAVY_TROUSERS := Color("#1D283A")
const COLOR_SKIN_WARM := Color("#C58C68")
const COLOR_AWNING_TERRACOTTA := Color("#A84232")
const COLOR_AWNING_CREAM := Color("#EDE3D2")
const COLOR_TANK_POLY := Color("#C9D2D8")
const COLOR_AC_BEIGE := Color("#CFC8BC")
const COLOR_TAXI_BLACK := Color("#1E2024")
const COLOR_TAXI_YELLOW := Color("#E2A41E")
const COLOR_SEDAN_CREAM := Color("#D8D4CA")
const COLOR_CAR_GLASS := Color("#25303A")
const COLOR_TIRE_RUBBER := Color("#1A1B1E")

var _material_cache: Dictionary = {}


## Builds and returns a dictionary mapping all 18 prop filenames (.res) to their ArrayMesh.
func build_all_props() -> Dictionary:
	return {
		"catenary_mast_center.res": build_catenary_mast_center(),
		"catenary_mast_side.res": build_catenary_mast_side(),
		"switch_lever_base.res": build_switch_lever_base(),
		"switch_lever_arm.res": build_switch_lever_arm(),
		"traffic_officer_kiosk.res": build_traffic_officer_kiosk(),
		"traffic_officer_figure.res": build_traffic_officer_figure(),
		"corniche_parapet_pier.res": build_corniche_parapet_pier(),
		"concrete_tetrapod.res": build_concrete_tetrapod(),
		"date_palm.res": build_date_palm(),
		"corniche_double_lantern.res": build_corniche_double_lantern(),
		"corridor_streetlamp.res": build_corridor_streetlamp(),
		"lamp_cone_volume.res": build_lamp_cone_volume(),
		"bollard.res": build_bollard(),
		"shopfront_awning.res": build_shopfront_awning(),
		"rooftop_water_tank.res": build_rooftop_water_tank(),
		"rooftop_ac_unit.res": build_rooftop_ac_unit(),
		"parked_car_taxi.res": build_parked_car_taxi(),
		"parked_car_sedan.res": build_parked_car_sedan(),
	}


## Builds the 8.8 m center median catenary mast with twin +/-X cantilever arms (5.70 m contact, 6.55 m messenger).
func build_catenary_mast_center() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_steel := _begin_surface()
	var st_base := _begin_surface()
	var st_ins := _begin_surface()

	# Concrete plinth and tapered tubular steel pole
	_add_tapered_cylinder(st_base, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.45, 0.0), 0.22, 0.19, 8)
	_add_tapered_cylinder(st_steel, Vector3(0.0, 0.45, 0.0), Vector3(0.0, 8.8, 0.0), 0.145, 0.085, 8)
	_add_tapered_cylinder(st_steel, Vector3(0.0, 8.8, 0.0), Vector3(0.0, 8.95, 0.0), 0.11, 0.02, 8)

	# Twin cantilever assemblies for +/-X tracks (double-track spacing ~4.02 m -> +/-2.01 m)
	for side_sign: float in [-1.0, 1.0]:
		var reach: float = side_sign * 2.04
		var wire_x: float = side_sign * 2.01
		_add_tube_segment(st_steel, Vector3(0.0, 7.65, 0.0), Vector3(reach, 6.55, 0.0), 0.028, 6)
		_add_tube_segment(st_steel, Vector3(0.0, 5.75, 0.0), Vector3(reach, 5.70, 0.0), 0.026, 6)
		_add_tube_segment(st_steel, Vector3(side_sign * 1.35, 6.90, 0.0), Vector3(wire_x, 5.72, 0.0), 0.018, 6)
		_add_box(st_ins, Vector3(side_sign * 0.35, 6.55, 0.0), Vector3(0.24, 0.09, 0.09))
		_add_box(st_ins, Vector3(side_sign * 0.35, 5.72, 0.0), Vector3(0.24, 0.09, 0.09))
		_add_box(st_ins, Vector3(wire_x, 6.55, 0.0), Vector3(0.08, 0.10, 0.12))
		_add_box(st_ins, Vector3(wire_x, 5.70, 0.0), Vector3(0.08, 0.08, 0.14))

	var merged := _begin_surface()
	merge_surface_into(merged, st_steel, COLOR_STEEL_MAST)
	merge_surface_into(merged, st_base, COLOR_CONCRETE)
	merge_surface_into(merged, st_ins, COLOR_DARK_IRON)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_metal_vc", 0.58, 0.35), "CatenaryMastCenter")
	return mesh


## Builds the 8.8 m single-cantilever side catenary mast with arm extending along -X toward the track.
func build_catenary_mast_side() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_steel := _begin_surface()
	var st_base := _begin_surface()
	var st_ins := _begin_surface()

	_add_tapered_cylinder(st_base, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.45, 0.0), 0.22, 0.19, 8)
	_add_tapered_cylinder(st_steel, Vector3(0.0, 0.45, 0.0), Vector3(0.0, 8.8, 0.0), 0.15, 0.085, 8)
	_add_tapered_cylinder(st_steel, Vector3(0.0, 8.8, 0.0), Vector3(0.0, 8.95, 0.0), 0.11, 0.02, 8)

	# Side mast placements orient -X toward nearest track (nominal 2.40 m clearance)
	_add_tube_segment(st_steel, Vector3(0.0, 7.75, 0.0), Vector3(-2.45, 6.55, 0.0), 0.030, 6)
	_add_tube_segment(st_steel, Vector3(0.0, 5.78, 0.0), Vector3(-2.45, 5.70, 0.0), 0.028, 6)
	_add_tube_segment(st_steel, Vector3(-1.60, 6.95, 0.0), Vector3(-2.40, 5.72, 0.0), 0.018, 6)
	_add_box(st_ins, Vector3(-0.40, 6.55, 0.0), Vector3(0.26, 0.09, 0.09))
	_add_box(st_ins, Vector3(-0.40, 5.74, 0.0), Vector3(0.26, 0.09, 0.09))
	_add_box(st_ins, Vector3(-2.40, 6.55, 0.0), Vector3(0.09, 0.10, 0.14))
	_add_box(st_ins, Vector3(-2.40, 5.70, 0.0), Vector3(0.09, 0.08, 0.16))

	var merged := _begin_surface()
	merge_surface_into(merged, st_steel, COLOR_STEEL_MAST)
	merge_surface_into(merged, st_base, COLOR_CONCRETE)
	merge_surface_into(merged, st_ins, COLOR_DARK_IRON)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_metal_vc", 0.58, 0.35), "CatenaryMastCenter")
	return mesh


## Builds the ground-throw manual track-switch base pedestal and quadrant housing.
func build_switch_lever_base() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_iron := _begin_surface()
	var st_hazard := _begin_surface()

	_add_box(st_hazard, Vector3(0.0, 0.04, 0.0), Vector3(0.58, 0.08, 0.42))
	_add_box(st_iron, Vector3(0.0, 0.21, 0.0), Vector3(0.36, 0.26, 0.28))
	_add_box(st_iron, Vector3(-0.18, 0.16, 0.0), Vector3(0.18, 0.10, 0.12))
	# Curved quadrant guide cheeks flanking pivot slot at y = 0.34
	_add_box(st_iron, Vector3(0.0, 0.36, 0.08), Vector3(0.42, 0.10, 0.04))
	_add_box(st_iron, Vector3(0.0, 0.36, -0.08), Vector3(0.42, 0.10, 0.04))

	var merged := _begin_surface()
	merge_surface_into(merged, st_iron, COLOR_DARK_IRON)
	merge_surface_into(merged, st_hazard, COLOR_HAZARD_YELLOW)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.68, 0.25), "SwitchLeverBase")
	return mesh


## Builds the weighted manual switch throw lever arm pivoted at local origin (0, 0, 0).
func build_switch_lever_arm() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_iron := _begin_surface()
	var st_paint := _begin_surface()
	var st_yellow := _begin_surface()

	# Pivot hub and primary throw shaft extending upward along +Y
	_add_tapered_cylinder(st_iron, Vector3(0.0, -0.04, -0.06), Vector3(0.0, 0.04, 0.06), 0.055, 0.055, 8)
	_add_tube_segment(st_iron, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.96, 0.0), 0.022, 6)
	# Weighted cast-iron ball near middle-lower throw + high-vis handle & aspect vane at tip
	_add_box(st_paint, Vector3(0.0, 0.44, 0.0), Vector3(0.14, 0.14, 0.12))
	_add_box(st_yellow, Vector3(0.0, 0.92, 0.0), Vector3(0.20, 0.14, 0.03))
	_add_tube_segment(st_iron, Vector3(0.0, 0.96, 0.0), Vector3(0.0, 1.08, 0.0), 0.028, 6)

	var merged := _begin_surface()
	merge_surface_into(merged, st_iron, COLOR_DARK_IRON)
	merge_surface_into(merged, st_paint, COLOR_SWITCH_RED)
	merge_surface_into(merged, st_yellow, COLOR_HAZARD_YELLOW)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.68, 0.25), "SwitchLeverArm")
	return mesh


## Builds the circular striped Alexandria traffic-officer podium base and shade umbrella.
func build_traffic_officer_kiosk() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_white := _begin_surface()
	var st_black := _begin_surface()
	var st_steel := _begin_surface()
	var st_canopy_blue := _begin_surface()

	# Circular tiered podium (0.28 m high) with alternating striped curb segments
	_add_tapered_cylinder(st_black, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.14, 0.0), 0.74, 0.70, 12)
	_add_tapered_cylinder(st_white, Vector3(0.0, 0.14, 0.0), Vector3(0.0, 0.28, 0.0), 0.68, 0.66, 12)
	# Pole offset slightly behind officer standing spot so officer stands cleanly at (0, 0.28, 0)
	_add_tapered_cylinder(st_steel, Vector3(-0.34, 0.28, 0.0), Vector3(-0.34, 2.55, 0.0), 0.032, 0.026, 8)
	_add_tapered_cylinder(st_canopy_blue, Vector3(0.0, 2.28, 0.0), Vector3(0.0, 2.62, 0.0), 1.18, 0.10, 8)
	_add_tapered_cylinder(st_white, Vector3(0.0, 2.22, 0.0), Vector3(0.0, 2.28, 0.0), 1.20, 1.18, 8)

	var merged := _begin_surface()
	merge_surface_into(merged, st_white, COLOR_WHITE_UNIFORM)
	merge_surface_into(merged, st_black, COLOR_DARK_IRON)
	merge_surface_into(merged, st_steel, COLOR_STEEL_MAST)
	merge_surface_into(merged, st_canopy_blue, Color("#1F3A6D"))
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.72, 0.05), "TrafficOfficerKiosk")
	return mesh


## Builds a uniformed Alexandria traffic police officer figure (feet at y = 0.0).
func build_traffic_officer_figure() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_navy := _begin_surface()
	var st_white := _begin_surface()
	var st_skin := _begin_surface()
	var st_leather := _begin_surface()

	# Boots and navy trousers
	_add_box(st_leather, Vector3(-0.11, 0.06, 0.02), Vector3(0.11, 0.12, 0.22))
	_add_box(st_leather, Vector3(0.11, 0.06, 0.02), Vector3(0.11, 0.12, 0.22))
	_add_tapered_cylinder(st_navy, Vector3(-0.11, 0.12, 0.0), Vector3(-0.10, 0.90, 0.0), 0.075, 0.095, 6)
	_add_tapered_cylinder(st_navy, Vector3(0.11, 0.12, 0.0), Vector3(0.10, 0.90, 0.0), 0.075, 0.095, 6)

	# White summer tunic torso, Sam Browne belt, and gesturing arms
	_add_box(st_white, Vector3(0.0, 1.18, 0.0), Vector3(0.42, 0.56, 0.24))
	_add_box(st_leather, Vector3(0.0, 0.96, 0.0), Vector3(0.44, 0.06, 0.26))
	_add_tube_segment(st_white, Vector3(0.22, 1.40, 0.0), Vector3(0.46, 1.66, 0.22), 0.055, 6)
	_add_tube_segment(st_white, Vector3(-0.22, 1.40, 0.0), Vector3(-0.48, 1.24, 0.14), 0.055, 6)
	_add_box(st_skin, Vector3(0.48, 1.70, 0.24), Vector3(0.08, 0.10, 0.08))
	_add_box(st_skin, Vector3(-0.51, 1.21, 0.16), Vector3(0.08, 0.08, 0.08))

	# Head and peaked white/navy traffic cap
	_add_tapered_cylinder(st_skin, Vector3(0.0, 1.46, 0.0), Vector3(0.0, 1.70, 0.0), 0.10, 0.11, 8)
	_add_tapered_cylinder(st_leather, Vector3(0.0, 1.68, 0.0), Vector3(0.0, 1.73, 0.0), 0.12, 0.12, 8)
	_add_box(st_leather, Vector3(0.0, 1.69, 0.10), Vector3(0.16, 0.025, 0.10))
	_add_tapered_cylinder(st_white, Vector3(0.0, 1.73, 0.0), Vector3(0.0, 1.81, 0.0), 0.12, 0.145, 8)

	var merged := _begin_surface()
	merge_surface_into(merged, st_navy, COLOR_NAVY_TROUSERS)
	merge_surface_into(merged, st_white, COLOR_WHITE_UNIFORM)
	merge_surface_into(merged, st_skin, COLOR_SKIN_WARM)
	merge_surface_into(merged, st_leather, COLOR_DARK_IRON)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.78, 0.02), "TrafficOfficerFigure")
	return mesh


## Builds the 0.60 m high carved limestone Corniche safety pier module.
func build_corniche_parapet_pier() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_stone := _begin_surface()

	# Base plinth + fluted pier body + beveled coping cap totaling 0.60 m height
	_add_box(st_stone, Vector3(0.0, 0.06, 0.0), Vector3(0.76, 0.12, 0.76))
	_add_box(st_stone, Vector3(0.0, 0.31, 0.0), Vector3(0.64, 0.38, 0.64))
	_add_box(st_stone, Vector3(0.0, 0.55, 0.0), Vector3(0.74, 0.10, 0.74))

	_commit_surface(mesh, st_stone, _get_limestone_material(), "CornicheLimestone")
	return mesh


## Builds an authentic 4-legged coastal concrete breakwater tetrapod (~2.4 m span).
func build_concrete_tetrapod() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_conc := _begin_surface()

	# Tripod of 3 lower legs + 1 upright leg meeting at hub y = 0.78 m
	var hub := Vector3(0.0, 0.78, 0.0)
	var leg_dirs: Array[Vector3] = [
		Vector3(0.0, 1.0, 0.0),
		Vector3(0.9428, -0.3333, 0.0).normalized(),
		Vector3(-0.4714, -0.3333, 0.8165).normalized(),
		Vector3(-0.4714, -0.3333, -0.8165).normalized(),
	]
	for dir: Vector3 in leg_dirs:
		var tip: Vector3 = hub + dir * 1.28
		_add_tapered_limb(st_conc, hub, tip, 0.42, 0.24, 6)

	_commit_surface(mesh, st_conc, _get_concrete_material(), "TetrapodConcrete")
	return mesh


## Builds a 12.5 m Mediterranean date palm with curved segmented trunk and arched frond crown.
func build_date_palm() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_bark := _begin_surface()
	var st_fronds := _begin_surface()

	# Gently curved segmented trunk (12.5 m tall)
	var segments: int = 12
	var total_h: float = 12.5
	var pts: Array[Vector3] = []
	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var curve_x: float = sin(t * PI * 0.75) * 0.65
		var curve_z: float = (1.0 - cos(t * PI * 0.5)) * 0.25
		pts.append(Vector3(curve_x, t * total_h, curve_z))

	for i: int in range(segments):
		var t0: float = float(i) / float(segments)
		var t1: float = float(i + 1) / float(segments)
		var r0: float = lerpf(0.36, 0.21, t0)
		var r1: float = lerpf(0.36, 0.21, t1)
		_add_tapered_cylinder(st_bark, pts[i], pts[i + 1], r0, r1, 7)

	# Crown hub + 14 radiating V-folded arched palm fronds across two vertical tiers
	var crown: Vector3 = pts[segments]
	_add_tapered_cylinder(st_bark, crown - Vector3(0.0, 0.35, 0.0), crown + Vector3(0.0, 0.25, 0.0), 0.28, 0.16, 7)
	var frond_count: int = 14
	for f: int in range(frond_count):
		var yaw: float = float(f) * (TAU / float(frond_count)) + (0.2 if f % 2 == 1 else 0.0)
		var elev: float = 0.52 if f % 2 == 0 else 0.18
		var length: float = 3.55 if f % 2 == 0 else 3.85
		_add_palm_frond(st_fronds, crown, yaw, elev, length)

	var merged := _begin_surface()
	merge_surface_into(merged, st_bark, COLOR_PALM_BARK)
	merge_surface_into(merged, st_fronds, COLOR_PALM_FROND)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_foliage_vc", 0.80, 0.0), "DatePalm")
	return mesh


## Builds the 7.5 m vintage fluted dark-iron double-arm Corniche street lantern.
func build_corniche_double_lantern() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_iron := _begin_surface()
	var st_glow := _begin_surface()

	# Stepped cast-iron plinth + tapered fluted shaft
	_add_tapered_cylinder(st_iron, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.55, 0.0), 0.28, 0.22, 8)
	_add_tapered_cylinder(st_iron, Vector3(0.0, 0.55, 0.0), Vector3(0.0, 1.15, 0.0), 0.20, 0.14, 8)
	_add_tapered_cylinder(st_iron, Vector3(0.0, 1.15, 0.0), Vector3(0.0, 6.70, 0.0), 0.11, 0.065, 8)
	_add_tapered_cylinder(st_iron, Vector3(0.0, 6.70, 0.0), Vector3(0.0, 7.50, 0.0), 0.09, 0.025, 8)

	# Twin curved swan-neck brackets along +/-X with suspended bell luminaires
	for s: float in [-1.0, 1.0]:
		var p0 := Vector3(0.0, 6.45, 0.0)
		var p1 := Vector3(s * 0.45, 7.18, 0.0)
		var p2 := Vector3(s * 0.92, 7.36, 0.0)
		var p3 := Vector3(s * 1.14, 6.95, 0.0)
		_add_tube_segment(st_iron, p0, p1, 0.028, 6)
		_add_tube_segment(st_iron, p1, p2, 0.024, 6)
		_add_tube_segment(st_iron, p2, p3, 0.022, 6)
		_add_tapered_cylinder(st_iron, p3 + Vector3(0.0, -0.04, 0.0), p3 + Vector3(0.0, 0.06, 0.0), 0.18, 0.06, 8)
		_add_tapered_cylinder(st_glow, p3 + Vector3(0.0, -0.34, 0.0), p3 + Vector3(0.0, -0.04, 0.0), 0.10, 0.16, 8)

	_commit_surface(mesh, st_iron, _get_dark_iron_material(), "WroughtIron")
	_commit_surface(mesh, st_glow, _get_sodium_emissive_material(), "LanternGlobes")
	return mesh


## Builds the 8.5 m single-arm corridor streetlamp with outreach arm pointing along -X.
func build_corridor_streetlamp() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_steel := _begin_surface()
	var st_glow := _begin_surface()

	_add_tapered_cylinder(st_steel, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.65, 0.0), 0.16, 0.13, 8)
	_add_tapered_cylinder(st_steel, Vector3(0.0, 0.65, 0.0), Vector3(0.0, 7.95, 0.0), 0.11, 0.06, 8)
	_add_tube_segment(st_steel, Vector3(0.0, 7.80, 0.0), Vector3(-0.95, 8.38, 0.0), 0.042, 6)
	_add_tube_segment(st_steel, Vector3(-0.95, 8.38, 0.0), Vector3(-1.85, 8.50, 0.0), 0.036, 6)
	_add_box(st_steel, Vector3(-2.05, 8.48, 0.0), Vector3(0.56, 0.12, 0.26))
	_add_box(st_glow, Vector3(-2.05, 8.40, 0.0), Vector3(0.42, 0.05, 0.18))

	_commit_surface(mesh, st_steel, _get_steel_material(), "StreetlampPole")
	_commit_surface(mesh, st_glow, _get_sodium_emissive_material(), "LuminaireLens")
	return mesh


## Builds the inverted translucent volumetric lamp cone (7.0 m tall, 3.2 m bottom radius).
func build_lamp_cone_volume() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := _begin_surface()

	var height: float = 7.0
	var r_bottom: float = 3.2
	var r_top: float = 0.16
	var sides: int = 12
	for i: int in range(sides):
		var a0: float = float(i) * (TAU / float(sides))
		var a1: float = float(i + 1) * (TAU / float(sides))
		var u0: float = float(i) / float(sides)
		var u1: float = float(i + 1) / float(sides)
		var p0 := Vector3(cos(a0) * r_bottom, 0.0, sin(a0) * r_bottom)
		var p1 := Vector3(cos(a1) * r_bottom, 0.0, sin(a1) * r_bottom)
		var p2 := Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
		var p3 := Vector3(cos(a0) * r_top, height, sin(a0) * r_top)
		_add_quad_uv(st, p0, p1, p2, p3, Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u1, 0.0), Vector2(u0, 0.0))

	_commit_surface(mesh, st, _get_lamp_cone_material(), "LampConeVolume")
	return mesh


## Builds a 1.0 m waist-high dark wrought-iron bollard post with hazard yellow collar.
func build_bollard() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_iron := _begin_surface()
	var st_yellow := _begin_surface()

	_add_tapered_cylinder(st_iron, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.05, 0.0), 0.11, 0.10, 8)
	_add_tapered_cylinder(st_iron, Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.78, 0.0), 0.058, 0.052, 8)
	_add_tapered_cylinder(st_yellow, Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.88, 0.0), 0.054, 0.054, 8)
	_add_tapered_cylinder(st_iron, Vector3(0.0, 0.88, 0.0), Vector3(0.0, 1.00, 0.0), 0.056, 0.022, 8)
	# Short rail connection lugs along +/-Z
	_add_box(st_iron, Vector3(0.0, 0.72, 0.0), Vector3(0.04, 0.04, 0.28))

	var merged := _begin_surface()
	merge_surface_into(merged, st_iron, COLOR_DARK_IRON)
	merge_surface_into(merged, st_yellow, COLOR_HAZARD_YELLOW)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.68, 0.25), "Bollard")
	return mesh


## Builds an angled ribbed shopfront awning (3.8 m wide along Z, projecting 1.4 m along +X).
func build_shopfront_awning() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_fabric := _begin_surface()
	var st_trim := _begin_surface()
	var st_iron := _begin_surface()

	var half_w: float = 1.90
	var proj_x: float = 1.40
	var drop_y: float = -0.58
	# Sloped canopy top & underside
	var tl := Vector3(0.0, 0.0, -half_w)
	var tr := Vector3(0.0, 0.0, half_w)
	var br := Vector3(proj_x, drop_y, half_w)
	var bl := Vector3(proj_x, drop_y, -half_w)
	_add_quad(st_fabric, tl, tr, br, bl)
	_add_quad(st_fabric, bl, br, tr, tl)
	# Front valance skirt & end gusset triangles
	_add_quad(st_trim, bl + Vector3(0.0, -0.22, 0.0), br + Vector3(0.0, -0.22, 0.0), br, bl)
	_add_quad(st_trim, br + Vector3(0.0, -0.22, 0.0), bl + Vector3(0.0, -0.22, 0.0), bl, br)
	_add_triangle(st_fabric, Vector3(0.0, 0.0, -half_w), Vector3(proj_x, drop_y, -half_w), Vector3(0.0, drop_y, -half_w))
	_add_triangle(st_fabric, Vector3(0.0, 0.0, half_w), Vector3(0.0, drop_y, half_w), Vector3(proj_x, drop_y, half_w))
	# Support brackets
	_add_tube_segment(st_iron, Vector3(0.0, drop_y - 0.10, -half_w + 0.12), Vector3(proj_x - 0.15, drop_y, -half_w + 0.12), 0.020, 4)
	_add_tube_segment(st_iron, Vector3(0.0, drop_y - 0.10, half_w - 0.12), Vector3(proj_x - 0.15, drop_y, half_w - 0.12), 0.020, 4)

	var merged := _begin_surface()
	merge_surface_into(merged, st_fabric, COLOR_AWNING_TERRACOTTA)
	merge_surface_into(merged, st_trim, COLOR_AWNING_CREAM)
	merge_surface_into(merged, st_iron, COLOR_DARK_IRON)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.85, 0.0), "ShopfrontAwning")
	return mesh


## Builds a classic Alexandrian rooftop cylindrical water tank on a steel cradle frame.
func build_rooftop_water_tank() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_tank := _begin_surface()
	var st_frame := _begin_surface()

	# 4-legged steel angle frame (0.0 to 0.60 m)
	for sx: float in [-0.42, 0.42]:
		for sz: float in [-0.42, 0.42]:
			_add_box(st_frame, Vector3(sx, 0.30, sz), Vector3(0.06, 0.60, 0.06))
	_add_box(st_frame, Vector3(0.0, 0.58, 0.0), Vector3(0.96, 0.06, 0.96))

	# Ribbed cylindrical tank + domed hatch (0.60 to 2.05 m)
	_add_tapered_cylinder(st_tank, Vector3(0.0, 0.60, 0.0), Vector3(0.0, 1.88, 0.0), 0.58, 0.58, 12)
	_add_tapered_cylinder(st_tank, Vector3(0.0, 1.88, 0.0), Vector3(0.0, 2.04, 0.0), 0.58, 0.24, 12)
	_add_tapered_cylinder(st_frame, Vector3(0.0, 1.05, 0.0), Vector3(0.0, 1.11, 0.0), 0.60, 0.60, 12)
	_add_tapered_cylinder(st_frame, Vector3(0.0, 1.48, 0.0), Vector3(0.0, 1.54, 0.0), 0.60, 0.60, 12)

	var merged := _begin_surface()
	merge_surface_into(merged, st_tank, COLOR_TANK_POLY)
	merge_surface_into(merged, st_frame, COLOR_DARK_IRON)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.55, 0.10), "RooftopWaterTank")
	return mesh


## Builds a rooftop/balcony outdoor AC condenser box with recessed fan grille.
func build_rooftop_ac_unit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_body := _begin_surface()
	var st_grille := _begin_surface()

	_add_box(st_grille, Vector3(0.0, 0.04, -0.26), Vector3(0.08, 0.08, 0.28))
	_add_box(st_grille, Vector3(0.0, 0.04, 0.26), Vector3(0.08, 0.08, 0.28))
	_add_box(st_body, Vector3(0.0, 0.39, 0.0), Vector3(0.34, 0.62, 0.88))
	# Fan housing disc on +X face
	_add_tapered_cylinder(st_grille, Vector3(0.16, 0.39, 0.14), Vector3(0.19, 0.39, 0.14), 0.22, 0.22, 10)
	_add_box(st_grille, Vector3(0.175, 0.39, -0.26), Vector3(0.02, 0.42, 0.18))

	var merged := _begin_surface()
	merge_surface_into(merged, st_body, COLOR_AC_BEIGE)
	merge_surface_into(merged, st_grille, COLOR_DARK_IRON)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_matte_vc", 0.65, 0.15), "RooftopACUnit")
	return mesh


## Builds a low-poly 4.30 m x 1.75 m x 1.45 m Alexandria black-and-yellow taxi sedan.
func build_parked_car_taxi() -> ArrayMesh:
	return _build_sedan_mesh(true)


## Builds a low-poly 4.30 m x 1.75 m x 1.45 m neutral street sedan.
func build_parked_car_sedan() -> ArrayMesh:
	return _build_sedan_mesh(false)


func _build_sedan_mesh(is_taxi: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_lower := _begin_surface()
	var st_upper := _begin_surface()
	var st_glass := _begin_surface()
	var st_wheel := _begin_surface()
	var st_lights := _begin_surface()

	# Lower body shell (4.30 m along Z, 1.75 m along X)
	_add_box(st_lower, Vector3(0.0, 0.48, 0.0), Vector3(1.75, 0.56, 4.30))
	# Upper cabin (yellow for Alexandria taxi, body-matched for sedan)
	_add_box(st_upper, Vector3(0.0, 1.08, -0.10), Vector3(1.48, 0.68, 2.25))
	# Glass bands (windshield, rear window, side glazing)
	_add_box(st_glass, Vector3(0.0, 1.06, -0.10), Vector3(1.51, 0.48, 2.30))
	# Bumpers
	_add_box(st_wheel, Vector3(0.0, 0.28, 2.16), Vector3(1.72, 0.14, 0.10))
	_add_box(st_wheel, Vector3(0.0, 0.28, -2.16), Vector3(1.72, 0.14, 0.10))
	# 4 wheels
	for sx: float in [-0.78, 0.78]:
		for sz: float in [-1.32, 1.32]:
			_add_tapered_cylinder(
				st_wheel,
				Vector3(sx - 0.11, 0.30, sz),
				Vector3(sx + 0.11, 0.30, sz),
				0.30,
				0.30,
				10
			)
	# Headlight lenses (+Z front) and roof taxi sign
	_add_box(st_lights, Vector3(-0.62, 0.52, 2.16), Vector3(0.28, 0.14, 0.04))
	_add_box(st_lights, Vector3(0.62, 0.52, 2.16), Vector3(0.28, 0.14, 0.04))
	if is_taxi:
		_add_box(st_upper, Vector3(0.0, 0.78, 0.0), Vector3(1.77, 0.10, 4.32))
		_add_box(st_lights, Vector3(0.0, 1.48, 0.15), Vector3(0.46, 0.14, 0.18))

	var merged := _begin_surface()
	if is_taxi:
		merge_surface_into(merged, st_lower, COLOR_TAXI_BLACK)
		merge_surface_into(merged, st_upper, COLOR_TAXI_YELLOW)
	else:
		merge_surface_into(merged, st_lower, COLOR_SEDAN_CREAM)
		merge_surface_into(merged, st_upper, COLOR_SEDAN_CREAM)
	merge_surface_into(merged, st_glass, COLOR_CAR_GLASS)
	merge_surface_into(merged, st_wheel, COLOR_TIRE_RUBBER)
	merge_surface_into(merged, st_lights, COLOR_SODIUM_GLOW)
	_commit_surface(mesh, merged, get_vertex_color_material("prop_car_vc", 0.42, 0.25), "VehicleBody")
	return mesh


## Creates and begins a triangle SurfaceTool.
static func begin_surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Copies all triangle vertices from `src` SurfaceTool into `dst` with a uniform vertex `tint`.
static func merge_surface_into(dst: SurfaceTool, src: SurfaceTool, tint: Color) -> void:
	var arrays: Array = src.commit_to_arrays()
	if arrays.is_empty():
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if indices.is_empty():
		for i: int in range(verts.size()):
			if i < norms.size():
				dst.set_normal(norms[i])
			if i < uvs.size():
				dst.set_uv(uvs[i])
			dst.set_color(tint)
			dst.add_vertex(verts[i])
	else:
		for idx: int in indices:
			if idx < norms.size():
				dst.set_normal(norms[idx])
			if idx < uvs.size():
				dst.set_uv(uvs[idx])
			dst.set_color(tint)
			dst.add_vertex(verts[idx])


## Returns a shared vertex-colored StandardMaterial3D for consolidated prop and landmark meshes.
func get_vertex_color_material(key: String, roughness: float, metallic: float) -> StandardMaterial3D:
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.roughness = roughness
	mat.metallic = metallic
	_material_cache[key] = mat
	return mat


## Commits a SurfaceTool into an ArrayMesh with a material and surface name.
static func commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material, surf_name: String) -> void:
	st.set_material(mat)
	st.commit(mesh)
	var idx: int = mesh.get_surface_count() - 1
	if idx >= 0:
		mesh.surface_set_name(idx, surf_name)


## Appends a clockwise-wound front-facing triangle with outward normal.
static func add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	if normal.length_squared() < 0.00001:
		return
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_uv(Vector2(0.5, 1.0))
	st.add_vertex(c)


## Appends a clockwise-wound quad with default [0,1] UVs.
static func add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	add_quad_uv(st, p0, p1, p2, p3, Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0))


## Appends a clockwise-wound quad with explicit UV coordinates.
static func add_quad_uv(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2
) -> void:
	# Godot 4 front faces use clockwise winding so (p2 - p0) x (p1 - p0) points outward.
	var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
	if normal.length_squared() < 0.00001:
		return
	st.set_normal(normal)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(normal)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_normal(normal)
	st.set_uv(uv2)
	st.add_vertex(p2)

	st.set_normal(normal)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(normal)
	st.set_uv(uv2)
	st.add_vertex(p2)
	st.set_normal(normal)
	st.set_uv(uv3)
	st.add_vertex(p3)


## Appends an axis-aligned box centered at center with extents size.
static func add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	add_oriented_box(st, center, size, 0.0)


## Appends a Y-rotated box centered at center with extents size and yaw in radians.
static func add_oriented_box(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var p000 := center + basis * Vector3(-hx, -hy, -hz)
	var p100 := center + basis * Vector3(hx, -hy, -hz)
	var p110 := center + basis * Vector3(hx, hy, -hz)
	var p010 := center + basis * Vector3(-hx, hy, -hz)
	var p001 := center + basis * Vector3(-hx, -hy, hz)
	var p101 := center + basis * Vector3(hx, -hy, hz)
	var p111 := center + basis * Vector3(hx, hy, hz)
	var p011 := center + basis * Vector3(-hx, hy, hz)

	add_quad(st, p001, p011, p111, p101)
	add_quad(st, p100, p110, p010, p000)
	add_quad(st, p101, p111, p110, p100)
	add_quad(st, p000, p010, p011, p001)
	add_quad(st, p011, p010, p110, p111)
	add_quad(st, p000, p001, p101, p100)


## Appends a capped tapered cylinder between p0 (radius r0) and p1 (radius r1).
static func add_tapered_cylinder(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	r0: float,
	r1: float,
	sides: int
) -> void:
	var axis: Vector3 = p1 - p0
	if axis.length_squared() < 0.00001:
		return
	var up: Vector3 = axis.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var tangent: Vector3 = up.cross(ref).normalized()
	var bitangent: Vector3 = up.cross(tangent).normalized()

	for i: int in range(sides):
		var a0: float = float(i) * (TAU / float(sides))
		var a1: float = float(i + 1) * (TAU / float(sides))
		var d0: Vector3 = tangent * cos(a0) + bitangent * sin(a0)
		var d1: Vector3 = tangent * cos(a1) + bitangent * sin(a1)
		var b0: Vector3 = p0 + d0 * r0
		var b1: Vector3 = p0 + d1 * r0
		var t1: Vector3 = p1 + d1 * r1
		var t0: Vector3 = p1 + d0 * r1
		add_quad(st, b0, b1, t1, t0)
		add_triangle(st, p1, t1, t0)
		add_triangle(st, p0, b0, b1)


func _begin_surface() -> SurfaceTool:
	return begin_surface()


func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material, surf_name: String) -> void:
	commit_surface(mesh, st, mat, surf_name)


func _add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	add_triangle(st, a, b, c)


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	add_quad(st, p0, p1, p2, p3)


func _add_quad_uv(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2
) -> void:
	add_quad_uv(st, p0, p1, p2, p3, uv0, uv1, uv2, uv3)


func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	add_box(st, center, size)


func _add_tapered_cylinder(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	r0: float,
	r1: float,
	sides: int
) -> void:
	add_tapered_cylinder(st, p0, p1, r0, r1, sides)


func _add_tube_segment(st: SurfaceTool, p0: Vector3, p1: Vector3, radius: float, sides: int) -> void:
	_add_tapered_cylinder(st, p0, p1, radius, radius, sides)


func _add_tapered_limb(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, sides: int) -> void:
	_add_tapered_cylinder(st, p0, p1, r0, r1, sides)


func _add_palm_frond(st: SurfaceTool, origin: Vector3, yaw: float, elev: float, length: float) -> void:
	var fwd := Vector3(cos(yaw), 0.0, sin(yaw))
	var side := Vector3(-sin(yaw), 0.0, cos(yaw))
	var segs: int = 5
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var p0: Vector3 = origin + fwd * (t0 * length) + Vector3.UP * (sin(t0 * PI * 0.72) * length * (0.28 + elev * 0.45) - t0 * t0 * 1.15)
		var p1: Vector3 = origin + fwd * (t1 * length) + Vector3.UP * (sin(t1 * PI * 0.72) * length * (0.28 + elev * 0.45) - t1 * t1 * 1.15)
		var w0: float = sin(clampf(t0 * 0.9 + 0.1, 0.05, 1.0) * PI) * 0.56
		var w1: float = sin(clampf(t1 * 0.9 + 0.1, 0.05, 1.0) * PI) * 0.56
		var droop0: Vector3 = Vector3.DOWN * (0.14 * w0)
		var droop1: Vector3 = Vector3.DOWN * (0.14 * w1)
		# V-folded double-sided leaflet blades
		var l0: Vector3 = p0 - side * w0 + droop0
		var l1: Vector3 = p1 - side * w1 + droop1
		var r0: Vector3 = p0 + side * w0 + droop0
		var r1: Vector3 = p1 + side * w1 + droop1
		_add_quad(st, l0, p0, p1, l1)
		_add_quad(st, l1, p1, p0, l0)
		_add_quad(st, p0, r0, r1, p1)
		_add_quad(st, p1, r1, r0, p0)


func _load_optional_texture(candidates: PackedStringArray) -> Texture2D:
	for path: String in candidates:
		if ResourceLoader.exists(path):
			var res: Resource = load(path)
			if res is Texture2D:
				return res as Texture2D
	return null


func _get_solid_material(key: String, color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_material_cache[key] = mat
	return mat


func _get_steel_material() -> StandardMaterial3D:
	if _material_cache.has("steel_mast"):
		return _material_cache["steel_mast"] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR_STEEL_MAST
	mat.roughness = 0.52
	mat.metallic = 0.65
	var tex: Texture2D = _load_optional_texture(PackedStringArray([
		"res://assets/textures/world/steel_albedo.png",
		"res://assets/textures/world/metal_steel_albedo.png",
	]))
	if tex != null:
		mat.albedo_texture = tex
	_material_cache["steel_mast"] = mat
	return mat


func _get_dark_iron_material() -> StandardMaterial3D:
	return _get_solid_material("dark_iron", COLOR_DARK_IRON, 0.55, 0.55)


func _get_concrete_material() -> StandardMaterial3D:
	if _material_cache.has("concrete"):
		return _material_cache["concrete"] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR_CONCRETE
	mat.roughness = 0.90
	mat.metallic = 0.0
	var tex: Texture2D = _load_optional_texture(PackedStringArray([
		"res://assets/textures/world/concrete_albedo.png",
		"res://assets/textures/world/platform_concrete_albedo.png",
		"res://assets/textures/world/corniche_stone_albedo.png",
	]))
	if tex != null:
		mat.albedo_texture = tex
		mat.albedo_color = COLOR_CONCRETE.lightened(0.15)
	_apply_optional_pbr_maps(mat, "corniche_stone")
	_material_cache["concrete"] = mat
	return mat


func _get_limestone_material() -> StandardMaterial3D:
	if _material_cache.has("limestone"):
		return _material_cache["limestone"] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR_LIMESTONE
	mat.roughness = 0.85
	mat.metallic = 0.0
	var tex: Texture2D = _load_optional_texture(PackedStringArray([
		"res://assets/textures/world/corniche_stone_albedo.png",
		"res://assets/textures/world/corniche_limestone_albedo.png",
		"res://assets/textures/world/limestone_albedo.png",
	]))
	if tex != null:
		mat.albedo_texture = tex
		mat.albedo_color = Color.WHITE
	_apply_optional_pbr_maps(mat, "corniche_stone")
	_material_cache["limestone"] = mat
	return mat


func _apply_optional_pbr_maps(mat: StandardMaterial3D, base_name: String) -> void:
	var n_path: String = "res://assets/textures/world/%s_normal.png" % base_name
	if ResourceLoader.exists(n_path):
		var n_res: Resource = load(n_path)
		if n_res is Texture2D:
			mat.normal_enabled = true
			mat.normal_texture = n_res as Texture2D
	var orm_path: String = "res://assets/textures/world/%s_orm.png" % base_name
	if ResourceLoader.exists(orm_path):
		var orm_res: Resource = load(orm_path)
		if orm_res is Texture2D:
			var orm_tex: Texture2D = orm_res as Texture2D
			mat.ao_enabled = true
			mat.ao_texture = orm_tex
			mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			mat.roughness_texture = orm_tex
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			mat.metallic_texture = orm_tex
			mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE


func _get_hazard_yellow_material() -> StandardMaterial3D:
	return _get_solid_material("hazard_yellow", COLOR_HAZARD_YELLOW, 0.58, 0.05)


func _get_palm_bark_material() -> StandardMaterial3D:
	return _get_solid_material("palm_bark", COLOR_PALM_BARK, 0.92, 0.0)


func _get_palm_frond_material() -> StandardMaterial3D:
	var mat := _get_solid_material("palm_frond", COLOR_PALM_FROND, 0.72, 0.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _get_sodium_emissive_material() -> StandardMaterial3D:
	if _material_cache.has("sodium_glow"):
		return _material_cache["sodium_glow"] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR_SODIUM_GLOW
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission = COLOR_SODIUM_GLOW
	mat.emission_energy_multiplier = 2.2
	_material_cache["sodium_glow"] = mat
	return mat


func _get_lamp_cone_material() -> Material:
	if _material_cache.has("lamp_cone"):
		return _material_cache["lamp_cone"] as Material
	var shader_path: String = "res://shaders/lamp_cone_add.gdshader"
	if ResourceLoader.exists(shader_path):
		var sh: Resource = load(shader_path)
		if sh is Shader:
			var sm := ShaderMaterial.new()
			sm.shader = sh as Shader
			_material_cache["lamp_cone"] = sm
			return sm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(COLOR_SODIUM_GLOW.r, COLOR_SODIUM_GLOW.g, COLOR_SODIUM_GLOW.b, 0.14)
	_material_cache["lamp_cone"] = mat
	return mat
