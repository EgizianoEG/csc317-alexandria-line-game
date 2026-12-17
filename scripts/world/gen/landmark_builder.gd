extends SceneTree
## Builds and saves all modular prop .res meshes and packs all 6 hero landmark .tscn scenes.
##
## Run headlessly at Sync Gate 2:
##   godot --headless --path . --script res://scripts/world/gen/landmark_builder.gd

const PropMeshFactoryScript := preload("res://scripts/world/gen/prop_mesh_factory.gd")

const PROP_OUTPUT_DIR: String = "res://assets/models/world/props/"
const PROP_GLB_DIR: String = "res://assets/models/world/props_glb/"
const HERO_GLB_DIR: String = "res://assets/models/world/hero_glb/"
const LANDMARK_MODEL_DIR: String = "res://assets/models/world/landmarks/"
const LANDMARK_SCENE_DIR: String = "res://scenes/world/landmarks/"

## Layer 1 (WorldStatic = 1) + Layer 5 (CameraBlocker = 16) = 17.
const LANDMARK_COLLISION_LAYER: int = 17

const COL_CREAM := Color("#EDE3D2")
const COL_OCHRE := Color("#C59B6D")
const COL_SANDSTONE := Color("#C6A488")
const COL_TERRACOTTA := Color("#D69A80")
const COL_TERRACOTTA_BRICK := Color("#B86B4E")
const COL_ABLAQ_DARK := Color("#8F4F3A")
const COL_ROOF_TILE := Color("#A6523B")
const COL_SHUTTER_GREEN := Color("#3F5E4D")
const COL_SHUTTER_BROWN := Color("#4A382E")
const COL_WROUGHT_IRON := Color("#232528")
const COL_CANOPY_CREAM := Color("#ECE3D3")
const COL_RAML_BLUE := Color("#1F3A6D")
const COL_RAML_SKY := Color("#3D85B2")
const COL_CONCRETE := Color("#9C978E")
const COL_TACTILE_YELLOW := Color("#E0AD2B")
const COL_BRONZE := Color("#7A5E34")
const COL_GLASS_DARK := Color("#26323D")
const COL_SODIUM_GLOW := Color("#F2A83B")
const COL_MOSQUE_GOLD := Color("#E6B668")
const COL_WINDOW_WARM := Color("#F9D593")
const COL_SHOP_WHITE := Color("#F4F6FA")
const COL_AWNING_RED := Color("#A84232")

var _materials: Dictionary = {}


func _init() -> void:
	_ensure_dir(PROP_OUTPUT_DIR)
	_ensure_dir(LANDMARK_MODEL_DIR)
	_ensure_dir(LANDMARK_SCENE_DIR)

	_build_and_save_props()
	_build_and_pack_landmarks()
	print("landmark_builder: completed props and 6 hero landmarks.")
	quit(0)


func _build_and_save_props() -> void:
	var factory: RefCounted = PropMeshFactoryScript.new()
	var props: Dictionary = factory.call("build_all_props") as Dictionary
	for filename: String in props.keys():
		var out_path: String = PROP_OUTPUT_DIR + filename
		var glb_path: String = "%s%s.glb" % [PROP_GLB_DIR, filename.get_basename()]
		var saved_from_glb: bool = false
		if ResourceLoader.exists(glb_path):
			var glb_scene: PackedScene = load(glb_path) as PackedScene
			if glb_scene != null:
				var inst: Node = glb_scene.instantiate()
				var mi: MeshInstance3D = _find_first_mesh_instance(inst)
				if mi != null and mi.mesh != null:
					var glb_mesh: Mesh = mi.mesh.duplicate(true) as Mesh
					var glb_err: Error = ResourceSaver.save(glb_mesh, out_path)
					if glb_err != OK:
						push_error("landmark_builder: failed to save GLB prop %s (err=%d)" % [out_path, glb_err])
					else:
						print("landmark_builder: saved prop from GLB ", out_path)
						saved_from_glb = true
				inst.free()
		if saved_from_glb:
			continue
		var mesh: ArrayMesh = props[filename] as ArrayMesh
		var err: Error = ResourceSaver.save(mesh, out_path)
		if err != OK:
			push_error("landmark_builder: failed to save prop %s (err=%d)" % [out_path, err])
		else:
			print("landmark_builder: saved prop ", out_path)

	var shrub_glb_path: String = PROP_GLB_DIR + "park_shrub.glb"
	if ResourceLoader.exists(shrub_glb_path):
		var shrub_scene: PackedScene = load(shrub_glb_path) as PackedScene
		if shrub_scene != null:
			var shrub_inst: Node = shrub_scene.instantiate()
			var shrub_mi: MeshInstance3D = _find_first_mesh_instance(shrub_inst)
			if shrub_mi != null and shrub_mi.mesh != null:
				var shrub_mesh: Mesh = shrub_mi.mesh.duplicate(true) as Mesh
				var shrub_out: String = PROP_OUTPUT_DIR + "park_shrub.res"
				var shrub_err: Error = ResourceSaver.save(shrub_mesh, shrub_out)
				if shrub_err != OK:
					push_error("landmark_builder: failed to save GLB prop %s (err=%d)" % [shrub_out, shrub_err])
				else:
					print("landmark_builder: saved prop from GLB ", shrub_out)
			shrub_inst.free()


func _build_and_pack_landmarks() -> void:
	_pack_landmark("raml_station_terminal", _build_raml_station_terminal())
	_pack_landmark("el_qaed_ibrahim_mosque", _build_el_qaed_ibrahim_mosque())
	_pack_landmark("cecil_hotel_arcade", _build_cecil_hotel_arcade())
	_pack_landmark("azarita_station_shelter", _build_azarita_station_shelter())
	_pack_landmark("little_venice_corner", _build_little_venice_corner())
	_pack_landmark("cinema_radio_facade", _build_cinema_radio_facade())


func _pack_landmark(landmark_id: String, root: Node3D) -> void:
	_set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var pack_err: Error = packed.pack(root)
	if pack_err != OK:
		push_error("landmark_builder: failed to pack %s (err=%d)" % [landmark_id, pack_err])
		root.free()
		return
	var scene_path: String = "%s%s.tscn" % [LANDMARK_SCENE_DIR, landmark_id]
	var save_err: Error = ResourceSaver.save(packed, scene_path)
	if save_err != OK:
		push_error("landmark_builder: failed to save %s (err=%d)" % [scene_path, save_err])
	else:
		print("landmark_builder: packed landmark ", scene_path)
	root.free()


