extends SceneTree
## Offline play build. Run after editing any source scene or rebuilding segments.
const OUT := "res://scenes/world/preview/"
var distant := {}
var finishes := {}
var foliage := SphereMesh.new()
var leaf_material := StandardMaterial3D.new()
var cube := BoxMesh.new()

func _initialize() -> void:
	cube.size = Vector3.ONE
	foliage.radial_segments = 8
	foliage.rings = 4
	foliage.radius = .93
	foliage.height = 1.75
	leaf_material.albedo_color = Color("#39652b")
	run.call_deferred()

func own(parent: Node, item: Node, scene: Node) -> void:
	parent.add_child(item,true)
	item.owner = scene

func assign_owner(item: Node, scene: Node) -> void:
	item.owner = scene
	for child in item.get_children():
		assign_owner(child,scene)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var source := load("res://scenes/world/alexandria_world.tscn").instantiate() as Node3D
	root.add_child(source)
	await physics_frame
	await physics_frame
	for segment: Node3D in source.get_node("CorridorStreamer").get_children():
		var scene := Node3D.new()
		scene.name = segment.name
		scene.set_meta("segment_id",segment.get_meta("segment_id"))
		var groups := {}
		var paving := {}
		var bodies := {}
		for area in segment.get_children():
			if area.name in [&"Platforms",&"OperationsAndSpawns"]:
				var copy := area.duplicate()
				scene.add_child(copy)
				assign_owner(copy,scene)
				continue
			collect(area,scene,groups,paving,bodies)
		for key: Array in groups:
			emit_group(scene,key,groups[key])
		for key: Array in paving:
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(paving[key])
			var holder := CollisionShape3D.new()
			holder.shape = shape
			own(bodies[key],holder,scene)
		var packed := PackedScene.new()
		if packed.pack(scene)!=OK or ResourceSaver.save(packed,OUT+str(segment.name)+".scn",ResourceSaver.FLAG_COMPRESS)!=OK:
			push_error("Could not bake "+str(segment.name))
			quit(1)
			return
		print(segment.name," baked ",scene.find_children("*","",true,false).size()," nodes")
		scene.free()
	quit()

func collect(n: Node, scene: Node3D, groups: Dictionary, paving: Dictionary, bodies: Dictionary) -> void:
	if n is Node3D:
		var xf: Transform3D = n.global_transform
		var cell := Vector2i(floori(xf.origin.x/64),floori(xf.origin.z/64))
		if n is Path3D and n.is_in_group("track_edges"):
			var path := Path3D.new()
			path.name = n.name
			path.curve = n.curve
			path.transform = xf
			for k in n.get_meta_list(): path.set_meta(k,n.get_meta(k))
			path.add_to_group("track_edges",true)
			own(scene,path,scene)
		elif n is CollisionShape3D and n.get_parent() is StaticBody3D and n.shape and not n.disabled:
			var body := n.get_parent() as StaticBody3D
			var key := [cell,body.collision_layer,body.collision_mask]
			if not bodies.has(key):
				var target := StaticBody3D.new()
				target.collision_layer = body.collision_layer
				target.collision_mask = body.collision_mask
				own(scene,target,scene)
				bodies[key] = target
			if n.shape is ConvexPolygonShape3D and n.shape.points.size()==8 and body.get_parent().has_meta("section"):
				var v: PackedVector3Array = xf * n.shape.points
				var tris: PackedVector3Array = paving.get(key,PackedVector3Array())
				for j in [4,5,6,4,6,7,0,1,5,0,5,4,1,2,6,1,6,5,2,3,7,2,7,6,3,0,4,3,4,7,0,2,1,0,3,2]:
					tris.append(v[j])
				paving[key] = tris
			else:
				var holder := CollisionShape3D.new()
				holder.shape = n.shape
				holder.transform = xf
				own(bodies[key],holder,scene)
		elif n is BakedMultiMeshInstance and n.multimesh.mesh.resource_path.contains("parked_car"):
			for transform in n.baked_transforms:
				var pos: Transform3D = xf * transform
				var key := [cell_for(pos.origin),n.multimesh.mesh,n.material_override,n.cast_shadow,n.visibility_range_end]
				if not groups.has(key): groups[key]=[]
				groups[key].append(pos)
		elif n is Label3D or n is CSGPolygon3D or n is OmniLight3D or n is BakedMultiMeshInstance:
			var item := n.duplicate() as Node3D
			item.transform = xf
			own(scene,item,scene)
		elif n is MeshInstance3D and n.mesh and (n.is_visible_in_tree() or (n.get_meta("rail_visibility",false) and n.get_parent().position.y >= .066)):
			var mesh: Mesh = n.mesh
			var mat: Material = n.material_override
			var limit: float = n.visibility_range_end
			var shadow: int = n.cast_shadow
			var size: Vector3 = n.get_aabb().size * xf.basis.get_scale().abs()
			var center: Vector3 = xf * n.get_aabb().get_center()
			cell = Vector2i(floori(center.x/64),floori(center.z/64))
			if size[size.max_axis_index()] < 3.5:
				limit = minf(limit if limit>0 else 1000,120.0)
				if size[size.min_axis_index()] < .12:
					shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mesh.resource_path.contains("parked_car") or mesh.resource_path.ends_with("/fence.obj"):
				cell = cell_for(center)
			if n.name.begins_with("Leaves") and n.get_script():
				var id := [cell_for(center),mesh,mat,shadow,200.0,"leaves"]
				if not groups.has(id): groups[id]=[]
				groups[id].append(xf)
				return
			var textured: bool = mesh is BoxMesh and mat is StandardMaterial3D and mat.uv1_triplanar
			if mesh is BoxMesh and mat and not textured:
				xf.basis = xf.basis.scaled_local(mesh.size)
				mesh = cube
			# Painted box parts share one draw per finish and spatial cell.
			# Texture mapping, transparency and emissive surfaces remain distinct.
			if mesh==cube and mat is StandardMaterial3D and not mat.albedo_texture and not mat.emission_enabled and not mat.transparency and not mat.vertex_color_use_as_albedo:
				var finish := [mat.roughness,mat.metallic,mat.cull_mode,mat.shading_mode]
				if not finishes.has(finish):
					var base := mat.duplicate() as StandardMaterial3D
					base.vertex_color_use_as_albedo = true
					base.vertex_color_is_srgb = true
					base.albedo_color = Color.WHITE
					finishes[finish] = base
				var id := [cell,mesh,finishes[finish],shadow,limit,"tint"]
				if not groups.has(id): groups[id]=[]
				groups[id].append([xf,mat.albedo_color])
				for child in n.get_children():
					collect(child,scene,groups,paving,bodies)
				return
			var merge := textured or n.has_meta("section") or n.name.begins_with("Road_") or n.name.begins_with("Bldg_")
			if merge:
				for i in mesh.get_surface_count():
					var material: Material = n.get_active_material(i)
					var id := [cell,null,material,shadow,limit,-1 if textured else (mesh as ArrayMesh).surface_get_format(i)]
					if not groups.has(id): groups[id]=[]
					groups[id].append([mesh,i,xf])
			else:
				var id := [cell,mesh,mat,shadow,limit]
				if not groups.has(id): groups[id]=[]
				groups[id].append(xf)
	for child in n.get_children():
		collect(child,scene,groups,paving,bodies)

