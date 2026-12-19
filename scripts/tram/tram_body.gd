class_name TramBody
extends CharacterBody3D
# Physics body of the tram. The station platforms (StationZone) look for bodies
# on physics layer 2 and read current_speed_mps and tram_spec from them.

const TRAM_LENGTH_M := 22.5   # change this to the real length of the tram model

var current_speed_mps := 0.0
var tram_spec: TramSpec


func _init():
	collision_layer = 2       # layer 2 = TramBody
	collision_mask = 0        # it does not need to collide with anything
	tram_spec = TramSpec.new()
	tram_spec.car_lengths_m = PackedFloat32Array([TRAM_LENGTH_M])


func _ready():
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 3.4, TRAM_LENGTH_M)
	shape.shape = box
	shape.position = Vector3(0.0, 1.7, 0.0)
	add_child(shape)
