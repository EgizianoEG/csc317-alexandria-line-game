extends Node3D

const BLUE = "225891"
const CREAM = "e4cc9b"
const BLACK = "202731"
const METAL = "828688"
const GLASS = "759aba"
var leaves := []
var batches := {}
var primitives := {}


## Queue a scaled box or cylinder in parent-local space, sharing geometry by shape and finish.
func part(parent, color, x, y, z, w, h, d, axis := 0, angle := 0.0):
	# A moving panel needs its own batch so its paint follows the hinge instead of the car body.
	var key: String = str(parent.get_instance_id()) + color + str(axis)
	if not batches.has(key):
		var node := MultiMeshInstance3D.new()
		node.name = "Parts_%s_%d" % [color, axis]
		parent.add_child(node, true)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var finish: String = color + ("_round" if axis else "_flat")
		if not primitives.has(finish):
			if axis:
				var cyl := CylinderMesh.new()
				cyl.height = 1
				cyl.radial_segments = 20
				mm.mesh = cyl
			else:
				mm.mesh = BoxMesh.new()
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(color)
			if color == GLASS:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color.a = .29
			mm.mesh.material = mat
			primitives[finish] = mm.mesh
		mm.mesh = primitives[finish]
		node.multimesh = mm
		batches[key] = [mm, [], node]
	# Scale the unit primitive along its own axes before rotating and translating it.
	var basis := Basis(Vector3.BACK, angle)
	if axis:
		basis *= Basis(Vector3.RIGHT if axis == 1 else Vector3.FORWARD, PI / 2)
	batches[key][1].append(
		Transform3D(basis * Basis.from_scale(Vector3(w, h, d)), Vector3(x, y, z))
	)


