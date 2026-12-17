extends SceneTree
## Run with --headless --script res://scripts/world/raml/rail_check.gd.
## Check the actual generated mesh vertices, then reshape one curve in memory.

const PREFIX := "seg_00_raml_terminus__"

var _failures := 0
var _sections := 0


func _initialize() -> void:
	_check.call_deferred()


func _expect(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_failures += 1


func _gauge(edge: Path3D) -> void:
	var a: PackedVector3Array = edge.get_node("BahriRail").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var b: PackedVector3Array = edge.get_node("QiblyRail").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Five profile strips. The last vertex across the first rail, and first
	# across the second rail, are on the two inner faces of the rail heads.
	var count := int(a.size() / 10.0)
	for i in count:
		var left := a[8*count + 2*i]
		var right := b[2*i+1]
		_sections += 1
		if absf(left.distance_to(right) - 1.435) > .0001:
			_expect(false, "%s gauge at section %d" % [edge.name, i])
			return


func _check() -> void:
	var rail := load("res://scenes/world/raml/rail.tscn").instantiate() as Node3D
	root.add_child(rail)
	var paths := get_nodes_in_group("track_edges")
	_expect(paths.size() == 7, "The preview expects seven track edges")
	var stops := 0
	for path: Path3D in paths:
		_gauge(path)
		var curve := path.curve
		for i in ceili(curve.get_baked_length()):
			var point := curve.sample_baked(i)
			if not path.has_node("BufferStop") or point.x >= 86:
				_expect(absf(point.y) < .001, "Street level at %s" % point)
			elif point.x <= 76:
				_expect(absf(point.y - .085) < .001, "Raised approach at %s" % point)
		if path.has_node("BufferStop"):
			stops += 1
			var mount := path.get_node("BufferStop/Mount") as Node3D
			_expect(mount.global_basis.x.dot(Vector3.RIGHT) > .99, "Buffer orientation")
			_expect(mount.global_position.distance_to(curve.sample_baked(1.05)) < .01, "Buffer placement")
	_expect(stops == 3, "Three terminal stops")
	var siding := rail.get_node(PREFIX+"raml_stub_bay_3") as Path3D
	var part := siding.get_node("QiblyRail") as MeshInstance3D
	var tie := siding.get_node("Tie_20/Mount/Sleeper") as MeshInstance3D
	var old_mesh := part.mesh
	var old_pos := tie.global_position
	var finish := StandardMaterial3D.new()
	part.material_override = finish
	tie.position.x += .012
	siding.curve.set_point_position(1, Vector3(20, .09, 13.35))
	await process_frame
	await process_frame
	_expect(part.mesh != old_mesh, "Curve change should refresh track geometry")
	_expect(part.material_override == finish, "Keep the override on a changed rail")
	_expect(absf(tie.global_position.z - old_pos.z) > .1, "Sleeper should follow a changed track")
	_expect(is_equal_approx(tie.position.x, .012), "Keep sleeper offset after reshaping")
	_gauge(siding)
	var saved := PackedScene.new()
	_expect(saved.pack(rail) == OK, "Pack edited rails into a scene")
	rail.free()
	var reopened := saved.instantiate()
	var edited := reopened.get_node(PREFIX+"raml_stub_bay_3") as Path3D
	var head := edited.get_node("QiblyRail") as MeshInstance3D
	_expect(head.mesh == null, "Generated mesh data should not be baked into edited scenes")
	root.add_child(reopened)
	_expect(head.material_override == finish, "Keep the manual finish after reloading")
	_expect(is_equal_approx(edited.curve.get_point_position(1).z, 13.35), "Keep custom curvature")
	_gauge(edited)
	reopened.free()
	print("Raml rails: %d gauge samples, %d failures." % [_sections, _failures])
	quit(1 if _failures else 0)
