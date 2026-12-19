@tool
class_name BakedMultiMeshInstance
extends MultiMeshInstance3D
## MultiMeshInstance3D wrapper that preserves instance transforms baked under headless generation.
## Godot 4 Dummy renderer does not serialize GPU MultiMesh buffers during headless PackedScene.pack(),
## so transforms are persisted in an exported array and re-uploaded to the MultiMesh on _ready().

## Baked world/local transforms for every MultiMesh instance.
@export var baked_colors := PackedColorArray()
@export var baked_transforms: Array[Transform3D] = []


func _ready() -> void:
	apply_baked_transforms()


## Uploads `baked_transforms` into `multimesh` if populated.
func apply_baked_transforms() -> void:
	if multimesh == null or baked_transforms.is_empty():
		return
	if multimesh.transform_format != MultiMesh.TRANSFORM_3D:
		multimesh.instance_count = 0
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
	if not baked_colors.is_empty() and not multimesh.use_colors:
		multimesh.instance_count = 0
		multimesh.use_colors = true
	if multimesh.instance_count != baked_transforms.size():
		multimesh.instance_count = baked_transforms.size()
	for i: int in range(baked_transforms.size()):
		multimesh.set_instance_transform(i, baked_transforms[i])
		if i < baked_colors.size():
			multimesh.set_instance_color(i,baked_colors[i])
