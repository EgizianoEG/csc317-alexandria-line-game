class_name MeshBuilders
extends RefCounted
## Offline geometry builders for Alexandria Line world segments (Passes A-D).
##
## All meshes follow Godot 4 clockwise front-face winding, gl_compatibility material
## constraints, and <= 4 materials per chunked ArrayMesh.

const TOR_Y: float = 4.20
const SEAWALL_Y: float = 3.80
const PARAPET_H: float = 0.60
const SEA_Y: float = 0.0
const GAUGE_M: float = 1.435
const CURB_BLACK := Color("#222428")
const CURB_YELLOW := Color("#D6A428")

const SHADER_FACADE_PATH: String = "res://shaders/alexandria_facade.gdshader"
const SHADER_WATER_PATH: String = "res://shaders/water_seafront.gdshader"
const SHADER_WIRE_PATH: String = "res://shaders/catenary_wire.gdshader"

const TEX_FACADE_ALB: String = "res://assets/textures/world/alexandria_facade_albedo.png"
const TEX_FACADE_NRM: String = "res://assets/textures/world/alexandria_facade_normal.png"
const TEX_FACADE_ORM: String = "res://assets/textures/world/alexandria_facade_orm.png"
const TEX_FACADE_EM: String = "res://assets/textures/world/alexandria_facade_emissive_mask.png"

const TEX_ROAD_ALB: String = "res://assets/textures/world/road_rail_albedo.png"
const TEX_ROAD_NRM: String = "res://assets/textures/world/road_rail_normal.png"
const TEX_ROAD_ORM: String = "res://assets/textures/world/road_rail_orm.png"

const TEX_CORN_ALB: String = "res://assets/textures/world/corniche_stone_albedo.png"
const TEX_CORN_NRM: String = "res://assets/textures/world/corniche_stone_normal.png"
const TEX_CORN_ORM: String = "res://assets/textures/world/corniche_stone_orm.png"

const PBR_BASE_DIR: String = "res://assets/textures/pbr/"
const TEX_PLASTER_ALB: String = "res://assets/textures/pbr/plaster/albedo.jpg"
const TEX_PLASTER_NRM: String = "res://assets/textures/pbr/plaster/normal_gl.jpg"
const TEX_PLASTER_RGH: String = "res://assets/textures/pbr/plaster/rough.jpg"

var _mat_cache: Dictionary = {}


## Creates the shared Alexandrian facade ShaderMaterial.
func get_facade_material() -> Material:
	if _mat_cache.has("facade"):
		return _mat_cache["facade"] as Material
	var shader: Shader = load(SHADER_FACADE_PATH) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("albedo_tex", load(TEX_FACADE_ALB))
	mat.set_shader_parameter("normal_tex", load(TEX_FACADE_NRM))
	mat.set_shader_parameter("orm_tex", load(TEX_FACADE_ORM))
	mat.set_shader_parameter("emissive_mask_tex", load(TEX_FACADE_EM))
	mat.set_shader_parameter("plaster_albedo_tex", load(TEX_PLASTER_ALB))
	mat.set_shader_parameter("plaster_normal_tex", load(TEX_PLASTER_NRM))
	mat.set_shader_parameter("plaster_rough_tex", load(TEX_PLASTER_RGH))
	_mat_cache["facade"] = mat
	return mat


## Creates the shared zero-copy opaque seafront ShaderMaterial.
func get_water_material() -> Material:
	if _mat_cache.has("water"):
		return _mat_cache["water"] as Material
	var shader: Shader = load(SHADER_WATER_PATH) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_mat_cache["water"] = mat
	return mat


## Creates the shared matte charcoal catenary wire ShaderMaterial.
func get_wire_material() -> Material:
	if _mat_cache.has("wire"):
		return _mat_cache["wire"] as Material
	var shader: Shader = load(SHADER_WIRE_PATH) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_mat_cache["wire"] = mat
	return mat


## Creates the shared road/rail/platform PBR trim-sheet material.
func get_road_rail_material() -> Material:
	if _mat_cache.has("road_rail"):
		return _mat_cache["road_rail"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(TEX_ROAD_ALB) as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load(TEX_ROAD_NRM) as Texture2D
	mat.ao_enabled = true
	mat.ao_texture = load(TEX_ROAD_ORM) as Texture2D
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness_texture = load(TEX_ROAD_ORM) as Texture2D
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.roughness = 1.0
	mat.metallic = 0.05
	_mat_cache["road_rail"] = mat
	return mat


## Creates a seamless 2K PBR StandardMaterial3D from `res://assets/textures/pbr/<subdir>/`.
func _make_pbr_material(
	cache_key: String,
	subdir: String,
	normal_scale: float = 1.0,
	roughness_mult: float = 1.0,
	metallic_val: float = 0.0
) -> Material:
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key] as Material
	var base: String = PBR_BASE_DIR + subdir + "/"
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(base + "albedo.jpg") as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load(base + "normal_gl.jpg") as Texture2D
	mat.normal_scale = normal_scale
	mat.roughness = roughness_mult
	mat.roughness_texture = load(base + "rough.jpg") as Texture2D
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	mat.ao_enabled = true
	mat.ao_texture = load(base + "ao.jpg") as Texture2D
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	mat.metallic = metallic_val
	mat.uv1_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[cache_key] = mat
	return mat


## Creates the seamless 2K asphalt roadway PBR material.
func get_asphalt_material() -> Material:
	var mat := _make_pbr_material("pbr_asphalt", "asphalt", 0.9, 1.0, 0.0) as StandardMaterial3D
	mat.albedo_color = Color(0.50, 0.51, 0.53)
	return mat


## Creates the seamless 2K crushed-stone railway ballast PBR material.
func get_ballast_material() -> Material:
	return _make_pbr_material("pbr_ballast", "ballast", 1.1, 1.0, 0.0)


## Creates the seamless 2K granite sett / cobblestone tramway PBR material.
func get_cobble_material() -> Material:
	return _make_pbr_material("pbr_cobble", "cobble", 1.0, 1.0, 0.0)


## Creates the seamless 2K sidewalk & urban ground paving PBR material.
func get_paving_material() -> Material:
	var mat := _make_pbr_material("pbr_paving", "paving", 0.85, 1.0, 0.0) as StandardMaterial3D
	mat.albedo_color = Color(0.76, 0.74, 0.70)
	return mat


## Creates the seamless 2K Corniche & curb limestone PBR material.
func get_limestone_material() -> Material:
	return _make_pbr_material("pbr_limestone", "limestone", 0.95, 1.0, 0.0)


