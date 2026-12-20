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
		"terminal":[Vector3(-353.561,3.5,16.201),Vector3(-363.269,0.6,13.730)],
		"junction":[Vector3(-291.355,24,-3.908),Vector3(-326.557,1,8.533)],
		"return":[Vector3(-318.848,6,-8.395),Vector3(-333.818,1,-16.513)],
		"cinema":[Vector3(-314.52,45,-7.25),Vector3(-268.96,3,25.14)],
		"mosque":[Vector3(-140,2,-26),Vector3(-78,25,-28)],
		"plaza":[Vector3(-121,1.7,-9),Vector3(-80,7,-24)],
		"island":[Vector3(-178,25,15),Vector3(-167,0,-6)],
		"sidewalk":[Vector3(-110,2,17),Vector3(-78,1.6,18)],
		"north":[Vector3(-98,38,-77),Vector3(-93,0,-43)],
		"loop":[Vector3(-221,56,20),Vector3(-132,0,-11)],
		"qaed":[Vector3(-106,2.35,2.7),Vector3(-61,3,0)],
		"qaed_return":[Vector3(-84,2.35,6.45),Vector3(-120,2,8)],
		"qibly":[Vector3(125,2.35,7.3),Vector3(167,2.4,8)],
		"bahri":[Vector3(271,2.35,1.6),Vector3(230,2.2,1)],
		"champollion":[Vector3(169,24,12),Vector3(197,1,5)],
		"corner":[Vector3(183,8,-3),Vector3(189,0,-11)],
		"bahri_plots":[Vector3(-173,66,-1),Vector3(-125,1,-70)],
		"mosque_road":[Vector3(-114,32,-69),Vector3(-116,0,-39)],
		"villa":[Vector3(-128,11,-72),Vector3(-77,5,-87)],
		"garden":[Vector3(-155,2.3,-36),Vector3(-164,1,-65)],
		"station":[Vector3(-148,2.1,3),Vector3(-162,1.1,-2)],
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
