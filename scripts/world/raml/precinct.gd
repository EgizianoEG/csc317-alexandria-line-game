extends Node3D
## The source is always a collection of individually editable nodes. On play,
## instance repeated static components with matching meshes and finishes.
## Exclude paths and followers so reshaping a curve keeps the railway live.

@export var batch_static_parts := true


func _ready() -> void:
	if not batch_static_parts or DisplayServer.get_name() == "headless":
		return
	var groups := {}
	var surfaces := {}
	for area in [$Street, $Station, $Urban, $CecilHotelArcade]:
		for part: MeshInstance3D in area.find_children("*", "MeshInstance3D"):
			if not part.is_visible_in_tree() or not part.mesh or part.layers != 1:
				continue
			if part.material_overlay or part.visibility_range_begin or part.get_surface_override_material(0):
				continue
			# Combine differently sized primitives sharing a finish. Keep the
			# street and platform batches separate so they can be culled.
			if part.mesh is PrimitiveMesh and part.material_override:
				var shadow := part.cast_shadow
				if part.get_aabb().get_shortest_axis_size() < .06:
					shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var cell := floori(to_local(part.global_position).x / 85.0)
				var bucket := [part.material_override, shadow, part.visibility_range_end, cell]
				if not surfaces.has(bucket):
					surfaces[bucket] = []
				surfaces[bucket].append(part)
				continue
			var key := [part.mesh, part.material_override, part.cast_shadow, part.visibility_range_end]
			if not groups.has(key):
				groups[key] = []
			groups[key].append(part)
	var inv := global_transform.affine_inverse()
	for key: Array in surfaces:
		var pieces: Array = surfaces[key]
		if pieces.size() < 2:
			continue
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for piece: MeshInstance3D in pieces:
			tool.append_from(piece.mesh, 0, inv * piece.global_transform)
			piece.layers = 0
		var surface := MeshInstance3D.new()
		surface.mesh = tool.commit()
		surface.material_override = key[0]
		surface.cast_shadow = key[1]
		surface.visibility_range_end = key[2]
		add_child(surface)
	for parts: Array in groups.values():
		if parts.size() < 3:
			continue
		var first: MeshInstance3D = parts[0]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = first.mesh
		instances.instance_count = parts.size()
		for i in parts.size():
			var part: MeshInstance3D = parts[i]
			instances.set_instance_transform(i, inv * part.global_transform)
			part.layers = 0 # Leave child lights, labels and collision nodes intact.
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.material_override = first.material_override
		batch.visibility_range_end = first.visibility_range_end
		batch.cast_shadow = first.cast_shadow
		add_child(batch)

