extends SceneTree
## Live OpenGL 3.3 (gl_compatibility) Gate 4 & Gate 5 QA Visual Auditor.
##
## Usage (must run WITHOUT --headless so OpenGL 3.3 renders frames and draw metrics):
##   Godot_v4.8-stable_win64_console.exe --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 --script res://scripts/world/qa/render_qa_views.gd

const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const SCREENSHOTS_DIR: String = "res://assets/map_data/qa/screenshots/"
const QA_REPORT_PATH: String = "res://assets/map_data/qa/qa_report_summary.json"
const STATIC_REPORT_PATH: String = "res://assets/map_data/qa/qa_report_static.json"


func _init() -> void:
	call_deferred("_run_visual_audit")


func _run_visual_audit() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCREENSHOTS_DIR))

	var packed_main: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	if packed_main == null:
		push_error("QA RENDER FAIL: Could not load %s" % MAIN_SCENE_PATH)
		quit(1)
		return

	var main_inst: Node = packed_main.instantiate()
	root.add_child(main_inst)
	# Hold the live driver and automatic camera updates during fixed shots.
	main_inst.process_mode = Node.PROCESS_MODE_DISABLED
	main_inst.hud.hide()
	for _k: int in range(6):
		await process_frame

	var world: Node = main_inst.get_node_or_null("AlexandriaWorld")
	var tgm: TrackGraphManager = world.get_node_or_null("TrackGraphManager") as TrackGraphManager
	var cab_cam: Camera3D = main_inst.get_node_or_null("FrontCar/CabCamera") as Camera3D
	var chase_cam: Camera3D = main_inst.get_node_or_null("FrontCar/ChasePivot/ChaseSpringArm/ChaseCamera") as Camera3D
	var orbit_cam: Camera3D = main_inst.get_node_or_null("FrontCar/OrbitCamera") as Camera3D
	var preview_rig: Node3D = main_inst.get_node_or_null("FrontCar") as Node3D

	var viewpoints: Array = [
		{
			"id": "raml_station",
			"edge_id": "seg_00_raml_terminus__bahri_main_trunk",
			"offset_m": TramDriver.START,
			"orbit_offset": Vector3(-36.0, 22.0, -34.0),
			"orbit_target_offset": Vector3(14.0, 4.0, -10.0),
		},
		{
			"id": "cecil_saad_zaghloul",
			"edge_id": "seg_00_raml_terminus__city_tram_west_qibly",
			"offset_m": 62.0,
			"orbit_offset": Vector3(-8.0, 26.0, -98.0),
			"orbit_target_offset": Vector3(-28.0, 10.0, -68.0),
		},
		{
			"id": "qaed_ibrahim_mosque",
			"edge_id": "seg_01_raml_to_qaed_ibrahim__bahri_main_trunk",
			"offset_m": 88.0,
			"orbit_offset": Vector3(-38.0, 26.0, -48.0),
			"orbit_target_offset": Vector3(28.0, 12.0, -28.0),
		},
		{
			"id": "corniche_seafront",
			"edge_id": "seg_01_raml_to_qaed_ibrahim__qaed_ibrahim_loop",
			"offset_m": 58.0,
			"orbit_offset": Vector3(-18.0, 22.0, -108.0),
			"orbit_target_offset": Vector3(-75.0, 1.0, -168.0),
		},
		{
			"id": "azarita_champollion",
			"edge_id": "seg_02_qaed_ibrahim_to_azarita__bahri_main_trunk",
			"offset_m": 152.0,
			"orbit_offset": Vector3(-34.0, 20.0, -36.0),
			"orbit_target_offset": Vector3(16.0, 5.0, -8.0),
		},
	]

	var peak_draws: int = 0
	var peak_tris: int = 0
	var shots: Array = []

	var bus: Node = root.get_node_or_null("TimeOfDayBus")
	for preset: String in ["day", "evening"]:
		if bus != null:
			bus.call("apply_preset", preset)
		for _f: int in range(4):
			await process_frame

		for vp: Dictionary in viewpoints:
			for i in 3:
				var sample := tgm.sample_bogie_transforms(vp.edge_id, vp.offset_m - i * TramDriver.PITCH, TramDriver.BOGIE_SPACING)
				if not sample.valid:
					push_error("Invalid sample for %s" % vp.id)
					quit(1)
					return
				var car: Node3D = main_inst.driver.cars[i]
				var forward: Vector3 = sample.front.origin - sample.rear.origin
				forward.y = 0
				car.global_transform = Transform3D(Basis.looking_at(forward.normalized()), sample.center.origin)
				car.global_position.y = 4.255

			var cam_specs: Array = [
				{"cam_name": "cab", "cam": cab_cam},
				{"cam_name": "chase", "cam": chase_cam},
				{"cam_name": "orbit", "cam": orbit_cam},
			]

			for cs: Dictionary in cam_specs:
				var cname: String = String(cs["cam_name"])
				var cam: Camera3D = cs["cam"] as Camera3D
				if cname == "orbit":
					var base_pos: Vector3 = preview_rig.global_position
					orbit_cam.global_position = base_pos + (vp["orbit_offset"] as Vector3)
					orbit_cam.look_at(base_pos + (vp["orbit_target_offset"] as Vector3), Vector3.UP)

				cam.current = true
				for _w: int in range(4):
					await process_frame

				var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
				peak_draws = maxi(peak_draws, draws)
				peak_tris = maxi(peak_tris, prims)

				var fname: String = "%s_%s_%s.png" % [String(vp["id"]), preset, cname]
				var out_path: String = SCREENSHOTS_DIR + fname
				var img: Image = root.get_viewport().get_texture().get_image()
				img.save_png(out_path)
				shots.append({
					"file": out_path,
					"viewpoint": vp["id"],
					"time_preset": preset,
					"camera": cname,
					"draw_calls": draws,
					"visible_primitives": prims,
				})
				print("Rendered %s -> draws=%d, tris=%d" % [fname, draws, prims])

	var standards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data/blueprints/tram_standards.json"))
	var limits: Dictionary = standards.clipping_and_perf
	var perf_pass: bool = peak_draws < limits.max_main_draws and peak_tris < limits.max_visible_tris
	var static_rep: Dictionary = {}
	if FileAccess.file_exists(STATIC_REPORT_PATH):
		static_rep = JSON.parse_string(FileAccess.get_file_as_string(STATIC_REPORT_PATH)) as Dictionary

	var summary := {
		"overall_status": "PASS" if (perf_pass and String(static_rep.get("status", "FAIL")) == "PASS") else "FAIL",
		"gate_4_live_perf": {
			"pass": perf_pass,
			"peak_draw_calls": peak_draws,
			"max_allowed_draw_calls": limits.max_main_draws,
			"peak_visible_tris": peak_tris,
			"max_allowed_visible_tris": limits.max_visible_tris,
		},
		"gate_5_screenshots": shots,
		"static_qa": static_rep,
	}
	var f := FileAccess.open(QA_REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary, "  "))
		f.close()

	print("QA RENDER SUMMARY: overall=%s, peak_draws=%d (<%d), peak_tris=%d (<%d), screenshots=%d" % [
		summary["overall_status"], peak_draws, limits.max_main_draws, peak_tris, limits.max_visible_tris, shots.size()
	])

	main_inst.queue_free()
	await process_frame
	quit(0 if String(summary["overall_status"]) == "PASS" else 1)
