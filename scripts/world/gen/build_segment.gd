extends SceneTree
## Headless segment synthesizer (Phase 3B, Passes A-F) for Alexandria Line (Godot 4.8).
##
## Usage:
##   Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/world/gen/build_segment.gd -- --segment seg_00_raml_terminus
##   Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/world/gen/build_segment.gd -- --all --build-world

const MeshBuildersScript := preload("res://scripts/world/gen/mesh_builders.gd")
const PropMeshFactoryScript := preload("res://scripts/world/gen/prop_mesh_factory.gd")
const BakedMultiMeshInstanceScript := preload("res://scripts/world/baked_multimesh_instance.gd")

const MANIFEST_PATH: String = "res://assets/map_data/blueprints/route_manifest.json"
const COMPILED_DIR: String = "res://assets/map_data/compiled/"
const GENERATED_MESH_DIR: String = "res://assets/models/world/generated/"
const SEGMENTS_SCENE_DIR: String = "res://scenes/world/segments/"
const PROP_DIR: String = "res://assets/models/world/props/"
const WORLD_SCENE_PATH: String = "res://scenes/world/alexandria_world.tscn"

const CHUNK_LEN_M: float = 100.0


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var target_segments: Array[String] = []
	var build_world: bool = false

	var i: int = 0
	while i < args.size():
		var arg: String = args[i]
		if arg == "--segment" and i + 1 < args.size():
			target_segments.append(args[i + 1])
			i += 2
			continue
		elif arg == "--all":
			target_segments = _load_active_segment_ids()
		elif arg == "--build-world":
			build_world = true
		i += 1

	if target_segments.is_empty():
		target_segments = _load_active_segment_ids()
		build_world = true

	var builders: RefCounted = MeshBuildersScript.new()
	for seg_id: String in target_segments:
		var ok: bool = _build_one_segment(seg_id, builders)
		if not ok:
			push_error("build_segment: failed building %s" % seg_id)
			quit(1)
			return

	if build_world:
		_build_alexandria_world_scene(_load_active_segment_ids())

	print("build_segment: completed successfully.")
	quit(0)


func _load_active_segment_ids() -> Array[String]:
	var manifest: Dictionary = _load_json(MANIFEST_PATH)
	var out: Array[String] = []
	for seg: Dictionary in manifest.get("segments", []):
		if bool(seg.get("active", true)):
			out.append(String(seg["segment_id"]))
	return out