## Builds Mahatet El Raml Station Terminal: curved headhouse, mural, twin U-canopies, 15 m clock pylon, and blue outer shelters.
func _build_raml_station_terminal() -> Node3D:
	var root := _create_landmark_root("RamlStationTerminal")
	var static_body := _create_static_body(root, "StaticBody3D")

	# Preserve all layer-17 colliders matching terminal footprint, clock pylon, wing piers, and outer shelters.
	_add_box_collider(static_body, "ConcourseDeckCol", Vector3(-10.8, 0.16, 4.0), Vector3(16.6, 0.32, 19.0))
	_add_box_collider(static_body, "HeadhouseBlockCol", Vector3(-10.8, 2.45, 4.0), Vector3(15.6, 4.90, 18.2))
	var pylon_pos := Vector3(-4.8, 0.0, 1.6)
	_add_box_collider(static_body, "ClockPylonCol", pylon_pos + Vector3(0.0, 7.50, 0.0), Vector3(2.85, 15.0, 2.85))
	_add_wing_canopy_colliders(static_body, Vector3(-3.2, 0.0, -5.6), Vector3(21.0, 0.0, -7.7), 4.55, "NorthWing")
	_add_wing_canopy_colliders(static_body, Vector3(-3.2, 0.0, 8.4), Vector3(23.0, 0.0, 2.3), 4.55, "SouthWing")
	_add_pitched_shelter_collider(static_body, Vector3(23.0, 0.0, -8.0), Vector3(38.0, 0.0, -10.2), 1.35, "NorthOuterShelter")
	_add_pitched_shelter_collider(static_body, Vector3(24.0, 0.0, 2.4), Vector3(40.5, 0.0, -1.5), 1.75, "SouthOuterShelter")

	if _instantiate_hero_glb(root, "raml_station_terminal"):
		return root

	var emissive_root := _create_emissive_group(root)

	var st_cream := _begin_surface()
	var st_brick := _begin_surface()
	var st_blue := _begin_surface()
	var st_sky := _begin_surface()
	var st_concrete := _begin_surface()
	var st_iron := _begin_surface()
	var st_glass := _begin_surface()
	var st_yellow := _begin_surface()
	var st_mural := _begin_surface()
	var st_sign := _begin_surface()
	var st_glow_sodium := _begin_surface()
	var st_glow_clock := _begin_surface()

	# 1. Ground concourse apron (y = 0.0..0.32 m) under headhouse (-19.2..-2.6, -5.5..+13.5)
	_add_box(st_concrete, Vector3(-10.8, 0.16, 4.0), Vector3(16.6, 0.32, 19.0))

	# 2. Curved single-story western headhouse arc (center (-9.5, 0, 4.0), radius 9.4 m)
	var arc_center := Vector3(-9.5, 0.0, 4.0)
	var arc_r: float = 9.4
	var arc_segs: int = 8
	for i: int in range(arc_segs):
		var a0: float = lerpf(-1.35, 1.35, float(i) / float(arc_segs))
		var a1: float = lerpf(-1.35, 1.35, float(i + 1) / float(arc_segs))
		var p0: Vector3 = arc_center + Vector3(-cos(a0) * arc_r, 0.0, sin(a0) * arc_r)
		var p1: Vector3 = arc_center + Vector3(-cos(a1) * arc_r, 0.0, sin(a1) * arc_r)
		var mid: Vector3 = (p0 + p1) * 0.5
		var seg_vec: Vector3 = p1 - p0
		var yaw: float = atan2(seg_vec.x, seg_vec.z)
		var seg_len: float = seg_vec.length()
		_add_oriented_box(st_cream, mid + Vector3(0.0, 4.35, 0.0), Vector3(0.75, 1.10, seg_len + 0.12), yaw)
		_add_oriented_box(st_cream, p0 + Vector3(0.0, 2.05, 0.0), Vector3(0.72, 3.50, 0.55), yaw)
		_add_oriented_box(st_glass, mid + Vector3(0.0, 1.85, 0.0), Vector3(0.32, 3.10, seg_len - 0.35), yaw)
		# Polychrome cultural mosaic mural panel & carved Arabic signage frieze along outer curve
		var outward := Vector3(cos((a0 + a1) * 0.5) * -0.42, 0.0, sin((a0 + a1) * 0.5) * 0.42)
		_add_oriented_box(st_mural, mid + outward + Vector3(0.0, 3.25, 0.0), Vector3(0.08, 1.15, seg_len - 0.08), yaw)
		_add_oriented_box(st_glow_sodium, mid + outward + Vector3(0.0, 4.10, 0.0), Vector3(0.10, 0.14, seg_len - 0.12), yaw)

	# Headhouse interior block & side enclosure walls (clear of tracks by > 3.0 m)
	_add_box(st_cream, Vector3(-7.0, 2.45, 4.0), Vector3(7.6, 4.90, 17.8))
	_add_box(st_glass, Vector3(-3.15, 2.15, 4.0), Vector3(0.18, 3.60, 15.0))

	# 3. Central 15 m brick/terracotta clock pylon at (-4.8, 0, +1.6)
	_add_box(st_brick, pylon_pos + Vector3(0.0, 2.60, 0.0), Vector3(2.85, 5.20, 2.85))
	_add_box(st_brick, pylon_pos + Vector3(0.0, 9.70, 0.0), Vector3(2.40, 9.00, 2.40))
	# Cream corner pilasters and stepped Art Deco/modernist crown (15.0 m + 1.6 m finial)
	for sx: float in [-1.18, 1.18]:
		for sz: float in [-1.18, 1.18]:
			_add_box(st_cream, pylon_pos + Vector3(sx, 7.30, sz), Vector3(0.30, 14.40, 0.30))
	_add_box(st_cream, pylon_pos + Vector3(0.0, 14.55, 0.0), Vector3(2.65, 0.70, 2.65))
	_add_box(st_brick, pylon_pos + Vector3(0.0, 15.10, 0.0), Vector3(1.55, 0.60, 1.55))
	_add_cylinder(st_iron, pylon_pos + Vector3(0.0, 15.40, 0.0), pylon_pos + Vector3(0.0, 16.80, 0.0), 0.06, 0.02, 8)
	# Vertical narrow slot window & 4-way circular illuminated clock faces at y = 12.6 m
	_add_box(st_glow_sodium, pylon_pos + Vector3(1.21, 8.20, 0.0), Vector3(0.05, 4.40, 0.32))
	_add_box(st_glow_sodium, pylon_pos + Vector3(-1.21, 8.20, 0.0), Vector3(0.05, 4.40, 0.32))
	for cdir: Vector3 in [Vector3(1.22, 0, 0), Vector3(-1.22, 0, 0), Vector3(0, 0, 1.22), Vector3(0, 0, -1.22)]:
		var face_c: Vector3 = pylon_pos + Vector3(0.0, 12.60, 0.0) + cdir
		_add_cylinder(st_iron, face_c - cdir * 0.03, face_c + cdir * 0.02, 0.74, 0.74, 14)
		_add_cylinder(st_glow_clock, face_c, face_c + cdir * 0.04, 0.64, 0.64, 14)

	# 4. Twin sweeping curved cream U-canopies (4.55 m soffit clearance) with radial ribs & sodium floodglow
	_add_box(st_cream, Vector3(-7.6, 4.74, 4.0), Vector3(10.2, 0.38, 19.2))
	for rz: float in [-4.5, -1.5, 1.5, 4.5, 7.5, 10.5]:
		_add_box(st_cream, Vector3(-7.6, 4.46, rz), Vector3(10.0, 0.22, 0.24))
	_add_box(st_glow_sodium, Vector3(-12.55, 4.52, 4.0), Vector3(0.14, 0.08, 18.4))

	# North & South wing canopies (verified >= 3.0 m clear of tracks)
	_build_wing_canopy(st_cream, st_glow_sodium, null, Vector3(-3.2, 0.0, -5.6), Vector3(21.0, 0.0, -7.7), 2.0, 4.55, "NorthWing")
	_build_wing_canopy(st_cream, st_glow_sodium, null, Vector3(-3.2, 0.0, 8.4), Vector3(23.0, 0.0, 2.3), 2.2, 4.55, "SouthWing")

	# 5. Cobalt-blue outer pitched platform shelters (aligned with OSM platforms 614224646 & 614224647)
	_build_pitched_platform_shelter(
		st_concrete, st_yellow, st_cream, st_blue, st_sky, st_sign, st_glow_sodium, null,
		Vector3(23.0, 0.0, -8.0), Vector3(38.0, 0.0, -10.2), 1.35, "NorthOuterShelter"
	)
	_build_pitched_platform_shelter(
		st_concrete, st_yellow, st_cream, st_blue, st_sky, st_sign, st_glow_sodium, null,
		Vector3(24.0, 0.0, 2.4), Vector3(40.5, 0.0, -1.5), 1.75, "SouthOuterShelter"
	)

	# Bilingual station sign mounted above western curved headhouse entrance
	_add_sign_board(st_sign, st_blue, Vector3(-18.95, 4.45, 4.0), Vector3(4.2, 0.85, 0.12), PI * 0.5)

	var main_mesh := ArrayMesh.new()
	var st_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_merged, st_cream, Color("#DED3BF"))
	PropMeshFactoryScript.merge_surface_into(st_merged, st_brick, COL_TERRACOTTA_BRICK)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_blue, COL_RAML_BLUE)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_sky, COL_RAML_SKY)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_concrete, Color("#7F7970"))
	PropMeshFactoryScript.merge_surface_into(st_merged, st_iron, COL_WROUGHT_IRON)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_glass, COL_GLASS_DARK)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_yellow, COL_TACTILE_YELLOW)
	_commit_surface(main_mesh, st_merged, _get_vc_mat("lm_vc_std", 0.78, 0.08), "StructureMerged")
	_commit_surface(main_mesh, st_mural, _get_mat("raml_mural", Color("#C98A5B"), 0.72, 0.0, ["raml_mural.png"]), "MosaicMural")
	_commit_surface(main_mesh, st_sign, _get_mat("sign_raml", COL_RAML_BLUE, 0.45, 0.05, ["sign_raml_station.png"]), "StationSign")
	_add_saved_mesh_instance(root, "StructureMesh", main_mesh, "raml_station_main.res")

	var em_mesh := ArrayMesh.new()
	var st_em_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_glow_sodium, COL_SODIUM_GLOW)
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_glow_clock, COL_WINDOW_WARM)
	_commit_surface(em_mesh, st_em_merged, _get_vc_emissive_mat("lm_vc_em", 1.50), "EmissiveMerged")
	_add_saved_mesh_instance(emissive_root, "EmissiveMesh", em_mesh, "raml_station_emissive.res")
	return root


