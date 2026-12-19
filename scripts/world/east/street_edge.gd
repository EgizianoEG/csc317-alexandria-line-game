@tool
extends Path3D
## Anchors follow a fraction of this edge. Edit the visible child to offset it.
## Each sidewalk/curb pair shares the same two end sections, even on bends.

func _ready() -> void:
	if not curve_changed.is_connected(realign):
		curve_changed.connect(realign)
	realign()

func _side(d: float) -> Vector3:
	var t := curve.sample_baked(d + .05) - curve.sample_baked(maxf(0, d - .05))
	return Vector3(-t.z, 0, t.x).normalized()

func realign() -> void:
	if not curve or curve.get_baked_length() < .01:
		return
	var length := curve.get_baked_length()
	for anchor: Node3D in get_children():
		if not anchor.has_meta("fraction"):
			continue
		var d := length * float(anchor.get_meta("fraction"))
		var side := _side(d)
		anchor.transform = Transform3D(Basis(Vector3.UP.cross(side), Vector3.UP, side), curve.sample_baked(d))
		var span := float(anchor.get_meta("span", 0.0)) * length
		if span <= 0:
			continue
		var lo := maxf(0, d - span * .5)
		var hi := minf(length, d + span * .5)
		var inv := anchor.transform.affine_inverse()
		var a := inv * curve.sample_baked(lo)
		var b := inv * curve.sample_baked(hi)
		for part: MeshInstance3D in anchor.get_children():
			if part.has_meta("section"):
				var section: Vector3 = part.get_meta("section")
				_slab(part, a, b, inv.basis * _side(lo), inv.basis * _side(hi), section, lo, length-hi)
			elif part.name == &"Panel":
				part.scale.x = a.distance_to(b) / 2.5
				var shape := BoxShape3D.new()
				shape.size = Vector3(2.5, .98, .09)
				part.get_node("Body/Shape").shape = shape

# For a return, the face and rear of the curb follow concentric arcs.
# Preserve the back of the paving against the building line.
func _corner(normal: Vector3, offset: float, distance: float, radius: float, direction: float) -> Vector3:
	var side: float = get_meta("returns",Vector3.ZERO).z
	if radius <= 0 or distance >= radius or absf(offset) > .24:
		return normal * offset
	var along := Vector3.UP.cross(normal)
	var x := clampf(1.0-distance/radius,0,1)
	var inner := radius - absf(offset)
	return normal * side * (radius-inner*sqrt(1-x*x)) + along * direction * x * absf(offset)

func _slab(part: MeshInstance3D, a: Vector3, b: Vector3, na: Vector3, nb: Vector3, section: Vector3, lo: float, remaining: float) -> void:
	var r: Vector3 = get_meta("returns",Vector3.ZERO)
	var length := curve.get_baked_length()
	var left := lo < length*.5
	var right := remaining < length*.5
	var v := PackedVector3Array()
	for offset: float in [section.x, section.y]:
		var p := a + _corner(na,offset,minf(lo,length-lo),r.x if left else r.y,1 if left else -1)
		var q := b + _corner(nb,offset,minf(remaining,length-remaining),r.y if right else r.x,-1 if right else 1)
		if v.is_empty():
			v.append_array([p,q])
		else:
			v.append_array([q,p])
	for i in 4:
		v.append(v[i] + Vector3.UP * section.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in [4,5,6,4,6,7, 0,2,1,0,3,2, 0,1,5,0,5,4, 1,2,6,1,6,5, 2,3,7,2,7,6, 3,0,4,3,4,7]:
		st.set_uv(Vector2(v[i].x, v[i].z))
		st.add_vertex(v[i])
	st.generate_normals()
	st.generate_tangents()
	part.mesh = st.commit()
	var hull := ConvexPolygonShape3D.new()
	hull.points = v
	part.get_node("Body/Shape").shape = hull