func _build_one_segment(seg_id: String, builders: Variant) -> bool:
	var geo: Dictionary = _load_json(COMPILED_DIR + seg_id + ".geo.json")
	var placements: Dictionary = _load_json(COMPILED_DIR + seg_id + ".placements.json")
	if geo.is_empty() or placements.is_empty():
		return false

	var mesh_dir: String = GENERATED_MESH_DIR + seg_id + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(mesh_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SEGMENTS_SCENE_DIR))

	var root := Node3D.new()
	root.name = _to_pascal_case(seg_id)
	root.set_meta("segment_id", seg_id)
	var is_raml_sett: bool = (seg_id == "seg_00_raml_terminus")
	if is_raml_sett and not preload("res://scripts/world/raml/precinct_mount.gd").mount(root, geo, placements):
		root.free()
		return false

	var eastern := seg_id in ["seg_01_raml_to_qaed_ibrahim", "seg_02_qaed_ibrahim_to_azarita"]
	if eastern and not preload("res://scripts/world/east/mount.gd").mount(root, geo, placements):
		root.free()
		return false

	var spine: Dictionary = geo.get("corridor_spine", {})
	var ux_arr: Array = spine.get("unit_dir_xz", [0.8678, -0.4968])
	var qx_arr: Array = spine.get("qibly_normal_xz", [0.4968, 0.8678])
	var bx_arr: Array = spine.get("bahri_normal_xz", [-0.4968, -0.8678])
	var spine_dir := Vector2(float(ux_arr[0]), float(ux_arr[1])).normalized()
	var qibly_n := Vector2(float(qx_arr[0]), float(qx_arr[1])).normalized()
	var bahri_n := Vector2(float(bx_arr[0]), float(bx_arr[1])).normalized()

	var s_min: float = float(geo.get("s_min_m", 0.0))
	var s_max: float = float(geo.get("s_max_m", 200.0))
	var tor_y: float = float(geo.get("tor_y_m", 4.20))
	var sea_offshore: float = float(geo.get("sea_apron_offshore_m", 250.0))

	var chunk_ranges: Array[Vector2] = _compute_chunks(s_min, s_max)
	var _seen_ids: Dictionary = {}

	# Pass A: Terrain, Corniche Seawall/Parapet & Seafront Water
	var env_chunks := Node3D.new()
	env_chunks.name = "TerrainAndSea"
	_add_owned(root, env_chunks, root)

	var raw_coast: Array[Vector2] = []
	for pt: Array in geo.get("coastline_xz", []):
		raw_coast.append(Vector2(float(pt[0]), float(pt[1])))

	for ci: int in range(chunk_ranges.size()):
		var cr: Vector2 = chunk_ranges[ci]
		var coast_slice: Array[Vector2] = _slice_polyline_s(raw_coast, spine_dir, cr.x, cr.y)

		var sea_mesh: ArrayMesh = builders.build_sea_chunk_mesh(coast_slice, bahri_n, sea_offshore)
		if sea_mesh.get_surface_count() > 0:
			var sea_res: String = mesh_dir + "sea_chunk_%02d.res" % ci
			ResourceSaver.save(sea_mesh, sea_res)
			var sea_mi := MeshInstance3D.new()
			sea_mi.name = "SeaChunk_%02d" % ci
			sea_mi.mesh = load(sea_res) as Mesh
			sea_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sea_mi.visibility_range_end = 1100.0
			sea_mi.visibility_range_end_margin = 20.0
			sea_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			_add_owned(env_chunks, sea_mi, root)

		var ter_res_dict: Dictionary = builders.build_terrain_and_seawall_chunk(
			coast_slice, spine_dir, qibly_n, cr.x, cr.y, 115.0
		)
		var ter_mesh: ArrayMesh = ter_res_dict["mesh"] as ArrayMesh
		if ter_mesh.get_surface_count() > 0:
			var ter_path: String = mesh_dir + "terrain_chunk_%02d.res" % ci
			ResourceSaver.save(ter_mesh, ter_path)
			var ter_mi := MeshInstance3D.new()
			ter_mi.name = "TerrainChunk_%02d" % ci
			ter_mi.mesh = load(ter_path) as Mesh
			ter_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ter_mi.visibility_range_end = 1100.0
			ter_mi.visibility_range_end_margin = 20.0
			ter_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			_add_owned(env_chunks, ter_mi, root)

			# Ground collider (Layer 1 WorldStatic + Layer 4 TrafficAndNPC)
			var g_tris: PackedVector3Array = ter_res_dict["ground_tris"]
			if g_tris.size() >= 3:
				_add_trimesh_body(ter_mi, "GroundCollider", g_tris, 9, root)
			# Seawall & parapet collider (Layer 1 WorldStatic + Layer 5 CameraBlocker)
			var sw_tris: PackedVector3Array = ter_res_dict["seawall_tris"]
			if sw_tris.size() >= 3:
				_add_trimesh_body(ter_mi, "SeawallCollider", sw_tris, 17, root)

	# Pass B: Roads, Grooved/Ballasted Rails, and Logical Path3D Curve3D Edges
	var rail_road_grp := Node3D.new()
	rail_road_grp.name = "RoadsAndTracks"
	_add_owned(root, rail_road_grp, root)

	for ci: int in range(chunk_ranges.size()):
		var cr: Vector2 = chunk_ranges[ci]
		var roads_slice: Array = _slice_items_by_s(geo.get("roads", []), spine_dir, cr.x, cr.y)
		if not roads_slice.is_empty():
			# One node per OSM road (selectable / re-texturable in the editor).
			for rd: Dictionary in roads_slice:
				var rid: String = String(rd.get("road_id", "road"))
				if _seen_ids.has("r_" + rid):
					continue
				_seen_ids["r_" + rid] = true
				var rd_dict: Dictionary = builders.build_roads_chunk_mesh([rd])
				var rd_mesh: ArrayMesh = rd_dict["mesh"] as ArrayMesh
				if rd_mesh.get_surface_count() > 0:
					var rd_path: String = mesh_dir + "road_%s.res" % rid
					ResourceSaver.save(rd_mesh, rd_path)
					var rd_mi := MeshInstance3D.new()
					rd_mi.name = "Road_" + rid
					rd_mi.set_meta("osm_way_id", int(rd.get("osm_way_id", 0) if rd.get("osm_way_id") != null else 0))
					rd_mi.mesh = load(rd_path) as Mesh
					rd_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var rd_hw: String = String(rd.get("highway", "residential"))
					var rd_is_main: bool = bool(rd.get("is_corniche", false)) or (rd_hw in ["primary", "secondary", "trunk", "tertiary"])
					rd_mi.visibility_range_end = 460.0 if rd_is_main else 200.0
					rd_mi.visibility_range_end_margin = 20.0
					rd_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					_add_owned(rail_road_grp, rd_mi, root)
					var rd_tris: PackedVector3Array = rd_dict["tris"]
					if rd_tris.size() >= 3:
						_add_trimesh_body(rd_mi, "RoadCollider", rd_tris, 9, root)

		var tracks_slice: Array = _slice_items_by_s(geo.get("tracks", []), spine_dir, cr.x, cr.y)
		if not tracks_slice.is_empty():
			for trk: Dictionary in tracks_slice:
				var teid: String = String(trk.get("edge_id", "track"))
				if _seen_ids.has("t_" + teid):
					continue
				_seen_ids["t_" + teid] = true
				var tr_mesh: ArrayMesh = builders.build_tracks_chunk_mesh([trk], is_raml_sett)
				if tr_mesh.get_surface_count() > 0:
					var tr_path: String = mesh_dir + "track_%s.res" % teid
					ResourceSaver.save(tr_mesh, tr_path)
					var tr_mi := MeshInstance3D.new()
					tr_mi.name = "Track_" + teid
					tr_mi.mesh = load(tr_path) as Mesh
					tr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					tr_mi.visibility_range_end = 360.0
					tr_mi.visibility_range_end_margin = 20.0
					tr_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					_add_owned(rail_road_grp, tr_mi, root)

	# Logical Path3D Track Edges (decoupled from baked visual rail chunks)
	var track_paths_grp := Node3D.new()
	track_paths_grp.name = "TrackPaths"
	_add_owned(root, track_paths_grp, root)
	for tr: Dictionary in geo.get("tracks", []):
		var edge_id: String = String(tr["edge_id"])
		var path_node := Path3D.new()
		path_node.name = edge_id
		path_node.set_meta("edge_id", edge_id)
		path_node.set_meta("osm_way_id", int(tr.get("osm_way_id", 0)))
		path_node.set_meta("role", String(tr.get("role", "")))
		path_node.set_meta("line_type", String(tr.get("line_type", "RAML")))
		path_node.add_to_group("track_edges")
		var curve := Curve3D.new()
		curve.bake_interval = float(tr.get("bake_interval_m", 0.5))
		for pt_arr: Array in tr.get("points_xyz", []):
			curve.add_point(Vector3(float(pt_arr[0]), float(pt_arr[1]) - 0.03, float(pt_arr[2])))
		path_node.curve = curve
		_add_owned(track_paths_grp, path_node, root)

	# Pass C: Chunked 3D Buildings + ConvexPolygonShape3D Colliders (Layer 1 + Layer 5 CameraBlocker)
	var bldg_grp := Node3D.new()
	bldg_grp.name = "Buildings"
	_add_owned(root, bldg_grp, root)
	var all_bldgs: Array = geo.get("buildings", [])
	for ci: int in range(chunk_ranges.size()):
		var cr: Vector2 = chunk_ranges[ci]
		var b_slice: Array = []
		for b: Dictionary in all_bldgs:
			var c_s: float = _poly_center_s(b.get("polygon_xz", []), spine_dir)
			if c_s >= cr.x and c_s < cr.y:
				b_slice.append(b)
		if b_slice.is_empty():
			continue
		# One MeshInstance3D + collider per building (named by building_id).
		for b: Dictionary in b_slice:
			var bid: String = String(b.get("building_id", "bldg"))
			if _seen_ids.has("b_" + bid):
				continue
			_seen_ids["b_" + bid] = true
			var b_mesh: ArrayMesh = builders.build_buildings_chunk_mesh([b])
			if b_mesh.get_surface_count() == 0:
				continue
			var b_path: String = mesh_dir + "bldg_%s.res" % bid
			ResourceSaver.save(b_mesh, b_path)
			var b_mi := MeshInstance3D.new()
			b_mi.name = "Bldg_" + bid
			b_mi.set_meta("osm_way_id", int(b.get("osm_way_id", 0) if b.get("osm_way_id") != null else 0))
			b_mi.set_meta("height_m", float(b.get("height_m", 0.0)))
			b_mi.mesh = load(b_path) as Mesh
			var b_tier: String = String(b.get("detail_tier", "full"))
			var b_height: float = float(b.get("height_m", 16.0))
			var b_is_full: bool = (b_tier == "full")
			b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if b_is_full else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_mi.visibility_range_end = (560.0 if b_height >= 14.0 else 420.0) if b_is_full else 320.0
			b_mi.visibility_range_end_margin = 20.0
			b_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			_add_owned(bldg_grp, b_mi, root)

			# Exact convex footprint collider on Layer 1 (WorldStatic) + Layer 5 (CameraBlocker) = 17
			var sb := StaticBody3D.new()
			sb.name = "Body"
			sb.collision_layer = 17
			sb.collision_mask = 0
			_add_owned(b_mi, sb, root)
			_add_building_convex_collider(sb, b, root)

	# Pass D: Platforms, Crossed-Quad Catenary Wires, and Hero Landmarks
	var plat_grp := Node3D.new()
	plat_grp.name = "Platforms"
	_add_owned(root, plat_grp, root)
	for plat: Dictionary in placements.get("platforms", []):
		if is_raml_sett or eastern:
			break # The editable decks replace the baked platforms. Keep the zone below.
		var pid: String = String(plat["platform_id"])
		var p_mesh: ArrayMesh = builders.build_platform_mesh(plat)
		var p_path: String = mesh_dir + "platform_%s.res" % pid
		ResourceSaver.save(p_mesh, p_path)
		var c_arr: Array = plat["center_xyz"]
		var p_node := Node3D.new()
		p_node.name = "Platform_" + _to_pascal_case(pid)
		p_node.position = Vector3(float(c_arr[0]), float(c_arr[1]), float(c_arr[2]))
		_add_owned(plat_grp, p_node, root)

		var p_mi := MeshInstance3D.new()
		p_mi.name = "DeckMesh"
		p_mi.mesh = load(p_path) as Mesh
		p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(plat.get("has_canopy", false)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p_mi.visibility_range_end = 900.0
		p_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_add_owned(p_node, p_mi, root)

		# Platform collider: WorldStatic (1) + TrafficAndNPC (8) + CameraBlocker (16) = 25
		var t_arr: Array = plat["tangent_xz"]
		var yaw: float = atan2(float(t_arr[0]), float(t_arr[1]))
		var sb_plat := StaticBody3D.new()
		sb_plat.name = "PlatformCollider"
		sb_plat.collision_layer = 25
		sb_plat.collision_mask = 0
		var col_shape := CollisionShape3D.new()
		col_shape.name = "BoxShape"
		var box := BoxShape3D.new()
		box.size = Vector3(float(plat["width_m"]), float(plat["height_above_tor_m"]), float(plat["length_m"]))
		col_shape.shape = box
		col_shape.position = Vector3(0.0, float(plat["height_above_tor_m"]) * 0.5, 0.0)
		col_shape.rotation.y = yaw
		_add_owned(p_node, sb_plat, root)
		_add_owned(sb_plat, col_shape, root)

		# Bilingual station sign board along platform
		var sign_tex_path: String = "res://assets/textures/world/sign_%s.png" % String(plat["station_id"])
		if ResourceLoader.exists(sign_tex_path):
			var sign_mi := MeshInstance3D.new()
			sign_mi.name = "StationSignBoard"
			var quad := QuadMesh.new()
			quad.size = Vector2(3.6, 0.9)
			var smat := StandardMaterial3D.new()
			smat.albedo_texture = load(sign_tex_path) as Texture2D
			smat.roughness = 0.55
			smat.cull_mode = BaseMaterial3D.CULL_DISABLED
			quad.material = smat
			sign_mi.mesh = quad
			var out_arr: Array = plat["outward_normal_xz"]
			sign_mi.position = Vector3(float(out_arr[0]) * 0.4, 2.35, float(out_arr[1]) * 0.4)
			sign_mi.rotation.y = yaw + PI * 0.5
			sign_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_owned(p_node, sign_mi, root)

	# StationZones (1 per unique station_id in segment, Area3D on Layer 3 TramSensors)
	var seen_stations: Dictionary = {}
	for plat: Dictionary in placements.get("platforms", []):
		var st_id: String = String(plat["station_id"])
		if seen_stations.has(st_id) and not eastern:
			continue
		var sz := StationZone.new()
		sz.name = "StationZone_" + _to_pascal_case(st_id)
		sz.station_id = st_id
		sz.station_name_en = String(plat.get("name_en", st_id))
		sz.station_name_ar = String(plat.get("name_ar", st_id))
		sz.platform_length_m = float(plat.get("length_m", 48.0))
		sz.platform_side = String(plat.get("side", "BAHRI"))
		var c_arr: Array = plat["center_xyz"]
		var nx_arr: Array = plat["outward_normal_xz"]
		var t_arr: Array = plat["tangent_xz"]
		# Shift sensor center back over the served track centerline
		var track_shift: float = float(plat["coping_offset_m"]) + float(plat["width_m"]) * 0.5
		sz.position = Vector3(
			float(c_arr[0]) - float(nx_arr[0]) * track_shift,
			tor_y + 1.5,
			float(c_arr[2]) - float(nx_arr[1]) * track_shift
		)
		sz.rotation.y = atan2(float(t_arr[0]), float(t_arr[1]))
		if is_raml_sett:
			var precinct := root.get_node("RamlPrecinct") as Node3D
			sz.position = precinct.transform * Vector3(25, 1.5, 0)
			sz.rotation.y = precinct.rotation.y + PI / 2
		var sz_shape := CollisionShape3D.new()
		sz_shape.name = "StopVolume"
		var sz_box := BoxShape3D.new()
		sz_box.size = Vector3(4.5, 4.0, float(plat.get("length_m", 48.0)))
		sz_shape.shape = sz_box
		# Staggered platforms share one station ID, with a volume per track.
		if seen_stations.has(st_id):
			var first: StationZone = seen_stations[st_id]
			sz_shape.transform = first.transform.affine_inverse() * sz.transform
			sz_shape.name = "StopVolume_" + str(plat.platform_id)
			_add_owned(first, sz_shape, root)
			sz.free()
			continue
		seen_stations[st_id] = sz
		_add_owned(plat_grp, sz, root)
		_add_owned(sz, sz_shape, root)

	# Crossed-quad catenary wire chunks (NEVER PRIMITIVE_LINES, cast_shadow OFF, visibility 260 m)
	var wires_grp := Node3D.new()
	wires_grp.name = "CatenaryWires"
	_add_owned(root, wires_grp, root)
	var all_wires: Array = placements.get("wire_spans", [])
	for ci: int in range(chunk_ranges.size()):
		var cr: Vector2 = chunk_ranges[ci]
		var w_slice: Array = []
		for ws: Dictionary in all_wires:
			var cs: Array = ws["contact_start_xyz"]
			var s_pos: float = Vector2(float(cs[0]), float(cs[2])).dot(spine_dir)
			if s_pos >= cr.x and s_pos < cr.y:
				w_slice.append(ws)
		if w_slice.is_empty():
			continue
		var w_mesh: ArrayMesh = builders.build_wires_chunk_mesh(w_slice)
		if w_mesh.get_surface_count() > 0:
			var w_path: String = mesh_dir + "wires_chunk_%02d.res" % ci
			ResourceSaver.save(w_mesh, w_path)
			var w_mi := MeshInstance3D.new()
			w_mi.name = "WiresChunk_%02d" % ci
			w_mi.mesh = load(w_path) as Mesh
			w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			w_mi.visibility_range_end = 260.0
			w_mi.visibility_range_end_margin = 20.0
			w_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			_add_owned(wires_grp, w_mi, root)

	# Hero Landmarks (instantiated scenes; NEVER touch children's owner!)
	var lm_grp := Node3D.new()
	lm_grp.name = "HeroLandmarks"
	_add_owned(root, lm_grp, root)
	for lm: Dictionary in geo.get("landmarks", []):
		var sc_path: String = String(lm.get("scene_path", ""))
		if not ResourceLoader.exists(sc_path):
			push_warning("Missing landmark scene: %s" % sc_path)
			continue
		var packed: PackedScene = load(sc_path) as PackedScene
		if packed == null:
			continue
		var inst: Node3D = packed.instantiate() as Node3D
		inst.name = _to_pascal_case(String(lm["landmark_id"]))
		var orig: Array = lm.get("origin_xz", [0.0, 0.0])
		inst.position = Vector3(float(orig[0]), tor_y, float(orig[1]))
		inst.rotation_degrees.y = float(lm.get("rotation_y_deg", 0.0))
		lm_grp.add_child(inst)
		inst.owner = root
		_apply_visibility_range_recursive(inst, 1100.0)

	# Pass E: MultiMeshInstance3D Prop Containers (use_colors/custom_data BEFORE instance_count, explicit custom_aabb)
	var props_grp := Node3D.new()
	props_grp.name = "StreetscapeProps"
	_add_owned(root, props_grp, root)

	var masts_center: Array = []
	var masts_side: Array = []
	for m: Dictionary in placements.get("catenary_masts", []):
		if String(m.get("kind", "")) == "center_twin_cantilever":
			masts_center.append(m)
		else:
			masts_side.append(m)

	_spawn_multimesh(props_grp, root, "CatenaryMastsCenter", PROP_DIR + "catenary_mast_center.res", masts_center, 320.0, true, false)
	_spawn_multimesh(props_grp, root, "CatenaryMastsSide", PROP_DIR + "catenary_mast_side.res", masts_side, 320.0, true, false)

	var corniche_lamps: Array = []
	var corridor_lamps: Array = []
	var lamp_cones: Array = []
	for sl: Dictionary in placements.get("streetlamps", []):
		var p_arr: Array = sl["pos_xyz"]
		var yaw: float = float(sl.get("yaw_rad", 0.0))
		if String(sl.get("kind", "")) == "corniche_double_lantern":
			corniche_lamps.append(sl)
			for s_off: float in [-1.14, 1.14]:
				var local_off := Vector3(s_off, 0.0, 0.0).rotated(Vector3.UP, yaw)
				lamp_cones.append({
					"pos_xyz": [float(p_arr[0]) + local_off.x, float(p_arr[1]), float(p_arr[2]) + local_off.z],
					"yaw_rad": yaw,
				})
		else:
			corridor_lamps.append(sl)
			var local_off := Vector3(-2.05, 1.2, 0.0).rotated(Vector3.UP, yaw)
			lamp_cones.append({
				"pos_xyz": [float(p_arr[0]) + local_off.x, float(p_arr[1]) + local_off.y, float(p_arr[2]) + local_off.z],
				"yaw_rad": yaw,
			})

	_spawn_multimesh(props_grp, root, "CornicheDoubleLanterns", PROP_DIR + "corniche_double_lantern.res", corniche_lamps, 280.0, true, false)
	_spawn_multimesh(props_grp, root, "CorridorStreetlamps", PROP_DIR + "corridor_streetlamp.res", corridor_lamps, 280.0, true, false)
	_spawn_multimesh(props_grp, root, "LampLightCones", PROP_DIR + "lamp_cone_volume.res", lamp_cones, 180.0, false, false)

	_spawn_multimesh(props_grp, root, "DatePalms", PROP_DIR + "date_palm.res", placements.get("palms", []), 480.0, true, false)
	_spawn_multimesh(props_grp, root, "ConcreteTetrapods", PROP_DIR + "concrete_tetrapod.res", placements.get("tetrapods", []), 450.0, false, true)
	_spawn_multimesh(props_grp, root, "CornicheParapetPiers", PROP_DIR + "corniche_parapet_pier.res", placements.get("parapet_piers", []), 450.0, false, false)
	_spawn_multimesh(props_grp, root, "Bollards", PROP_DIR + "bollard.res", placements.get("bollards", []), 150.0, false, false)
	_spawn_multimesh(props_grp, root, "ShopfrontAwnings", PROP_DIR + "shopfront_awning.res", placements.get("awnings", []), 150.0, false, false)

	var tanks: Array = []
	var acs: Array = []
	for rt: Dictionary in placements.get("rooftop_clutter", []):
		if String(rt.get("kind", "")) == "water_tank":
			tanks.append(rt)
		else:
			acs.append(rt)
	_spawn_multimesh(props_grp, root, "RooftopWaterTanks", PROP_DIR + "rooftop_water_tank.res", tanks, 150.0, false, false)
	_spawn_multimesh(props_grp, root, "RooftopACUnits", PROP_DIR + "rooftop_ac_unit.res", acs, 150.0, false, false)

	var taxis: Array = []
	var sedans: Array = []
	for pc: Dictionary in placements.get("parked_cars", []):
		if String(pc.get("kind", "")) == "alex_taxi":
			taxis.append(pc)
		else:
			sedans.append(pc)
	_spawn_multimesh(props_grp, root, "ParkedTaxis", PROP_DIR + "parked_car_taxi.res", taxis, 180.0, false, false)
	_spawn_multimesh(props_grp, root, "ParkedSedans", PROP_DIR + "parked_car_sedan.res", sedans, 180.0, false, false)

	# Pass F: Domain Switches + ManualSwitchLevers + TrafficOfficerControllers + TramSpawnPoints
	var ops_grp := Node3D.new()
	ops_grp.name = "OperationsAndSpawns"
	_add_owned(root, ops_grp, root)

	var base_mesh: Mesh = load(PROP_DIR + "switch_lever_base.res") as Mesh
	var arm_mesh: Mesh = load(PROP_DIR + "switch_lever_arm.res") as Mesh
	for sw_d: Dictionary in placements.get("switch_levers", []):
		var sw_id: String = String(sw_d["switch_id"])
		var ts := TrackSwitch.new()
		ts.name = "TrackSwitch_" + _to_pascal_case(sw_id)
		ts.switch_id = sw_id
		ts.osm_node_id = int(sw_d.get("osm_node_id", 0))
		ts.set_meta("junction_name", String(sw_d.get("junction_name", sw_id)))
		ts.straight_edge_id = "%s__bahri_main_trunk" % seg_id
		ts.diverging_edge_id = "%s__qaed_ibrahim_loop" % seg_id if seg_id == "seg_01_raml_to_qaed_ibrahim" else "%s__raml_stub_bay_2" % seg_id
		var sp_arr: Array = sw_d["switch_pos_xyz"]
		ts.position = Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2]))
		_add_owned(ops_grp, ts, root)

		var lever := ManualSwitchLever.new()
		lever.name = "ManualSwitchLever_" + _to_pascal_case(sw_id)
		lever.switch_id = sw_id
		var lp_arr: Array = sw_d["lever_pos_xyz"]
		lever.position = Vector3(float(lp_arr[0]), float(lp_arr[1]), float(lp_arr[2]))
		lever.rotation.y = float(sw_d.get("yaw_rad", 0.0))
		_add_owned(ops_grp, lever, root)
		lever.target_switch_path = NodePath("../" + ts.name)

		var mi_base := MeshInstance3D.new()
		mi_base.name = "Base"
		mi_base.mesh = base_mesh
		mi_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_base.visibility_range_end = 260.0
		mi_base.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_add_owned(lever, mi_base, root)

		var mi_arm := MeshInstance3D.new()
		mi_arm.name = "LeverArm"
		mi_arm.mesh = arm_mesh
		mi_arm.position = Vector3(0.0, 0.22, 0.0)
		mi_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_arm.visibility_range_end = 260.0
		mi_arm.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_add_owned(lever, mi_arm, root)

	var kiosk_mesh: Mesh = load(PROP_DIR + "traffic_officer_kiosk.res") as Mesh
	var fig_mesh: Mesh = load(PROP_DIR + "traffic_officer_figure.res") as Mesh
	for off_d: Dictionary in placements.get("traffic_officers", []):
		var cid: String = String(off_d["crossing_id"])
		var ctrl := TrafficOfficerController.new()
		ctrl.name = "TrafficOfficer_" + _to_pascal_case(cid)
		ctrl.crossing_id = cid
		ctrl.crossing_name_en = String(off_d.get("name_en", cid))
		ctrl.crossing_name_ar = String(off_d.get("name_ar", cid))
		var op_arr: Array = off_d["officer_pos_xyz"]
		ctrl.position = Vector3(float(op_arr[0]), float(op_arr[1]), float(op_arr[2]))
		ctrl.rotation.y = float(off_d.get("yaw_rad", 0.0))
		_add_owned(ops_grp, ctrl, root)

		var mi_kiosk := MeshInstance3D.new()
		mi_kiosk.name = "Kiosk"
		mi_kiosk.mesh = kiosk_mesh
		mi_kiosk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_kiosk.visibility_range_end = 300.0
		mi_kiosk.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_add_owned(ctrl, mi_kiosk, root)

		var mi_fig := MeshInstance3D.new()
		mi_fig.name = "OfficerArms"
		mi_fig.mesh = fig_mesh
		mi_fig.position = Vector3(0.0, 0.24, 0.0)
		mi_fig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_fig.visibility_range_end = 300.0
		mi_fig.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		_add_owned(ctrl, mi_fig, root)

	for sp_d: Dictionary in placements.get("spawn_points", []):
		var sp := TramSpawnPoint.new()
		sp.name = "Spawn_" + _to_pascal_case(String(sp_d["spawn_id"]))
		sp.spawn_id = String(sp_d["spawn_id"])
		sp.route_id = String(sp_d["route_id"])
		sp.edge_id = String(sp_d["edge_id"])
		sp.start_offset_m = float(sp_d["start_offset_m"])
		sp.direction = int(sp_d["direction"])
		sp.line_type = String(sp_d["line_type"])
		var pos_arr: Array = sp_d["pos_xyz"]
		sp.position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		_add_owned(ops_grp, sp, root)

	var packed_seg := PackedScene.new()
	var err: Error = packed_seg.pack(root)
	if err != OK:
		push_error("Failed packing %s: %s" % [seg_id, error_string(err)])
		root.free()
		return false

	var seg_scene_path: String = SEGMENTS_SCENE_DIR + seg_id + ".tscn"
	ResourceSaver.save(packed_seg, seg_scene_path)
	root.free()
	print("build_segment: packed %s" % seg_scene_path)
	return true


