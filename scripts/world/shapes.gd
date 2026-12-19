class_name Shapes
extends RefCounted
# Helpers that create coloured shapes

static func add_mesh(parent: Node, res: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	m.mesh = res
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


static func add_box(parent: Node, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var b = BoxMesh.new()
	b.size = size
	return add_mesh(parent, b, pos, color)
