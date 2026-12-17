extends Node3D
## Godot keeps each curb, post and column independent in the editor.
## Collapse repeated modules at runtime only. Leave physics and labels in place.

@export var batch_repetitions := true


func _ready() -> void:
	if not batch_repetitions or DisplayServer.get_name() == "headless":
		return
	var groups := {}
	for part: MeshInstance3D in find_children("*", "MeshInstance3D"):
		if not part.is_visible_in_tree() or not part.mesh or part.material_overlay:
			continue
		if part.layers != 1 or part.visibility_range_end or part.get_surface_override_material(0):
			continue
		var key := [part.mesh, part.material_override, part.cast_shadow]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	var inv := global_transform.affine_inverse()
	for key: Array in groups:
		var parts: Array = groups[key]
		if parts.size() < 3:
			continue
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = key[0]
		instances.instance_count = parts.size()
		for i in parts.size():
			instances.set_instance_transform(i, inv * parts[i].global_transform)
			parts[i].layers = 0
			parts[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.material_override = key[1]
		batch.cast_shadow = key[2]
		add_child(batch)
