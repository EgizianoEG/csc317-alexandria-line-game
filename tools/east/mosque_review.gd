extends SceneTree
## Inspect the isolated asset with --headless, or capture close and distant views
## with --windowed --resolution 900x1080. All output stays under .godot.

func _initialize() -> void:
	call_deferred("_review")

func _review() -> void:
	var mosque := load("res://scenes/world/east/mosque.tscn").instantiate() as Node3D
	root.add_child(mosque)
	var scene := PackedScene.new()
	assert(scene.pack(mosque) == OK)
	var reloaded := scene.instantiate()
	assert(reloaded.get_node("Forecourt/Entrance/LeftPier/Body/Shape") is CollisionShape3D)
	reloaded.free()
	await physics_frame
	await physics_frame
	for side in ["Forecourt","Railway","Seaward"]:
		var door := mosque.get_node(side+"/Entrance") as Node3D
		for x in [-1.35,0.0,1.35]:
			var query := PhysicsRayQueryParameters3D.create(
				door.to_global(Vector3(x,2.2,5)), door.to_global(Vector3(x,2.2,0.06)))
			assert(mosque.get_world_3d().direct_space_state.intersect_ray(query).is_empty())
		var pier := PhysicsRayQueryParameters3D.create(
			door.to_global(Vector3(2.9,2.2,5)), door.to_global(Vector3(2.9,2.2,0.06)))
		assert(not mosque.get_world_3d().direct_space_state.intersect_ray(pier).is_empty())
		for i in 8:
			var tread := Vector3(0, 2, 3.7 - .26 * i - .005)
			var downward := PhysicsRayQueryParameters3D.create(
				door.to_global(tread), door.to_global(tread + Vector3.DOWN*3))
			var hit := mosque.get_world_3d().direct_space_state.intersect_ray(downward)
			assert(not hit.is_empty() and absf(hit.position.y - .15*(i+1)) < .02)
	print("Mosque portico and reload checks passed")
	if DisplayServer.get_name() == "headless":
		quit()
		return
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("86bede")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("e5eaff")
	environment.ambient_light_energy = 0.55
	var camera := Camera3D.new()
	camera.environment = environment
	camera.fov = 53
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.2
	root.add_child(sun)
	for shot in [
		["tower", Vector3(-49,9,68), Vector3(-4,30,0)],
		["door", Vector3(-8,2,35), Vector3(0,8,12)],
		["track", Vector3(36,7,22), Vector3(8,8,2)]]:
		camera.look_at_from_position(shot[1],shot[2])
		for frame in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		var photo := root.get_texture().get_image()
		photo.save_jpg("res://.godot/mosque_"+shot[0]+".jpg", .94)
		print(shot[0],"  ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
