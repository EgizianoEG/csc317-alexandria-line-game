@tool
extends MeshInstance3D
## A leafy branch cluster shared across the pruned roadside figs.
static var crown: ArrayMesh

func _ready() -> void:
	if not crown:
		crown = _grow()
	mesh = crown

func _validate_property(property: Dictionary) -> void:
	if property.name == "mesh":
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY

func _grow() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 317
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var core := SphereMesh.new()
	core.radius = .79
	core.height = 1.48
	core.radial_segments = 12
	core.rings = 8
	for v: Vector3 in core.get_faces():
		var n := v.normalized()
		var ripple := sin(n.x*17 + n.z*5)*cos(n.y*11)
		st.set_color(Color("#274622").lightened(.045*(ripple+1)))
		st.set_normal(n)
		st.add_vertex(v*(1.0+.16*ripple))
	for i in 260:
		var y := rng.randf_range(-1,1)
		var phi := i * 2.399963
		var r := sqrt(1.0-y*y)
		var n := Vector3(cos(phi)*r,y,sin(phi)*r)
		var t := n.cross(Vector3.UP).normalized()
		var base := n*rng.randf_range(.65,.96)
		var end := base+n*rng.randf_range(.14,.30)+Vector3.DOWN*.07
		var mid := base.lerp(end,.45)
		var w := t*rng.randf_range(.05,.123)
		var tint := Color("#234325").lerp(Color("#76923c"),rng.randf_range(.06,.83)+y*.13)
		for point: Vector3 in [base, mid+w, end, end, mid-w, base]:
			st.set_color(tint)
			st.set_normal(n)
			st.add_vertex(point)
	return st.commit()