## Builds El Qaed Ibrahim Mosque (Mario Rossi 1948): Neo-Mamluk sandstone & ablaq prayer hall, shakhsheekha roof, and ~60 m minaret.
func _build_el_qaed_ibrahim_mosque() -> Node3D:
	var root := _create_landmark_root("ElQaedIbrahimMosque")
	var static_body := _create_static_body(root, "StaticBody3D")

	# Preserve all layer-17 colliders for prayer hall, South/West porticoes, and 60 m minaret.
	_add_box_collider(static_body, "PrayerHallCol", Vector3(0.0, 8.50, 0.0), Vector3(24.2, 17.0, 24.2))
	for p_ang: float in [0.0, -PI * 0.5]:
		var pfwd := Vector3(sin(p_ang), 0.0, cos(p_ang))
		var pcenter: Vector3 = pfwd * 13.4
		_add_box_collider(static_body, "PorticoCol_%d" % int(round(rad_to_deg(p_ang))), pcenter + Vector3(0.0, 4.8, 0.0), Vector3(7.8, 9.6, 3.2))
	var mp := Vector3(13.2, 0.0, 9.6)
	_add_box_collider(static_body, "MinaretCol", mp + Vector3(0.0, 29.0, 0.0), Vector3(4.8, 58.0, 4.8))

	if _instantiate_hero_glb(root, "el_qaed_ibrahim_mosque"):
		return root

	var emissive_root := _create_emissive_group(root)

	var st_sand := _begin_surface()
	var st_cream := _begin_surface()
	var st_ablaq := _begin_surface()
	var st_tile := _begin_surface()
	var st_brown := _begin_surface()
	var st_bronze := _begin_surface()
	var st_gold := _begin_surface()
	var st_clock := _begin_surface()

	# 1. Granite terrace plinth & main 24 m x 24 m Neo-Mamluk prayer hall (y = 0..17.0 m)
	_add_box(st_cream, Vector3(0.0, 0.25, 0.0), Vector3(26.0, 0.50, 26.0))
	_add_box(st_sand, Vector3(0.0, 8.75, 0.0), Vector3(24.0, 16.50, 24.0))

	# Horizontal ablaq stone banding & crenellated stepped shurfat parapet (y = 17.0..18.2 m)
	for band_y: float in [2.6, 5.4, 11.2, 14.8]:
		_add_box(st_ablaq, Vector3(0.0, band_y, 0.0), Vector3(24.24, 0.52, 24.24))
	_add_box(st_cream, Vector3(0.0, 16.75, 0.0), Vector3(24.55, 0.45, 24.55))

	for side_idx: int in range(4):
		var angle: float = float(side_idx) * PI * 0.5
		var fwd := Vector3(sin(angle), 0.0, cos(angle))
		var right := Vector3(cos(angle), 0.0, -sin(angle))
		# Stepped crenellations along perimeter
		for k: int in range(-9, 10):
			var cpos: Vector3 = fwd * 11.85 + right * (float(k) * 1.22)
			_add_oriented_box(st_sand, cpos + Vector3(0.0, 17.55, 0.0), Vector3(0.68, 1.10, 0.42), angle)
			_add_oriented_box(st_cream, cpos + Vector3(0.0, 18.18, 0.0), Vector3(0.42, 0.36, 0.46), angle)
		# Recessed tall pointed-arch lancet bays & warm uplight sills
		for bay: int in [-7, -3, 3, 7]:
			var bpos: Vector3 = fwd * 12.06 + right * float(bay)
			_add_oriented_box(st_brown, bpos + Vector3(0.0, 8.80, 0.0), Vector3(1.45, 5.60, 0.18), angle)
			_add_oriented_box(st_gold, bpos + Vector3(0.0, 8.80, 0.0) + fwd * 0.06, Vector3(1.10, 4.90, 0.08), angle)
		# Uplight cornice frieze strip
		_add_oriented_box(st_gold, fwd * 12.22 + Vector3(0.0, 16.45, 0.0), Vector3(23.6, 0.22, 0.12), angle)

	# Arched Entrance Porticoes (South +Z & West -X)
	for p_ang: float in [0.0, -PI * 0.5]:
		var pfwd := Vector3(sin(p_ang), 0.0, cos(p_ang))
		var pright := Vector3(cos(p_ang), 0.0, -sin(p_ang))
		var pcenter: Vector3 = pfwd * 13.4
		_add_oriented_box(st_sand, pcenter + Vector3(0.0, 4.80, 0.0), Vector3(7.6, 9.6, 2.8), p_ang)
		_add_oriented_box(st_ablaq, pcenter + Vector3(0.0, 8.20, 0.0), Vector3(7.8, 0.55, 3.0), p_ang)
		_add_oriented_box(st_brown, pcenter + pfwd * 1.38 + Vector3(0.0, 3.20, 0.0), Vector3(3.6, 6.2, 0.18), p_ang)
		_add_oriented_box(st_gold, pcenter + pfwd * 1.44 + Vector3(0.0, 6.80, 0.0), Vector3(4.2, 0.35, 0.14), p_ang)
		_add_oriented_box(st_cream, pcenter + pfwd * 1.80 + Vector3(0.0, 0.25, 0.0), Vector3(8.2, 0.50, 1.4), p_ang)
		for sx: float in [-3.1, 3.1]:
			_add_oriented_box(st_sand, pcenter + pright * sx + Vector3(0.0, 5.10, 0.0), Vector3(0.9, 10.2, 3.0), p_ang)

	# 2. Octagonal Shakhsheekha lantern roof (y = 17.0..24.8 m)
	_add_cylinder(st_sand, Vector3(0.0, 17.0, 0.0), Vector3(0.0, 20.4, 0.0), 6.8, 6.8, 8)
	_add_cylinder(st_gold, Vector3(0.0, 17.6, 0.0), Vector3(0.0, 19.8, 0.0), 6.86, 6.86, 8)
	_add_cylinder(st_tile, Vector3(0.0, 20.4, 0.0), Vector3(0.0, 24.8, 0.0), 7.45, 0.35, 8)
	_add_cylinder(st_bronze, Vector3(0.0, 24.8, 0.0), Vector3(0.0, 26.6, 0.0), 0.14, 0.04, 8)

	# 3. Slender ~60 m Multi-Tiered Minaret at (13.2, 0.0, 9.6)
	_add_box(st_sand, mp + Vector3(0.0, 12.25, 0.0), Vector3(4.6, 24.5, 4.6))
	for my: float in [4.0, 9.0, 14.0, 23.0]:
		_add_box(st_ablaq, mp + Vector3(0.0, my, 0.0), Vector3(4.76, 0.50, 4.76))
	# 4-sided circular illuminated clock face at ~20 m elevation
	for cdir: Vector3 in [Vector3(2.34, 0, 0), Vector3(-2.34, 0, 0), Vector3(0, 0, 2.34), Vector3(0, 0, -2.34)]:
		var fc: Vector3 = mp + Vector3(0.0, 20.0, 0.0) + cdir
		_add_cylinder(st_bronze, fc - cdir * 0.04, fc + cdir * 0.02, 1.32, 1.32, 16)
		_add_cylinder(st_clock, fc, fc + cdir * 0.05, 1.12, 1.12, 16)

	# First muqarnas balcony (y = 24.5..26.2 m)
	_add_cylinder(st_cream, mp + Vector3(0.0, 24.5, 0.0), mp + Vector3(0.0, 25.4, 0.0), 2.4, 3.15, 8)
	_add_cylinder(st_sand, mp + Vector3(0.0, 25.4, 0.0), mp + Vector3(0.0, 26.2, 0.0), 3.15, 3.15, 8)
	_add_cylinder(st_gold, mp + Vector3(0.0, 24.6, 0.0), mp + Vector3(0.0, 25.1, 0.0), 3.18, 3.18, 8)

	# Octagonal middle shaft (y = 26.2..39.5 m)
	_add_cylinder(st_sand, mp + Vector3(0.0, 26.2, 0.0), mp + Vector3(0.0, 39.5, 0.0), 1.95, 1.80, 8)
	_add_cylinder(st_ablaq, mp + Vector3(0.0, 33.0, 0.0), mp + Vector3(0.0, 33.5, 0.0), 1.92, 1.92, 8)

	# Second muqarnas balcony (y = 39.5..41.2 m)
	_add_cylinder(st_cream, mp + Vector3(0.0, 39.5, 0.0), mp + Vector3(0.0, 40.3, 0.0), 1.82, 2.55, 8)
	_add_cylinder(st_sand, mp + Vector3(0.0, 40.3, 0.0), mp + Vector3(0.0, 41.2, 0.0), 2.55, 2.55, 8)
	_add_cylinder(st_gold, mp + Vector3(0.0, 39.6, 0.0), mp + Vector3(0.0, 40.1, 0.0), 2.58, 2.58, 8)

	# Open 8-column pavilion (y = 41.2..48.5 m)
	_add_cylinder(st_cream, mp + Vector3(0.0, 41.2, 0.0), mp + Vector3(0.0, 41.8, 0.0), 1.55, 1.55, 8)
	for c: int in range(8):
		var a: float = float(c) * (TAU / 8.0)
		var col_off := Vector3(cos(a) * 1.25, 0.0, sin(a) * 1.25)
		_add_cylinder(st_cream, mp + col_off + Vector3(0.0, 41.8, 0.0), mp + col_off + Vector3(0.0, 47.6, 0.0), 0.16, 0.14, 6)
	_add_cylinder(st_gold, mp + Vector3(0.0, 42.0, 0.0), mp + Vector3(0.0, 47.2, 0.0), 0.85, 0.85, 8)
	_add_cylinder(st_sand, mp + Vector3(0.0, 47.6, 0.0), mp + Vector3(0.0, 48.6, 0.0), 1.72, 1.65, 8)

	# Ribbed bulbous egg pinnacle (y = 48.6..56.5 m) + bronze crescent finial (to 60.5 m)
	var egg_profiles: Array[Vector2] = [
		Vector2(48.6, 1.25),
		Vector2(49.8, 1.58),
		Vector2(51.6, 1.64),
		Vector2(53.4, 1.32),
		Vector2(55.0, 0.72),
		Vector2(56.5, 0.16),
	]
	for e: int in range(egg_profiles.size() - 1):
		var p0: Vector2 = egg_profiles[e]
		var p1: Vector2 = egg_profiles[e + 1]
		_add_cylinder(st_cream, mp + Vector3(0.0, p0.x, 0.0), mp + Vector3(0.0, p1.x, 0.0), p0.y, p1.y, 12)
	_add_cylinder(st_bronze, mp + Vector3(0.0, 56.5, 0.0), mp + Vector3(0.0, 59.8, 0.0), 0.12, 0.05, 8)
	_add_box(st_bronze, mp + Vector3(0.0, 60.1, 0.0), Vector3(0.95, 0.75, 0.12))

	var main_mesh := ArrayMesh.new()
	var st_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_merged, st_sand, COL_SANDSTONE)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_cream, Color("#DFD3BF"))
	PropMeshFactoryScript.merge_surface_into(st_merged, st_ablaq, COL_ABLAQ_DARK)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_tile, COL_ROOF_TILE)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_brown, COL_SHUTTER_BROWN)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_bronze, COL_BRONZE)
	_commit_surface(main_mesh, st_merged, _get_vc_mat("lm_vc_stone", 0.82, 0.05), "MosqueMerged")
	_add_saved_mesh_instance(root, "StructureMesh", main_mesh, "el_qaed_ibrahim_main.res")

	var em_mesh := ArrayMesh.new()
	var st_em_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_gold, COL_MOSQUE_GOLD)
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_clock, COL_WINDOW_WARM)
	_commit_surface(em_mesh, st_em_merged, _get_vc_emissive_mat("lm_vc_em_mosque", 1.45), "MosqueEmissiveMerged")
	_add_saved_mesh_instance(emissive_root, "EmissiveMesh", em_mesh, "el_qaed_ibrahim_emissive.res")
	return root


