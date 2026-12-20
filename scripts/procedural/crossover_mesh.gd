extends RefCounted
## Draw the one Azarita crossover on the same curve as the tram.
static func build(graph: TrackGraphManager, driver: TramDriver) -> void:
	var rails := MultiMesh.new()
	rails.transform_format = MultiMesh.TRANSFORM_3D
	rails.mesh = BoxMesh.new()
	rails.instance_count = 80 * 3
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("918e88")
	rails.mesh.material = metal
	var step := (TramDriver.SWITCH_END - TramDriver.SWITCH_START) / 80.0
	for k in 80:
		var at := TramDriver.SWITCH_START + k * step
		var a := driver.crossover(at)
		var b := driver.crossover(at + step)
		# Orient each box along the chord between consecutive curve samples.
		var basis := Basis.looking_at((b - a).normalized())
		for j in 3:
			var size := Vector3(.07, .09, a.distance_to(b) + .004)
			var shift := Vector3((j - 1) * .7175, -.045, 0)
			if j == 1:
				size = Vector3(2.45, .08, .19)
				shift.y = -.13
			rails.set_instance_transform(
				k * 3 + j,
				Transform3D(basis * Basis.from_scale(size), (a + b) / 2 + basis * shift)
			)
	var links := MultiMeshInstance3D.new()
	links.name = "TramCrossovers"
	links.multimesh = rails
	graph.add_child(links)
	# All sampled positions are already in world space. Avoid applying the graph transform
	# twice.
	links.global_transform = Transform3D.IDENTITY