## Create one car by fleet index. An optional callback expands the batches into editor nodes.
func build(index: int, expand := Callable()):
	part(self, BLACK, 0, .71, 0, 1.24, .22, 16.4)
	for span in [[-8.2, -6.5], [-5.1, -1.2], [.2, 5.3], [6.7, 8.2]]:
		for side in [-1, 1]:
			part(self, BLACK, side * .9, .71, (span[0] + span[1]) / 2, .56, .22, span[1] - span[0])
	# The rear cab faces outward. Its local left and right are reversed in the train frame.
	if index == 2:
		rotation.y = PI
	for z in [-4.6, 4.6]:
		var bogie := Node3D.new()
		bogie.name = "Bogie0" if z < 0 else "Bogie1"
		add_child(bogie)
		part(bogie, BLACK, 0, .46, -sign(z) * .82, 2, .25, 2.25)
		for x in [-.718, .718]:
			for axle in [-1.64, 0] if z > 0 else [0, 1.64]:
				part(bogie, BLACK, x, .34, axle, .68, .16, .68, 2)
	for z in [-2, 0, 2]:
		part(self, METAL, 0, .45, z, 1.94, .37, 1.6)
		part(self, METAL, 0, 3.5, z, .68, .1, .54)
	for side in [-1, 1]:
		var x: float = side * 1.21
		# Leave gaps between side sections for the three doorways on each side.
		for span in [[-7.79, -6.5], [-5.1, -1.2], [.2, 5.3], [6.7, 7.79]]:
			var mid: float = (span[0] + span[1]) / 2
			var length: float = span[1] - span[0]
			part(self, BLUE, x, 1.02, mid, .085, 1.22, length)
			part(self, CREAM, x, 2.925, mid, .085, .35, length)
			part(self, CREAM, x, 1.68, mid, .082, .12, length)
			part(self, BLUE, x, 3.14, mid, .087, .1, length)
			part(self, GLASS, x, 2.21, mid, .035, 1.06, length)
			var n := (3 if mid < 0 else 4) if length > 3 else 1
			for k in n + 1:
				part(self, CREAM, x, 2.21, span[0] + .055 + (length - .11) * k / n, .09, 1.06, .11)
			for k in n:
				trim(
					Vector3(side * 1.255, 2.245, span[0] + length * (k + .5) / n),
					length / n - .065,
					1.04,
					.116,
					true
				)
			if n > 1:
				for k in n:
					for j in 4:
						part(
							self,
							METAL,
							x * 1.037,
							2.82 + j * .056,
							span[0] + length * (k + .5) / n,
							.012,
							.021,
							.96
						)
				var logo := Label3D.new()
				logo.text = "\u0627\u0644\u0627\u0633\u0643\u0646\u062f\u0631\u064a\u0629"
				logo.font_size = 64
				logo.pixel_size = .004
				logo.position = Vector3(side * 1.262, 1.33, mid)
				logo.rotation.y = side * PI / 2
				logo.name = "SideLettering"
				add_child(logo, true)
				part(self, BLACK, x, 1.94, mid, .05, .034, length)
		for z in [-5.8, -.5, 6.0]:
			part(self, BLUE, x, 3.14, z, .087, .1, 1.4)
			# Fixed threshold, two treads and the central handrail.
			for step in 2:
				part(self, METAL, side * (1.07 - step * .30), .46 + step * .18, z, .30, .09, 1.39)
				part(self, BLACK, side * (.93 - step * .30), .55 + step * .18, z, .035, .18, 1.39)
			part(self, METAL, side * .89, 1.88, z, .037, 2.39, .037)
			# Build two mirrored folding pairs. Their closed offsets are measured from the doorway
			# centre.
			for direction in [-1, 1]:
				var pair := []
				for panel in 2:
					var leaf := Node3D.new()
					add_child(leaf)
					leaf.name = (
						"Door%d_%s_%s_%d"
						% [
							roundi((z + 6) * 10),
							"L" if side < 0 else "R",
							"A" if direction < 0 else "B",
							panel + 1
						]
					)
					pair.append(leaf)
					leaf.position = Vector3(x, 0, z + direction * (.525 - panel * .35))
					# A narrow rubber strip along the folding seam of each panel.
					part(leaf, BLACK, 0, 1.755, -direction * .171, .046, 2.69, .007)
					part(leaf, BLUE, 0, 1.02, 0, .043, 1.22, .342)
					part(leaf, CREAM, 0, 2.89, 0, .043, .42, .342)
					part(leaf, GLASS, 0, 2.155, 0, .019, 1.05, .235)
					for k in [-1, 1]:
						part(leaf, CREAM, 0, 2.155, k * .145, .043, 1.05, .052)
						part(leaf, BLACK, 0, 2.155, k * .115, .045, 1.05, .012)
				leaves.append(
					{
						"pair": pair,
						"x": x,
						"z": z,
						"dir": direction,
						"side": side * (-1 if index == 2 else 1)
					}
				)
		var end: float = side * 8.107
		part(self, GLASS, 0, 2.22, end, 1.84, 1.08, .025)
		part(self, CREAM, 0, 2.22, end, .038, 1.08, .085)
		part(self, BLACK, 0, .58, side * 8.36, .24, .17, .37)
		part(self, BLACK, 0, 2.957, side * 8.139, .98, .21, .035)
		var number := Label3D.new()
		number.text = str(174 + index)
		number.position = Vector3(0, 1.27, side * 8.26)
		number.rotation.y = PI if side < 0 else 0
		number.pixel_size = .007
		number.name = "FleetNumber"
		add_child(number, true)
		for u in [-.62, .62]:
			part(self, BLACK, u, 1.32, side * 8.26, .26, .025, .26, 1)
			part(self, "fff3c6", u, 1.32, side * 8.28, .19, .025, .19, 1)
			part(self, BLACK, u * .63, 1.87, side * 8.14, .022, .51, .023, 0, sign(u) * .7)
	for z in [-4.6, 4.6]:
		for side in [-1, 1]:
			for axle in [-1.64, 0] if z > 0 else [0, 1.64]:
				part(self, BLACK, side * 1.11, .354, z + axle, .64, .11, .64, 2)
				part(self, METAL, side * 1.17, .354, z + axle, .42, .08, .42, 2)
				part(self, BLACK, side * 1.217, .354, z + axle, .21, .07, .21, 2)
			part(self, METAL, side * 1.19, .395, z - sign(z) * .82, .082, .135, 1.82)
	shell()
	# Only the two end cars carry driver controls and roof current collectors.
	if index != 1:
		cab()
		for side in [-1, 1]:
			for level in [0, 1]:
				var arm := Node3D.new()
				arm.name = "PantographArm"
				add_child(arm, true)
				arm.position = Vector3(0, 4 + level * 1.08, -4 + side * .78)
				arm.rotation.x = side * (2 * level - 1) * .606
				for x in [-.34, .34]:
					part(arm, BLACK, x, 0, 0, .047, .047, 1.9)
		part(self, BLACK, 0, 5.63, -4, 1.95, .06, .16)
	for pair in batches.values():
		var mm: MultiMesh = pair[0]
		# The headless renderer cannot read transforms back from MultiMesh.
		if expand.is_valid():
			expand.call(pair[2], pair[1])
			pair[2].free()
			continue
		mm.instance_count = pair[1].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, pair[1][i])
	batches.clear()
	primitives.clear()


