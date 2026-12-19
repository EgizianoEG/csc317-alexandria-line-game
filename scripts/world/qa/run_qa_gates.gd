extends SceneTree
## Headless Automated QA Verifier (Gates 1-4) for Alexandria Line (Godot 4.8).
##
## Usage:
##   Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/world/qa/run_qa_gates.gd

const WORLD_SCENE_PATH: String = "res://scenes/world/alexandria_world.tscn"
const COMPILED_DIR: String = "res://assets/map_data/compiled/"
const QA_OUT_DIR: String = "res://assets/map_data/qa/"
const RamlMount := preload("res://scripts/world/raml/precinct_mount.gd")

const SEGMENTS: Array[String] = [
	"seg_00_raml_terminus",
	"seg_01_raml_to_qaed_ibrahim",
	"seg_02_qaed_ibrahim_to_azarita",
]

const EXPECTED_STATIONS: Array[String] = ["raml_station", "qaed_ibrahim", "azarita"]
const EXPECTED_SWITCHES: Array[String] = [
	"sw_raml_stub_south",
	"sw_raml_throat_west",
	"sw_raml_throat_bahri_east",
	"sw_raml_throat_qibly_east",
	"sw_qaed_loop_west_bahri",
	"sw_qaed_loop_west_qibly",
	"sw_qaed_loop_east_entry",
]
const EXPECTED_OFFICERS: Array[String] = [
	"xing_safeya_zaghloul",
	"xing_qaed_ibrahim_plaza",
	"xing_champollion",
]


func _init() -> void:
	call_deferred("_run_all_gates")


func _run_all_gates() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(QA_OUT_DIR))

	var packed_world: PackedScene = load(WORLD_SCENE_PATH) as PackedScene
	if packed_world == null:
		push_error("QA FAIL: Could not load %s" % WORLD_SCENE_PATH)
		quit(1)
		return

	var source_world: Node = packed_world.instantiate()
	root.add_child(source_world)
	await process_frame
	await physics_frame

	var world: Node = source_world
	var tgm: TrackGraphManager = world.get_node_or_null("TrackGraphManager") as TrackGraphManager if world != null else null
	if tgm == null:
		push_error("QA FAIL: TrackGraphManager not found under AlexandriaWorld")
		quit(1)
		return
	tgm.rebuild_index()

	var gate2: Dictionary = _verify_gate2_seams(tgm)
	var gate3: Dictionary = _verify_gate3_contract(world, tgm)
	var gate4: Dictionary = _verify_gate4_static(world)

	var all_pass: bool = bool(gate2["pass"]) and bool(gate3["pass"]) and bool(gate4["pass"])
	var summary_segments: Dictionary = {}

	for sid: String in SEGMENTS:
		var gate1: Dictionary = _verify_gate1_clearance(sid, tgm)
		if not bool(gate1["pass"]):
			all_pass = false
		var seg_report := {
			"segment_id": sid,
			"gate_1_clearance": gate1,
			"gate_2_seams": gate2,
			"gate_3_contract": gate3,
			"gate_4_gl_compat_static": gate4,
			"overall_static_status": "PASS" if (bool(gate1["pass"]) and bool(gate2["pass"]) and bool(gate3["pass"]) and bool(gate4["pass"])) else "FAIL",
		}
		summary_segments[sid] = seg_report
		_write_json(QA_OUT_DIR + "qa_report_%s.json" % sid, seg_report)

	var summary := {
		"status": "PASS" if all_pass else "FAIL",
		"segments": summary_segments,
	}
	_write_json(QA_OUT_DIR + "qa_report_static.json", summary)

	print("QA STATIC SUMMARY: %s" % summary["status"])
	for sid: String in SEGMENTS:
		var g1: Dictionary = summary_segments[sid]["gate_1_clearance"]
		print("  %s -> min_bldg=%.2fm min_pole=%.2fm wire=[%.2f,%.2f]m status=%s" % [
			sid,
			float(g1["min_building_clearance_m"]),
			float(g1["min_pole_clearance_m"]),
			float(g1["min_wire_height_m"]),
			float(g1["max_wire_height_m"]),
			summary_segments[sid]["overall_static_status"],
		])
	print("  Gate 2 seams: %s (max_pos_mm=%.4f, max_ang_deg=%.4f)" % [
		"PASS" if gate2["pass"] else "FAIL",
		float(gate2["max_pos_delta_mm"]),
		float(gate2["max_angle_delta_deg"]),
	])
	print("  Gate 3 contract: %s (stations=%d/3, switches=%d/7, levers=%d/7, officers=%d/3, spawns=%d)" % [
		"PASS" if gate3["pass"] else "FAIL",
		int(gate3["stations_resolved"]),
		int(gate3["switches_resolved"]),
		int(gate3["levers_resolved"]),
		int(gate3["officers_resolved"]),
		int(gate3["spawn_points_count"]),
	])
	print("  Gate 4 static: %s (dir_lights=%d, shadowed_local=%d, max_lights_aabb=%d, line_meshes=%d)" % [
		"PASS" if gate4["pass"] else "FAIL",
		int(gate4["directional_lights"]),
		int(gate4["shadowed_local_lights"]),
		int(gate4["max_lights_per_aabb"]),
		int(gate4["line_primitive_meshes"]),
	])

	source_world.queue_free()
	await process_frame
	quit(0 if all_pass else 1)


