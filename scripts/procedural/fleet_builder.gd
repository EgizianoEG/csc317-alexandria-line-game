extends RefCounted
## Build the interactive consist and two lightweight parked copies.


static func assemble(parent: Node3D, driver: TramDriver, rig: Node3D) -> void:
	for i in 3:
		var mount := rig if i == 0 else Node3D.new()
		if i > 0:
			mount.name = "MiddleCar" if i == 1 else "RearCar"
			parent.add_child(mount)
		var car := preload("res://scripts/procedural/blue_car.gd").new()
		car.name = "BlueRamlTram"
		mount.add_child(car)
		car.build(i)
		driver.cars.append(mount)


static func park(parent: Node3D, driver: TramDriver) -> void:
	for bay in [2, 3]:
		var track := driver.graph.get_edge("seg_00_raml_terminus__raml_stub_bay_%d" % bay) as Path3D
		var train := Node3D.new()
		train.name = "ParkedBay%d" % bay
		parent.add_child(train)
		for i in 3:
			var car := driver.cars[i].get_node("BlueRamlTram").duplicate() as Node3D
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


# Parked doors never move. Combine all instances of each paint finish per car.
static func _batch_parked_panels(car: Node3D) -> void:
	var groups := {}
	for node in car.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = node.multimesh
		if not mm.mesh is BoxMesh:
			continue
		var key: Color = mm.mesh.material.albedo_color
		if not groups.has(key):
			groups[key] = [mm.mesh, []]
		var relative: Transform3D = car.global_transform.affine_inverse() * node.global_transform
		for i in mm.instance_count:
			groups[key][1].append(relative * mm.get_instance_transform(i))
		node.free()
	for group in groups.values():
		var batch := MultiMeshInstance3D.new()
		batch.name = "PanelBatch%d" % car.get_child_count()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = group[0]
		mm.instance_count = group[1].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, group[1][i])
		batch.multimesh = mm
		car.add_child(batch)
