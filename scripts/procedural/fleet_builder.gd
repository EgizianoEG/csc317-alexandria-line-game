extends RefCounted
## Assemble the one playable train.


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
