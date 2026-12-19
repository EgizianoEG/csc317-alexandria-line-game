extends SceneTree
## Generate editable defaults. Never overwrite the authored scenes.

const CarBuilder = preload("res://scripts/procedural/blue_car.gd")
const UI = preload("res://scripts/procedural/ui_builder.gd")
const OUTPUT = "res://generated_defaults/"
const CARS = ["FrontCar", "MiddleCar", "RearCar"]


## Wait until the scene tree is ready before creating defaults.
func _initialize() -> void:
	run.call_deferred()


## Generate car and UI defaults in a separate folder to protect authored scenes.
func run() -> void:
	if DirAccess.dir_exists_absolute(OUTPUT):
		push_error("Move the previous generated_defaults folder before regenerating.")
		quit(1)
		return
	for folder in ["tram", "ui"]:
		if DirAccess.make_dir_recursive_absolute(OUTPUT + folder) != OK:
			quit(1)
			return
	for index in CARS.size():
		var car := CarBuilder.new()
		car.name = "BlueRamlTram"
		car.build(index, expand_parts)
		# Doors uses this relative path to restore each pair after loading the car.
		for door in car.leaves:
			var first: Node3D = door.pair[0]
			first.set_meta("fold_partner", first.get_path_to(door.pair[1]))
			first.set_meta("fold_direction", door.dir)
			first.set_meta("platform_side", door.side)
		car.set_script(null)
		for bogie in 2:
			var truck := car.get_node("Bogie%d" % bogie) as Node3D
			truck.position.z = (bogie - .5) * TramDriver.BOGIE_SPACING
		group_parts(car)
		var seat := car.get_node_or_null("DriverCab/DriverSeat") as Node3D
		if seat:
			var pivot := Vector3(-.33, 1.29, -6.91)
			seat.position += pivot
			for piece in seat.get_children():
				piece.position -= pivot
		if not save_scene(car, "tram/" + CARS[index]):
			return
	var menu := preload("res://scripts/ui/departure_menu.gd").new()
	menu.name = "DepartureMenu"
	UI.menu(menu, menu.fleet)
	if not save_scene(menu, "ui/DepartureMenu"):
		return
	var hud := HudLayer.new()
	hud.name = "DrivingHUD"
	UI.hud(hud)
	if not save_scene(hud, "ui/DrivingHUD"):
		return
	var result := EndScreen.new()
	result.name = "TripResult"
	UI.result(result)
	if save_scene(result, "ui/TripResult"):
		print("Generated editable scenes under ", OUTPUT)
		quit()


## Give every descendant an owner so PackedScene includes it when saving.
func save_scene(node: Node, path: String) -> bool:
	for child in node.find_children("*", "", true, false):
		child.owner = node
	var packed := PackedScene.new()
	var error := packed.pack(node)
	if error == OK:
		error = ResourceSaver.save(packed, OUTPUT + path + ".tscn")
	node.free()
	if error != OK:
		push_error("Cannot save " + path + " " + error_string(error))
		quit(1)
	return error == OK


## Restore individual editable primitives from their original local transforms.
func expand_parts(batch: MultiMeshInstance3D, transforms: Array) -> void:
	var parent := batch.get_parent()
	for pose in transforms:
		var part := MeshInstance3D.new()
		part.mesh = batch.multimesh.mesh
		part.transform = pose
		part.name = part_name(parent, part)
		part.set_meta("batch_at_runtime", true)
		parent.add_child(part, true)


## Infer editor labels from each primitive parent, material and dimensions.
func part_name(parent: Node, part: MeshInstance3D) -> String:
	var pos := part.position
	var size := part.scale.abs()
	if part.mesh.material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return "Glass"
	if parent.name.begins_with("Door"):
		return "DoorPanel" if size.z > .3 else "WindowFrame"
	if parent.name.begins_with("Bogie"):
		return "Wheel" if part.mesh is CylinderMesh else "AxleFrame"
	if parent.name == &"DriverSeat":
		if size.x > .4:
			return "Backrest" if size.y > .4 else "Cushion"
		return "Pedestal" if size.x > .1 else "Armrest"
	if parent.name.begins_with("Pantograph"):
		return "ArmBar"
	if parent.name.begins_with("CabPost"):
		return "Pillar"
	if pos.y > 5:
		return "ContactStrip"
	if pos.y > 3.3:
		return "RoofVent"
	if pos.y < .7:
		return "WheelDetail" if part.mesh is CylinderMesh else "Underframe"
	if pos.z < -7.6 and absf(pos.x) < 1 and pos.y < 1.9 and pos.z > -8.05:
		if size.x < .01:
			return "DialMark"
		if part.mesh is CylinderMesh:
			return "Gauge" if pos.y > 1.6 else "Button"
		return "Console"
	if absf(pos.z) > 8:
		return "EndFitting"
	if pos.y > 2.8 and size.y < .04:
		return "VentSlat"
	if pos.y < .85:
		return "Floor"
	if size.x < .05 and size.y > 2:
		return "Handrail"
	return "BodySection"


## Group parts around useful editing pivots while preserving car-space positions.
func group_parts(car: Node3D) -> void:
	var sections := {}
	for node in car.get_children():
		var label := String(node.name)
		var section := ""
		var pivot := Vector3.ZERO
		if label.begins_with("Door"):
			section = label.get_slice("_", 0) + "_" + label.get_slice("_", 1)
			var direction := int(node.get_meta("fold_direction", -1))
			pivot = node.position - Vector3(0, 0, direction * .525)
		elif label.begins_with("Console") or label.begins_with("Button") or label.begins_with("Gauge") or label.begins_with("DialMark") or label == "DriverSeat":
			section = "DriverCab"
			pivot = Vector3(0, 1.5, -7.5)
		elif label.begins_with("Pantograph") or label == "ContactStrip":
			section = "Pantograph"
			pivot = Vector3(0, 3.5, -4)
		elif label.begins_with("CabPost"):
			section = "WindowPillars"
		elif node is MeshInstance3D:
			section = "Bodywork"
			for role in ["Glass", "Floor", "Underframe", "VentSlat", "WheelDetail", "RoofVent", "Handrail", "EndFitting"]:
				if label.begins_with(role):
					section = role + "Group"
					break
		if section.is_empty():
			continue
		if not sections.has(section):
			var group := Node3D.new()
			group.name = section
			group.position = pivot
			car.add_child(group)
			sections[section] = group
		var parent: Node3D = sections[section]
		node.reparent(parent, false)
		# Subtract the group translation so the part stays in place.
		node.position -= parent.position