## Creates the dark weathered creosote timber / concrete sleeper PBR material.
func get_sleeper_material() -> Material:
	if _mat_cache.has("sleeper"):
		return _mat_cache["sleeper"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#4A423A")
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.normal_enabled = true
	mat.normal_texture = load(PBR_BASE_DIR + "ballast/normal_gl.jpg") as Texture2D
	mat.normal_scale = 0.4
	_mat_cache["sleeper"] = mat
	return mat


## Creates the shared Corniche limestone PBR material (delegates to seamless 2K limestone).
func get_corniche_material() -> Material:
	return get_limestone_material()


## Creates the weathered Alexandria sidewalk/paving material (delegates to seamless 2K paving).
func get_ground_paving_material() -> Material:
	return get_paving_material()


## Creates the brushed steel material for rail heads.
func get_rail_steel_material() -> Material:
	if _mat_cache.has("rail_steel"):
		return _mat_cache["rail_steel"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#888D94")
	mat.metallic = 0.85
	mat.roughness = 0.34
	_mat_cache["rail_steel"] = mat
	return mat


## Creates the canopy cream / blue trim material for platforms.
func get_canopy_material(is_blue: bool) -> Material:
	var key: String = "canopy_blue" if is_blue else "canopy_cream"
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#3D85B2") if is_blue else Color("#ECE3D3")
	mat.roughness = 0.72
	mat.metallic = 0.1
	_mat_cache[key] = mat
	return mat


## Creates the Mediterranean park grass PBR material (falls back cleanly to matte green).
func get_grass_material() -> Material:
	if _mat_cache.has("pbr_grass"):
		return _mat_cache["pbr_grass"] as Material
	var base: String = PBR_BASE_DIR + "grass/"
	if ResourceLoader.exists(base + "albedo.jpg"):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load(base + "albedo.jpg") as Texture2D
		if ResourceLoader.exists(base + "normal_gl.jpg"):
			mat.normal_enabled = true
			mat.normal_texture = load(base + "normal_gl.jpg") as Texture2D
			mat.normal_scale = 0.9
		if ResourceLoader.exists(base + "rough.jpg"):
			mat.roughness_texture = load(base + "rough.jpg") as Texture2D
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
			mat.roughness = 1.0
		else:
			mat.roughness = 0.92
		if ResourceLoader.exists(base + "ao.jpg"):
			mat.ao_enabled = true
			mat.ao_texture = load(base + "ao.jpg") as Texture2D
			mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
		mat.metallic = 0.0
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mat_cache["pbr_grass"] = mat
		return mat
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color("#4A6B38")
	fallback.roughness = 0.92
	fallback.metallic = 0.0
	_mat_cache["pbr_grass"] = fallback
	return fallback


## Creates the vertex-colored Egyptian alternating black-and-yellow curbstone material.
func get_curb_stripe_material() -> Material:
	if _mat_cache.has("curb_stripe"):
		return _mat_cache["curb_stripe"] as Material
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.metallic = 0.0
	var nrm_path: String = PBR_BASE_DIR + "limestone/normal_gl.jpg"
	if ResourceLoader.exists(nrm_path):
		mat.normal_enabled = true
		mat.normal_texture = load(nrm_path) as Texture2D
		mat.normal_scale = 0.75
	_mat_cache["curb_stripe"] = mat
	return mat


## Creates the weathered off-white road lane marking paint material.
func get_lane_marking_material() -> Material:
	if _mat_cache.has("lane_marking"):
		return _mat_cache["lane_marking"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#DCD8CE")
	mat.roughness = 0.78
	mat.metallic = 0.0
	_mat_cache["lane_marking"] = mat
	return mat


## Creates the dark weathered cast-iron pedestrian guardrail material.
func get_guardrail_material() -> Material:
	if _mat_cache.has("guardrail"):
		return _mat_cache["guardrail"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#2B2E33")
	mat.metallic = 0.65
	mat.roughness = 0.52
	_mat_cache["guardrail"] = mat
	return mat


## Builds the subdivided opaque Mediterranean sea apron mesh (+250 m offshore) with COLOR.r shore-distance.
func build_sea_chunk_mesh(
	coast_pts: Array[Vector2],
	bahri_n: Vector2,
	sea_offshore_m: float
) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if coast_pts.size() < 2:
		return mesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Subdivide near shore for smooth surf gradient & wave displacement
	var offshore_steps: PackedFloat32Array = PackedFloat32Array([0.0, 4.0, 10.0, 18.0, 30.0, 60.0, 110.0, 175.0, sea_offshore_m])
	var bn: Vector2 = bahri_n.normalized()

	for i: int in range(coast_pts.size() - 1):
		var c0: Vector2 = coast_pts[i]
		var c1: Vector2 = coast_pts[i + 1]
		for j: int in range(offshore_steps.size() - 1):
			var d0: float = offshore_steps[j]
			var d1: float = offshore_steps[j + 1]
			var r0: float = clampf(d0 / 30.0, 0.0, 1.0)
			var r1: float = clampf(d1 / 30.0, 0.0, 1.0)

			var p00 := Vector3(c0.x + bn.x * d0, SEA_Y, c0.y + bn.y * d0)
			var p10 := Vector3(c1.x + bn.x * d0, SEA_Y, c1.y + bn.y * d0)
			var p11 := Vector3(c1.x + bn.x * d1, SEA_Y, c1.y + bn.y * d1)
			var p01 := Vector3(c0.x + bn.x * d1, SEA_Y, c0.y + bn.y * d1)

			_add_quad_colored(
				st,
				p00, p01, p11, p10,
				Vector2(float(i), d0 * 0.05),
				Vector2(float(i), d1 * 0.05),
				Vector2(float(i + 1), d1 * 0.05),
				Vector2(float(i + 1), d0 * 0.05),
				Color(r0, 0.0, 0.0, 1.0),
				Color(r1, 0.0, 0.0, 1.0),
				Color(r1, 0.0, 0.0, 1.0),
				Color(r0, 0.0, 0.0, 1.0)
			)

	st.set_material(get_water_material())
	st.commit(mesh)
	mesh.surface_set_name(0, "SeafrontWater")
	return mesh


## Builds the Corniche seawall, 0.60 m limestone safety parapet, and inland corridor ground slab.
func build_terrain_and_seawall_chunk(
	coast_pts: Array[Vector2],
	spine_dir: Vector2,
	qibly_n: Vector2,
	s0: float,
	s1: float,
	q_inland_max: float
) -> Dictionary:
	var visual_mesh := ArrayMesh.new()
	var seawall_collider_tris: PackedVector3Array = PackedVector3Array()
	var ground_collider_tris: PackedVector3Array = PackedVector3Array()

	var st_corniche := SurfaceTool.new()
	st_corniche.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ground := SurfaceTool.new()
	st_ground.begin(Mesh.PRIMITIVE_TRIANGLES)

	var ground_y: float = TOR_Y - 0.07
	var qn: Vector2 = qibly_n.normalized()
	var bn: Vector2 = -qn
	var u_corn_acc: float = 0.0
	var u_ground_acc: float = 0.0

	# 1. Ground slab from coastline inland to q_inland_max along chunk [s0, s1]
	if coast_pts.size() >= 2:
		for i: int in range(coast_pts.size() - 1):
			var c0: Vector2 = coast_pts[i]
			var c1: Vector2 = coast_pts[i + 1]
			var len_seg: float = c0.distance_to(c1)
			if len_seg < 0.05:
				continue
			# Promenade edge 6 m inland from seawall
			var pr0: Vector2 = c0 + qn * 6.0
			var pr1: Vector2 = c1 + qn * 6.0
			# Far inland boundary at q_inland_max along qibly normal from spine
			var sc0: float = c0.dot(spine_dir)
			var sc1: float = c1.dot(spine_dir)
			var in0: Vector2 = spine_dir * sc0 + qn * q_inland_max
			var in1: Vector2 = spine_dir * sc1 + qn * q_inland_max

			var uc0: float = u_corn_acc
			var uc1: float = u_corn_acc + len_seg / 2.5
			u_corn_acc = uc1

			# Seawall vertical face (SEA_Y - 1.2 -> SEAWALL_Y, facing seaward)
			var sw_b0 := Vector3(c0.x, -1.2, c0.y)
			var sw_b1 := Vector3(c1.x, -1.2, c1.y)
			var sw_t0 := Vector3(c0.x, SEAWALL_Y, c0.y)
			var sw_t1 := Vector3(c1.x, SEAWALL_Y, c1.y)
			var v_sw_h: float = (SEAWALL_Y - (-1.2)) / 2.5
			_add_quad_uv(
				st_corniche, sw_b1, sw_t1, sw_t0, sw_b0,
				Vector2(uc1, v_sw_h), Vector2(uc1, 0.0),
				Vector2(uc0, 0.0), Vector2(uc0, v_sw_h)
			)

			# Low 0.60 m safety parapet wall (0.45 m thick) along coastline
			var par_w: float = 0.45
			var p_sea0 := Vector3(c0.x, SEAWALL_Y, c0.y)
			var p_sea1 := Vector3(c1.x, SEAWALL_Y, c1.y)
			var p_top_sea0 := Vector3(c0.x, SEAWALL_Y + PARAPET_H, c0.y)
			var p_top_sea1 := Vector3(c1.x, SEAWALL_Y + PARAPET_H, c1.y)
			var p_in0 := Vector3(c0.x + qn.x * par_w, SEAWALL_Y, c0.y + qn.y * par_w)
			var p_in1 := Vector3(c1.x + qn.x * par_w, SEAWALL_Y, c1.y + qn.y * par_w)
			var p_top_in0 := Vector3(p_in0.x, SEAWALL_Y + PARAPET_H, p_in0.z)
			var p_top_in1 := Vector3(p_in1.x, SEAWALL_Y + PARAPET_H, p_in1.z)

			var v_par_h: float = PARAPET_H / 2.5
			var v_par_w: float = par_w / 2.5
			# Outer (-Z), inner (+Z), top (+Y) faces of parapet
			_add_quad_uv(st_corniche, p_sea1, p_top_sea1, p_top_sea0, p_sea0,
				Vector2(uc1, v_par_h), Vector2(uc1, 0.0), Vector2(uc0, 0.0), Vector2(uc0, v_par_h))
			_add_quad_uv(st_corniche, p_in0, p_top_in0, p_top_in1, p_in1,
				Vector2(uc0, v_par_h), Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, v_par_h))
			_add_quad_uv(st_corniche, p_top_sea0, p_top_sea1, p_top_in1, p_top_in0,
				Vector2(uc0, v_par_w), Vector2(uc1, v_par_w), Vector2(uc1, 0.0), Vector2(uc0, 0.0))

			_push_quad_tris(seawall_collider_tris, sw_b1, p_top_sea1, p_top_sea0, sw_b0)
			_push_quad_tris(seawall_collider_tris, p_in0, p_top_in0, p_top_in1, p_in1)
			_push_quad_tris(seawall_collider_tris, p_top_sea0, p_top_sea1, p_top_in1, p_top_in0)

			# Promenade paving deck (SEAWALL_Y -> ground_y slope over 6 m, +Y up)
			var pm_a := Vector3(c0.x, SEAWALL_Y, c0.y)
			var pm_b := Vector3(pr0.x, ground_y, pr0.y)
			var pm_c := Vector3(pr1.x, ground_y, pr1.y)
			var pm_d := Vector3(c1.x, SEAWALL_Y, c1.y)
			var v_prom: float = 6.0 / 2.5
			_add_quad_uv(
				st_corniche, pm_a, pm_d, pm_c, pm_b,
				Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, v_prom), Vector2(uc0, v_prom)
			)
			_push_quad_tris(ground_collider_tris, pm_a, pm_d, pm_c, pm_b)

			# Inland urban ground plane (+Y up) in continuous dark asphalt (4.0 m tile)
			var g_a := Vector3(pr0.x, ground_y, pr0.y)
			var g_b := Vector3(in0.x, ground_y, in0.y)
			var g_c := Vector3(in1.x, ground_y, in1.y)
			var g_d := Vector3(pr1.x, ground_y, pr1.y)
			var ug0: float = u_ground_acc
			var ug1: float = u_ground_acc + len_seg / 4.0
			u_ground_acc = ug1
			var v_in0: float = c0.distance_to(in0) / 4.0
			var v_in1: float = c1.distance_to(in1) / 4.0
			_add_quad_uv(
				st_ground, g_a, g_d, g_c, g_b,
				Vector2(ug0, 0.0), Vector2(ug1, 0.0), Vector2(ug1, v_in1), Vector2(ug0, v_in0)
			)
			_push_quad_tris(ground_collider_tris, g_a, g_d, g_c, g_b)
	else:
		# Fallback flat ground slab (+Y up)
		var q0: float = -80.0
		var c0_p: Vector2 = spine_dir * s0 + qn * q0
		var c1_p: Vector2 = spine_dir * s1 + qn * q0
		var in0_p: Vector2 = spine_dir * s0 + qn * q_inland_max
		var in1_p: Vector2 = spine_dir * s1 + qn * q_inland_max
		var ga := Vector3(c0_p.x, ground_y, c0_p.y)
		var gb := Vector3(in0_p.x, ground_y, in0_p.y)
		var gc := Vector3(in1_p.x, ground_y, in1_p.y)
		var gd := Vector3(c1_p.x, ground_y, c1_p.y)
		var u_span: float = absf(s1 - s0) / 4.0
		var v_span: float = absf(q_inland_max - q0) / 4.0
		_add_quad_uv(st_ground, ga, gd, gc, gb, Vector2(0.0, 0.0), Vector2(u_span, 0.0), Vector2(u_span, v_span), Vector2(0.0, v_span))
		_push_quad_tris(ground_collider_tris, ga, gd, gc, gb)

	# Ensure bn unused variable silence
	var _unused_bn: float = bn.x
	st_corniche.set_material(get_limestone_material())
	st_corniche.commit(visual_mesh)
	if visual_mesh.get_surface_count() > 0:
		visual_mesh.surface_set_name(visual_mesh.get_surface_count() - 1, "CornichePromenade")
	st_ground.set_material(get_asphalt_material())
	st_ground.commit(visual_mesh)
	if visual_mesh.get_surface_count() > 0:
		visual_mesh.surface_set_name(visual_mesh.get_surface_count() - 1, "CorridorGround")

	return {
		"mesh": visual_mesh,
		"seawall_tris": seawall_collider_tris,
		"ground_tris": ground_collider_tris,
	}


## Builds a batched road ribbon ArrayMesh (asphalt roadways, footways, dashed lane markings, 0.18 m Egyptian black-and-yellow curbs) + collider triangles.
func build_roads_chunk_mesh(roads: Array) -> Dictionary:
	var mesh := ArrayMesh.new()
	var st_asphalt := SurfaceTool.new()
	st_asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_footway := SurfaceTool.new()
	st_footway.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_markings := SurfaceTool.new()
	st_markings.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_asphalt: bool = false
	var has_footway: bool = false
	var has_markings: bool = false
	var has_curb: bool = false
	var col_tris := PackedVector3Array()

	const CURB_H: float = 0.18
	const CURB_W: float = 0.22
	const DASH_LEN: float = 3.0
	const DASH_CYCLE: float = 7.0 # 3.0 m dash + 4.0 m gap
	const MARK_HALF_W: float = 0.07

	for rd: Dictionary in roads:
		var pts_raw: Array = rd.get("points_xyz", [])
		if pts_raw.size() < 2:
			continue
		var hw: float = float(rd.get("width_m", 8.0)) * 0.5
		var highway: String = String(rd.get("highway", "residential"))
		var is_foot: bool = (highway == "footway" or highway == "pedestrian")
		var is_main: bool = bool(rd.get("is_corniche", false)) or (highway in ["primary", "secondary", "trunk", "tertiary"])
		var y_road: float = TOR_Y - (0.04 if is_foot else 0.03)
		var v_road: float = (hw * 2.0) / 4.0
		var u_rd_acc: float = 0.0
		var cum_s: float = 0.0

		for i: int in range(pts_raw.size() - 1):
			var a_arr: Array = pts_raw[i]
			var b_arr: Array = pts_raw[i + 1]
			var a := Vector2(float(a_arr[0]), float(a_arr[2]))
			var b := Vector2(float(b_arr[0]), float(b_arr[2]))
			var seg_len: float = a.distance_to(b)
			if seg_len < 0.05:
				continue
			var dir: Vector2 = (b - a) / seg_len
			var nrm_unit := Vector2(-dir.y, dir.x)
			var nrm := nrm_unit * hw
			var p0 := Vector3(a.x - nrm.x, y_road, a.y - nrm.y)
			var p1 := Vector3(a.x + nrm.x, y_road, a.y + nrm.y)
			var p2 := Vector3(b.x + nrm.x, y_road, b.y + nrm.y)
			var p3 := Vector3(b.x - nrm.x, y_road, b.y - nrm.y)
			var u0: float = u_rd_acc
			var u1: float = u_rd_acc + seg_len / 4.0
			u_rd_acc = u1
			if is_foot:
				_add_quad_uv(st_footway, p0, p3, p2, p1, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, v_road), Vector2(u0, v_road))
				has_footway = true
			else:
				_add_quad_uv(st_asphalt, p0, p3, p2, p1, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, v_road), Vector2(u0, v_road))
				has_asphalt = true

				# Dashed white lane centerlines (0.14 m wide, 3.0 m dash / 4.0 m gap) on main & Corniche roads
				if is_main:
					var y_mark: float = y_road + 0.008
					var m_nrm: Vector2 = nrm_unit * MARK_HALF_W
					var k_start: int = int(floor(cum_s / DASH_CYCLE))
					var k_end: int = int(floor((cum_s + seg_len) / DASH_CYCLE))
					for k: int in range(k_start, k_end + 1):
						var d0: float = maxf(0.0, float(k) * DASH_CYCLE - cum_s)
						var d1: float = minf(seg_len, float(k) * DASH_CYCLE + DASH_LEN - cum_s)
						if d1 - d0 < 0.05:
							continue
						var da: Vector2 = a + dir * d0
						var db: Vector2 = a + dir * d1
						var mp0 := Vector3(da.x - m_nrm.x, y_mark, da.y - m_nrm.y)
						var mp1 := Vector3(da.x + m_nrm.x, y_mark, da.y + m_nrm.y)
						var mp2 := Vector3(db.x + m_nrm.x, y_mark, db.y + m_nrm.y)
						var mp3 := Vector3(db.x - m_nrm.x, y_mark, db.y - m_nrm.y)
						_add_quad_uv(st_markings, mp0, mp3, mp2, mp1, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))
						has_markings = true

				# 0.18 m tall x 0.22 m wide alternating 1.0 m black-and-yellow Egyptian curbstones
				var y_top: float = y_road + CURB_H
				for side_sign: float in [-1.0, 1.0]:
					_add_striped_curb_segment(st_curb, a, b, dir, nrm_unit, side_sign, hw, CURB_W, y_road, y_top, cum_s)
				has_curb = true

			cum_s += seg_len
			_push_quad_tris(col_tris, p0, p3, p2, p1)

	if has_asphalt:
		st_asphalt.set_material(get_asphalt_material())
		st_asphalt.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "AsphaltRoads")
	if has_footway:
		st_footway.set_material(get_paving_material())
		st_footway.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "FootwayPaving")
	if has_markings:
		st_markings.set_material(get_lane_marking_material())
		st_markings.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "LaneMarkings")
	if has_curb:
		st_curb.set_material(get_curb_stripe_material())
		st_curb.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "RoadCurbs")
	return {"mesh": mesh, "tris": col_tris}