## Assemble the seat, mirrors, instrument panel and controls in the forward end of a cab car.
func cab():
	var seat := Node3D.new()
	seat.name = "DriverSeat"
	add_child(seat)
	part(seat, BLACK, -.33, 1.03, -6.91, .18, .44, .18)
	part(seat, "493831", -.33, 1.29, -6.91, .5, .13, .48)
	part(seat, "493831", -.33, 1.61, -6.64, .5, .66, .10)
	for side in [-1, 1]:
		part(seat, METAL, -.33 + side * .25, 1.4, -6.81, .028, .32, .03)
		part(seat, BLACK, -.33 + side * .25, 1.56, -6.91, .05, .04, .30)
		part(self, METAL, side * 1.27, 2.54, -7.76, .26, .025, .025)
		part(self, BLACK, side * 1.39, 2.4, -7.76, .15, .29, .04)
		part(self, "98b2bd", side * 1.39, 2.4, -7.731, .13, .26, .012)
	for i in 7:
		part(self, BLACK, -.55 + i * .12, 1.33, -7.805, .045, .025, .045, 1)
		part(self, METAL, -.55 + i * .12, 1.35, -7.77, .014, .055, .015)
	for x in [-.55, .19]:
		for y in [1.28, 1.785]:
			part(self, BLACK, x, y, -7.812, .014, .025, .014, 1)
	part(self, CREAM, 0, 1.96, -6.47, 2.34, 2.35, .055)
	part(self, METAL, 0, 1.50, -8.07, 2.3, .13, .13)
	part(self, "5695bf", 0, 2.714, -8.055, 1.84, .085, .02)
	part(self, METAL, -.18, 1.53, -7.94, .96, .58, .23)
	for i in 5:
		var x := -.54 + i * .175
		part(self, BLACK, x, 1.68, -7.81, .138, .025, .138, 1)
		part(self, CREAM, x, 1.68, -7.791, .106, .025, .106, 1)
		# Sine and cosine place graduations around each dial in the dashboard plane.
		for tick in 9:
			var a := (tick - 4) * .49
			part(
				self,
				BLACK,
				x + .043 * sin(a),
				1.68 + .043 * cos(a),
				-7.775,
				.003,
				.011,
				.004,
				0,
				-a
			)
		part(self, BLACK, x, 1.694, -7.77, .007, .05, .012, 0, .35 * i - .7)
		part(self, BLACK, x, 1.495, -7.8, .084, .025, .084, 1)
		part(self, "bf3430" if i == 1 else "568679", x, 1.495, -7.78, .056, .025, .056, 1)
	for x in [-.9, .53]:
		part(self, METAL, x, 1.25, -7.76, .28, .88, .3)
		part(self, BLACK, x, 1.76, -7.76, .042, .2, .042)
		part(self, BLACK, x, 1.86, -7.76, .21, .055, .07)


# Build trim as continuous strips, with quarter-circle corners in the panel plane.
var panels := {}