## Builds Steigenberger Cecil Hotel: 6-floor Italianate cream/ochre landmark with ground colonnade, balconies, cornice, and corner turrets.
func _build_cecil_hotel_arcade() -> Node3D:
	var root := _create_landmark_root("CecilHotelArcade")
	var static_body := _create_static_body(root, "StaticBody3D")
	var emissive_root := _create_emissive_group(root)

	var st_cream := _begin_surface()
	var st_ochre := _begin_surface()
	var st_shutter := _begin_surface()
	var st_iron := _begin_surface()
	var st_tile := _begin_surface()
	var st_glow_shop := _begin_surface()
	var st_glow_win := _begin_surface()

	# Core 6-floor volume (28.0 m x 35.0 m core behind 1.0 m colonnade arcade, 23.0 m eave)
	_add_box(st_cream, Vector3(0.0, 2.50, 0.0), Vector3(28.0, 5.0, 35.0))
	_add_box(st_ochre, Vector3(0.0, 14.0, 0.0), Vector3(29.8, 18.0, 36.8))
	_add_box_collider(static_body, "HotelMassCol", Vector3(0.0, 11.8, 0.0), Vector3(30.4, 23.6, 37.4))

	# Ground-floor arched colonnade piers (y = 0..5.0 m) & warm arcade shopfronts
	for ix: int in range(-3, 4):
		var px: float = float(ix) * 4.5
		_add_box(st_cream, Vector3(px, 2.50, -18.1), Vector3(1.15, 5.0, 1.15))
		_add_box(st_cream, Vector3(px, 2.50, 18.1), Vector3(1.15, 5.0, 1.15))
	for iz: int in range(-4, 5):
		var pz: float = float(iz) * 4.2
		_add_box(st_cream, Vector3(-14.6, 2.50, pz), Vector3(1.15, 5.0, 1.15))
		_add_box(st_cream, Vector3(14.6, 2.50, pz), Vector3(1.15, 5.0, 1.15))
	_add_box(st_cream, Vector3(0.0, 4.65, -18.1), Vector3(30.2, 0.75, 1.25))
	_add_box(st_cream, Vector3(0.0, 4.65, 18.1), Vector3(30.2, 0.75, 1.25))
	_add_box(st_cream, Vector3(-14.6, 4.65, 0.0), Vector3(1.25, 0.75, 37.2))
	_add_box(st_cream, Vector3(14.6, 4.65, 0.0), Vector3(1.25, 0.75, 37.2))
	# Ground lobby/arcade warm glazing
	_add_box(st_glow_shop, Vector3(0.0, 2.10, 0.0), Vector3(28.15, 3.20, 35.15))

	# 5 upper floors (y = 5.0..23.0 m): horizontal belt courses, windows, shutters, and wrought-iron balconies
	for floor_i: int in range(5):
		var fy: float = 5.0 + float(floor_i) * 3.6
		_add_box(st_cream, Vector3(0.0, fy + 0.12, 0.0), Vector3(30.3, 0.24, 37.3))
		for bx: int in range(-3, 4):
			var wx: float = float(bx) * 4.0
			for sz_sign: float in [-1.0, 1.0]:
				var wz: float = sz_sign * 18.45
				_add_box(st_shutter, Vector3(wx, fy + 1.85, wz), Vector3(1.65, 2.25, 0.16))
				_add_box(st_cream, Vector3(wx, fy + 3.12, wz + sz_sign * 0.08), Vector3(1.95, 0.28, 0.26))
				if (floor_i + abs(bx)) % 3 == 0:
					_add_box(st_glow_win, Vector3(wx, fy + 1.85, wz + sz_sign * 0.06), Vector3(1.05, 1.85, 0.08))
				if floor_i >= 1 and abs(bx) % 2 == 1:
					_add_box(st_cream, Vector3(wx, fy + 0.22, wz + sz_sign * 0.45), Vector3(2.2, 0.18, 0.85))
					_add_box(st_iron, Vector3(wx, fy + 0.72, wz + sz_sign * 0.82), Vector3(2.2, 0.90, 0.06))

	# Heavy dentiled Italianate cornice + parapet (y = 22.8..24.4 m) + 4 corner turrets (to 26.8 m)
	_add_box(st_cream, Vector3(0.0, 23.05, 0.0), Vector3(31.1, 0.70, 38.1))
	_add_box(st_cream, Vector3(0.0, 23.85, 0.0), Vector3(30.1, 0.90, 37.1))
	for cx: float in [-13.0, 13.0]:
		for cz: float in [-16.5, 16.5]:
			_add_box(st_cream, Vector3(cx, 24.8, cz), Vector3(4.5, 2.8, 4.5))
			_add_cylinder(st_tile, Vector3(cx, 26.2, cz), Vector3(cx, 27.6, cz), 3.1, 0.25, 4)

	var main_mesh := ArrayMesh.new()
	var st_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_merged, st_cream, Color("#DED3BF"))
	PropMeshFactoryScript.merge_surface_into(st_merged, st_ochre, COL_OCHRE)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_shutter, COL_SHUTTER_GREEN)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_iron, COL_WROUGHT_IRON)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_tile, COL_ROOF_TILE)
	_commit_surface(main_mesh, st_merged, _get_vc_mat("lm_vc_std", 0.78, 0.08), "CecilMerged")
	_add_saved_mesh_instance(root, "StructureMesh", main_mesh, "cecil_hotel_main.res")

	var em_mesh := ArrayMesh.new()
	var st_em_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_glow_shop, COL_SHOP_WHITE)
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_glow_win, COL_WINDOW_WARM)
	_commit_surface(em_mesh, st_em_merged, _get_vc_emissive_mat("lm_vc_em", 1.30), "CecilEmissiveMerged")
	_add_saved_mesh_instance(emissive_root, "EmissiveMesh", em_mesh, "cecil_hotel_emissive.res")
	return root


