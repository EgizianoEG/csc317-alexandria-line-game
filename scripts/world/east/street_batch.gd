extends Node3D
## One render batch per finish and 60 m cell. Never change editor meshes,
## collision bodies, or the authored scene. Path anchors are ready first.
@export var batch_on_play := true

func _ready() -> void:
	if not batch_on_play or DisplayServer.get_name() == "headless":
		return
	var cells := {}
	var repeats := {}
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if not piece.mesh or piece.layers != 1 or not piece.is_visible_in_tree() or piece.material_overlay:
			continue
		if piece.mesh.get_surface_count() != 1 or piece.get_surface_override_material(0):
			continue
		var cell := floori(to_local(piece.global_position).x / 60)
		var shadow := piece.cast_shadow
		if piece.name == &"Panel" or piece.get_aabb().get_shortest_axis_size() < .085:
			shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var key := [cell, piece.material_override, shadow, piece.visibility_range_end]
		# Keep imported meshes and their distance levels intact.
		if not piece.mesh.resource_path.is_empty() and not piece.mesh.resource_path.contains("::"):
			key.append(piece.mesh)
			if not repeats.has(key):
				repeats[key] = []
			repeats[key].append(piece)
			continue
		if not piece.material_override:
			continue
		if not cells.has(key):
			cells[key] = []
		cells[key].append(piece)
	var inv := global_transform.affine_inverse()
	for key: Array in repeats:
		var parts: Array = repeats[key]
		if parts.size() < 2:
			continue
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = key[4]
		instances.instance_count = parts.size()
		for i in parts.size():
			instances.set_instance_transform(i, inv * parts[i].global_transform)
			parts[i].layers = 0
			parts[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.material_override = key[1]
		batch.cast_shadow = key[2]
		batch.visibility_range_end = key[3]
		add_child(batch)
	for key: Array in cells:
		if cells[key].size() < 3:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for piece: MeshInstance3D in cells[key]:
			st.append_from(piece.mesh, 0, inv * piece.global_transform)
			piece.layers = 0
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var batch := MeshInstance3D.new()
		batch.mesh = st.commit()
		batch.material_override = key[1]
		batch.cast_shadow = key[2]
		batch.visibility_range_end = key[3]
		add_child(batch)
