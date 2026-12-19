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
		check(bay.has_node("Paving/Body/Shape"),"Isolated curb at "+str(bay.get_path()))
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
	var tracks := get_nodes_in_group("track_edges")
	check(not tracks.is_empty(),"No tracks to check")
	for marking: MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
		var location := str(marking.get_path())
		if location.contains("/Crossings/") or location.contains("/Markings/"):
			for rail: Path3D in tracks:
				var nearest := rail.curve.get_closest_point(rail.to_local(marking.global_position))
				var local: Vector3 = marking.to_local(rail.to_global(nearest))
				check(not marking.get_aabb().grow(1.85).has_point(local),"Paint over track at "+location)
		if marking.name.begins_with("Road_") and marking.mesh is ArrayMesh:
			var road_mesh := marking.mesh as ArrayMesh
			if road_mesh.surface_find_by_name("RoadCurbs") >= 0:
				check(road_mesh.surface_find_by_name("FootwayPaving") >= 0,"Curb without paving at "+location)
			var paint := road_mesh.surface_find_by_name("LaneMarkings")
			if paint >= 0:
				# Check dash ends and midpoints against all segments, including seams.
				var vertices: PackedVector3Array = road_mesh.surface_get_arrays(paint)[Mesh.ARRAY_VERTEX]
				for k in range(0,vertices.size(),6):
					for t in [0.0,.5,1.0]:
						var point := marking.to_global(vertices[k].lerp(vertices[k+2],t))
						for rail: Path3D in tracks:
							var p := rail.to_local(point)
							var delta := rail.curve.get_closest_point(p) - p
							check(Vector2(delta.x,delta.z).length()>1.4,"Lane paint over track at "+location)
	for officer in world.find_children("TrafficOfficer_*","Node3D",true,false):
		check(officer.find_children("*","MeshInstance3D",true,false).is_empty(),
			"Officer geometry in crossing "+str(officer.name))
	for segment in world.get_node("CorridorStreamer").get_children():
		if not segment.has_node("EasternStreet"):
			continue
		for path in segment.get_node("EasternRail").get_children():
			sweep(path,world.get_world_3d().direct_space_state)
		var street: Node3D = segment.get_node("EasternStreet")
		var edges := street.get_node("Edges")
		check(edges.find_child("FicusNitida",true,false)!=null,"No sidewalk figs")
		check(edges.find_child("Palm*",true,false)==null,"Palm on sidewalk")
		if segment.has_node("QaaedMosque"):
			var house := street.get_node("Frontages/BahriVilla/Residence") as Node3D
			var plaza := street.get_node("BahriPlaza") as Node3D
			var door := house.get_node("Door") as Node3D
			var landing := plaza.to_global(Vector3(35,.6,-19))
			check(house.global_basis.z.dot(door.global_position.direction_to(landing))>.96,"Villa faces away from plaza")
			for side in ["StreetStep","VillaStep"]:
				for i in 3:
					var step := plaza.get_node(side+str(i)) as MeshInstance3D
					check(is_equal_approx(step.position.y+step.get_aabb().end.y,.15*(i+1)),"Bad plaza riser")
			check(not street.has_node("Crossings"),"Crossing beside the island stop")
			check(segment.has_node("qaed_ibrahim_bahri") and not segment.has_node("qaed_ibrahim_qibly"),
				"Qaaed needs only the island stop")
			check(street.get_node("Forecourt").find_child("Panel",true,false)==null,
				"Unexpected plaza fence")
		var space := world.get_world_3d().direct_space_state
		var crossings := [Vector2(-199,6)] if segment.has_node("QaaedMosque") else [Vector2(199,8)]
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
			var limit := 10.4 if platform.name == &"qaed_ibrahim_bahri" else 23.0
			var a: Vector3 = platform.to_global(Vector3(-limit,1.32,-.83))
			var b: Vector3 = platform.to_global(Vector3(limit,1.32,-.83))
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

