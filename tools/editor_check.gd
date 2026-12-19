extends SceneTree
## Check authored scripts, including tools outside the normal startup scene.
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check_scripts(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			var script := load(folder.path_join(file)) as GDScript
			if script == null or not script.can_instantiate():
				push_error(folder.path_join(file))
				failures += 1
	for subdir in DirAccess.get_directories_at(folder):
		if not subdir.begins_with("."):
			check_scripts(folder.path_join(subdir))


func run() -> void:
	check_scripts("res://scripts")
	check_scripts("res://tools")
	if failures or change_scene_to_file("res://scenes/main.tscn") != OK:
		quit(1)
		return
	for frame in 5:
		await process_frame
	for path in [
		"FrontCar/CabCamera",
		"MiddleCar/StationDetector",
		"RearCar/BlueRamlTram",
		"TramDriver",
		"DrivingHUD/SpeedAndRoute",
		"DepartureMenu/DeparturePanel/Choices/DepartureRails/Bay3",
		"FrontCar/FoldingDoors",
		"AlexandriaWorld/TrackGraphManager/TramCrossovers"
	]:
		if not current_scene.has_node(path):
			push_error("Missing node " + path)
			quit(1)
			return
	print("Project scripts and nodes passed")
	quit()