## Builds El Azarita Station Waiting Shelter on the Qibly platform (z = +2.45..+4.25, y_base = 0.32 m).
func _build_azarita_station_shelter() -> Node3D:
	var root := _create_landmark_root("AzaritaStationShelter")
	var static_body := _create_static_body(root, "StaticBody3D")

	# All parts sit cleanly on top of Azarita Qibly platform (y = 0.32 m) and >= 2.4 m from track centerline (z = 0.0)
	var yb: float = 0.32
	_add_box_collider(static_body, "ShelterBackWallCol", Vector3(0.0, yb + 1.40, 4.08), Vector3(12.2, 2.80, 0.25))
	_add_box_collider(static_body, "ShelterRoofCol", Vector3(0.0, yb + 3.05, 3.34), Vector3(12.2, 0.65, 1.95))

	if _instantiate_hero_glb(root, "azarita_station_shelter"):
		return root

	var emissive_root := _create_emissive_group(root)

	var st_cream := _begin_surface()
	var st_blue := _begin_surface()
	var st_sky := _begin_surface()
	var st_iron := _begin_surface()
	var st_wood := _begin_surface()
	var st_sign := _begin_surface()
	var st_glow := _begin_surface()

	# Rear windbreak wall (cream upper + Raml-blue lower dado) & wrought-iron guardrail along z = +4.15
	_add_box(st_blue, Vector3(0.0, yb + 0.55, 4.08), Vector3(11.6, 1.10, 0.16))
	_add_box(st_cream, Vector3(0.0, yb + 1.85, 4.08), Vector3(11.6, 1.50, 0.14))
	_add_box(st_iron, Vector3(0.0, yb + 0.52, 4.24), Vector3(12.2, 1.04, 0.06))
	for px: float in [-5.6, -2.8, 0.0, 2.8, 5.6]:
		_add_box(st_cream, Vector3(px, yb + 1.38, 4.05), Vector3(0.14, 2.76, 0.18))
		_add_box(st_cream, Vector3(px, yb + 1.38, 2.60), Vector3(0.12, 2.76, 0.12))

	# Two waiting benches
	for bx: float in [-2.8, 2.8]:
		_add_box(st_iron, Vector3(bx - 1.1, yb + 0.22, 3.55), Vector3(0.08, 0.44, 0.48))
		_add_box(st_iron, Vector3(bx + 1.1, yb + 0.22, 3.55), Vector3(0.08, 0.44, 0.48))
		_add_box(st_wood, Vector3(bx, yb + 0.46, 3.55), Vector3(2.45, 0.08, 0.50))
		_add_box(st_wood, Vector3(bx, yb + 0.78, 3.80), Vector3(2.45, 0.46, 0.08))

	# Pitched Raml-blue & cream shelter roof (y = 3.08..3.72 m)
	_add_pitched_roof(st_sky, st_cream, Vector3(0.0, yb + 2.78, 3.34), 12.2, 1.95, 0.58, 0.0)
	_add_box(st_blue, Vector3(0.0, yb + 2.76, 2.38), Vector3(12.24, 0.22, 0.08))
	_add_box(st_glow, Vector3(0.0, yb + 2.70, 3.34), Vector3(10.8, 0.06, 0.24))

	# Bilingual "sign_azarita.png" fascia board & upright platform totem sign
	_add_sign_board(st_sign, st_blue, Vector3(0.0, yb + 3.05, 2.34), Vector3(3.40, 0.65, 0.08), 0.0)
	_add_box(st_iron, Vector3(-6.25, yb + 1.25, 3.40), Vector3(0.10, 2.50, 0.10))
	_add_sign_board(st_sign, st_blue, Vector3(-6.25, yb + 2.20, 3.40), Vector3(1.85, 0.55, 0.10), PI * 0.5)

	var main_mesh := ArrayMesh.new()
	var st_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_merged, st_cream, Color("#DED3BF"))
	PropMeshFactoryScript.merge_surface_into(st_merged, st_blue, COL_RAML_BLUE)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_sky, COL_RAML_SKY)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_iron, COL_WROUGHT_IRON)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_wood, COL_SHUTTER_BROWN)
	_commit_surface(main_mesh, st_merged, _get_vc_mat("lm_vc_std", 0.78, 0.08), "AzaritaShelterMerged")
	_commit_surface(main_mesh, st_sign, _get_mat("sign_azarita", COL_RAML_BLUE, 0.45, 0.05, ["sign_azarita.png"]), "AzaritaSign")
	_add_saved_mesh_instance(root, "StructureMesh", main_mesh, "azarita_shelter_main.res")

	var em_mesh := ArrayMesh.new()
	_commit_surface(em_mesh, st_glow, _get_emissive_mat("em_az", COL_SHOP_WHITE, 1.35), "ShelterLight")
	_add_saved_mesh_instance(emissive_root, "EmissiveMesh", em_mesh, "azarita_shelter_emissive.res")
	return root