func _verify_gate1_clearance(seg_id: String, tgm: TrackGraphManager) -> Dictionary:
	var geo: Dictionary = _load_json(COMPILED_DIR + seg_id + ".geo.json")
	var pl: Dictionary = _load_json(COMPILED_DIR + seg_id + ".placements.json")
	var errors: Array[String] = []

	var paths: Array[Path3D] = []
	var precinct: Node3D
	for tr: Dictionary in geo.get("tracks", []):
		var edge: Path3D = tgm.get_edge(String(tr["edge_id"]))
		if edge != null and edge.curve != null:
			paths.append(edge)
			if edge.get_parent().get_parent().scene_file_path == RamlMount.SCENE:
				precinct = edge.get_parent().get_parent() as Node3D
		else:
			errors.append("Missing track geometry: %s" % tr.edge_id)

	# 0.5 m dynamic clearance sweep along every Curve3D edge
	var sample_pts: Array[Vector2] = []
	for path in paths:
		var c := path.curve
		var blen: float = c.get_baked_length()
		var d: float = 0.0
		while d <= blen:
			var p := path.to_global(c.sample_baked(d, true))
			sample_pts.append(Vector2(p.x, p.z))
			d += 0.5
		var p_end := path.to_global(c.sample_baked(blen, true))
		sample_pts.append(Vector2(p_end.x, p_end.z))

	var min_bldg: float = 999.0
	var east: Node3D
	if seg_id != SEGMENTS[0] and not paths.is_empty():
		east = paths[0].get_parent().get_parent()
		geo.buildings = geo.buildings.filter(preload("res://scripts/world/east/mount.gd").keep_building)
		for key in ["EasternStreet/Frontages","QaaedMosque"]:
			var district := east.get_node_or_null(key)
			if not district:
				continue
			for shape: CollisionShape3D in district.find_children("*","CollisionShape3D",true,false):
				if shape.shape is BoxShape3D:
					var half: Vector3 = shape.shape.size * .5
					for sp in sample_pts:
						var delta := shape.to_local(Vector3(sp.x,shape.global_position.y,sp.y)).abs() - half
						min_bldg = minf(min_bldg,Vector2(maxf(delta.x,0),maxf(delta.z,0)).length())
	if precinct:
		# The retained map footprints are outside the replacement area. Measure
		# scene-authored buildings against their actual collision footprints.
		geo.buildings = geo.buildings.filter(RamlMount._old_building)
		for district in ["Urban", "CecilHotelArcade"]:
			for shape: CollisionShape3D in precinct.get_node(district).find_children("*", "CollisionShape3D"):
				if shape.shape is BoxShape3D:
					var half: Vector3 = shape.shape.size * .5
					for sp in sample_pts:
						var local := shape.to_local(Vector3(sp.x, shape.global_position.y, sp.y))
						var delta := local.abs() - half
						min_bldg = minf(min_bldg, Vector2(maxf(0, delta.x), maxf(0, delta.z)).length())
	for b: Dictionary in geo.get("buildings", []):
		for pt: Array in b.get("polygon_xz", []):
			var p2 := Vector2(float(pt[0]), float(pt[1]))
			for sp: Vector2 in sample_pts:
				min_bldg = minf(min_bldg, p2.distance_to(sp))
	if min_bldg < 2.20:
		errors.append("min_bldg %.3fm < 2.20m" % min_bldg)

	var min_pole: float = 999.0
	if east:
		pl.catenary_masts = []
		for mast: Node3D in east.get_node("EasternStreet/Power").get_children():
			var pos := mast.global_position
			pl.catenary_masts.append({"pos_xyz":[pos.x,pos.y,pos.z]})
		if pl.catenary_masts.is_empty():
			errors.append("Missing eastern supports")
	if precinct:
		pl.catenary_masts = []
		for mast: MeshInstance3D in precinct.get_node("Street/Power").find_children("Mast", "MeshInstance3D"):
			var m := mast.global_position
			pl.catenary_masts.append({"pos_xyz":[m.x, m.y, m.z]})
		if pl.catenary_masts.is_empty():
			errors.append("No Raml masts mounted")
	for m: Dictionary in pl.get("catenary_masts", []):
		var arr: Array = m["pos_xyz"]
		var p2 := Vector2(float(arr[0]), float(arr[2]))
		for sp: Vector2 in sample_pts:
			min_pole = minf(min_pole, p2.distance_to(sp))
	for sw: Dictionary in pl.get("switch_levers", []):
		var arr: Array = sw["lever_pos_xyz"]
		var p2 := Vector2(float(arr[0]), float(arr[2]))
		var lever := tgm.get_switch_lever(sw.switch_id)
		if lever:
			p2 = Vector2(lever.global_position.x, lever.global_position.z)
		for sp: Vector2 in sample_pts:
			min_pole = minf(min_pole, p2.distance_to(sp))
	for off: Dictionary in pl.get("traffic_officers", []):
		var arr: Array = off["officer_pos_xyz"]
		var p2 := Vector2(float(arr[0]), float(arr[2]))
		var officer := tgm.get_traffic_officer(off.crossing_id)
		if officer:
			p2 = Vector2(officer.global_position.x, officer.global_position.z)
		for sp: Vector2 in sample_pts:
			min_pole = minf(min_pole, p2.distance_to(sp))
	if min_pole < 1.95:
		errors.append("min_pole %.3fm < 1.95m" % min_pole)

	var tor_y: float = float(geo.get("tor_y_m", 4.20))
	var min_wire_h: float = 999.0
	var max_wire_h: float = -999.0
	if east:
		pl.wire_spans = []
		for edge in paths:
			var mesh: Mesh = edge.get_node("ContactWires").mesh
			if not mesh:
				errors.append("Missing contact wire on "+str(edge.name))
				continue
			var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			# Each span contains seven crossed strips of 12 vertices.
			for j in range(0, vertices.size(), 84):
				var tip := (vertices[j]+vertices[j+1])*.5
				var h := tip.y-edge.curve.get_closest_point(Vector3(tip.x,0,tip.z)).y
				min_wire_h = minf(min_wire_h,h)
				max_wire_h = maxf(max_wire_h,h)
	if precinct:
		pl.wire_spans = []
		for span: MeshInstance3D in precinct.get_node("Street/Contact").find_children("Contact*", "MeshInstance3D"):
			var edge := tgm.get_edge(seg_id + "__" + str(span.get_parent().get_parent().name))
			if edge == null:
				errors.append("Unmapped contact wire %s" % span.get_path())
				continue
			for sign_y: float in [-.5, .5]:
				var tip := span.to_global(Vector3.UP * sign_y * span.mesh.height)
				var rail := edge.to_global(edge.curve.get_closest_point(edge.to_local(tip)))
				min_wire_h = minf(min_wire_h, tip.y - rail.y)
				max_wire_h = maxf(max_wire_h, tip.y - rail.y)
		if min_wire_h > max_wire_h:
			errors.append("No Raml contact wires mounted")
	for ws: Dictionary in pl.get("wire_spans", []):
		for key: String in ["contact_start_xyz", "contact_end_xyz"]:
			var h: float = float(ws[key][1]) - tor_y
			min_wire_h = minf(min_wire_h, h)
			max_wire_h = maxf(max_wire_h, h)
	if min_wire_h < 5.50 or max_wire_h > 6.00:
		errors.append("wire_height [%.3f, %.3f] outside [5.50, 6.00]" % [min_wire_h, max_wire_h])

	var min_gap: float = 999.0
	var max_gap: float = -999.0
	if east:
		var actual := []
		for platform: Dictionary in pl.platforms:
			var edge := tgm.get_edge(platform.served_edge_id)
			var coping := east.get_node_or_null(str(platform.platform_id)+"/Platform/Coping")
			if not edge or not coping or not coping.get_child_count():
				errors.append("Missing platform or edge: "+str(platform.platform_id))
				continue
			for stone: MeshInstance3D in coping.get_children():
				var tip := stone.to_global(Vector3(0,0,stone.get_aabb().position.z))
				var center := edge.to_global(edge.curve.get_closest_point(edge.to_local(tip)))
				var delta := tip-center
				actual.append({"carbody_gap_m":Vector2(delta.x,delta.z).length()-1.25})
		pl.platforms = actual
	if precinct:
		# The three replacement decks have individually editable coping stones.
		# Measure the near face of each stone against its actual centreline.
		var standards := _load_json("res://assets/map_data/blueprints/tram_standards.json")
		var half_width := float(standards.rolling_stock_envelope.carbody_width_nominal_m) / 2.0
		var roles := ["bahri_main_trunk", "raml_stub_bay_2", "raml_stub_bay_3"]
		pl.platforms = []
		for i in roles.size():
			var path := tgm.get_edge(seg_id + "__" + roles[i])
			var deck := precinct.get_node_or_null("Street/Platforms/Coping%d" % (i+1))
			if not path or not deck or not deck.get_child_count():
				errors.append("Missing platform or edge: %s" % roles[i])
				continue
			for stone: MeshInstance3D in deck.get_children():
				var center := Vector3(stone.global_position)
				var near := path.to_global(path.curve.get_closest_point(path.to_local(center)))
				var point := stone.to_local(near)
				point.y = 0
				var edge_position := stone.to_global(point.clamp(stone.get_aabb().position, stone.get_aabb().end))
				var delta := edge_position-near
				var gap := Vector2(delta.x, delta.z).length() - half_width
				pl.platforms.append({"carbody_gap_m": gap})
	for plat: Dictionary in pl.get("platforms", []):
		var g: float = float(plat["carbody_gap_m"])
		min_gap = minf(min_gap, g)
		max_gap = maxf(max_gap, g)
		if g < 0.05 or g > 0.15:
			errors.append("platform gap %.3f out of [0.05, 0.15]" % g)

	return {
		"pass": errors.is_empty(),
		"errors": errors,
		"min_building_clearance_m": snappedf(min_bldg, 0.001),
		"min_pole_clearance_m": snappedf(min_pole, 0.001),
		"min_wire_height_m": snappedf(min_wire_h, 0.001),
		"max_wire_height_m": snappedf(max_wire_h, 0.001),
		"platform_gap_min_m": snappedf(min_gap, 0.001),
		"platform_gap_max_m": snappedf(max_gap, 0.001),
		"sweep_points": sample_pts.size(),
	}


