extends SceneTree
## Godot headless regression checks for live paths, collision and authored edits.
const M := preload("res://scripts/world/east/mount.gd")
var errors := {}
var samples := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok and not errors.has(reason):
		errors[reason] = true
		push_error(reason)

func sweep(edge: Path3D, space: PhysicsDirectSpaceState3D) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(2.60,4.30,16.5)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	var length := edge.curve.get_baked_length()
	for i in range(10,int(length*2)-9):
		var a := edge.to_global(edge.curve.sample_baked(i*.5-4.6))
		var b := edge.to_global(edge.curve.sample_baked(i*.5+4.6))
		var c := a.lerp(b,.5)
		c.y = M.ORIGIN.y + 2.15 + .11
		q.transform = Transform3D(Basis.looking_at((b-a)*Vector3(1,0,1)),c)
		for hit in space.intersect_shape(q):
			check(false,str(edge.name)+" tram body hits "+str(hit.collider.get_path()))
		samples += 1

func check_path(road: Path3D) -> void:
	var previous := PackedVector3Array()
	for bay: Node3D in road.get_children():
		if not bay.has_node("Curb"):
			continue
		var shape: ConvexPolygonShape3D = bay.get_node("Curb/Body/Shape").shape
		var points := bay.transform * shape.points
		if not previous.is_empty():
			check(previous[5].distance_to(points[4])<.001 and previous[6].distance_to(points[7])<.001,
				str(road.name)+" curb gap at "+str(bay.name))
		previous = points

func run() -> void:
	var world := load("res://scenes/world/alexandria_world.tscn").instantiate() as Node3D
	root.add_child(world)
	await physics_frame
	await physics_frame
	for segment in world.get_node("CorridorStreamer").get_children():
		if not segment.has_node("EasternStreet"):
			continue
		for path in segment.get_node("EasternRail").get_children():
			sweep(path,world.get_world_3d().direct_space_state)
		var street: Node3D = segment.get_node("EasternStreet")
		var space := world.get_world_3d().direct_space_state
		var crossings := [Vector2(-199,6),Vector2(-155,4)] if segment.has_node("QaaedMosque") else [Vector2(199,8)]
		for crossing: Vector2 in crossings:
			for side in [-1,1]:
				var x: float = crossing.x + side*(crossing.y-1.35)
				var from := street.to_global(Vector3(x,1,-9))
				var to := street.to_global(Vector3(x,1,15))
				var query := PhysicsRayQueryParameters3D.create(from,to,1)
				check(space.intersect_ray(query).is_empty(),"Obstructed crossing at "+str(x))
		for platform in segment.get_children():
			if not platform.has_node("Platform/Coping"):
				continue
			var a: Vector3 = platform.to_global(Vector3(-23,1.32,-.83))
			var b: Vector3 = platform.to_global(Vector3(23,1.32,-.83))
			check(space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1)).is_empty(),
				"Blocked boarding strip "+str(platform.name))
		for path in street.get_node("Edges").get_children():
			check_path(path)
		var road: Path3D = street.get_node("Edges/North2")
		var lamp: MeshInstance3D = road.get_node("Light0/Lamp")
		var before := lamp.global_position
		lamp.position.x += .3
		road.curve.set_point_position(0, road.curve.get_point_position(0)+Vector3.BACK*1.2)
		await process_frame
		check_path(road)
		check(lamp.global_position.distance_to(before)>.45,"Lamp did not follow edge")
		var saved := PackedScene.new()
		check(saved.pack(street)==OK,"Pack edited street")
		var copy := saved.instantiate()
		root.add_child(copy)
		var other: Node3D = copy.get_node("Edges/North2/Light0/Lamp")
		check(is_equal_approx(other.position.x,.3),"Lamp override lost")
		check(other.global_position.distance_to(lamp.global_position)<.001,"Lamp placement changed on reload")
		check(other.get_node("Body/Shape").global_position.distance_to(lamp.get_node("Body/Shape").global_position)<.001,"Lamp collision drift")
		copy.free()
	print("Eastern street and tram checks: ",samples," body samples, ",errors.size()," failures")
	quit(0 if errors.is_empty() else 1)