## Builds Farah & Salem ("Little Venice") 5-floor Belle Epoque Neo-Venetian corner building.
func _build_little_venice_corner() -> Node3D:
	var root := _create_landmark_root("LittleVeniceCorner")
	var static_body := _create_static_body(root, "StaticBody3D")
	var emissive_root := _create_emissive_group(root)

	var st_cream := _begin_surface()
	var st_terra := _begin_surface()
	var st_shutter := _begin_surface()
	var st_iron := _begin_surface()
	var st_awning := _begin_surface()
	var st_glow_shop := _begin_surface()
	var st_glow_win := _begin_surface()

	# 5-floor core volume (39 m x 42 m, 18.2 m eave) + chamfered corner pavilion overlooking Raml throat
	_add_box(st_cream, Vector3(0.0, 2.30, 0.0), Vector3(39.0, 4.6, 42.0))
	_add_box(st_terra, Vector3(0.0, 11.40, 0.0), Vector3(39.4, 13.6, 42.4))
	_add_oriented_box(st_cream, Vector3(-16.5, 10.6, 17.5), Vector3(9.5, 21.2, 7.5), PI * 0.25)
	_add_box_collider(static_body, "LittleVeniceCol", Vector3(0.0, 9.6, 0.0), Vector3(40.0, 19.2, 43.0))

	# 4 upper floor ledges, Venetian loggia windows, shutters, balconies, and ground awning
	for floor_i: int in range(4):
		var fy: float = 4.6 + float(floor_i) * 3.4
		_add_box(st_cream, Vector3(0.0, fy + 0.12, 0.0), Vector3(40.0, 0.24, 43.0))
		for ix: int in range(-4, 5):
			var wx: float = float(ix) * 4.1
			_add_box(st_shutter, Vector3(wx, fy + 1.75, 21.25), Vector3(1.55, 2.15, 0.16))
			_add_box(st_cream, Vector3(wx, fy + 2.92, 21.32), Vector3(1.85, 0.30, 0.24))
			if (floor_i + abs(ix)) % 3 == 1:
				_add_box(st_glow_win, Vector3(wx, fy + 1.75, 21.30), Vector3(0.95, 1.75, 0.08))
			if abs(ix) % 2 == 0:
				_add_box(st_cream, Vector3(wx, fy + 0.20, 21.70), Vector3(2.25, 0.18, 0.90))
				_add_box(st_iron, Vector3(wx, fy + 0.68, 22.12), Vector3(2.25, 0.85, 0.06))

	# Ground-floor arcade awning & warm cafe frontage facing +Z (Raml throat)
	_add_box(st_awning, Vector3(0.0, 3.95, 22.0), Vector3(34.0, 0.24, 2.1))
	_add_box(st_glow_shop, Vector3(0.0, 2.0, 21.1), Vector3(35.0, 3.2, 0.20))

	# Ornate roofline cornice & scalloped Venetian corner gable
	_add_box(st_cream, Vector3(0.0, 18.4, 0.0), Vector3(40.6, 0.65, 43.6))
	_add_box(st_cream, Vector3(0.0, 19.1, 0.0), Vector3(39.6, 0.85, 42.6))
	_add_oriented_box(st_terra, Vector3(-16.5, 21.5, 17.5), Vector3(7.2, 2.2, 1.2), PI * 0.25)

	var main_mesh := ArrayMesh.new()
	var st_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_merged, st_cream, Color("#DED3BF"))
	PropMeshFactoryScript.merge_surface_into(st_merged, st_terra, COL_TERRACOTTA)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_shutter, COL_SHUTTER_GREEN)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_iron, COL_WROUGHT_IRON)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_awning, COL_AWNING_RED)
	_commit_surface(main_mesh, st_merged, _get_vc_mat("lm_vc_std", 0.78, 0.08), "LittleVeniceMerged")
	_add_saved_mesh_instance(root, "StructureMesh", main_mesh, "little_venice_main.res")

	var em_mesh := ArrayMesh.new()
	var st_em_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_glow_shop, COL_SHOP_WHITE)
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_glow_win, COL_WINDOW_WARM)
	_commit_surface(em_mesh, st_em_merged, _get_vc_emissive_mat("lm_vc_em", 1.25), "VeniceEmissiveMerged")
	_add_saved_mesh_instance(emissive_root, "EmissiveMesh", em_mesh, "little_venice_emissive.res")
	return root


