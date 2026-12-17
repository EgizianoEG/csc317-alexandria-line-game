@tool
extends MeshInstance3D
## A Curve3D generates the surface. Store only edits made to the mesh node
## (e.g. transform and material_override) when saving the scene in the editor.


func _validate_property(property: Dictionary) -> void:
	if property.name == "mesh":
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY
