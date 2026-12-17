@tool
extends "res://scripts/world/raml/rail_path.gd"
## Matching rail heads, web and flangeway at the Raml seam. Relative to the
## asphalt, y=0 is embedded and y=.089 is the top of an exposed rail.
## The path is both the preview edge and the source of the visible geometry.

@export var inner_edge := 0.0:
	set(value):
		inner_edge = value
		if is_inside_tree():
			_queue_update()
@export var vegetation := false:
	set(value):
		vegetation = value
		if is_inside_tree():
			_queue_update()


func _rebuild() -> void:
	super._rebuild()
	if not is_inside_tree() or curve == null or curve.point_count < 2:
		return
	var length := curve.get_baked_length()
	if length < .01:
		return
	var centers := PackedVector3Array()
	var normals := PackedVector3Array()
	var intervals := ceili(length / STEP)
	for i in intervals + 1:
		var s := length * i / intervals
		var p := curve.sample_baked(s, true)
		var delta := curve.sample_baked(s + .12, true) - curve.sample_baked(s - .12, true)
		# Bury the ballast below the road at grade crossings. Expose it as
		# the rail rises out of the asphalt. Lower the loop slightly at merges.
		p.y = minf(.012, p.y - .042) - (.002 if branch else 0.0)
		centers.append(p)
		normals.append(Vector3(-delta.z, 0, delta.x).normalized())
	_sweep("Gravel", centers, normals, 0, [
		Vector2(-1.32, -.02), Vector2(-1.25, 0), Vector2(1.25, 0), Vector2(1.32, -.02)])
	# Each track owns the strip to the centre of the median. Allow a small
	# overlap at varying track spacings and stagger heights to avoid z-fighting.
	if inner_edge != 0:
		var y := -.003 if inner_edge > 0 else -.005
		_sweep("Median", centers, normals, 0, [
			Vector2(minf(inner_edge, 1.20), y), Vector2(maxf(inner_edge, -1.20), y)])
	elif has_node("Median"):
		$Median.mesh = null
	if vegetation:
		_sweep("Infill", centers, normals, 0, [
			Vector2(-.54, .001), Vector2(-.47, .008), Vector2(.47, .008), Vector2(.54, .001)])
	elif has_node("Infill"):
		$Infill.mesh = null
	_update_sleepers()
	_update_wires()


func _update_sleepers() -> void:
	# Editors retain individually movable children. At runtime batch identical
	# sleepers after applying every child's local override, never before.
	var batches: Dictionary = {}
	for mount in get_children():
		if not mount is PathFollow3D:
			continue
		var sleeper := mount.get_node_or_null("Sleeper") as MeshInstance3D
		if not sleeper or not sleeper.mesh:
			continue
		# Do not batch a deliberately hidden or individually painted tie.
		if Engine.is_editor_hint():
			continue
		if not sleeper.has_meta("rail_visibility"):
			sleeper.set_meta("rail_visibility", sleeper.visible)
		var exposed: bool = mount.position.y >= .066 and sleeper.get_meta("rail_visibility")
		sleeper.visible = exposed and sleeper.material_override != null
		if not exposed or sleeper.visible:
			continue
		if not batches.has(sleeper.mesh):
			batches[sleeper.mesh] = []
		batches[sleeper.mesh].append(mount.transform * sleeper.transform)
	if Engine.is_editor_hint():
		return
	for item in get_children(true):
		if item is MultiMeshInstance3D and item.has_meta("rail_batch"):
			item.free()
	for mesh: Mesh in batches:
		var instance := MultiMeshInstance3D.new()
		instance.set_meta("rail_batch", true)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = batches[mesh].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, batches[mesh][i])
		instance.multimesh = multi
		add_child(instance, false, Node.INTERNAL_MODE_BACK)

# Dropper and contact points share the rail curve. The messenger dips between
# supports while the contact wire stays level across asphalt transitions.
@export var wire_offsets: Dictionary[int, Vector3] = {}:
	set(value):
		wire_offsets = value
		if is_inside_tree():
			_queue_update()


func _update_wires() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := curve.get_baked_length()
	var count := ceili(length / (5.0 if branch else 14.0))
	var previous := Vector3.ZERO
	for i in count+1:
		var distance := length * i / count
		var tangent := curve.sample_baked(distance+.15) - curve.sample_baked(distance-.15)
		var side := Vector3(-tangent.z,0,tangent.x).normalized()
		var p := curve.sample_baked(distance,true)
		p.y = 5.734
		# No stagger at shared segment endpoints.
		if i != 0 and i != count:
			p += side * (.16 if i % 2 else -.16)
		p += wire_offsets.get(i,Vector3.ZERO)
		if i > 0:
			_contact(st,previous,p,length*(i-1)/count,distance)
		previous = p
	$ContactWires.mesh = st.commit()


func _contact(st: SurfaceTool, a: Vector3, b: Vector3, start: float, finish: float) -> void:
	# A single long chord cuts across a tight bend. Add registration points
	# only where the wire would stray outside the 20 cm stagger envelope.
	if finish-start > 1.0:
		var mid := (start+finish)*.5
		var rail := curve.sample_baked(mid,true)
		var chord := a.lerp(b,.5)
		if Vector2(chord.x-rail.x,chord.z-rail.z).length() > .10:
			rail.y = chord.y
			_contact(st,a,rail,start,mid)
			_contact(st,rail,b,mid,finish)
			return
	_wire(st,a,b,.012)
	var last := a + Vector3.UP * .85
	for j in range(1,5):
		var t := j / 4.0
		var foot := a.lerp(b,t)
		var top := foot + Vector3.UP * (.85 - .15*4*t*(1-t))
		_wire(st,last,top,.010)
		if j == 2 or j == 4:
			_wire(st,foot,top,.007)
		last = top


func _wire(st: SurfaceTool, a: Vector3, b: Vector3, radius: float) -> void:
	var axis := (b-a).normalized()
	var cross := axis.cross(Vector3.UP if absf(axis.y) < .99 else Vector3.RIGHT).normalized()
	for n: Vector3 in [cross,axis.cross(cross)]:
		var d := n*radius
		st.set_normal(axis.cross(n))
		for point: Vector3 in [a-d,a+d,b+d,b+d,b-d,a-d]:
			st.add_vertex(point)