func _verify_gate2_seams(tgm: TrackGraphManager) -> Dictionary:
	var errors: Array[String] = []
	var max_pos_mm: float = 0.0
	var max_ang_deg: float = 0.0
	var pairs: Array = [
		["seg_00_raml_terminus__bahri_main_trunk", "seg_01_raml_to_qaed_ibrahim__bahri_main_trunk"],
		["seg_00_raml_terminus__qibly_main_trunk", "seg_01_raml_to_qaed_ibrahim__qibly_main_trunk"],
		["seg_01_raml_to_qaed_ibrahim__bahri_main_trunk", "seg_02_qaed_ibrahim_to_azarita__bahri_main_trunk"],
		["seg_01_raml_to_qaed_ibrahim__qibly_main_trunk", "seg_02_qaed_ibrahim_to_azarita__qibly_main_trunk"],
	]
	var seam_details: Array = []
	for pair: Array in pairs:
		var ea: Path3D = tgm.get_edge(String(pair[0]))
		var eb: Path3D = tgm.get_edge(String(pair[1]))
		if ea == null or eb == null or ea.curve == null or eb.curve == null:
			errors.append("Missing edge for seam %s -> %s" % [pair[0], pair[1]])
			continue
		var end := ea.curve.point_count - 1
		var pa := ea.to_global(ea.curve.get_point_position(end))
		var pb := eb.to_global(eb.curve.get_point_position(0))
		var pos_mm: float = pa.distance_to(pb) * 1000.0
		# A cubic's terminal tangent follows its handle. Straight map segments
		# without handles use the direction of the adjacent chord.
		var ta := -(ea.global_basis * ea.curve.get_point_in(end))
		var tb := eb.global_basis * eb.curve.get_point_out(0)
		if ta.is_zero_approx():
			ta = pa - ea.to_global(ea.curve.get_point_position(end - 1))
		if tb.is_zero_approx():
			tb = eb.to_global(eb.curve.get_point_position(1)) - pb
		ta = ta.normalized()
		tb = tb.normalized()
		var ang_deg: float = rad_to_deg(acos(clampf(ta.dot(tb), -1.0, 1.0)))
		max_pos_mm = maxf(max_pos_mm, pos_mm)
		max_ang_deg = maxf(max_ang_deg, ang_deg)
		seam_details.append({
			"from": pair[0],
			"to": pair[1],
			"pos_delta_mm": snappedf(pos_mm, 0.0001),
			"angle_delta_deg": snappedf(ang_deg, 0.0001),
		})
		if pos_mm > 5.0 or ang_deg > 0.25:
			errors.append("Seam %s -> %s delta exceeded (%.3f mm, %.3f deg)" % [pair[0], pair[1], pos_mm, ang_deg])

	return {
		"pass": errors.is_empty(),
		"errors": errors,
		"max_pos_delta_mm": snappedf(max_pos_mm, 0.0001),
		"max_angle_delta_deg": snappedf(max_ang_deg, 0.0001),
		"seams": seam_details,
	}