## Builds vintage Art Deco / Belle Epoque Cinema Radio corner block with illuminated marquee canopy.
func _build_cinema_radio_facade() -> Node3D:
	var root := _create_landmark_root("CinemaRadioFacade")
	var static_body := _create_static_body(root, "StaticBody3D")
	var emissive_root := _create_emissive_group(root)

	var st_sand := _begin_surface()
	var st_cream := _begin_surface()
	var st_iron := _begin_surface()
	var st_glass := _begin_surface()
	var st_marquee := _begin_surface()
	var st_win := _begin_surface()

	# Main 5-floor block (35 m x 52 m, 18.5 m eave) + Art Deco stepped corner tower (-X, -Z facing Raml throat)
	_add_box(st_sand, Vector3(0.0, 9.25, 0.0), Vector3(35.0, 18.5, 52.0))
	_add_box(st_cream, Vector3(-13.5, 11.75, -22.0), Vector3(9.2, 23.5, 9.2))
	_add_box(st_sand, Vector3(-13.5, 24.10, -22.0), Vector3(6.8, 1.4, 6.8))
	_add_box_collider(static_body, "CinemaMassCol", Vector3(0.0, 9.5, 0.0), Vector3(35.6, 19.0, 52.6))

	# Vertical Art Deco fluted pilasters along north (-Z) and west (-X) street fronts
	for px: int in range(-4, 5):
		_add_box(st_cream, Vector3(float(px) * 3.8, 11.5, -26.15), Vector3(0.55, 13.5, 0.35))
		_add_box(st_glass, Vector3(float(px) * 3.8 + 1.9, 11.5, -26.05), Vector3(1.85, 11.0, 0.16))
		if abs(px) % 2 == 0:
			_add_box(st_win, Vector3(float(px) * 3.8 + 1.9, 10.5, -26.10), Vector3(1.40, 2.40, 0.08))
	for pz: int in range(-5, 6):
		_add_box(st_cream, Vector3(-17.65, 11.5, float(pz) * 4.4), Vector3(0.35, 13.5, 0.55))

	# Illuminated Art Deco cinema marquee canopy along -Z facade (z = -26.0..-28.4, > 9 m clear of track)
	_add_box(st_iron, Vector3(-4.0, 4.55, -27.25), Vector3(18.5, 1.15, 2.5))
	_add_box(st_marquee, Vector3(-4.0, 4.55, -28.52), Vector3(18.0, 0.85, 0.12))
	_add_box(st_marquee, Vector3(-4.0, 3.96, -27.25), Vector3(17.8, 0.06, 2.1))
	# Vertical "RADIO" cinema blade sign on stepped corner tower
	_add_box(st_iron, Vector3(-13.5, 14.5, -27.2), Vector3(0.45, 9.5, 1.35))
	_add_box(st_marquee, Vector3(-13.5, 14.5, -27.90), Vector3(0.52, 8.8, 0.14))

	# Roofline cornice & parapet
	_add_box(st_cream, Vector3(0.0, 18.8, 0.0), Vector3(36.0, 0.80, 53.0))

	var main_mesh := ArrayMesh.new()
	var st_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_merged, st_sand, COL_SANDSTONE)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_cream, Color("#DED3BF"))
	PropMeshFactoryScript.merge_surface_into(st_merged, st_iron, COL_WROUGHT_IRON)
	PropMeshFactoryScript.merge_surface_into(st_merged, st_glass, COL_GLASS_DARK)
	_commit_surface(main_mesh, st_merged, _get_vc_mat("lm_vc_std", 0.78, 0.08), "CinemaRadioMerged")
	_add_saved_mesh_instance(root, "StructureMesh", main_mesh, "cinema_radio_main.res")

	var em_mesh := ArrayMesh.new()
	var st_em_merged := _begin_surface()
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_marquee, COL_SODIUM_GLOW)
	PropMeshFactoryScript.merge_surface_into(st_em_merged, st_win, COL_WINDOW_WARM)
	_commit_surface(em_mesh, st_em_merged, _get_vc_emissive_mat("lm_vc_em", 1.45), "CinemaEmissiveMerged")
	_add_saved_mesh_instance(emissive_root, "EmissiveMesh", em_mesh, "cinema_radio_emissive.res")
	return root


func _build_wing_canopy(
	st_cream: SurfaceTool,
	st_glow: SurfaceTool,
	static_body: StaticBody3D,
	p0: Vector3,
	p1: Vector3,
	width: float,
	clearance_y: float,
	tag: String
) -> void:
	var delta: Vector3 = p1 - p0
	var length: float = delta.length()
	var mid: Vector3 = (p0 + p1) * 0.5
	var yaw: float = atan2(delta.x, delta.z)
	# Canopy deck & perimeter glow strip
	_add_oriented_box(st_cream, mid + Vector3(0.0, clearance_y + 0.18, 0.0), Vector3(width, 0.36, length), yaw)
	_add_oriented_box(st_glow, mid + Vector3(0.0, clearance_y - 0.02, 0.0), Vector3(width * 0.65, 0.06, length - 0.8), yaw)

	# Radial transverse soffit ribs & tapered supporting piers
	var rib_count: int = maxi(3, int(floor(length / 2.6)))
	for r: int in range(rib_count + 1):
		var t: float = float(r) / float(rib_count)
		var rp: Vector3 = p0.lerp(p1, t)
		_add_oriented_box(st_cream, rp + Vector3(0.0, clearance_y - 0.10, 0.0), Vector3(width - 0.10, 0.20, 0.22), yaw)
	var col_count: int = maxi(2, int(floor(length / 6.5)))
	for c: int in range(col_count + 1):
		var t: float = float(c) / float(col_count)
		var cp: Vector3 = p0.lerp(p1, t)
		_add_cylinder(st_cream, cp, cp + Vector3(0.0, clearance_y, 0.0), 0.22, 0.16, 8)
		if static_body != null:
			_add_box_collider(static_body, "%sPier_%d" % [tag, c], cp + Vector3(0.0, clearance_y * 0.5, 0.0), Vector3(0.45, clearance_y, 0.45))


func _add_wing_canopy_colliders(
	static_body: StaticBody3D,
	p0: Vector3,
	p1: Vector3,
	clearance_y: float,
	tag: String
) -> void:
	var length: float = (p1 - p0).length()
	var col_count: int = maxi(2, int(floor(length / 6.5)))
	for c: int in range(col_count + 1):
		var t: float = float(c) / float(col_count)
		var cp: Vector3 = p0.lerp(p1, t)
		_add_box_collider(static_body, "%sPier_%d" % [tag, c], cp + Vector3(0.0, clearance_y * 0.5, 0.0), Vector3(0.45, clearance_y, 0.45))


func _add_pitched_shelter_collider(
	static_body: StaticBody3D,
	p0: Vector3,
	p1: Vector3,
	width: float,
	tag: String
) -> void:
	var length: float = (p1 - p0).length()
	var mid: Vector3 = (p0 + p1) * 0.5
	_add_box_collider(static_body, "%sDeckCol" % tag, mid + Vector3(0.0, 0.16, 0.0), Vector3(width, 0.32, length))


