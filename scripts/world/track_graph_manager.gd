class_name TrackGraphManager
extends Node
## Discovers and indexes track Path3D edges and station zones.

## Optional root node to scan for track entities; defaults to parent or active scene root.
@export var search_root_path: NodePath = NodePath()

var _edges_by_id: Dictionary = {}
var _stations_by_id: Dictionary = {}


## Initialize the lookup tables when this manager joins the world.
func _ready() -> void:
	add_to_group("track_graph_manager")
	rebuild_index()


## Scans the configured search root and scene groups to rebuild all lookup indices.
func rebuild_index() -> void:
	_edges_by_id.clear()
	_stations_by_id.clear()

	var root: Node = _resolve_search_root()
	if root != null:
		_scan_subtree(root)

	if is_inside_tree():
		_merge_group_nodes()


## Returns the indexed `Path3D` track edge for `edge_id`, or `null` if not found.
func get_edge(edge_id: String) -> Path3D:
	return _edges_by_id.get(edge_id, null) as Path3D


## Returns the indexed `StationZone` for `station_id`, or `null` if not found.
func get_station(station_id: String) -> StationZone:
	return _stations_by_id.get(station_id, null) as StationZone


## Samples world-space front and rear bogie transforms on `edge_id` using `Curve3D.sample_baked_with_rotation()`.
func sample_bogie_transforms(edge_id: String, center_offset_m: float, bogie_spacing_m: float) -> Dictionary:
	var edge: Path3D = get_edge(edge_id)
	if edge == null or edge.curve == null:
		return {
			"valid": false,
			"edge_length_m": 0.0,
			"front": Transform3D.IDENTITY,
			"rear": Transform3D.IDENTITY,
			"center": Transform3D.IDENTITY,
		}

	var curve: Curve3D = edge.curve
	var baked_len: float = curve.get_baked_length()
	var half_spacing: float = maxf(0.0, bogie_spacing_m * 0.5)
	var center_s: float = clampf(center_offset_m, 0.0, baked_len)
	var front_s: float = clampf(center_offset_m + half_spacing, 0.0, baked_len)
	var rear_s: float = clampf(center_offset_m - half_spacing, 0.0, baked_len)

	var edge_xform: Transform3D = edge.global_transform
	var front_xform: Transform3D = edge_xform * curve.sample_baked_with_rotation(front_s, true, true)
	var rear_xform: Transform3D = edge_xform * curve.sample_baked_with_rotation(rear_s, true, true)
	var center_xform: Transform3D = edge_xform * curve.sample_baked_with_rotation(center_s, true, true)

	return {
		"valid": true,
		"edge_length_m": baked_len,
		"front": front_xform,
		"rear": rear_xform,
		"center": center_xform,
	}


## Prefer the configured subtree, then the parent and finally the active scene.
func _resolve_search_root() -> Node:
	if not search_root_path.is_empty():
		var explicit_root: Node = get_node_or_null(search_root_path)
		if explicit_root != null:
			return explicit_root
	var parent_node: Node = get_parent()
	if parent_node != null:
		return parent_node
	if is_inside_tree():
		return get_tree().current_scene
	return null


## Walk every descendant so entities inside nested segment scenes enter the index.
func _scan_subtree(node: Node) -> void:
	_register_node(node)
	for child: Node in node.get_children():
		_scan_subtree(child)


## Include registered track entities that live outside the search subtree.
func _merge_group_nodes() -> void:
	var tree: SceneTree = get_tree()
	for group_name: String in ["track_edges", "station_zones"]:
		for node: Node in tree.get_nodes_in_group(group_name):
			_register_node(node)


## Index each supported entity by its logical ID.
func _register_node(node: Node) -> void:
	if node is Path3D:
		# Road paths and rail paths both use Path3D. Only rail paths belong in the driving graph.
		if node.has_meta("street_edge"):
			return
		var path_node: Path3D = node as Path3D
		var resolved_edge_id: String = _resolve_edge_id(path_node)
		if not resolved_edge_id.is_empty():
			_edges_by_id[resolved_edge_id] = path_node
	elif node is StationZone:
		var station: StationZone = node as StationZone
		var key: String = station.station_id if not station.station_id.is_empty() else String(station.name)
		_stations_by_id[key] = station


## Prefer explicit edge metadata, then a populated property, then the path node name.
func _resolve_edge_id(path_node: Path3D) -> String:
	if path_node.has_meta("edge_id"):
		return String(path_node.get_meta("edge_id"))
	if "edge_id" in path_node:
		var prop_id: String = String(path_node.get("edge_id"))
		if not prop_id.is_empty():
			return prop_id
	return String(path_node.name)