func _build_alexandria_world_scene(seg_ids: Array[String]) -> void:
	var world := Node3D.new()
	world.name = "AlexandriaWorld"

	var env_rig := EnvironmentRig.new()
	env_rig.name = "EnvironmentRig"
	_add_owned(world, env_rig, world)

	var tgm := TrackGraphManager.new()
	tgm.name = "TrackGraphManager"
	_add_owned(world, tgm, world)

	var streamer := CorridorStreamer.new()
	streamer.name = "CorridorStreamer"
	_add_owned(world, streamer, world)

	for sid: String in seg_ids:
		var seg_path: String = SEGMENTS_SCENE_DIR + sid + ".tscn"
		if not ResourceLoader.exists(seg_path):
			continue
		var packed: PackedScene = load(seg_path) as PackedScene
		var inst: Node3D = packed.instantiate() as Node3D
		streamer.add_child(inst)
		inst.owner = world

	tgm.search_root_path = NodePath("../CorridorStreamer")
	streamer.track_graph_manager_path = NodePath("../TrackGraphManager")

	var packed_world := PackedScene.new()
	packed_world.pack(world)
	ResourceSaver.save(packed_world, WORLD_SCENE_PATH)
	world.free()
	print("build_segment: packed %s" % WORLD_SCENE_PATH)


