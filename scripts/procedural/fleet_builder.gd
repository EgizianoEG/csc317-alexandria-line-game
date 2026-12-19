extends RefCounted
## Build the interactive consist and two lightweight parked copies.


## Attach saved or generated cars to the three mounts the driver positions along the rails.
static func assemble(
	parent: Node3D, driver: TramDriver, rig: Node3D, scene: PackedScene = null
) -> void:
	var consist := scene.instantiate() if scene else null
	for i in 3:
		var mount := rig if i == 0 else Node3D.new()
		if i > 0:
			mount.name = "MiddleCar" if i == 1 else "RearCar"
			parent.add_child(mount)
		var car: Node3D
		if consist:
			car = consist.get_node(["FrontCar", "MiddleCar", "RearCar"][i])
			# Detach the scene ownership link before freeing the temporary assembly root.
			car.owner = null
			consist.remove_child(car)
			# The rig already handles the separation shown in the editor preview.
			car.position.z -= i * TramDriver.PITCH
			_batch_editor_meshes(car)
		else:
			car = preload("res://scripts/procedural/blue_car.gd").new()
			car.build(i)
		car.name = "BlueRamlTram"
		mount.add_child(car)
		driver.cars.append(mount)
	if consist:
		consist.free()


## Convert eligible static parts to instances in their parent's coordinates during play.
static func _batch_editor_meshes(car: Node3D) -> void:
	var groups := {}
	for item in car.find_children("*", "MeshInstance3D", true, false):
		var part := item as MeshInstance3D
		if not part.get_meta("batch_at_runtime", false) or not part.mesh:
			continue
		# Keep scripted parts, hidden nodes and parent nodes intact for runtime behaviour.
		if part.get_child_count() or part.get_script() or not part.visible:
			continue
		if not part.mesh is PrimitiveMesh or part.material_override or part.material_overlay:
			continue
		if part.get_surface_override_material(0):
			continue
		# Only siblings sharing geometry, shadow settings and render layers can use the same batch.
		var key := [part.get_parent(), part.mesh, part.cast_shadow, part.layers]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key in groups:
		var parts: Array = groups[key]
		var batch := MultiMeshInstance3D.new()
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = key[1]
		mesh.instance_count = parts.size()
		for i in parts.size():
			mesh.set_instance_transform(i, parts[i].transform)
			parts[i].free()
		batch.multimesh = mesh
		batch.cast_shadow = key[2]
		batch.layers = key[3]
		batch.name = "PaintBatch"
		key[0].add_child(batch, true)


## Copy the train onto the two unselected rails and register their front couplers as obstacles.
static func park(parent: Node3D, driver: TramDriver) -> void:
	for bay in [2, 3]:
		var track := driver.graph.get_edge("seg_00_raml_terminus__raml_stub_bay_%d" % bay) as Path3D
		var train := Node3D.new()
		train.name = "ParkedBay%d" % bay
		parent.add_child(train)
		for i in 3:
			var car := driver.cars[i].get_node("BlueRamlTram").duplicate(0) as Node3D
			car.name = ["FrontCar", "MiddleCar", "RearCar"][i]
			train.add_child(car)
			var d := TramDriver.START - i * TramDriver.PITCH
			if i == 0:
				driver.network.occupied["bay%d" % bay] = d + driver.network.COUPLER
			var a := track.to_global(track.curve.sample_baked(d + 4.6))
			var b := track.to_global(track.curve.sample_baked(d - 4.6))
			car.global_transform = (
				Transform3D(Basis.looking_at((a - b).normalized()), (a + b) / 2)
				* Transform3D(car.basis, Vector3.ZERO)
			)
			for j in 2:
				var bogie := car.get_node("Bogie%d" % j) as Node3D
				bogie.global_position = a if j == 0 else b
			_batch_parked_panels(car)
			for item in car.get_children():
				if item is Label3D and item.text.is_valid_int():
					item.text = str(174 + bay * 3 + i)
				if item is GeometryInstance3D:
					item.visibility_range_end = 240


## Combine stationary panels in car space because parked doors never animate.
static func _batch_parked_panels(car: Node3D) -> void:
	var groups := {}
	for node in car.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = node.multimesh
		if not mm or not mm.mesh is BoxMesh or not node.is_visible_in_tree():
			continue
		var key := [mm.mesh, node.cast_shadow, node.layers]
		if not groups.has(key):
			groups[key] = [mm.mesh, []]
		# Inverse car transform times child world transform maps each panel into car-local
		# coordinates.
		var relative: Transform3D = car.global_transform.affine_inverse() * node.global_transform
		for i in mm.instance_count:
			groups[key][1].append(relative * mm.get_instance_transform(i))
		node.free()
	for key in groups:
		var group: Array = groups[key]
		var batch := MultiMeshInstance3D.new()
		batch.cast_shadow = key[1]
		batch.layers = key[2]
		batch.name = "PanelBatch%d" % car.get_child_count()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = group[0]
		mm.instance_count = group[1].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, group[1][i])
		batch.multimesh = mm
		car.add_child(batch)