func _verify_gate3_contract(world: Node, tgm: TrackGraphManager) -> Dictionary:
	var errors: Array[String] = []
	var st_ok: int = 0
	for sid: String in EXPECTED_STATIONS:
		if tgm.get_station(sid) != null:
			st_ok += 1
		else:
			errors.append("Missing StationZone: %s" % sid)

	var sw_ok: int = 0
	var lv_ok: int = 0
	for sw_id: String in EXPECTED_SWITCHES:
		if tgm.get_switch(sw_id) != null:
			sw_ok += 1
		else:
			errors.append("Missing TrackSwitch: %s" % sw_id)
		var lever: ManualSwitchLever = tgm.get_switch_lever(sw_id)
		if lever != null:
			lv_ok += 1
		else:
			errors.append("Missing ManualSwitchLever: %s" % sw_id)

	var off_ok: int = 0
	for cid: String in EXPECTED_OFFICERS:
		if tgm.get_traffic_officer(cid) != null:
			off_ok += 1
		else:
			errors.append("Missing TrafficOfficerController: %s" % cid)

	var spawns: Array[TramSpawnPoint] = tgm.get_spawn_points()
	if spawns.is_empty():
		errors.append("No TramSpawnPoints resolved")

	# Verify CameraBlocker is excluded from thin wires/props
	var bad_cam_blockers: int = 0
	var nodes_to_check: Array[Node] = [world]
	while not nodes_to_check.is_empty():
		var cur: Node = nodes_to_check.pop_back()
		for ch: Node in cur.get_children():
			nodes_to_check.append(ch)
		if cur is StaticBody3D:
			var sb := cur as StaticBody3D
			var lname: String = sb.name.to_lower()
			if (sb.collision_layer & 16) != 0 and ("wire" in lname or "mast" in lname or "palm" in lname or "lamp" in lname):
				bad_cam_blockers += 1
				errors.append("CameraBlocker attached to thin prop: %s" % sb.name)

	return {
		"pass": errors.is_empty(),
		"errors": errors,
		"stations_resolved": st_ok,
		"switches_resolved": sw_ok,
		"levers_resolved": lv_ok,
		"officers_resolved": off_ok,
		"spawn_points_count": spawns.size(),
		"bad_camera_blockers": bad_cam_blockers,
	}