## Builds batched track bed (granite setts or gravel ballast), 3D sleepers, cast-iron guardrails on ballasted tracks, and twin 1.435 m steel rails.
func build_tracks_chunk_mesh(tracks: Array, is_raml_sett: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_bed := SurfaceTool.new()
	st_bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sleepers := SurfaceTool.new()
	st_sleepers.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rails := SurfaceTool.new()
	st_rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_guardrails := SurfaceTool.new()
	st_guardrails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_bed: bool = false
	var has_sleepers: bool = false
	var has_rails: bool = false
	var has_guardrails: bool = false

	var bed_half_w: float = 1.25
	var v_bed: float = (bed_half_w * 2.0) / 2.5
	var rail_w: float = 0.072
	var half_g: float = (GAUGE_M + rail_w) * 0.5

	const SLEEPER_SPACING: float = 0.75
	const SLEEPER_HALF_W: float = 1.10 # 2.20 m total width across normal
	const SLEEPER_HALF_L: float = 0.11 # 0.22 m total length along tangent
	const GUARD_OFFSET: float = 1.55
	const GUARD_POST_SPACING: float = 2.5
	const GUARD_H: float = 0.90
	const GUARD_TOP_Y: float = 0.88
	const GUARD_MID_Y: float = 0.48
	const GUARD_POST_HALF: float = 0.03
	const GUARD_BAR_HALF: float = 0.025

	for tr: Dictionary in tracks:
		var pts_raw: Array = tr.get("points_xyz", [])
		if pts_raw.size() < 2:
			continue
		var u_bed_acc: float = 0.0
		var cum_s: float = 0.0
		var next_sleeper_s: float = SLEEPER_SPACING * 0.5
		var next_post_s: float = GUARD_POST_SPACING * 0.5

		for i: int in range(pts_raw.size() - 1):
			var a_arr: Array = pts_raw[i]
			var b_arr: Array = pts_raw[i + 1]
			var a := Vector2(float(a_arr[0]), float(a_arr[2]))
			var b := Vector2(float(b_arr[0]), float(b_arr[2]))
			var seg_len: float = a.distance_to(b)
			if seg_len < 0.05:
				continue
			var dir: Vector2 = (b - a) / seg_len
			var nrm := Vector2(-dir.y, dir.x)
			# Keep downstream running rails inset in the asphalt. Only the
			# station's three Curve3D approaches have exposed sleepers.
			var y_bed: float = TOR_Y - .03
			var y_rail_bot: float = TOR_Y - 0.055
			var y_rail_top: float = y_bed + .004

			# Track bed strip with true-meter UVs (1 UV unit = 2.5 m)
			var b0 := Vector3(a.x - nrm.x * bed_half_w, y_bed, a.y - nrm.y * bed_half_w)
			var b1 := Vector3(a.x + nrm.x * bed_half_w, y_bed, a.y + nrm.y * bed_half_w)
			var b2 := Vector3(b.x + nrm.x * bed_half_w, y_bed, b.y + nrm.y * bed_half_w)
			var b3 := Vector3(b.x - nrm.x * bed_half_w, y_bed, b.y - nrm.y * bed_half_w)
			var ub0: float = u_bed_acc
			var ub1: float = u_bed_acc + seg_len / 2.5
			u_bed_acc = ub1
			_add_quad_uv(st_bed, b0, b3, b2, b1, Vector2(ub0, 0.0), Vector2(ub1, 0.0), Vector2(ub1, v_bed), Vector2(ub0, v_bed))
			has_bed = true

			# 3D sleepers every 0.75 m + continuous cast-iron guardrails on ballasted tracks
			if not is_raml_sett:
				var sl_y0: float = TOR_Y - 0.145
				var sl_y1: float = TOR_Y - 0.045
				while next_sleeper_s <= cum_s + seg_len:
					var local_s: float = next_sleeper_s - cum_s
					var cen_2d: Vector2 = a + dir * local_s
					var c_back: Vector2 = cen_2d - dir * SLEEPER_HALF_L
					var c_front: Vector2 = cen_2d + dir * SLEEPER_HALF_L
					var bl_2d: Vector2 = c_back - nrm * SLEEPER_HALF_W
					var br_2d: Vector2 = c_back + nrm * SLEEPER_HALF_W
					var fr_2d: Vector2 = c_front + nrm * SLEEPER_HALF_W
					var fl_2d: Vector2 = c_front - nrm * SLEEPER_HALF_W

					var tbl := Vector3(bl_2d.x, sl_y1, bl_2d.y)
					var tbr := Vector3(br_2d.x, sl_y1, br_2d.y)
					var tfr := Vector3(fr_2d.x, sl_y1, fr_2d.y)
					var tfl := Vector3(fl_2d.x, sl_y1, fl_2d.y)
					var bbl := Vector3(bl_2d.x, sl_y0, bl_2d.y)
					var bbr := Vector3(br_2d.x, sl_y0, br_2d.y)
					var bfr := Vector3(fr_2d.x, sl_y0, fr_2d.y)
					var bfl := Vector3(fl_2d.x, sl_y0, fl_2d.y)

					# Top (+Y)
					_add_quad_uv(st_sleepers, tbl, tfl, tfr, tbr, Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.2, 1.0), Vector2(0.0, 1.0))
					# Front (+dir), Back (-dir), Right (+nrm), Left (-nrm)
					_add_quad_uv(st_sleepers, bfr, tfr, tfl, bfl, Vector2(0.0, 0.1), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 0.1))
					_add_quad_uv(st_sleepers, bbl, tbl, tbr, bbr, Vector2(0.0, 0.1), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 0.1))
					_add_quad_uv(st_sleepers, bbr, tbr, tfr, bfr, Vector2(0.0, 0.1), Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.2, 0.1))
					_add_quad_uv(st_sleepers, bfl, tfl, tbl, bbl, Vector2(0.0, 0.1), Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.2, 0.1))
					has_sleepers = true
					next_sleeper_s += SLEEPER_SPACING

				# Street side only. Interior faces and the loop remain unfenced.
				var outside: Array[float] = []
				match tr.get("role", ""):
					"bahri_main_trunk": outside.append(-1.0)
					"qibly_main_trunk": outside.append(1.0)
				var y_g0: float = TOR_Y - 0.07
				for g_side: float in outside:
					var ga_c: Vector2 = a + nrm * (g_side * GUARD_OFFSET)
					var gb_c: Vector2 = b + nrm * (g_side * GUARD_OFFSET)
					var rail_in_a: Vector2 = ga_c - nrm * GUARD_BAR_HALF
					var rail_in_b: Vector2 = gb_c - nrm * GUARD_BAR_HALF
					var rail_out_a: Vector2 = ga_c + nrm * GUARD_BAR_HALF
					var rail_out_b: Vector2 = gb_c + nrm * GUARD_BAR_HALF
					for ry: float in [y_g0 + GUARD_MID_Y, y_g0 + GUARD_TOP_Y]:
						_add_solid_box_uv(st_guardrails, rail_in_a, rail_in_b, rail_out_b, rail_out_a, ry - GUARD_BAR_HALF, ry + GUARD_BAR_HALF)
				has_guardrails = has_guardrails or not outside.is_empty()

				while next_post_s <= cum_s + seg_len:
					var lp: float = next_post_s - cum_s
					var p_cen: Vector2 = a + dir * lp
					for g_side: float in outside:
						var gp: Vector2 = p_cen + nrm * (g_side * GUARD_OFFSET)
						var pa: Vector2 = gp - dir * GUARD_POST_HALF - nrm * GUARD_POST_HALF
						var pb: Vector2 = gp + dir * GUARD_POST_HALF - nrm * GUARD_POST_HALF
						var pb_o: Vector2 = gp + dir * GUARD_POST_HALF + nrm * GUARD_POST_HALF
						var pa_o: Vector2 = gp - dir * GUARD_POST_HALF + nrm * GUARD_POST_HALF
						_add_solid_box_uv(st_guardrails, pa, pb, pb_o, pa_o, y_g0, y_g0 + GUARD_H)
					next_post_s += GUARD_POST_SPACING
			cum_s += seg_len

			# Left & right brushed steel rail heads + outer flange faces
			var u_rail: float = seg_len
			for side: float in [-1.0, 1.0]:
				var rc: float = side * half_g
				var r_in: float = rc - side * (rail_w * 0.5)
				var r_out: float = rc + side * (rail_w * 0.5)
				var ra0 := Vector3(a.x + nrm.x * r_in, y_rail_top, a.y + nrm.y * r_in)
				var ra1 := Vector3(a.x + nrm.x * r_out, y_rail_top, a.y + nrm.y * r_out)
				var rb1 := Vector3(b.x + nrm.x * r_out, y_rail_top, b.y + nrm.y * r_out)
				var rb0 := Vector3(b.x + nrm.x * r_in, y_rail_top, b.y + nrm.y * r_in)
				if side > 0.0:
					_add_quad_uv(st_rails, ra0, rb0, rb1, ra1, Vector2(0.0, 0.0), Vector2(u_rail, 0.0), Vector2(u_rail, 1.0), Vector2(0.0, 1.0))
				else:
					_add_quad_uv(st_rails, ra1, rb1, rb0, ra0, Vector2(0.0, 0.0), Vector2(u_rail, 0.0), Vector2(u_rail, 1.0), Vector2(0.0, 1.0))

				var fa0 := Vector3(ra0.x, y_rail_bot, ra0.z)
				var fb0 := Vector3(rb0.x, y_rail_bot, rb0.z)
				_add_quad_uv(st_rails, fa0, fb0, rb0, ra0, Vector2(0.0, 0.0), Vector2(u_rail, 0.0), Vector2(u_rail, 1.0), Vector2(0.0, 1.0))
				var fa1 := Vector3(ra1.x, y_rail_bot, ra1.z)
				var fb1 := Vector3(rb1.x, y_rail_bot, rb1.z)
				_add_quad_uv(st_rails, ra1, rb1, fb1, fa1, Vector2(0.0, 0.0), Vector2(u_rail, 0.0), Vector2(u_rail, 1.0), Vector2(0.0, 1.0))
			has_rails = true

	if has_bed:
		st_bed.set_material(get_asphalt_material())
		st_bed.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "TrackBed")
	if has_sleepers:
		st_sleepers.set_material(get_sleeper_material())
		st_sleepers.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "TrackSleepers")
	if has_rails:
		st_rails.set_material(get_rail_steel_material())
		st_rails.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "SteelRails")
	if has_guardrails:
		st_guardrails.set_material(get_guardrail_material())
		st_guardrails.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "TrackGuardrails")
	return mesh


