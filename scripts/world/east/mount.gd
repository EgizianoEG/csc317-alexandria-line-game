extends RefCounted
## Only the segment wrapper is regenerated. Geometry and manual offsets live
## in independent source scenes. Coordinates are metres along the Bahri tangent.
const DIR := "res://scenes/world/east/"
const ORIGIN := Vector3(349.392, 4.166, -215.122)
const YAW := 0.48401558
const WEST := Rect2(-246,-38,221,56)
const EAST := Rect2(-25,-12,325,30)
const PLAZA := Rect2(-117,-45,59,33)
const CROSSING := Rect2(191,-37,16,85)
const FRONTAGES := [Rect2(43,-30,147,18), Rect2(208,-31,46,19), Rect2(113,18,74,18)]

static func local_point(p: Array) -> Vector2:
	return (Vector2(p[0], p[-1]) - Vector2(ORIGIN.x, ORIGIN.z)).rotated(YAW)

static func _clip(roads: Array, rect: Rect2) -> Array:
	var output := []
	var outline := PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),
		rect.end,Vector2(rect.position.x,rect.end.y)])
	for road: Dictionary in roads:
		var points := PackedVector2Array()
		for p: Array in road.points_xyz:
			points.append(local_point(p))
		var runs := Geometry2D.clip_polyline_with_polygon(points, outline)
		for i in runs.size():
			var copy := road.duplicate()
			if i:
				copy.road_id += "_branch" + str(i)
			copy.points_xyz = []
			for xy: Vector2 in runs[i]:
				var pt := xy.rotated(-YAW)
				copy.points_xyz.append([pt.x+ORIGIN.x,road.points_xyz[0][1],pt.y+ORIGIN.z])
			output.append(copy)
	return output

static func keep_building(b: Dictionary) -> bool:
	if b.building_id in ["bldg_1071669685","bldg_1071669686"]:
		return false # The two Bahri parcels now have authored surfaces.
	for pt: Array in b.polygon_xz:
		var p := local_point(pt)
		if PLAZA.has_point(p) or Rect2(110,18,80,8).has_point(p) or Rect2(208,-16,46,6).has_point(p):
			return false
	return true

static func _outside(item: Dictionary) -> bool:
	var pt := local_point(item.pos_xyz)
	for r: Rect2 in [WEST,EAST,PLAZA,CROSSING] + FRONTAGES:
		if r.grow(1.2).has_point(pt):
			return false
	return true

static func _add(root: Node3D, file: String, label: String) -> Node3D:
	var scene := load(DIR+file+".tscn") as PackedScene
	if not scene:
		return null
	var piece := scene.instantiate() as Node3D
	piece.name = label
	root.add_child(piece)
	piece.owner = root
	return piece

static func mount(root: Node3D, geo: Dictionary, placements: Dictionary) -> bool:
	var qaed: bool = geo.order_index == 1
	var suffix := "01" if qaed else "02"
	if not _add(root,"rail_"+suffix,"EasternRail"):
		return false
	var street := _add(root,"street_"+suffix,"EasternStreet")
	if not street:
		return false
	street.position = ORIGIN
	street.rotation.y = YAW
	if qaed:
		var mosque := _add(root,"mosque","QaaedMosque")
		if not mosque:
			return false
		mosque.position = street.transform * Vector3(-77.9,.18,-27.8)
		mosque.rotation.y = YAW - PI/2
	for plat: Dictionary in placements.platforms:
		var platform := _add(root,"station_"+str(plat.platform_id),str(plat.platform_id))
		if not platform:
			return false
		var p: Array = plat.center_xyz
		platform.position = Vector3(p[0],p[1],p[2])
		platform.rotation.y = atan2(plat.outward_normal_xz[0],plat.outward_normal_xz[1])
	geo.tracks = []
	placements.wire_spans = [] # Editable track scenes own the overhead spans.
	placements.catenary_masts = [] # Street/Power owns the individual supports.
	geo.landmarks = geo.landmarks.filter(func(lm): return lm.landmark_id not in ["el_qaed_ibrahim_mosque","azarita_station_shelter"])
	geo.buildings = geo.buildings.filter(keep_building)
	# Superseded service paths and dead ends beneath the two plazas.
	if qaed:
		geo.roads = geo.roads.filter(func(r): return r.road_id not in ["rd_1284300557_0","rd_1284300565_0",
			"rd_1284300573_0","rd_741608974_0","rd_907678168_0","rd_1297666508_0","rd_1297666510_0"])
	for rect: Rect2 in [WEST,EAST,PLAZA,CROSSING] + FRONTAGES:
		geo.roads = _clip(geo.roads,rect)
	if qaed:
		# The raised terrace owns this edge. A second generated sidewalk
		# would leave a short freestanding tile at the clipped road end.
		for road: Dictionary in geo.roads:
			if road.road_id == "rd_1497205041_0":
				road["authored_sidewalk"] = true
	for key in ["palms","streetlamps","parked_cars","bollards","awnings","rooftop_clutter"]:
		placements[key] = placements[key].filter(_outside)
		if qaed and key == "parked_cars":
			# Keep the landings and the cross street clear of parked vehicles.
			placements[key] = placements[key].filter(func(car):
				var pt := local_point(car.pos_xyz)
				return pt.distance_to(Vector2(-126,-75))>4 and pt.distance_to(Vector2(-151,-42))>4 and pt.distance_to(Vector2(-157,-33))>4)
		if qaed and key in ["awnings","rooftop_clutter"]:
			placements[key] = placements[key].filter(func(prop):
				return not Rect2(-202,-116,155,65).has_point(local_point(prop.pos_xyz)))
	return true