func _verify_gate4_static(world: Node) -> Dictionary:
	var errors: Array[String] = []
	var dir_lights: int = 0
	var shadowed_local: int = 0
	var local_light_count: int = 0
	var line_meshes: int = 0
	var forbidden_env: int = 0
	var max_materials_per_chunk: int = 0

	var stack: Array[Node] = [world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch: Node in n.get_children():
			stack.append(ch)
		if n is DirectionalLight3D:
			dir_lights += 1
			var dl := n as DirectionalLight3D
			if not dl.shadow_enabled or not is_equal_approx(dl.directional_shadow_max_distance,100.0):
				errors.append("Expected the 100 m preview shadow range")
			if dl.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS:
				errors.append("DirectionalLight3D not using SHADOW_PARALLEL_2_SPLITS")
		elif n is OmniLight3D or n is SpotLight3D:
			local_light_count += 1
			var l3d := n as Light3D
			if l3d.shadow_enabled:
				shadowed_local += 1
				errors.append("Shadowed local light forbidden: %s" % n.name)
		elif n is WorldEnvironment:
			var we := n as WorldEnvironment
			if we.environment != null:
				var e: Environment = we.environment
				if e.sdfgi_enabled or e.volumetric_fog_enabled or e.ssao_enabled or e.ssil_enabled or e.ssr_enabled:
					forbidden_env += 1
					errors.append("Forbidden environment GI/SSAO/SSR/VolumetricFog enabled")
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				max_materials_per_chunk = maxi(max_materials_per_chunk, mi.mesh.get_surface_count())
				if mi.mesh is ArrayMesh:
					var am := mi.mesh as ArrayMesh
					for si: int in range(am.get_surface_count()):
						if am.surface_get_primitive_type(si) == Mesh.PRIMITIVE_LINES:
							line_meshes += 1
							errors.append("PRIMITIVE_LINES forbidden on %s" % mi.name)

	if dir_lights != 1:
		errors.append("Expected exactly 1 DirectionalLight3D, got %d" % dir_lights)
	var max_lights_per_aabb: int = dir_lights + local_light_count
	if max_lights_per_aabb >= 8:
		errors.append("Too many overlapping lights (%d >= 8)" % max_lights_per_aabb)

	return {
		"pass": errors.is_empty(),
		"errors": errors,
		"directional_lights": dir_lights,
		"shadowed_local_lights": shadowed_local,
		"max_lights_per_aabb": max_lights_per_aabb,
		"line_primitive_meshes": line_meshes,
		"forbidden_env_features": forbidden_env,
		"max_materials_per_chunk": max_materials_per_chunk,
	}


func _load_json(path: String) -> Dictionary:
	var txt: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}


func _write_json(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "  "))
		f.close()
