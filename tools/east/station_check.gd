extends SceneTree
## Run with --headless --script res://tools/east/station_check.gd.
## Omit --headless for additional trackside review images in .godot.

var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		failed = true


func run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(-3, 1.95, -10)
	camera.look_at(Vector3(0, 1.8, 0))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 155, 0)
	light.shadow_enabled = true
	root.add_child(light)
	var sky := Environment.new()
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color.WHITE
	sky.ambient_light_energy = .55
	camera.environment = sky
	for station in ["qaed_ibrahim","azarita"]:
		for side in (["bahri"] if station=="qaed_ibrahim" else ["qibly","bahri"]):
			var id := "%s_%s" % [station, side]
			var scene := load("res://scenes/world/east/station_%s.tscn" % id) as PackedScene
			var platform := scene.instantiate() as Node3D
			root.add_child(platform)
			check(platform.get_node("Platform/Coping").get_child_count() == (69 if station=="qaed_ibrahim" else 80), id+" coping count")
			for end in ["WestEnd","EastEnd"]:
				var landing := platform.get_node("Platform/"+end)
				check(landing.get_node("RoundedCoping").use_collision,id+" curved coping")
				for i in [1,2]:
					check(landing.has_node("Step%d/Body/Shape" % i),id+" step collision")
			for part: MeshInstance3D in platform.find_children("*", "MeshInstance3D"):
				check(part.mesh != null, id + str(part.get_path()))
				var bounds := part.global_transform * part.get_aabb()
				check(bounds.position.z >= -1.4002, id + " intrudes on boarding gap " + part.name)
				check(bounds.end.z <= (5.4 if station=="qaed_ibrahim" else 1.4002), id + " protrudes into street " + part.name)
			if DisplayServer.get_name() != "headless" and side == "qibly":
				for i in 4:
					await process_frame
				root.get_texture().get_image().save_png("res://.godot/station_%s.png" % id)
			var column := platform.get_node("Shelter/Column1") as Node3D
			var body := column.get_node("Body/Shape") as CollisionShape3D
			var origin := body.global_position
			column.position.x += .1
			check(body.global_position.is_equal_approx(origin + Vector3.RIGHT*.1), id+" column collider")
			var edited := PackedScene.new()
			check(edited.pack(platform)==OK, id+" pack")
			var path := "res://.godot/station_check.tscn"
			check(ResourceSaver.save(edited,path)==OK, id+" save")
			var fresh := ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
			var reloaded := fresh.instantiate()
			check(reloaded.get_node("Shelter/Column1").position == column.position, id+" column reload")
			reloaded.free()
			platform.free()
			print("Inspected ", id)
	quit(1 if failed else 0)