## Builds a crossed-quad catenary wire ArrayMesh (contact + messenger + droppers every 6.5 m).
func build_wires_chunk_mesh(wire_spans: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w: float = 0.012 # 2.4 cm total ribbon width

	for ws: Dictionary in wire_spans:
		var cs: Array = ws["contact_start_xyz"]
		var ce: Array = ws["contact_end_xyz"]
		var ms: Array = ws["messenger_start_xyz"]
		var me: Array = ws["messenger_end_xyz"]
		var p_cs := Vector3(float(cs[0]), float(cs[1]), float(cs[2]))
		var p_ce := Vector3(float(ce[0]), float(ce[1]), float(ce[2]))
		var p_ms := Vector3(float(ms[0]), float(ms[1]), float(ms[2]))
		var p_me := Vector3(float(me[0]), float(me[1]), float(me[2]))

		_add_crossed_ribbon(st, p_cs, p_ce, half_w)
		_add_crossed_ribbon(st, p_ms, p_me, half_w * 0.9)

		var span_len: float = p_cs.distance_to(p_ce)
		var step: float = float(ws.get("dropper_spacing_m", 6.5))
		var n_drop: int = maxi(1, int(floor(span_len / step)))
		for k: int in range(1, n_drop + 1):
			var t: float = float(k) / float(n_drop + 1)
			var dc: Vector3 = p_cs.lerp(p_ce, t)
			# Subtle realistic messenger catenary sag (~0.18 m at midspan)
			var sag: float = 0.18 * (4.0 * t * (1.0 - t))
			var dm: Vector3 = p_ms.lerp(p_me, t) - Vector3(0.0, sag, 0.0)
			_add_crossed_ribbon(st, dc, dm, half_w * 0.65)

	st.set_material(get_wire_material())
	st.commit(mesh)
	if mesh.get_surface_count() > 0:
		mesh.surface_set_name(0, "CatenaryWires")
	return mesh


## Builds a batched 3D architectural building chunk ArrayMesh with raised 0.18 m sidewalks,
## Egyptian black-and-yellow curbstones, recessed ground-floor shopfronts, 3D balcony loggias,
## cornice overhangs, and vertex COLOR encoded for alexandria_facade.gdshader.
func build_buildings_chunk_mesh(buildings: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sidewalk := SurfaceTool.new()
	st_sidewalk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_sidewalk: bool = false

	const SW_W: float = 2.4
	const SW_H: float = 0.18
	const SW_CURB_LIP: float = 0.18

	for b: Dictionary in buildings:
		var poly_raw: Array = b.get("polygon_xz", [])
		if poly_raw.size() < 3:
			continue
		var poly: Array[Vector2] = []
		for pt: Array in poly_raw:
			poly.append(Vector2(float(pt[0]), float(pt[1])))

		# Ensure CCW polygon in (x, z) so outward edge normal points right of (p1 - p0)
		if _signed_area_2d(poly) > 0.0:
			poly.reverse()

		var base_y: float = float(b.get("base_y", TOR_Y))
		var h: float = float(b.get("height_m", 16.0))
		var floors: int = int(b.get("floors", 4))
		var is_full: bool = (String(b.get("detail_tier", "full")) == "full")
		var pal_idx: int = int(b.get("palette_index", 0))
		var seed_u: float = float(b.get("seed_unit", 0.5))
		var v_col := Color(float(pal_idx) * 0.20 + 0.06, 0.35 + seed_u * 0.45, seed_u, 1.0)

		var ground_h: float = minf(4.2, h * 0.35)
		var cornice_h: float = 0.85
		var upper_h: float = maxf(1.0, h - ground_h - cornice_h)

		# Raised 2.4 m wide, 0.18 m high tiled sidewalk plinth + alternating black-and-yellow curbstone around full-tier buildings
		if is_full:
			var n_pts: int = poly.size()
			var edge_norms: Array[Vector2] = []
			for ei: int in range(n_pts):
				var ev: Vector2 = poly[(ei + 1) % n_pts] - poly[ei]
				var el: float = ev.length()
				if el < 0.01:
					edge_norms.append(Vector2(1.0, 0.0))
				else:
					var ed: Vector2 = ev / el
					edge_norms.append(Vector2(-ed.y, ed.x))
			var outer_poly: Array[Vector2] = []
			var inner_lip_poly: Array[Vector2] = []
			for vi: int in range(n_pts):
				var n_prev: Vector2 = edge_norms[(vi - 1 + n_pts) % n_pts]
				var n_curr: Vector2 = edge_norms[vi]
				var bis: Vector2 = n_prev + n_curr
				if bis.length_squared() < 0.001:
					bis = n_curr
				else:
					bis = bis.normalized()
				var denom: float = maxf(0.45, bis.dot(n_curr))
				var miter_d: float = minf(SW_W / denom, SW_W * 2.0)
				var lip_d: float = maxf(0.2, miter_d - SW_CURB_LIP / denom)
				outer_poly.append(poly[vi] + bis * miter_d)
				inner_lip_poly.append(poly[vi] + bis * lip_d)

			var y_sw_bot: float = base_y - 0.07
			var y_sw_top: float = y_sw_bot + SW_H
			var sw_curb_s: float = 0.0
			for ei: int in range(n_pts):
				var a: Vector2 = poly[ei]
				var c: Vector2 = poly[(ei + 1) % n_pts]
				var oa: Vector2 = outer_poly[ei]
				var oc: Vector2 = outer_poly[(ei + 1) % n_pts]
				var la: Vector2 = inner_lip_poly[ei]
				var lc: Vector2 = inner_lip_poly[(ei + 1) % n_pts]
				if a.distance_to(c) < 0.1 or oa.distance_to(oc) < 0.1:
					continue
				# Tiled sidewalk top deck (1.8 m world-space tile, +Y up)
				_add_quad_uv(
					st_sidewalk,
					Vector3(a.x, y_sw_top, a.y),
					Vector3(c.x, y_sw_top, c.y),
					Vector3(lc.x, y_sw_top, lc.y),
					Vector3(la.x, y_sw_top, la.y),
					Vector2(a.x / 1.8, a.y / 1.8),
					Vector2(c.x / 1.8, c.y / 1.8),
					Vector2(lc.x / 1.8, lc.y / 1.8),
					Vector2(la.x / 1.8, la.y / 1.8)
				)
				# Alternating 1.0 m black-and-yellow Egyptian curbstone outer face + top cap
				var o_len: float = oa.distance_to(oc)
				var o_dir: Vector2 = (oc - oa) / o_len
				var cur_t: float = 0.0
				while cur_t < o_len - 0.01:
					var next_t: float = minf(o_len, floor(sw_curb_s + cur_t) + 1.0 - sw_curb_s)
					if next_t <= cur_t + 0.01:
						next_t = minf(o_len, cur_t + 1.0)
					var f0: float = cur_t / o_len
					var f1: float = next_t / o_len
					var s_oa: Vector2 = oa.lerp(oc, f0)
					var s_oc: Vector2 = oa.lerp(oc, f1)
					var s_la: Vector2 = la.lerp(lc, f0)
					var s_lc: Vector2 = la.lerp(lc, f1)
					var stripe_col: Color = CURB_YELLOW if (int(floor(sw_curb_s + (cur_t + next_t) * 0.5)) % 2 == 0) else CURB_BLACK
					var uc0: float = (sw_curb_s + cur_t) / 2.5
					var uc1: float = (sw_curb_s + next_t) / 2.5
					var vc_h: float = SW_H / 2.5
					# Outer vertical curbstone face (normal outward)
					_add_quad_colored(
						st_curb,
						Vector3(s_oa.x, y_sw_bot, s_oa.y),
						Vector3(s_oa.x, y_sw_top, s_oa.y),
						Vector3(s_oc.x, y_sw_top, s_oc.y),
						Vector3(s_oc.x, y_sw_bot, s_oc.y),
						Vector2(uc0, vc_h), Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, vc_h),
						stripe_col, stripe_col, stripe_col, stripe_col
					)
					# Top curbstone rim strip (+Y up)
					_add_quad_colored(
						st_curb,
						Vector3(s_la.x, y_sw_top + 0.004, s_la.y),
						Vector3(s_lc.x, y_sw_top + 0.004, s_lc.y),
						Vector3(s_oc.x, y_sw_top + 0.004, s_oc.y),
						Vector3(s_oa.x, y_sw_top + 0.004, s_oa.y),
						Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, 0.1), Vector2(uc0, 0.1),
						stripe_col, stripe_col, stripe_col, stripe_col
					)
					cur_t = next_t
				var _unused_odir: float = o_dir.x
				sw_curb_s += o_len
				has_sidewalk = true

		for ei: int in range(poly.size()):
			var a: Vector2 = poly[ei]
			var c: Vector2 = poly[(ei + 1) % poly.size()]
			var edge_vec: Vector2 = c - a
			var edge_len: float = edge_vec.length()
			if edge_len < 0.2:
				continue
			var dir: Vector2 = edge_vec / edge_len
			# Outward normal for clockwise/Y-down check: verify via signed area
			var out_n := Vector2(-dir.y, dir.x)
			var u_rep: float = maxf(1.0, roundf(edge_len / 4.0))

			# Ground floor band (v in [0.00, 0.25])
			var g0 := Vector3(a.x, base_y, a.y)
			var g1 := Vector3(c.x, base_y, c.y)
			var g2 := Vector3(c.x, base_y + ground_h, c.y)
			var g3 := Vector3(a.x, base_y + ground_h, a.y)
			var v_g0: float = 0.24 if is_full else 0.99
			var v_g1: float = 0.01 if is_full else 0.86
			_add_quad_colored(st, g0, g3, g2, g1, Vector2(0.0, v_g0), Vector2(0.0, v_g1), Vector2(u_rep, v_g1), Vector2(u_rep, v_g0), v_col, v_col, v_col, v_col)

			# Upper residential floors tiled per story (v in [0.26, 0.44] or [0.46, 0.64])
			var y_u0: float = base_y + ground_h
			var y_u1: float = base_y + ground_h + upper_h
			var upper_floors: int = maxi(1, floors - 1)
			var fl_h: float = upper_h / float(upper_floors)
			var use_green: bool = (int(b.get("shutter_index", 0)) == 0)
			var vf_bot: float = 0.44 if use_green else 0.64
			var vf_top: float = 0.26 if use_green else 0.46
			for fl_i: int in range(upper_floors):
				var fy0: float = y_u0 + float(fl_i) * fl_h
				var fy1: float = fy0 + fl_h
				var u0 := Vector3(a.x, fy0, a.y)
				var u1 := Vector3(c.x, fy0, c.y)
				var u2 := Vector3(c.x, fy1, c.y)
				var u3 := Vector3(a.x, fy1, a.y)
				_add_quad_colored(st, u0, u3, u2, u1, Vector2(0.0, vf_bot), Vector2(0.0, vf_top), Vector2(u_rep, vf_top), Vector2(u_rep, vf_bot), v_col, v_col, v_col, v_col)
			var u2_top := Vector3(c.x, y_u1, c.y)
			var u3_top := Vector3(a.x, y_u1, a.y)

			# Cornice & parapet band (v in [0.65, 0.84]) + 3D projecting cornice lip on full-tier
			var y_c1: float = base_y + h
			var c_proj: float = 0.38 if is_full else 0.12
			var c_a: Vector2 = a + out_n * c_proj
			var c_c: Vector2 = c + out_n * c_proj
			var c0 := Vector3(c_a.x, y_u1, c_a.y)
			var c1 := Vector3(c_c.x, y_u1, c_c.y)
			var c2 := Vector3(c_c.x, y_c1, c_c.y)
			var c3 := Vector3(c_a.x, y_c1, c_a.y)
			_add_quad_colored(st, c0, c3, c2, c1, Vector2(0.0, 0.83), Vector2(0.0, 0.66), Vector2(u_rep, 0.66), Vector2(u_rep, 0.83), v_col, v_col, v_col, v_col)
			# Cornice soffit underside
			_add_quad_colored(st, u3_top, c0, c1, u2_top, Vector2(0.0, 0.98), Vector2(0.0, 0.86), Vector2(u_rep, 0.86), Vector2(u_rep, 0.98), v_col, v_col, v_col, v_col)

			# Full-tier architectural 3D relief: recessed ground-floor shopfronts + upper floor stringcourses
			if is_full:
				# Ground-floor projecting stone pilasters (0.45 m deep x 0.55 m wide) every 4.0 m
				if edge_len >= 3.5:
					var pil_count: int = maxi(2, int(round(edge_len / 4.0)) + 1)
					for pi: int in range(pil_count):
						var pt_t: float = float(pi) / float(pil_count - 1)
						var s_pos: float = lerpf(0.275, edge_len - 0.275, pt_t)
						var p_cen: Vector2 = a + dir * s_pos
						var pa: Vector2 = p_cen - dir * 0.275
						var pb: Vector2 = p_cen + dir * 0.275
						_add_box_ribbon(st, pa, pb, pb + out_n * 0.45, pa + out_n * 0.45, base_y, y_u0, v_col, 0.86, 0.98, 0.25)
				# 0.45 m projecting ground-floor shopfront cornice/fascia slab
				_add_box_ribbon(st, a, c, c + out_n * 0.45, a + out_n * 0.45, y_u0 - 0.26, y_u0 + 0.14, v_col, 0.86, 0.98, u_rep)
				# Upper floor horizontal stringcourse ledges (0.16 m projection, 0.20 m tall)
				var la_out: Vector2 = a + out_n * 0.16
				var lc_out: Vector2 = c + out_n * 0.16
				for fl_i: int in range(1, upper_floors):
					var fy_ledge: float = y_u0 + float(fl_i) * fl_h
					_add_box_ribbon(st, a, c, lc_out, la_out, fy_ledge - 0.10, fy_ledge + 0.10, v_col, 0.86, 0.98, u_rep)

			# 0.90 m rooftop parapet wall (0.30 m thick, inset inward from facade wall)
			var par_thick: float = 0.30
			var par_h: float = 0.90
			var par_a_in: Vector2 = a - out_n * par_thick
			var par_c_in: Vector2 = c - out_n * par_thick
			var yp0: float = y_c1
			var yp1: float = y_c1 + par_h
			var po_a0 := Vector3(a.x, yp0, a.y)
			var po_a1 := Vector3(a.x, yp1, a.y)
			var po_c1 := Vector3(c.x, yp1, c.y)
			var po_c0 := Vector3(c.x, yp0, c.y)
			var pi_a0 := Vector3(par_a_in.x, yp0, par_a_in.y)
			var pi_a1 := Vector3(par_a_in.x, yp1, par_a_in.y)
			var pi_c1 := Vector3(par_c_in.x, yp1, par_c_in.y)
			var pi_c0 := Vector3(par_c_in.x, yp0, par_c_in.y)
			_add_quad_colored(st, po_a0, po_a1, po_c1, po_c0, Vector2(0.0, 0.98), Vector2(0.0, 0.86), Vector2(u_rep, 0.86), Vector2(u_rep, 0.98), v_col, v_col, v_col, v_col)
			_add_quad_colored(st, pi_c0, pi_c1, pi_a1, pi_a0, Vector2(0.0, 0.98), Vector2(0.0, 0.86), Vector2(u_rep, 0.86), Vector2(u_rep, 0.98), v_col, v_col, v_col, v_col)
			_add_quad_colored(st, pi_a1, po_a1, po_c1, pi_c1, Vector2(0.0, 0.98), Vector2(0.0, 0.86), Vector2(u_rep, 0.86), Vector2(u_rep, 0.98), v_col, v_col, v_col, v_col)

			# Upper-floor 3D balcony loggias on full-tier facades >= 6.0 m:
			# 0.85 m projecting slabs + solid 0.95 m parapet walls + side wing dividers
			if is_full and edge_len >= 6.0:
				var balc_count: int = maxi(1, mini(5, int(floor((edge_len - 1.0) / 4.2))))
				var bay_w: float = clampf((edge_len - 1.2) / float(balc_count) - 0.65, 1.8, 3.0)
				var bw_half: float = bay_w * 0.5
				var balc_floors: int = mini(upper_floors, 7)
				for bi: int in range(balc_count):
					var t_center: float = (float(bi) + 0.5) / float(balc_count)
					var mid_pt: Vector2 = a.lerp(c, t_center)
					var bp0: Vector2 = mid_pt - dir * bw_half
					var bp1: Vector2 = mid_pt + dir * bw_half
					var bp0_out: Vector2 = bp0 + out_n * 0.85
					var bp1_out: Vector2 = bp1 + out_n * 0.85
					var par_in0: Vector2 = bp0 + out_n * 0.69
					var par_in1: Vector2 = bp1 + out_n * 0.69
					for fl_i: int in range(balc_floors):
						var by: float = y_u0 + float(fl_i) * fl_h
						# 0.85 m projecting balcony floor slab
						_add_box_ribbon(st, bp0, bp1, bp1_out, bp0_out, by, by + 0.22, v_col, 0.86, 0.98, 1.0)
						# Solid 0.95 m front parapet wall (0.16 m thick)
						_add_box_ribbon(st, par_in0, par_in1, bp1_out, bp0_out, by + 0.22, by + 1.17, v_col, 0.86, 0.98, 1.0)
						# Left & right side wing dividers (0.16 m thick)
						_add_box_ribbon(st, bp0, bp0 + dir * 0.16, bp0 + dir * 0.16 + out_n * 0.69, bp0 + out_n * 0.69, by + 0.22, by + 1.17, v_col, 0.86, 0.98, 0.25)
						_add_box_ribbon(st, bp1 - dir * 0.16, bp1, bp1 + out_n * 0.69, bp1 - dir * 0.16 + out_n * 0.69, by + 0.22, by + 1.17, v_col, 0.86, 0.98, 0.25)

		# Roof cap (ear-clipping / fan from centroid for convex & near-convex building footprints)
		var cen := Vector2.ZERO
		for p: Vector2 in poly:
			cen += p
		cen /= float(poly.size())
		var y_roof: float = base_y + h
		var c_roof := Vector3(cen.x, y_roof, cen.y)
		for ei: int in range(poly.size()):
			var a: Vector2 = poly[ei]
			var b_pt: Vector2 = poly[(ei + 1) % poly.size()]
			_add_tri_colored(
				st,
				c_roof,
				Vector3(b_pt.x, y_roof, b_pt.y),
				Vector3(a.x, y_roof, a.y),
				Vector2(0.5, 0.92), Vector2(1.0, 0.98), Vector2(0.0, 0.98),
				v_col
			)

	st.set_material(get_facade_material())
	st.commit(mesh)
	if mesh.get_surface_count() > 0:
		mesh.surface_set_name(0, "AlexandriaBuildings")
	if has_sidewalk:
		st_sidewalk.set_material(get_paving_material())
		st_sidewalk.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "BuildingSidewalks")
		st_curb.set_material(get_curb_stripe_material())
		st_curb.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, "SidewalkCurbs")
	return mesh


