extends RefCounted
## Draw the exact rail curves sampled by the driver.


## Draw both Azarita crossovers and both Raml connectors from the same curves used for driving.
static func build(graph: TrackGraphManager, network: RefCounted) -> void:
	var rails := MultiMesh.new()
	rails.transform_format = MultiMesh.TRANSFORM_3D
	rails.mesh = BoxMesh.new()
	var bends: Array[Curve3D] = [network.diamond, network.raml_left]
	# Each of 80 steps on either Azarita crossover needs two rails and one sleeper.
	var pieces := 2 * 80 * 3
	for bend in bends:
		pieces += 2 * ceili(bend.get_baked_length() / .45)
	rails.instance_count = pieces
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("918e88")
	rails.mesh.material = metal
	for i in 2:
		for k in 80:
			var key := "cross%d" % (i + 1)
			var step: float = network.blocks[key].length / 80
			var a: Vector3 = network.sample(key, k * step)
			var b: Vector3 = network.sample(key, (k + 1) * step)
			# Orient each box along the chord between consecutive curve samples.
			var basis := Basis.looking_at((b - a).normalized())
			for j in 3:
				var size := Vector3(.07, .09, a.distance_to(b) + .004)
				var shift := Vector3((j - 1) * .7175, -.045, 0)
				if j == 1:
					size = Vector3(2.45, .08, .19)
					shift.y = -.13
				rails.set_instance_transform(
					(i * 80 + k) * 3 + j,
					Transform3D(basis * Basis.from_scale(size), (a + b) / 2 + basis * shift)
				)
	# Append the embedded Raml rail pairs after the sleeper sections in the same buffer.
	var first := 2 * 80 * 3
	for bend in bends:
		var length := bend.get_baked_length()
		var count := ceili(length / .45)
		for k in count:
			var a := bend.sample_baked(length * k / count)
			var b := bend.sample_baked(length * (k + 1) / count)
			var basis := Basis.looking_at((b - a).normalized())
			for j in 2:
				var shift := Vector3((j - .5) * 1.507, -.045, 0)
				var size := Vector3(.072, .09, a.distance_to(b) + .004)
				rails.set_instance_transform(
					first + k * 2 + j,
					Transform3D(basis * Basis.from_scale(size), (a + b) / 2 + basis * shift)
				)
		first += count * 2
	var links := MultiMeshInstance3D.new()
	links.name = "TramCrossovers"
	links.multimesh = rails
	graph.add_child(links)
	# All sampled positions are already in world space. Avoid applying the graph transform
	# twice.
	links.global_transform = Transform3D.IDENTITY
