@tool
extends Path3D
## Raml track in local metres. Regenerate mesh data, never replace the edited
## nodes. The Path3D also drives the existing preview and the sleeper followers.

const GAUGE := 1.435
const HEAD := .072
const OFFSET := (GAUGE + HEAD) * .5
const STEP := .32

@export var terminal_bed := false
@export var branch := false

var _pending := false


func _ready() -> void:
	curve_changed.connect(_queue_update)
	_rebuild()


func _queue_update() -> void:
	if not _pending:
		_pending = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree():
		return
	if curve == null or curve.point_count < 2 or curve.get_baked_length() < .01:
		for child in get_children():
			if child is MeshInstance3D:
				child.mesh = null
		return

	# Shared cross sections prevent gaps at chord boundaries. Measure gauge
	# perpendicular to the local tangent, not along the station's global z axis.
	# Give inset rails a small render bias so they remain visible on asphalt.
	# Fade it out on exposed track, including the joint with the next segment.
	var crown := .004 if branch else .006
	var length := curve.get_baked_length()
	var intervals := ceili(length / STEP)
	var centers := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in intervals + 1:
		var distance := length * i / intervals
		var a := curve.sample_baked(maxf(0, distance - .12), true)
		var b := curve.sample_baked(minf(length, distance + .12), true)
		var lateral := Vector3(a.z - b.z, 0, b.x - a.x).normalized()
		var p := curve.sample_baked(distance, true)
		p.y -= crown * smoothstep(0.0, .025, p.y)
		centers.push_back(p)
		normals.push_back(lateral)

	# Narrow dark flangeways remain visible in the asphalt. A few millimetres
	# separate wear faces at diamonds to avoid coplanar shimmer in OpenGL.
	for side in [-1.0, 1.0]:
		var rail := "Bahri" if side < 0 else "Qibly"
		var rc: float = side * OFFSET
		_sweep(rail+"Rail", centers, normals, rc, [
			Vector2(-.036, -.025), Vector2(-.036, crown-.004),
			Vector2(-.032, crown), Vector2(.032, crown),
			Vector2(.036, crown-.004), Vector2(.036, -.025)])
		_sweep(rail+"Web", centers, normals, rc, [
			Vector2(-.070, -.045), Vector2(-.014, -.038),
			Vector2(-.014, -.023), Vector2(.014, -.023),
			Vector2(.014, -.038), Vector2(.070, -.045)])
		_sweep(rail+"Groove", centers, normals, rc-side*.022, [
			Vector2(-.085, -.0005), Vector2(-.085, .0015),
			Vector2(.085, .0015), Vector2(.085, -.0005)], true)

	if terminal_bed:
		_sweep("Ballast", centers, normals, 0, [
			Vector2(-1.48, -.09), Vector2(-1.29, -.066),
			Vector2(1.29, -.066), Vector2(1.48, -.09)])


# The cross section runs from left to right. Keep sharp profile corners
# but share indexed vertices along each strip for smooth bends.
func _sweep(part: String, centers: PackedVector3Array, normals: PackedVector3Array,
		offset: float, profile: Array[Vector2], road_level := false) -> void:
	var target := get_node_or_null(NodePath(part)) as MeshInstance3D
	if target == null:
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for k in profile.size()-1:
		var span := profile[k+1] - profile[k]
		var distance := 0.0
		for i in centers.size():
			var p := centers[i]
			if i > 0:
				distance += p.distance_to(centers[i-1])
			if road_level:
				p.y = 0.0
			var n := normals[i]
			var surface_normal := (Vector3.UP * span.x - n * span.y).normalized()
			for j in 2:
				var q := profile[k+j]
				tool.set_normal(surface_normal)
				tool.set_uv(Vector2(distance, j * span.length()))
				tool.add_vertex(p + n * (offset+q.x) + Vector3.UP*q.y)
			if i > 0:
				for index in [base-2, base, base+1, base-2, base+1, base-1]:
					tool.add_index(index)
			base += 2
	tool.generate_tangents()
	target.mesh = tool.commit()