## Builds a raised 0.22 m curbed green park island (top grass at 2.5 m tile + 0.35 m beveled limestone curb rim).
func build_park_island_mesh(center_xz: Vector2, half_extents: Vector2, rot_y_rad: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_grass := SurfaceTool.new()
	st_grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb := SurfaceTool.new()
	st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)

	const ISLAND_H: float = 0.22
	const RIM_W: float = 0.35
	const BEVEL_W: float = 0.08
	const BEVEL_H: float = 0.05

	var y0: float = TOR_Y - 0.07
	var y_top: float = y0 + ISLAND_H
	var y_bev: float = y_top - BEVEL_H
	var hx: float = maxf(1.0, half_extents.x)
	var hz: float = maxf(1.0, half_extents.y)
	var ix: float = maxf(0.5, hx - RIM_W)
	var iz: float = maxf(0.5, hz - RIM_W)
	var bx: float = hx - BEVEL_W
	var bz: float = hz - BEVEL_W

	var basis := Basis(Vector3.UP, rot_y_rad)
	var orig := Vector3(center_xz.x, 0.0, center_xz.y)

	# Local-to-world helper via inline transform
	var gi0: Vector3 = orig + basis * Vector3(-ix, y_top, -iz)
	var gi1: Vector3 = orig + basis * Vector3(ix, y_top, -iz)
	var gi2: Vector3 = orig + basis * Vector3(ix, y_top, iz)
	var gi3: Vector3 = orig + basis * Vector3(-ix, y_top, iz)
	var u_g: float = (ix * 2.0) / 2.5
	var v_g: float = (iz * 2.0) / 2.5
	# Top grass quad (+Y up: (-x,-z) -> (+x,-z) -> (+x,+z) -> (-x,+z))
	_add_quad_uv(st_grass, gi0, gi1, gi2, gi3, Vector2(0.0, 0.0), Vector2(u_g, 0.0), Vector2(u_g, v_g), Vector2(0.0, v_g))

	# 4 mitered beveled limestone curb rim sides around perimeter (CW in top view: NW->NE->SE->SW)
	var in_ring: Array[Vector2] = [Vector2(-ix, -iz), Vector2(ix, -iz), Vector2(ix, iz), Vector2(-ix, iz)]
	var bev_ring: Array[Vector2] = [Vector2(-bx, -bz), Vector2(bx, -bz), Vector2(bx, bz), Vector2(-bx, bz)]
	var out_ring: Array[Vector2] = [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]

	for si: int in range(4):
		var nj: int = (si + 1) % 4
		var p_in0: Vector2 = in_ring[si]
		var p_in1: Vector2 = in_ring[nj]
		var p_bv0: Vector2 = bev_ring[si]
		var p_bv1: Vector2 = bev_ring[nj]
		var p_ot0: Vector2 = out_ring[si]
		var p_ot1: Vector2 = out_ring[nj]
		var seg_u: float = p_ot0.distance_to(p_ot1) / 2.5

		var vi0: Vector3 = orig + basis * Vector3(p_in0.x, y_top, p_in0.y)
		var vi1: Vector3 = orig + basis * Vector3(p_in1.x, y_top, p_in1.y)
		var vb0: Vector3 = orig + basis * Vector3(p_bv0.x, y_top, p_bv0.y)
		var vb1: Vector3 = orig + basis * Vector3(p_bv1.x, y_top, p_bv1.y)
		var vo0_b: Vector3 = orig + basis * Vector3(p_ot0.x, y_bev, p_ot0.y)
		var vo1_b: Vector3 = orig + basis * Vector3(p_ot1.x, y_bev, p_ot1.y)
		var vo0_0: Vector3 = orig + basis * Vector3(p_ot0.x, y0, p_ot0.y)
		var vo1_0: Vector3 = orig + basis * Vector3(p_ot1.x, y0, p_ot1.y)

		# Flat top rim (+Y up)
		_add_quad_uv(st_curb, vb0, vb1, vi1, vi0, Vector2(0.0, 0.0), Vector2(seg_u, 0.0), Vector2(seg_u, 0.14), Vector2(0.0, 0.14))
		# Outer beveled chamfer slope
		_add_quad_uv(st_curb, vo0_b, vo1_b, vb1, vb0, Vector2(0.0, 0.05), Vector2(seg_u, 0.05), Vector2(seg_u, 0.0), Vector2(0.0, 0.0))
		# Outer vertical curb skirt
		_add_quad_uv(st_curb, vo0_0, vo1_0, vo1_b, vo0_b, Vector2(0.0, 0.12), Vector2(seg_u, 0.12), Vector2(seg_u, 0.05), Vector2(0.0, 0.05))

	st_grass.set_material(get_grass_material())
	st_grass.commit(mesh)
	mesh.surface_set_name(0, "ParkGrass")
	st_curb.set_material(get_limestone_material())
	st_curb.commit(mesh)
	mesh.surface_set_name(1, "ParkCurbRim")
	return mesh


