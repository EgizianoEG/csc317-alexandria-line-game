class_name CorridorStreamer
extends Node3D
## Mounts and unmounts corridor segment scenes and notifies TrackGraphManager when topology changes.

## Emitted after a corridor segment scene is instantiated and its track index rebuilt.
signal segment_mounted(segment_id: String)
## Emitted after a corridor segment instance is removed and the track index rebuilt.
signal segment_unmounted(segment_id: String)

## Optional NodePath to the TrackGraphManager responsible for indexing mounted segments.
@export var track_graph_manager_path: NodePath = NodePath()

var _mounted_segments: Dictionary = {}


## Returns the identifiers of all currently mounted corridor segments in insertion order.
func get_loaded_segment_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for seg_id: Variant in _mounted_segments.keys():
		ids.append(String(seg_id))
	return ids


## Loads, instantiates, and mounts a segment `.tscn` scene under this streamer, then rebuilds the track index.
func mount_segment_scene(scene_path: String) -> Node3D:
	if scene_path.is_empty():
		push_warning("CorridorStreamer: Empty segment scene path.")
		return null

	var packed: Resource = ResourceLoader.load(scene_path)
	if not (packed is PackedScene):
		push_warning("CorridorStreamer: Resource at '%s' is not a PackedScene." % scene_path)
		return null

	var instance: Node = (packed as PackedScene).instantiate()
	if not (instance is Node3D):
		if instance != null:
			instance.queue_free()
		push_warning("CorridorStreamer: Segment root at '%s' must inherit Node3D." % scene_path)
		return null

	var segment_root: Node3D = instance as Node3D
	var seg_id: String = _resolve_segment_id(segment_root, scene_path)
	if _mounted_segments.has(seg_id):
		var existing: Node3D = _mounted_segments[seg_id] as Node3D
		if is_instance_valid(existing):
			segment_root.queue_free()
			return existing

	add_child(segment_root)
	_mounted_segments[seg_id] = segment_root
	_rebuild_track_graph()
	segment_mounted.emit(seg_id)
	return segment_root


## Unmounts and frees a previously mounted corridor segment by `segment_id`.
func unmount_segment(segment_id: String) -> bool:
	if not _mounted_segments.has(segment_id):
		return false
	var segment_root: Node3D = _mounted_segments[segment_id] as Node3D
	_mounted_segments.erase(segment_id)
	if is_instance_valid(segment_root):
		if segment_root.get_parent() == self:
			remove_child(segment_root)
		segment_root.queue_free()
	_rebuild_track_graph()
	segment_unmounted.emit(segment_id)
	return true


func _resolve_segment_id(segment_root: Node3D, scene_path: String) -> String:
	if segment_root.has_meta("segment_id"):
		var meta_id: String = String(segment_root.get_meta("segment_id"))
		if not meta_id.is_empty():
			return meta_id
	if "segment_id" in segment_root:
		var prop_id: String = String(segment_root.get("segment_id"))
		if not prop_id.is_empty():
			return prop_id
	if not String(segment_root.name).is_empty():
		return String(segment_root.name)
	return scene_path.get_file().get_basename()


func _rebuild_track_graph() -> void:
	var manager: TrackGraphManager = _resolve_track_graph_manager()
	if manager != null:
		manager.rebuild_index()


func _resolve_track_graph_manager() -> TrackGraphManager:
	if not track_graph_manager_path.is_empty():
		var explicit_mgr: Node = get_node_or_null(track_graph_manager_path)
		if explicit_mgr is TrackGraphManager:
			return explicit_mgr as TrackGraphManager

	for child: Node in get_children():
		if child is TrackGraphManager:
			return child as TrackGraphManager

	var parent_node: Node = get_parent()
	if parent_node != null:
		for sibling: Node in parent_node.get_children():
			if sibling is TrackGraphManager:
				return sibling as TrackGraphManager

	if is_inside_tree():
		var grouped: Array[Node] = get_tree().get_nodes_in_group("track_graph_manager")
		for node: Node in grouped:
			if node is TrackGraphManager:
				return node as TrackGraphManager
	return null
