extends RefCounted
## The Raml editor scenes own this part of the compiled map. Keep terrain,
## seafront, simulation markers and the rest of the corridor in the regular pass.

const SCENE := "res://scenes/world/raml/precinct.tscn"
const HEADING := 39.5
const FOOTPRINT := Rect2(-108, -39, 218, 80)


static func _local(point: Array) -> Vector2:
	return Vector2(point[0], point[-1]).rotated(deg_to_rad(HEADING))


static func _world(x: float, y: float, z: float) -> Array:
	var pt := Vector2(x,z).rotated(deg_to_rad(-HEADING))
	return [pt.x, y, pt.y]


static func _old_building(building: Dictionary) -> bool:
	for point: Array in building.polygon_xz:
		if FOOTPRINT.has_point(_local(point)):
			return false
	return true


static func _outside(item: Dictionary) -> bool:
	var pt := _local(item.pos_xyz)
	return not FOOTPRINT.has_point(pt) and not Rect2(-102,-75,37,40).has_point(pt)


static func _roads_outside(roads: Array) -> Array:
	# Clip each polyline against the replacement deck to avoid overlapping
	# road markings and curbs. Keep the parts leading out of the precinct.
	var result := []
	var outline := PackedVector2Array([FOOTPRINT.position, Vector2(110,-39),
			FOOTPRINT.end, Vector2(-108,41)])
	for road: Dictionary in roads:
		# This spur runs under Little Venice and left an isolated curb in
		# the junction. The pedestrian square now connects both frontages.
		if road.road_id == "rd_178125342_0":
			continue
		var points := PackedVector2Array()
		for point: Array in road.points_xyz:
			points.append(_local(point))
		var runs := Geometry2D.clip_polyline_with_polygon(points, outline)
		for i in runs.size():
			var copy := road.duplicate()
			copy.road_id = str(road.road_id) + "_approach_" + str(i)
			copy.points_xyz = []
			for pt: Vector2 in runs[i]:
				copy.points_xyz.append(_world(pt.x, road.points_xyz[0][1], pt.y))
			result.append(copy)
	return result


static func mount(segment: Node3D, geo: Dictionary, placements: Dictionary) -> bool:
	var source := load(SCENE) as PackedScene
	if not source:
		push_error("Raml precinct is missing. Preserve the edited scenes under scenes/world/raml.")
		return false
	var precinct := source.instantiate() as Node3D
	precinct.name = "RamlPrecinct"
	precinct.position.y = float(geo.tor_y_m) - .03
	precinct.rotation_degrees.y = HEADING
	segment.add_child(precinct)
	precinct.owner = segment
	geo.tracks = []
	geo.roads = _roads_outside(geo.roads)
	geo.buildings = geo.buildings.filter(_old_building)
	# Trim the overlapping background block at the landmark party wall.
	for building: Dictionary in geo.buildings:
		if building.building_id == "bldg_1135526849":
			var outline := PackedVector2Array()
			for pt: Array in building.polygon_xz:
				outline.append(_local(pt))
			var cuts := Geometry2D.clip_polygons(outline,PackedVector2Array([
				Vector2(100,-76),Vector2(144,-76),Vector2(144,-25),Vector2(100,-25)]))
			if cuts.size()==1:
				building.polygon_xz = []
				for pt: Vector2 in cuts[0]:
					var p := _world(pt.x,0,pt.y)
					building.polygon_xz.append([p[0],p[2]])
	var remaining := []
	for landmark: Dictionary in geo.landmarks:
		match landmark.landmark_id:
			"cinema_radio_facade":
				# Keep the 35.6 x 52.6 m block parallel to the Raml grid,
				# behind the south curb and east of the oblique cross street.
				var center := _world(144, 0, 51)
				landmark.origin_xz = [center[0],center[2]]
				landmark.rotation_y_deg = HEADING
			"raml_station_terminal", "cecil_hotel_arcade":
				continue
			"little_venice_corner":
				var loc := _world(123,0,-49)
				landmark.origin_xz = [loc[0],loc[2]]
				landmark.rotation_y_deg = HEADING
		remaining.append(landmark)
	geo.landmarks = remaining
	# These existing marker nodes are also visible props. Keep them beside the
	# new railway without changing switch IDs, targets or driving logic.
	var equipment := {
		"sw_raml_stub_south": [110,4,110,6.5],
		"sw_raml_throat_west": [106,0,105,-7.5],
		"sw_raml_throat_bahri_east": [136,0,138,-2.5],
		"sw_raml_throat_qibly_east": [136,4,138,6.5],
	}
	for marker: Dictionary in placements.switch_levers:
		if equipment.has(marker.switch_id):
			var p: Array = equipment[marker.switch_id]
			marker.switch_pos_xyz = _world(p[0],precinct.position.y,p[1])
			marker.lever_pos_xyz = _world(p[2],precinct.position.y,p[3])
	for officer: Dictionary in placements.traffic_officers:
		if officer.crossing_id == "xing_safeya_zaghloul":
			officer.officer_pos_xyz = _world(-63,precinct.position.y,-22.5)
	placements.catenary_masts = []
	placements.wire_spans = []
	for key in ["streetlamps","palms","bollards","awnings","rooftop_clutter","parked_cars"]:
		placements[key] = placements[key].filter(_outside)
	return true