## Builds a station platform mesh (0.32 m height, tactile yellow strip, hazard curb, optional canopy).
func build_platform_mesh(plat: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_deck := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)

	var len_m: float = float(plat.get("length_m", 48.0))
	var wid_m: float = float(plat.get("width_m", 2.8))
	var h_m: float = float(plat.get("height_above_tor_m", 0.32))
	var tx_arr: Array = plat["tangent_xz"]
	var nx_arr: Array = plat["outward_normal_xz"]
	var t_dir := Vector2(float(tx_arr[0]), float(tx_arr[1])).normalized()
	var out_n := Vector2(float(nx_arr[0]), float(nx_arr[1])).normalized()

	var hl: float = len_m * 0.5
	var hw: float = wid_m * 0.5
	var p_in_s := -t_dir * hl - out_n * hw
	var p_in_e := t_dir * hl - out_n * hw
	var p_out_e := t_dir * hl + out_n * hw
	var p_out_s := -t_dir * hl + out_n * hw

	# Concrete main deck (0.0 -> h_m)
	var b0 := Vector3(p_in_s.x, 0.0, p_in_s.y)
	var b1 := Vector3(p_in_e.x, 0.0, p_in_e.y)
	var b2 := Vector3(p_out_e.x, 0.0, p_out_e.y)
	var b3 := Vector3(p_out_s.x, 0.0, p_out_s.y)
	var t0 := Vector3(p_in_s.x, h_m, p_in_s.y)
	var t1 := Vector3(p_in_e.x, h_m, p_in_e.y)
	var t2 := Vector3(p_out_e.x, h_m, p_out_e.y)
	var t3 := Vector3(p_out_s.x, h_m, p_out_s.y)

	var u_len: float = len_m * 0.25
	# Top deck (concrete v in [0.73, 0.88], +Y up)
	_add_quad_uv(st_deck, t0, t1, t2, t3, Vector2(0.0, 0.73), Vector2(u_len, 0.73), Vector2(u_len, 0.88), Vector2(0.0, 0.88))
	# Coping side facing track (-out_n)
	_add_quad_uv(st_deck, b0, t0, t1, b1, Vector2(0.0, 0.995), Vector2(0.0, 0.965), Vector2(u_len, 0.965), Vector2(u_len, 0.995))
	# Outer (+out_n) & end skirts (concrete)
	_add_quad_uv(st_deck, b2, t2, t3, b3, Vector2(0.0, 0.88), Vector2(0.0, 0.73), Vector2(u_len, 0.73), Vector2(u_len, 0.88))
	_add_quad_uv(st_deck, b3, t3, t0, b0, Vector2(0.0, 0.88), Vector2(0.0, 0.73), Vector2(1.0, 0.73), Vector2(1.0, 0.88))
	_add_quad_uv(st_deck, b1, t1, t2, b2, Vector2(0.0, 0.88), Vector2(0.0, 0.73), Vector2(1.0, 0.73), Vector2(1.0, 0.88))

	# Tactile yellow strip 0.35 m back from coping edge (+Y up)
	var tac_in: Vector2 = -out_n * (hw - 0.35)
	var tac_out: Vector2 = -out_n * (hw - 0.75)
	var ts0 := Vector3(-t_dir.x * hl + tac_in.x, h_m + 0.006, -t_dir.y * hl + tac_in.y)
	var ts1 := Vector3(-t_dir.x * hl + tac_out.x, h_m + 0.006, -t_dir.y * hl + tac_out.y)
	var ts2 := Vector3(t_dir.x * hl + tac_out.x, h_m + 0.006, t_dir.y * hl + tac_out.y)
	var ts3 := Vector3(t_dir.x * hl + tac_in.x, h_m + 0.006, t_dir.y * hl + tac_in.y)
	_add_quad_uv(st_deck, ts0, ts3, ts2, ts1, Vector2(0.0, 0.905), Vector2(u_len, 0.905), Vector2(u_len, 0.955), Vector2(0.0, 0.955))

	st_deck.set_material(get_road_rail_material())
	st_deck.commit(mesh)
	mesh.surface_set_name(0, "PlatformDeck")

	# Optional weathered cream & Raml blue shelter canopy (e.g., Qaed Ibrahim platforms)
	if bool(plat.get("has_canopy", false)):
		var st_cream := SurfaceTool.new()
		st_cream.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_blue := SurfaceTool.new()
		st_blue.begin(Mesh.PRIMITIVE_TRIANGLES)
		var yaw: float = atan2(t_dir.x, t_dir.y)
		var can_len: float = minf(16.0, len_m * 0.42)
		# Roof slab + 4 steel columns + blue fascia trim
		PropMeshFactory.add_oriented_box(st_cream, Vector3(0.0, h_m + 3.25, 0.0), Vector3(wid_m * 0.85, 0.14, can_len), yaw)
		PropMeshFactory.add_oriented_box(st_blue, Vector3(0.0, h_m + 3.35, 0.0), Vector3(wid_m * 0.88, 0.16, can_len + 0.12), yaw)
		for sz: float in [-can_len * 0.36, can_len * 0.36]:
			var p_col := Vector3(t_dir.x * sz, h_m + 1.60, t_dir.y * sz)
			PropMeshFactory.add_oriented_box(st_blue, p_col, Vector3(0.14, 3.20, 0.14), yaw)
		st_cream.set_material(get_canopy_material(false))
		st_cream.commit(mesh)
		st_blue.set_material(get_canopy_material(true))
		st_blue.commit(mesh)

	return mesh