## Sample a rounded rectangular perimeter with six angular steps per corner.
func ring(w: float, h: float, r: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for corner in 4:
		var center := Vector2(1 if corner in [0, 3] else -1, 1 if corner < 2 else -1)
		center *= Vector2(w / 2 - r, h / 2 - r)
		for k in 7:
			result.append(center + Vector2.from_angle((corner + k / 6.0) * PI / 2) * r)
	return result


## Connect matching perimeter points with triangles and accumulate them by paint colour.
func strip(color: String, a: Array, b: Array):
	if not panels.has(color):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		panels[color] = st
	var tool: SurfaceTool = panels[color]
	for i in a.size():
		# Wrap the final perimeter edge to the first point to close the strip.
		var j := (i + 1) % a.size()
		for v in [a[i], b[i], a[j], a[j], b[i], b[j]]:
			tool.add_vertex(v)


## Join inset rings in the side or end plane to form a layered window surround.
func trim(center: Vector3, w: float, h: float, r: float, side: bool):
	var prev := []
	for k in 4:
		var inset: float = [0, .024, .035, .056][k]
		var row := []
		for v in ring(w - inset * 2, h - inset * 2, r - inset):
			row.append(center + (Vector3(0, v.y, v.x) if side else Vector3(v.x, v.y, 0)))
		if k:
			strip([CREAM, CREAM, "bdb7a5", BLACK][k], prev, row)
		prev = row


## Loft rounded body sections and commit the painted surfaces as separate meshes.
func shell():
	var prev := []
	# Each cross section supplies height, width, length and corner radius in metres.
	for section in [
		[.33, 2.33, 16.17, .34],
		[.4, 2.44, 16.31, .38],
		[1.58, 2.5, 16.5, .38],
		[1.63, 2.5, 16.5, .38],
		[1.67, 2.49, 16.49, .38],
		[1.74, 2.49, 16.46, .37],
		[2.76, 2.48, 16.27, .36],
		[2.94, 2.48, 16.24, .37],
		[3.09, 2.47, 16.23, .38],
		[3.18, 2.43, 16.2, .38],
		[3.26, 2.31, 16.08, .38],
		[3.32, 2.12, 15.88, .37],
		[3.36, 1.8, 15.58, .35],
		[3.38, 1.35, 15.2, .32],
		[3.38, .01, 14, .004]
	]:
		var y: float = section[0]
		var row := []
		for v in ring(section[1], section[2], section[3]):
			var height := y
			if y == 3.09 and absf(v.y) > 7.8:
				height -= .18 * (1 - smoothstep(.44, 1.1, absf(v.x)))
			row.append(Vector3(v.x, height, v.y))
		if not prev.is_empty() and y != 2.76:
			var color := BLUE if y <= 1.63 or y >= 3.18 else CREAM
			if y >= 3.32:
				color = "c4bfb0"
			if y < 3.18:
				# Only the ends here. Side panels leave clear door openings.
				for i in row.size():
					var j := (i + 1) % row.size()
					if absf(row[i].z - row[j].z) < 1:
						strip(color, [prev[i], prev[j]], [row[i], row[j]])
			else:
				strip(color, prev, row)
		prev = row
	for side in [-1, 1]:
		for x in [-.985, .985]:
			part(self, CREAM, x, 2.25, side * 8.06, .15, 1.06, .11)
		for k in 6:
			var angle: float = k * PI / 10
			for u in [-1, 1]:
				var post := Node3D.new()
				post.name = "CabPost"
				add_child(post, true)
				post.position = Vector3(
					u * (.875 + .32 * sin(angle)), 2.25, side * (7.775 + .32 * cos(angle))
				)
				post.rotation.y = u * side * angle
				part(post, CREAM, 0, 0, 0, .126, 1.05, .07)
		trim(Vector3(0, 2.25, side * 8.136), 1.91, 1.04, .14, false)
		trim(Vector3(0, 2.957, side * 8.16), 1.01, .258, .078, false)
		for x in [-.62, .62]:
			part(self, BLACK, x, 1.065, side * 8.23, .19, .037, .19, 1)
			part(self, "ce8935", x, 1.065, side * 8.255, .125, .03, .125, 1)
			part(self, METAL, x, .535, side * 8.207, .12, .2, .11)
		part(self, METAL, 0, .49, side * 8.25, 1.38, .085, .09)
		var destination := Label3D.new()
		destination.text = "\u0627\u0644\u0631\u0645\u0644"
		destination.font_size = 64
		destination.pixel_size = .0024
		destination.position = Vector3(0, 2.96, side * 8.17)
		destination.rotation.y = PI if side < 0 else 0
		destination.name = "Destination"
		add_child(destination, true)
	# Generate face normals before committing so lighting follows the curved shell.
	for color in panels:
		var node := MeshInstance3D.new()
		var st: SurfaceTool = panels[color]
		st.generate_normals()
		node.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(color)
		node.material_override = mat
		node.name = "BodyPanel"
		add_child(node, true)
	panels.clear()