func _spawn_multimesh(
	parent: Node3D,
	owner_root: Node,
	node_name: String,
	mesh_path: String,
	items: Array,
	vis_end: float,
	cast_shadows: bool,
	use_3d_rot: bool
) -> void:
	if items.is_empty() or not ResourceLoader.exists(mesh_path):
		return
	var mesh: Mesh = load(mesh_path) as Mesh
	if mesh == null:
		return

	var mm := MultiMesh.new()
	mm.mesh = mesh
	# Configure format flags strictly BEFORE setting instance_count
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.use_custom_data = false
	mm.instance_count = items.size()

	var xforms: Array[Transform3D] = []
	var min_pt := Vector3(1e9, 1e9, 1e9)
	var max_pt := Vector3(-1e9, -1e9, -1e9)
	for i: int in range(items.size()):
		var item: Dictionary = items[i]
		var p_arr: Array = item["pos_xyz"]
		var pos := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		var scale_f: float = float(item.get("scale", 1.0))
		var basis := Basis.IDENTITY
		if use_3d_rot and item.has("rot_xyz"):
			var r_arr: Array = item["rot_xyz"]
			basis = Basis.from_euler(Vector3(float(r_arr[0]), float(r_arr[1]), float(r_arr[2])))
		else:
			basis = Basis(Vector3.UP, float(item.get("yaw_rad", 0.0)))
		basis = basis.scaled(Vector3.ONE * scale_f)
		var xf := Transform3D(basis, pos)
		mm.set_instance_transform(i, xf)
		xforms.append(xf)
		min_pt = min_pt.min(pos)
		max_pt = max_pt.max(pos)

	var mmi: MultiMeshInstance3D = BakedMultiMeshInstanceScript.new() as MultiMeshInstance3D
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.set("baked_transforms", xforms)
	mmi.custom_aabb = AABB(min_pt - Vector3(6.0, 4.0, 6.0), (max_pt - min_pt) + Vector3(12.0, 22.0, 12.0))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 20.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	_add_owned(parent, mmi, owner_root)