func _add_striped_curb_segment(
	st_curb: SurfaceTool,
	a: Vector2,
	b: Vector2,
	dir: Vector2,
	nrm_unit: Vector2,
	side_sign: float,
	hw: float,
	curb_w: float,
	y_bot: float,
	y_top: float,
	start_s: float
) -> void:
	var seg_len: float = a.distance_to(b)
	var vc_h: float = (y_top - y_bot) / 2.5
	var vc_w: float = curb_w / 2.5
	var cur_t: float = 0.0
	while cur_t < seg_len - 0.01:
		var next_t: float = minf(seg_len, floor(start_s + cur_t) + 1.0 - start_s)
		if next_t <= cur_t + 0.01:
			next_t = minf(seg_len, cur_t + 1.0)
		var sa: Vector2 = a + dir * cur_t
		var sb: Vector2 = a + dir * next_t
		var col: Color = CURB_YELLOW if (int(floor(start_s + (cur_t + next_t) * 0.5)) % 2 == 0) else CURB_BLACK
		var uc0: float = (start_s + cur_t) / 2.5
		var uc1: float = (start_s + next_t) / 2.5

		var ia: Vector2 = sa + nrm_unit * (side_sign * hw)
		var ib: Vector2 = sb + nrm_unit * (side_sign * hw)
		var oa: Vector2 = sa + nrm_unit * (side_sign * (hw + curb_w))
		var ob: Vector2 = sb + nrm_unit * (side_sign * (hw + curb_w))

		var ia_b := Vector3(ia.x, y_bot, ia.y)
		var ib_b := Vector3(ib.x, y_bot, ib.y)
		var ia_t := Vector3(ia.x, y_top, ia.y)
		var ib_t := Vector3(ib.x, y_top, ib.y)
		var oa_b := Vector3(oa.x, y_bot, oa.y)
		var ob_b := Vector3(ob.x, y_bot, ob.y)
		var oa_t := Vector3(oa.x, y_top, oa.y)
		var ob_t := Vector3(ob.x, y_top, ob.y)

		if side_sign > 0.0:
			_add_quad_colored(st_curb, ia_t, ib_t, ob_t, oa_t,
				Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, vc_w), Vector2(uc0, vc_w),
				col, col, col, col)
			_add_quad_colored(st_curb, ib_b, ib_t, ia_t, ia_b,
				Vector2(uc1, vc_h), Vector2(uc1, 0.0), Vector2(uc0, 0.0), Vector2(uc0, vc_h),
				col, col, col, col)
			_add_quad_colored(st_curb, oa_b, oa_t, ob_t, ob_b,
				Vector2(uc0, vc_h), Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, vc_h),
				col, col, col, col)
		else:
			_add_quad_colored(st_curb, oa_t, ob_t, ib_t, ia_t,
				Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, vc_w), Vector2(uc0, vc_w),
				col, col, col, col)
			_add_quad_colored(st_curb, ia_b, ia_t, ib_t, ib_b,
				Vector2(uc0, vc_h), Vector2(uc0, 0.0), Vector2(uc1, 0.0), Vector2(uc1, vc_h),
				col, col, col, col)
			_add_quad_colored(st_curb, ob_b, ob_t, oa_t, oa_b,
				Vector2(uc1, vc_h), Vector2(uc1, 0.0), Vector2(uc0, 0.0), Vector2(uc0, vc_h),
				col, col, col, col)
		cur_t = next_t