func cell_for(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/32),floori(p.z/32))

func far_mesh(path: String) -> Mesh:
	if not distant.has(path):
		var props := PropMeshFactory.new()
		if path.ends_with("/fence.obj"):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for y in [.1,.77,.91]:
				PropMeshFactory.add_box(st,Vector3(0,y,0),Vector3(2.5,.055,.05))
			for i in 12:
				PropMeshFactory.add_box(st,Vector3(-1.25+i*2.5/12,.46,0),Vector3(.035,.92,.04))
			distant[path] = st.commit()
		else:
			distant[path] = props.build_parked_car_taxi() if path.contains("taxi") else props.build_parked_car_sedan()
	return distant[path]

func emit_group(scene: Node3D,key: Array,parts: Array) -> void:
	var path: String = key[1].resource_path if key[1]!=null else ""
	var leaves: bool = key.size()==6 and key[1]!=null and key[5]=="leaves"
	if leaves or path.contains("parked_car") or path.ends_with("/fence.obj"):
		# Identical bounds keep the near and far ranges synchronized.
		var near := make_group(key,parts)
		var far_key := key.duplicate()
		far_key[1] = foliage if leaves else far_mesh(path)
		if leaves:
			far_key[2] = leaf_material
		far_key[3] = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var far := make_group(far_key,parts)
		var bounds := AABB()
		for i in parts.size():
			var box: AABB = parts[i] * key[1].get_aabb()
			bounds = box if i==0 else bounds.merge(box)
		if parts.size()==1: bounds = key[1].get_aabb()
		near.custom_aabb = bounds
		far.custom_aabb = bounds
		near.visibility_range_end = 62
		near.visibility_range_end_margin = 0
		far.visibility_range_begin = 62
		own(scene,near,scene)
		own(scene,far,scene)
	else:
		own(scene,make_group(key,parts),scene)

func make_group(key: Array,parts: Array) -> GeometryInstance3D:
	var result: GeometryInstance3D
	if key[1]==null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for entry: Array in parts:
			st.append_from(entry[0],entry[1],entry[2])
		var combined := MeshInstance3D.new()
		combined.mesh = st.commit()
		result = combined
	elif parts.size()==1 and (key.size()==5 or key[5]!="tint"):
		var single := MeshInstance3D.new()
		single.mesh = key[1]
		single.transform = parts[0]
		result = single
	else:
		var batch := BakedMultiMeshInstance.new()
		batch.multimesh = MultiMesh.new()
		batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		batch.multimesh.mesh = key[1]
		if key.size()>5 and key[5]=="tint":
			var colors := PackedColorArray()
			for part: Array in parts:
				batch.baked_transforms.append(part[0])
				colors.append(part[1])
			batch.baked_colors = colors
		else:
			batch.baked_transforms.assign(parts)
		result = batch
	result.cast_shadow = key[3]
	result.material_override = key[2]
	result.visibility_range_end = key[4]
	result.visibility_range_end_margin = 10 if key[4]>0 else 0
	return result