func _build_pitched_platform_shelter(
	st_conc: SurfaceTool,
	st_yellow: SurfaceTool,
	st_cream: SurfaceTool,
	st_blue: SurfaceTool,
	st_sky: SurfaceTool,
	st_sign: SurfaceTool,
	st_glow: SurfaceTool,
	static_body: StaticBody3D,
	p0: Vector3,
	p1: Vector3,
	width: float,
	tag: String
) -> void:
	var delta: Vector3 = p1 - p0
	var length: float = delta.length()
	var mid: Vector3 = (p0 + p1) * 0.5
	var yaw: float = atan2(delta.x, delta.z)

	# Platform slab (0.32 m high) + tactile yellow edge strip
	_add_oriented_box(st_conc, mid + Vector3(0.0, 0.16, 0.0), Vector3(width, 0.32, length), yaw)
	_add_oriented_box(st_yellow, mid + Vector3(0.0, 0.325, 0.0), Vector3(width - 0.16, 0.02, length - 0.2), yaw)

	# Steel posts & pitched cobalt/sky-blue canopy roof
	for t: float in [0.1, 0.5, 0.9]:
		var sp: Vector3 = p0.lerp(p1, t)
		_add_cylinder(st_cream, sp + Vector3(0.0, 0.32, 0.0), sp + Vector3(0.0, 3.20, 0.0), 0.10, 0.09, 8)
	_add_pitched_roof(st_sky, st_cream, mid + Vector3(0.0, 3.20, 0.0), width, length, 0.55, yaw)
	_add_oriented_box(st_blue, mid + Vector3(0.0, 3.16, 0.0), Vector3(width + 0.06, 0.16, length + 0.06), yaw)
	_add_oriented_box(st_glow, mid + Vector3(0.0, 3.10, 0.0), Vector3(0.32, 0.06, length - 1.2), yaw)
	_add_sign_board(st_sign, st_blue, mid + Vector3(0.0, 2.85, 0.0), Vector3(0.10, 0.55, 2.40), yaw)
	if static_body != null:
		_add_box_collider(static_body, "%sDeckCol" % tag, mid + Vector3(0.0, 0.16, 0.0), Vector3(width, 0.32, length))


func _add_pitched_roof(
	st_roof: SurfaceTool,
	st_soffit: SurfaceTool,
	center: Vector3,
	width: float,
	length: float,
	ridge_h: float,
	yaw: float
) -> void:
	var hw: float = width * 0.5
	var hl: float = length * 0.5
	var basis := Basis(Vector3.UP, yaw)
	var bl := center + basis * Vector3(-hw, 0.0, -hl)
	var br := center + basis * Vector3(hw, 0.0, -hl)
	var fl := center + basis * Vector3(-hw, 0.0, hl)
	var fr := center + basis * Vector3(hw, 0.0, hl)
	var rb := center + basis * Vector3(0.0, ridge_h, -hl)
	var rf := center + basis * Vector3(0.0, ridge_h, hl)

	_add_quad(st_roof, bl, rb, rf, fl)
	_add_quad(st_roof, rf, rb, br, fr)
	_add_quad(st_soffit, bl, fl, fr, br)
	_add_triangle(st_soffit, bl, br, rb)
	_add_triangle(st_soffit, fl, rf, fr)


func _add_sign_board(
	st_sign: SurfaceTool,
	st_frame: SurfaceTool,
	center: Vector3,
	size: Vector3,
	yaw: float
) -> void:
	_add_oriented_box(st_frame, center, size, yaw)
	var basis := Basis(Vector3.UP, yaw)
	var hz: float = size.z * 0.5 + 0.01
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	# Front & back UV-mapped sign faces along local +/-Z
	var f0 := center + basis * Vector3(-hx, -hy, hz)
	var f1 := center + basis * Vector3(-hx, hy, hz)
	var f2 := center + basis * Vector3(hx, hy, hz)
	var f3 := center + basis * Vector3(hx, -hy, hz)
	_add_quad_uv(st_sign, f0, f1, f2, f3, Vector2(0.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0))

	var b0 := center + basis * Vector3(hx, -hy, -hz)
	var b1 := center + basis * Vector3(hx, hy, -hz)
	var b2 := center + basis * Vector3(-hx, hy, -hz)
	var b3 := center + basis * Vector3(-hx, -hy, -hz)
	_add_quad_uv(st_sign, b0, b1, b2, b3, Vector2(0.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0))


func _create_landmark_root(node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	return root


func _create_static_body(parent: Node3D, node_name: String) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = LANDMARK_COLLISION_LAYER
	sb.collision_mask = 0
	parent.add_child(sb)
	return sb


func _create_emissive_group(parent: Node3D) -> Node3D:
	var em := Node3D.new()
	em.name = "NightEmissiveSurfaces"
	em.add_to_group("night_emissive_surfaces", true)
	parent.add_child(em)
	return em


func _add_box_collider(sb: StaticBody3D, col_name: String, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.name = col_name
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = center
	sb.add_child(cs)


func _add_saved_mesh_instance(parent: Node3D, node_name: String, mesh: ArrayMesh, res_filename: String) -> void:
	var res_path: String = LANDMARK_MODEL_DIR + res_filename
	var err: Error = ResourceSaver.save(mesh, res_path)
	if err != OK:
		push_error("landmark_builder: failed to save %s (err=%d)" % [res_path, err])
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = load(res_path) if err == OK else mesh
	if parent.is_in_group("night_emissive_surfaces"):
		mi.add_to_group("night_emissive_surfaces", true)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)


func _instantiate_hero_glb(root: Node3D, glb_id: String) -> bool:
	var glb_path: String = "%s%s.glb" % [HERO_GLB_DIR, glb_id]
	if not ResourceLoader.exists(glb_path):
		return false
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		return false
	var inst: Node3D = packed.instantiate() as Node3D
	if inst == null:
		return false
	inst.name = "VisualModel"
	root.add_child(inst)
	return true


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			return mi
	for child: Node in node.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


func _set_owner_recursive(node: Node, root: Node) -> void:
	for child: Node in node.get_children():
		child.owner = root
		# Do not overwrite owner inside nested PackedScene (.glb) instances.
		if child.scene_file_path.is_empty():
			_set_owner_recursive(child, root)


func _begin_surface() -> SurfaceTool:
	return PropMeshFactoryScript.begin_surface()


func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material, surf_name: String) -> void:
	PropMeshFactoryScript.commit_surface(mesh, st, mat, surf_name)


func _add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	PropMeshFactoryScript.add_triangle(st, a, b, c)


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	PropMeshFactoryScript.add_quad(st, p0, p1, p2, p3)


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
	PropMeshFactoryScript.add_quad_uv(st, p0, p1, p2, p3, uv0, uv1, uv2, uv3)


func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	PropMeshFactoryScript.add_box(st, center, size)


func _add_oriented_box(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float) -> void:
	PropMeshFactoryScript.add_oriented_box(st, center, size, yaw)


func _add_cylinder(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	r0: float,
	r1: float,
	sides: int
) -> void:
	PropMeshFactoryScript.add_tapered_cylinder(st, p0, p1, r0, r1, sides)


func _get_mat(
	key: String,
	color: Color,
	roughness: float,
	metallic: float,
	texture_candidates: Array[String] = []
) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	for filename: String in texture_candidates:
		var path: String = "res://assets/textures/world/" + filename
		if ResourceLoader.exists(path):
			var res: Resource = load(path)
			if res is Texture2D:
				mat.albedo_texture = res as Texture2D
				mat.albedo_color = color.lightened(0.25) if filename.begins_with("corniche_stone") else Color.WHITE
				break
	_materials[key] = mat
	return mat


func _get_vc_mat(key: String, roughness: float, metallic: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.roughness = roughness
	mat.metallic = metallic
	_materials[key] = mat
	return mat


func _get_vc_emissive_mat(key: String, energy: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = COL_WINDOW_WARM
	mat.emission_energy_multiplier = energy
	_materials[key] = mat
	return mat


func _get_emissive_mat(key: String, color: Color, energy: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	_materials[key] = mat
	return mat


func _ensure_dir(res_dir: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(res_dir)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