func _add_solid_box_uv(
	st: SurfaceTool,
	a: Vector2,
	b: Vector2,
	b_out: Vector2,
	a_out: Vector2,
	y0: float,
	y1: float
) -> void:
	var p0 := Vector3(a_out.x, y0, a_out.y)
	var p1 := Vector3(b_out.x, y0, b_out.y)
	var p2 := Vector3(b_out.x, y1, b_out.y)
	var p3 := Vector3(a_out.x, y1, a_out.y)
	var u0 := Vector3(a.x, y0, a.y)
	var u1 := Vector3(b.x, y0, b.y)
	var t0 := Vector3(a.x, y1, a.y)
	var t1 := Vector3(b.x, y1, b.y)
	var uv0 := Vector2(0.0, 1.0)
	var uv1 := Vector2(0.0, 0.0)
	var uv2 := Vector2(1.0, 0.0)
	var uv3 := Vector2(1.0, 1.0)
	_add_quad_uv(st, p0, p3, p2, p1, uv0, uv1, uv2, uv3)
	_add_quad_uv(st, u1, t1, t0, u0, uv0, uv1, uv2, uv3)
	_add_quad_uv(st, p3, t0, t1, p2, uv0, uv1, uv2, uv3)
	_add_quad_uv(st, u0, p0, p1, u1, uv0, uv1, uv2, uv3)
	_add_quad_uv(st, u0, t0, p3, p0, uv0, uv1, uv2, uv3)
	_add_quad_uv(st, p1, p2, t1, u1, uv0, uv1, uv2, uv3)


func _add_crossed_ribbon(st: SurfaceTool, a: Vector3, b: Vector3, hw: float) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.01:
		return
	var d_n: Vector3 = dir / length
	var up := Vector3.UP
	if absf(d_n.dot(up)) > 0.96:
		up = Vector3.RIGHT
	var side_a: Vector3 = d_n.cross(up).normalized() * hw
	var side_b: Vector3 = d_n.cross(side_a).normalized() * hw
	_add_quad_uv(st, a - side_a, a + side_a, b + side_a, b - side_a, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))
	_add_quad_uv(st, a - side_b, a + side_b, b + side_b, b - side_b, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))


func _add_box_ribbon(
	st: SurfaceTool,
	a: Vector2,
	b: Vector2,
	b_out: Vector2,
	a_out: Vector2,
	y0: float,
	y1: float,
	col: Color,
	v0: float,
	v1: float,
	u_rep: float = 1.0
) -> void:
	var p0 := Vector3(a_out.x, y0, a_out.y)
	var p1 := Vector3(b_out.x, y0, b_out.y)
	var p2 := Vector3(b_out.x, y1, b_out.y)
	var p3 := Vector3(a_out.x, y1, a_out.y)
	_add_quad_colored(st, p0, p3, p2, p1, Vector2(0.0, v1), Vector2(0.0, v0), Vector2(u_rep, v0), Vector2(u_rep, v1), col, col, col, col)
	var t0 := Vector3(a.x, y1, a.y)
	var t1 := Vector3(b.x, y1, b.y)
	_add_quad_colored(st, p3, t0, t1, p2, Vector2(0.0, v1), Vector2(0.0, v0), Vector2(u_rep, v0), Vector2(u_rep, v1), col, col, col, col)
	var u0 := Vector3(a.x, y0, a.y)
	var u1 := Vector3(b.x, y0, b.y)
	_add_quad_colored(st, u0, p0, p1, u1, Vector2(0.0, v1), Vector2(0.0, v0), Vector2(u_rep, v0), Vector2(u_rep, v1), col, col, col, col)
	_add_quad_colored(st, u0, t0, p3, p0, Vector2(0.0, v1), Vector2(0.0, v0), Vector2(0.25, v0), Vector2(0.25, v1), col, col, col, col)
	_add_quad_colored(st, p1, p2, t1, u1, Vector2(0.0, v1), Vector2(0.0, v0), Vector2(0.25, v0), Vector2(0.25, v1), col, col, col, col)


func _add_quad_uv(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2
) -> void:
	var n: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
	if n.length_squared() < 0.00001:
		return
	st.set_normal(n)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_normal(n)
	st.set_uv(uv2)
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_uv(uv2)
	st.add_vertex(p2)
	st.set_normal(n)
	st.set_uv(uv3)
	st.add_vertex(p3)


func _add_quad_colored(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color
) -> void:
	var n: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
	if n.length_squared() < 0.00001:
		return
	st.set_normal(n)
	st.set_color(c0)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_color(c1)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_normal(n)
	st.set_color(c2)
	st.set_uv(uv2)
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_color(c0)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_color(c2)
	st.set_uv(uv2)
	st.add_vertex(p2)
	st.set_normal(n)
	st.set_color(c3)
	st.set_uv(uv3)
	st.add_vertex(p3)


func _add_tri_colored(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uva: Vector2,
	uvb: Vector2,
	uvc: Vector2,
	col: Color
) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.00001:
		return
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(uvc)
	st.add_vertex(c)


func _push_quad_tris(arr: PackedVector3Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	arr.append(p0)
	arr.append(p1)
	arr.append(p2)
	arr.append(p0)
	arr.append(p2)
	arr.append(p3)


func _signed_area_2d(poly: Array[Vector2]) -> float:
	var a: float = 0.0
	for i: int in range(poly.size()):
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[(i + 1) % poly.size()]
		a += p0.x * p1.y - p1.x * p0.y
	return 0.5 * a
