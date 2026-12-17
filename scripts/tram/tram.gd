class_name Tram
extends Node3D
# الترام: شكل ترام اسكندرية (أزرق وكريمي)، السرعة (W وS)، كاميرتين، perspective/ortho

const MAX_SPEED := 18.0
const ACCEL := 3.0
const BRAKE := 6.0
const DRAG := 0.4
const WHEEL_RADIUS := 0.45

const BLUE := Color("1f5fa6")
const DARK_BLUE := Color("164a82")
const CREAM := Color("f1e6c8")
const GLASS := Color("2b3a4a")
const GRAY := Color("4a5057")

var speed := 0.0
var cab_mode := true
var ortho := false
var yaw := 0.0
var pitch := 0.0
var orbit_angle := 0.6
var cab_pivot: Node3D
var cab_cam: Camera3D
var orbit_cam: Camera3D
var wheels: Array = []


func _ready():
	_build_body()
	_build_wheels()

	# كاميرا السواق مع mouse look
	cab_pivot = Node3D.new()
	cab_pivot.position = Vector3(0, 3.0, -5.7)
	add_child(cab_pivot)
	cab_cam = Camera3D.new()
	cab_pivot.add_child(cab_cam)

	# كاميرا بتلف حوالين الترام
	orbit_cam = Camera3D.new()
	orbit_cam.top_level = true
	add_child(orbit_cam)
	cab_cam.make_current()


func _build_body():
	# الجزء التحتاني أزرق، والفوقاني كريمي
	Shapes.add_box(self, Vector3(2.6, 1.5, 12.0), Vector3(0, 1.25, 0), BLUE)
	Shapes.add_box(self, Vector3(2.6, 1.5, 12.0), Vector3(0, 2.75, 0), CREAM)
	# شريط أزرق رفيع بين الجزئين
	Shapes.add_box(self, Vector3(2.62, 0.12, 12.02), Vector3(0, 2.0, 0), DARK_BLUE)
	# الأرضية والصدّام
	Shapes.add_box(self, Vector3(2.5, 0.3, 12.2), Vector3(0, 0.6, 0), GRAY)
	# السقف
	Shapes.add_box(self, Vector3(2.4, 0.25, 12.2), Vector3(0, 3.6, 0), GRAY)

	# خمس شبابيك على كل جنب
	for i in range(5):
		var z = -4.4 + i * 2.2
		Shapes.add_box(self, Vector3(2.66, 0.8, 1.7), Vector3(0, 2.9, z), GLASS)

	# بابين على كل جنب (أزرق غامق)
	for z in [-2.2, 2.2]:
		Shapes.add_box(self, Vector3(2.64, 1.9, 1.2), Vector3(0, 1.75, z), DARK_BLUE)

	# كشافين قدام
	for x in [-0.8, 0.8]:
		Shapes.add_box(self, Vector3(0.3, 0.3, 0.1), Vector3(x, 1.0, -6.05), Color("fff2b0"))

	# عمود التروللي فوق السقف
	Shapes.add_box(self, Vector3(0.08, 0.9, 0.08), Vector3(0, 4.15, 3.0), GRAY)
	Shapes.add_box(self, Vector3(0.08, 0.08, 2.5), Vector3(0, 4.6, 3.0), GRAY)


func _build_wheels():
	# 8 عجلات: 4 جنب كل قضيب، على بوجيين
	for z in [-4.0, -2.8, 2.8, 4.0]:
		for x in [-1.0, 1.0]:
			var c = CylinderMesh.new()
			c.top_radius = WHEEL_RADIUS
			c.bottom_radius = WHEEL_RADIUS
			c.height = 0.15
			var w = Shapes.add_mesh(self, c, Vector3(x, WHEEL_RADIUS, z), Color("2b2f33"))
			w.rotation_degrees.z = 90   # نخلي محور العجلة على X
			wheels.append(w)


func _input(event):
	if event is InputEventMouseMotion:
		if cab_mode:
			yaw = clamp(yaw - event.relative.x * 0.003, -1.6, 1.6)
			pitch = clamp(pitch - event.relative.y * 0.003, -0.6, 0.6)
			cab_pivot.rotation = Vector3(pitch, yaw, 0)
		else:
			orbit_angle -= event.relative.x * 0.01
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C:
				cab_mode = not cab_mode
				if cab_mode:
					cab_cam.make_current()
				else:
					orbit_cam.make_current()
			KEY_P:
				_toggle_projection()
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _toggle_projection():
	ortho = not ortho
	for c in [cab_cam, orbit_cam]:
		if ortho:
			c.projection = Camera3D.PROJECTION_ORTHOGONAL
			c.size = 8.0 if c == cab_cam else 30.0
		else:
			c.projection = Camera3D.PROJECTION_PERSPECTIVE


func _process(delta):
	if Input.is_key_pressed(KEY_W):
		speed += ACCEL * delta
	elif Input.is_key_pressed(KEY_S):
		speed -= BRAKE * delta
	else:
		speed -= DRAG * delta
	speed = clamp(speed, 0.0, MAX_SPEED)
	position.z -= speed * delta

	# العجلات بتلف بسرعة الترام
	for w in wheels:
		w.rotate_object_local(Vector3.UP, speed * delta / WHEEL_RADIUS)

	var target = global_position + Vector3(0, 2, 0)
	orbit_cam.global_position = target + Vector3(sin(orbit_angle) * 22.0, 8.0, cos(orbit_angle) * 22.0)
	orbit_cam.look_at(target)
