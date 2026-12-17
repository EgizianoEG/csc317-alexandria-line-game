class_name GameWorld
extends Node3D
# العالم: طريق، رصيف، بحر، قضبان، مباني، نخيل، محطات

const TRACK_LENGTH := 600.0
const STATION_Z := [-50.0, -300.0, -550.0]
const STATION_NAMES := ["Raml Station", "Sidi Gaber", "Sidi Bishr"]


func _ready():
	var mid = -TRACK_LENGTH / 2.0
	var len = TRACK_LENGTH + 100.0

	# طريق ورصيف وسور الكورنيش والبحر
	Shapes.add_box(self, Vector3(24, 0.2, len), Vector3(0, -0.1, mid), Color("6b6f73"))
	Shapes.add_box(self, Vector3(6, 0.3, len), Vector3(-15, -0.05, mid), Color("b9b2a3"))
	Shapes.add_box(self, Vector3(6, 0.3, len), Vector3(15, -0.05, mid), Color("b9b2a3"))
	Shapes.add_box(self, Vector3(1, 1.0, len), Vector3(18.5, 0.4, mid), Color("a8a090"))
	Shapes.add_box(self, Vector3(200, 0.2, len), Vector3(120, -1.5, mid), Color("3e7fa8"))

	# قضبان وفلنكات
	for x in [-0.72, 0.72]:
		Shapes.add_box(self, Vector3(0.08, 0.15, len), Vector3(x, 0.08, mid), Color("8a8f96"))
	for i in range(330):
		Shapes.add_box(self, Vector3(2.2, 0.08, 0.3), Vector3(0, 0.04, 10.0 - i * 2.0), Color("5a4a3a"))

	# مباني على الشمال
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var tones = [Color("d8c39a"), Color("c9a98b"), Color("e3d2b0"), Color("bfa98a")]
	for i in range(64):
		var h = rng.randf_range(8.0, 26.0)
		Shapes.add_box(self, Vector3(9, h, 9), Vector3(-24.0, h / 2.0, 20.0 - i * 10.0), tones[i % 4])

	# نخيل على ناحية البحر
	for i in range(32):
		var z = 10.0 - i * 20.0
		var trunk = CylinderMesh.new()
		trunk.top_radius = 0.2
		trunk.bottom_radius = 0.3
		trunk.height = 7.0
		Shapes.add_mesh(self, trunk, Vector3(15.0, 3.5, z), Color("7a5c3a"))
		var leaves = SphereMesh.new()
		leaves.radius = 2.2
		leaves.height = 2.4
		Shapes.add_mesh(self, leaves, Vector3(15.0, 7.4, z), Color("3f7d3a"))

	# المحطات على اليمين
	for z in STATION_Z:
		Shapes.add_box(self, Vector3(4, 0.5, 26), Vector3(3.6, 0.25, z), Color("c9c4b8"))
		Shapes.add_box(self, Vector3(4.6, 0.3, 26), Vector3(3.6, 3.6, z), Color("2f6f8f"))
		for dz in [-11.0, 11.0]:
			Shapes.add_box(self, Vector3(0.2, 3.2, 0.2), Vector3(5.2, 2.0, z + dz), Color("4a5057"))
		Shapes.add_box(self, Vector3(0.2, 1.2, 4.0), Vector3(5.2, 2.6, z), Color("ffffff"))