func _add_trimesh_body(parent: Node3D, node_name: String, tris: PackedVector3Array, col_layer: int, owner_root: Node) -> void:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = col_layer
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(tris)
	cs.shape = shape
	_add_owned(parent, sb, owner_root)
	_add_owned(sb, cs, owner_root)


func _add_building_convex_collider(sb: StaticBody3D, b: Dictionary, owner_root: Node) -> void:
	var poly_raw: Array = b.get("polygon_xz", [])
	if poly_raw.size() < 3:
		return
	var base_y: float = float(b.get("base_y", 4.20))
	var h: float = float(b.get("height_m", 16.0))
	var pts := PackedVector3Array()
	for pt: Array in poly_raw:
		var x: float = float(pt[0])
		var z: float = float(pt[1])
		pts.append(Vector3(x, base_y, z))
		pts.append(Vector3(x, base_y + h, z))
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.name = String(b.get("building_id", "Bldg"))
	cs.shape = shape
	_add_owned(sb, cs, owner_root)


func _compute_chunks(s_min: float, s_max: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var cur: float = s_min
	while cur < s_max - 0.1:
		var nxt: float = minf(s_max, cur + CHUNK_LEN_M)
		if s_max - nxt < 35.0:
			nxt = s_max
		out.append(Vector2(cur, nxt))
		cur = nxt
	return out


func _slice_polyline_s(pts: Array[Vector2], spine_dir: Vector2, s0: float, s1: float) -> Array[Vector2]:
	var pieces: Array = _slice_polyline_pieces(pts, spine_dir, s0, s1)
	var out: Array[Vector2] = []
	for piece: Array in pieces:
		for p: Vector2 in piece:
			if out.is_empty() or out[out.size() - 1].distance_to(p) > 0.05:
				out.append(p)
	return out


func _slice_polyline_pieces(pts: Array[Vector2], spine_dir: Vector2, s0: float, s1: float) -> Array:
	if pts.size() < 2:
		return []
	var pieces: Array = []
	var cur: Array[Vector2] = []
	for i: int in range(pts.size()):
		var p: Vector2 = pts[i]
		var sp: float = p.dot(spine_dir)
		var inside: bool = (sp >= s0 - 0.01 and sp <= s1 + 0.01)
		if i > 0:
			var prev: Vector2 = pts[i - 1]
			var sprev: float = prev.dot(spine_dir)
			var hits: Array[Vector2] = []
			for thr: float in [s0, s1]:
				if (sprev < thr and sp > thr) or (sprev > thr and sp < thr):
					var t: float = (thr - sprev) / (sp - sprev)
					hits.append(prev.lerp(p, t))
			if hits.size() == 2 and prev.distance_to(hits[1]) < prev.distance_to(hits[0]):
				var tmp: Vector2 = hits[0]
				hits[0] = hits[1]
				hits[1] = tmp
			for h: Vector2 in hits:
				if cur.is_empty() or cur[cur.size() - 1].distance_to(h) > 0.05:
					cur.append(h)
				if not inside and cur.size() >= 2:
					pieces.append(cur)
					cur = []
		if inside:
			if cur.is_empty() or cur[cur.size() - 1].distance_to(p) > 0.05:
				cur.append(p)
		elif not cur.is_empty():
			if cur.size() >= 2:
				pieces.append(cur)
			cur = []
	if cur.size() >= 2:
		pieces.append(cur)
	return pieces


func _slice_items_by_s(items: Array, spine_dir: Vector2, s0: float, s1: float) -> Array:
	var out: Array = []
	for item: Dictionary in items:
		var raw_pts: Array = item.get("points_xyz", [])
		if raw_pts.size() < 2:
			continue
		var pts2: Array[Vector2] = []
		var y_val: float = float(raw_pts[0][1])
		for pa: Array in raw_pts:
			pts2.append(Vector2(float(pa[0]), float(pa[2])))
		var pieces: Array = _slice_polyline_pieces(pts2, spine_dir, s0, s1)
		for clipped: Array in pieces:
			if clipped.size() >= 2:
				var copy_item: Dictionary = item.duplicate(false)
				var pts3: Array = []
				for p: Vector2 in clipped:
					pts3.append([p.x, y_val, p.y])
				copy_item["points_xyz"] = pts3
				out.append(copy_item)
	return out


func _poly_center_s(poly_raw: Array, spine_dir: Vector2) -> float:
	if poly_raw.is_empty():
		return 0.0
	var cen := Vector2.ZERO
	for pt: Array in poly_raw:
		cen += Vector2(float(pt[0]), float(pt[1]))
	cen /= float(poly_raw.size())
	return cen.dot(spine_dir)


func _apply_visibility_range_recursive(node: Node, vis_end: float) -> void:
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		if gi.visibility_range_end <= 0.0:
			gi.visibility_range_end = vis_end
			gi.visibility_range_end_margin = 20.0
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	for child: Node in node.get_children():
		_apply_visibility_range_recursive(child, vis_end)


func _add_owned(parent: Node, child: Node, owner_root: Node) -> void:
	parent.add_child(child)
	child.owner = owner_root


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Missing JSON file: %s" % path)
		return {}
	var txt: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _to_pascal_case(snake: String) -> String:
	var parts: PackedStringArray = snake.split("_", false)
	var res: String = ""
	for p: String in parts:
		if not p.is_empty():
			res += p.substr(0, 1).to_upper() + p.substr(1)
	return res
