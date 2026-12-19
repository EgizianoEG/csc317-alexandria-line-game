extends SceneTree
## Headless checks of the authored rail surfaces, not only compiler metadata.
## godot --headless --path . --script res://scripts/world/east/rail_check.gd

var _failures := 0
var _sections := 0
var _samples := 0
var _min_gap := INF
var _max_gap := -INF


func _initialize() -> void:
	_check.call_deferred()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _gauge(edge: Path3D) -> void:
	var a: PackedVector3Array = edge.get_node("BahriRail").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var b: PackedVector3Array = edge.get_node("QiblyRail").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var count := int(a.size() / 10.0)
	for i in count:
		_sections += 1
		if absf(a[8*count + 2*i].distance_to(b[2*i+1]) - 1.435) > .0002:
			_expect(false, "%s gauge at section %d" % [edge.name, i])
			return


func _platform(edge: Path3D, p: Dictionary) -> void:
	var center := Vector3(p.center_xyz[0],p.center_xyz[1],p.center_xyz[2])
	var normal := Vector3(p.outward_normal_xz[0],0,p.outward_normal_xz[1])
	var half := float(p.length_m) / 2
	var coping: Node3D
	var station: Node3D
	if p.station_id == "qaed_ibrahim":
		station = load("res://scenes/world/east/station_qaed_ibrahim_bahri.tscn").instantiate()
		coping = station.get_node("Platform/Coping")
	for i in roundi(20 * half) + 1:
		var s := float(p.served_offset_m) + i * .1 - half
		var pt := edge.to_global(edge.curve.sample_baked(s,true))
		var gap := (center - pt).dot(normal) - float(p.width_m) * .5 - 1.25
		if coping:
			var block := coping.get_child(clampi(floori(i / 6.0),0,coping.get_child_count()-1)) as Node3D
			gap += block.position.z + 1.27
		_samples += 1
		_min_gap = minf(_min_gap,gap)
		_max_gap = maxf(_max_gap,gap)
		if gap < .05 or gap > .15 or absf(pt.y - center.y) > .002:
			_expect(false, "%s edge gap %.4f at %.2f, rail level %.4f" % [edge.name, gap, s, pt.y])
			break
	if station:
		station.free()
	if p.station_id == "azarita":
		var crossing := edge.curve.get_closest_offset(Vector3(527.702,0,-303.505))
		var approach := 1.0 if p.side == "BAHRI" else -1.0
		_expect((float(p.served_offset_m)-crossing) * approach > half + 8, "Azarita platform order or road overlap")


func _wires(edge: Path3D) -> void:
	var wire := edge.get_node("ContactWires") as MeshInstance3D
	var verts: PackedVector3Array = wire.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# One contact strip plus four messenger chords and two droppers per span.
	var worst := 0.0
	for i in range(0,verts.size(),7*12):
		var a := (verts[i]+verts[i+1])*.5
		var b := (verts[i+2]+verts[i+4])*.5
		for j in 9:
			var point := a.lerp(b,j/8.0)
			var rail := edge.curve.get_closest_point(Vector3(point.x,0,point.z))
			var h := point.y-rail.y
			var error := Vector2(point.x-rail.x,point.z-rail.z).length()
			worst = maxf(worst,error)
			_expect(h>=5.5 and h<=6.0, "Wire height outside design range")
	print(edge.name," max contact deviation ",snappedf(worst,.001)," m")
	_expect(worst<=.20,"Contact line strays from track on "+str(edge.name))


func _check() -> void:
	for number in ["01","02"]:
		var rail := load("res://scenes/world/east/rail_"+number+".tscn").instantiate() as Node3D
		root.add_child(rail)
		var segment := String(rail.get_child(0).name).split("__")[0]
		var pl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data/compiled/"+segment+".placements.json"))
		for edge: Path3D in rail.get_children():
			_gauge(edge)
			_wires(edge)
			for p: Dictionary in pl.platforms:
				if p.served_edge_id == edge.name:
					_platform(edge,p)
			var crossings := [Vector2(527.702,-303.505)]
			if number == "01":
				crossings = [Vector2(172.861,-122.355)]
				if edge.get_meta("role") == "qaed_ibrahim_loop":
					crossings = []
					for pt in edge.curve.get_baked_points():
						_expect(absf(pt.y)<.001,"Turnaround rail above asphalt")
			for crossing: Vector2 in crossings:
				var s := edge.curve.get_closest_offset(Vector3(crossing.x,0,crossing.y))
				var radius := 5.6 if number == "02" else (3.7 if crossing.x < 180 else 1.8)
				for d in [-radius,0.0,radius]:
					var pt := edge.curve.sample_baked(s+d,true)
					_expect(absf(pt.y)<.001, "%s crossing not flush at %s" % [edge.name,pt])
		var edited := rail.get_child(0) as Path3D
		var tie := edited.get_node("Tie_30/Sleeper") as MeshInstance3D
		var old := tie.global_position
		tie.position.x += .012
		edited.curve.set_point_position(1, edited.curve.get_point_position(1) + Vector3.FORWARD)
		await process_frame
		await process_frame
		_gauge(edited)
		_expect(tie.global_position.distance_to(old) > .01,"Sleeper did not follow curve")
		var saved := PackedScene.new()
		_expect(saved.pack(rail) == OK, "Could not save rail scene")
		rail.free()
		var reopened := saved.instantiate()
		root.add_child(reopened)
		var restored := reopened.get_child(0).get_node("Tie_30/Sleeper") as MeshInstance3D
		_expect(is_equal_approx(restored.position.x,.012), "Lost sleeper offset")
		_gauge(reopened.get_child(0))
		reopened.free()
	print("Eastern rails: %d gauge samples, %d gap samples [%.5f,%.5f] m, %d failures." % [_sections,_samples,_min_gap,_max_gap,_failures])
	quit(1 if _failures else 0)


