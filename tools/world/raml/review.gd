extends SceneTree
## Inspect the mounted precinct. Use --headless for geometry checks or
## --rendering-method gl_compatibility --resolution 1280x800 for images.

const VIEWS := {
	"roof": [Vector3(-6,34,2),Vector3(-6,0,2),39],
	"overview": [Vector3(-60,53,58), Vector3(10,1,1), 46],
	"plaza": [Vector3(-34,1.9,4), Vector3(-6,5.8,2), 48],
	"terminal": [Vector3(25,2.5,2), Vector3(-3,5.2,2), 49],
	"canopy": [Vector3(26,1.96,6.85), Vector3(8,1.8,8.2), 64],
	"saad": [Vector3(18,2,23), Vector3(7,2.7,9), 55],
	"shops": [Vector3(-16,2,2),Vector3(-37,2.4,2),45],
	"mural": [Vector3(-54,6.4,-10),Vector3(-45,2.3,0),57],
	"approach": [Vector3(91,4.7,9),Vector3(61,0,4),53],
	"cecil": [Vector3(-56,8,-14),Vector3(-84,10,-50),53],
	"junction": [Vector3(99,29,18),Vector3(78,0,0),54],
	"evening": [Vector3(-32,2.4,10), Vector3(-5,5.1,2),53],
}

func _initialize() -> void:
	_review.call_deferred()


func _review() -> void:
	var scene := load("res://scenes/world/alexandria_world.tscn") as PackedScene
	var world := scene.instantiate()
	root.add_child(world)
	await process_frame
	var zone := world.get_node("CorridorStreamer/Seg00RamlTerminus/RamlPrecinct") as Node3D
	if not zone:
		quit(1)
		return
	var graph := world.get_node("TrackGraphManager") as TrackGraphManager
	graph.rebuild_index()
	var fences := get_nodes_in_group("raml_street_fence")
	var errors := 0
	var head := zone.get_node("Station/Canopy/Head") as MeshInstance3D
	var outline: PackedVector3Array = head.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var max_error := 0.0
	for point in outline:
		max_error = maxf(max_error, absf(Vector2(point.x,point.z).length()-8.5))
	var front := zone.to_local(head.to_global(Vector3(head.get_aabb().position.x,0,0)))
	var frame := zone.to_local(zone.get_node("Urban/MosaicBuilding").global_position)
	var shop := zone.get_node("Station/Pavilion/CentralShop") as Node3D
	var corner := head.to_local(shop.to_global(Vector3(0,0,2.35)))
	var overhang := 8.5 - Vector2(corner.x,corner.z).length()
	if max_error > .002 or absf(front.x-frame.x-24) > .002 or overhang < .60:
		push_error("Check canopy radius, plaza span and pavilion clearance")
		errors += 1
	print("Canopy radius error %.5f m, corner cover %.3f m, plaza %.3f m" %
			[max_error, overhang, front.x-frame.x])
	var tracks := zone.get_node("Rail").find_children("*","Path3D")
	if tracks.size() != 7 or fences.is_empty():
		errors += 1
	for edge: Path3D in tracks:
		if graph.get_edge(edge.name) != edge:
			push_error("Missing track index entry for "+edge.name)
			errors += 1
	for panel: Node3D in fences:
		for end in [-1.25,0,1.25]:
			var point := zone.to_local(panel.to_global(Vector3(end,0,0)))
			var low := INF
			var high := -INF
			for edge: Path3D in tracks:
				var nearest := edge.curve.get_closest_point(point)
				if absf(nearest.x-point.x) < 1.0:
					low = minf(low,nearest.z)
					high = maxf(high,nearest.z)
			if point.z > low-1.5 and point.z < high+1.5:
				push_error("Fence conflicts with rail corridor at %s" % point)
				errors += 1
	print("Raml: %d paths, %d street panels, %d conflicts" % [tracks.size(),fences.size(),errors])
	if DisplayServer.get_name() != "headless":
		var camera := Camera3D.new()
		world.add_child(camera)
		camera.current = true
		var output := "res://.godot/raml_views/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
		for key: String in VIEWS:
			if key=="evening":
				root.get_node("TimeOfDayBus").apply_preset("evening")
			camera.global_position = zone.to_global(VIEWS[key][0])
			var up := -zone.global_basis.z if key == "roof" else Vector3.UP
			camera.look_at(zone.to_global(VIEWS[key][1]),up)
			camera.fov = VIEWS[key][2]
			for i in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image.save_jpg(output+key+".jpg",.94)!=OK:
				errors += 1
			print(key, " draws: ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit(1 if errors else 0)

