extends SceneTree
## World-space review of both stops, separate from the driving camera.
const Mount := preload("res://scripts/world/east/mount.gd")
const OUT := "res://.godot/east_views/"
func _initialize() -> void:
	review.call_deferred()

func review() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var world := load("res://scenes/world/alexandria_world.tscn").instantiate() as Node3D
	root.add_child(world)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 66
	var views := {
		"mosque":[Vector3(-140,2,-26),Vector3(-78,25,-28)],
		"plaza":[Vector3(-121,1.7,-9),Vector3(-80,7,-24)],
		"loop":[Vector3(-221,56,20),Vector3(-132,0,-11)],
		"qaed":[Vector3(-106,2.35,2.7),Vector3(-61,3,0)],
		"qaed_return":[Vector3(-84,2.35,6.45),Vector3(-120,2,8)],
		"qibly":[Vector3(125,2.35,7.3),Vector3(167,2.4,8)],
		"bahri":[Vector3(271,2.35,1.6),Vector3(230,2.2,1)],
		"champollion":[Vector3(169,24,12),Vector3(197,1,5)],
		"station":[Vector3(-86,1.85,5),Vector3(-71,2,0)],
		"shelter":[Vector3(150,1.8,4),Vector3(162,1.8,10)],
		"crossing":[Vector3(197,1.65,-10),Vector3(168,3,11)]}
	for preset in ["day","evening"]:
		root.get_node("TimeOfDayBus").apply_preset(preset)
		for key in views:
			camera.position = Mount.ORIGIN + views[key][0].rotated(Vector3.UP,Mount.YAW)
			camera.look_at(Mount.ORIGIN + views[key][1].rotated(Vector3.UP,Mount.YAW))
			for i in 4:
				await process_frame
			root.get_texture().get_image().save_jpg(OUT+key+"_"+preset+".jpg",.94)
			print(key," ",preset)
	quit()
