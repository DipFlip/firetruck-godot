class_name RoomProps
extends RefCounted

# The furniture and forgotten toys around the mat. They are seen from far off,
# so each gets one readable material of its own: grain, weave, knit or plush.
static var soft_boxes: Dictionary = {}
static var cloths: Dictionary = {}

# A box whose edges keep the same radius whatever its proportions, unlike a
# scaled one. `puff` swells every face like an overfilled cushion.
static func soft_box(parent: Node3D, at: Vector3, size: Vector3, radius: float, paint: Material, puff: float = 0.0) -> MeshInstance3D:
	var key := str([size, radius, puff])
	if not soft_boxes.has(key):
		var half := size * 0.5
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for axis in 3:
			for side in [-1.0, 1.0]:
				var u := (axis + 1) % 3
				var v := (axis + 2) % 3
				var us := _steps(half[u], radius, puff)
				var vs := _steps(half[v], radius, puff)
				var grid: Array = []
				for a in us:
					var row: Array = []
					for b in vs:
						var p := Vector3.ZERO
						p[axis] = half[axis] * side
						p[u] = a
						p[v] = b
						var core := p.clamp(-half + Vector3.ONE * radius, half - Vector3.ONE * radius)
						p = core + (p - core).normalized() * radius
						if puff > 0:
							# Measured on the flat face, so neighbouring faces still meet.
							p[axis] += side * puff * (1 - pow(a / half[u], 2)) * (1 - pow(b / half[v], 2))
						row.append(p / size)
					grid.append(row)
				for i in us.size() - 1:
					for j in vs.size() - 1:
						var quad: Array = [grid[i][j], grid[i][j + 1], grid[i + 1][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]]
						if side < 0: quad.reverse()
						for p in quad: tool.add_vertex(p)
		tool.index()
		tool.generate_normals()
		# Smooth in true proportions: undo the squeeze that sizing brings.
		var arrays := tool.commit_to_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in points.size():
			var p := points[i] * size
			var core := p.clamp(-half + Vector3.ONE * radius, half - Vector3.ONE * radius)
			var away := p - core
			if puff <= 0 and away.length() > 0.001: normals[i] = (away.normalized() * size).normalized()
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		soft_boxes[key] = mesh
	var node := MeshInstance3D.new()
	node.mesh = soft_boxes[key]
	node.scale = size
	node.material_override = paint
	parent.add_child(node)
	node.position = at
	return node

static func _steps(half: float, radius: float, puff: float) -> Array[float]:
	var steps: Array[float] = []
	for t in [0.0, 0.3, 0.6, 0.85]: steps.append(-half + radius * t)
	var middle := 9 if puff > 0 else 1
	for i in middle + 1: steps.append(lerpf(-half + radius, half - radius, float(i) / middle))
	for t in [0.85, 0.6, 0.3, 0.0]: steps.append(half - radius * t)
	return steps

static func cloth(color: Color, kind: int, thread: float = 1.0) -> ShaderMaterial:
	var key := str([color, kind, thread])
	if not cloths.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://shaders/soft_cloth.gdshader")
		paint.set_shader_parameter("dye", color)
		paint.set_shader_parameter("kind", kind)
		paint.set_shader_parameter("thread", thread)
		cloths[key] = paint
	return cloths[key]

static func wood(color: Color, seed: float, upright: bool = false, painted: bool = false, figure: float = 0.32) -> ShaderMaterial:
	var paint := Playroom.wood_finish(color, false, painted)
	paint.set_shader_parameter("grain_seed", seed)
	paint.set_shader_parameter("upright", upright)
	paint.set_shader_parameter("figure", figure)
	return paint

static func _dressed(node: MeshInstance3D, paint: Material) -> MeshInstance3D:
	node.material_override = paint
	return node

static func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var rod := TownProps.cylinder(parent, (a + b) * 0.5, radius, a.distance_to(b), color)
	rod.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	return rod

# A smooth cord through some points, as one mesh.
static func _cord(parent: Node3D, points: Array, radius: float, color: Color, paint: Material = null) -> MeshInstance3D:
	var path := Curve3D.new()
	for i in points.size():
		var before: Vector3 = points[maxi(0, i - 1)]
		var after: Vector3 = points[mini(points.size() - 1, i + 1)]
		var pull: Vector3 = (after - before) / 6.0
		path.add_point(points[i], -pull, pull)
	path.bake_interval = maxf(0.3, radius * 1.9)
	var line := path.get_baked_points()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := Vector3.RIGHT
	var rings: Array = []
	for i in line.size():
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(0, i - 1)]).normalized()
		side = (side - way * side.dot(way))
		if side.length() < 0.05: side = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT)
		side = side.normalized()
		var up := way.cross(side)
		var ring: Array = []
		var thick := radius * (0.35 if i == 0 or i == line.size() - 1 else 1.0)
		for k in 8: ring.append(line[i] + (side * cos(k * TAU / 7) + up * sin(k * TAU / 7)) * thick)
		rings.append(ring)
	for i in rings.size() - 1:
		for k in 7:
			for p in [rings[i][k], rings[i + 1][k], rings[i][k + 1], rings[i][k + 1], rings[i + 1][k], rings[i + 1][k + 1]]: tool.add_vertex(p)
	tool.index()
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = paint if paint else TownProps.material(color)
	parent.add_child(node)
	return node

static func skirting(room: Node3D) -> void:
	for turn in 2:
		var side := Node3D.new()
		side.rotation.y = PI * 0.5 * turn
		room.add_child(side)
		var cream := Color("e9dcc2")
		soft_box(side, Vector3(0, 3.2, -136.3), Vector3(600, 6.4, 3.0), 0.5, TownProps.material(cream))
		soft_box(side, Vector3(0, 6.9, -136.8), Vector3(600, 1.3, 2.2), 0.6, TownProps.material(cream))
		soft_box(side, Vector3(0, 0.55, -134.5), Vector3(600, 1.1, 1.3), 0.5, TownProps.material(Color("dccaa8")))

static func dresser(room: Node3D, at: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Dresser"
	room.add_child(root)
	root.position = at
	var oak := Color("b98f63")
	for side in [-1, 1]:
		soft_box(root, Vector3(side * 25.2, 35, 0), Vector3(2.8, 62, 31), 0.5, wood(oak, 0.21 + side * 0.1, true))
		for z in [-12.5, 12.5]:
			var foot := TownProps.lathe(root, Vector3(side * 22, 0, z), [Vector2(0, 0), Vector2(1.5, 0), Vector2(1.9, 0.6), Vector2(2.7, 4.4), Vector2(2.7, 5.2), Vector2(0, 5.2)], Color("a77c52"))
			foot.scale = Vector3.ONE
	soft_box(root, Vector3(0, 35, -14.4), Vector3(49, 62, 2), 0.3, wood(oak, 0.6, true))
	soft_box(root, Vector3(0, 5.4, 0.2), Vector3(50.5, 3.2, 30.4), 0.5, wood(oak, 0.33))
	# Dark gaps show between the drawers and the frame.
	TownProps.box(root, Vector3(0, 35, 12.6), Vector3(48, 59, 1.5), Color("5a4632"))
	soft_box(root, Vector3(0, 67.2, 0.4), Vector3(56.5, 2.8, 35), 1.0, wood(Color("cfa878"), 0.77))
	for i in 3:
		var y := 16.4 + i * 19.6
		var front := soft_box(root, Vector3(0, y, 15.0), Vector3(47.2, 18.4, 3.2), 0.9, wood(Color("efe2c8"), 0.15 + i * 0.27, false, true))
		front.name = "DrawerFront%d" % i
		soft_box(root, Vector3(0, y, 16.55), Vector3(41.5, 12.8, 0.7), 0.3, wood(Color("e6d6b6"), 0.4 + i * 0.2, false, true))
		for x in [-13, 13]:
			var knob := TownProps.lathe(root, Vector3(x, y, 16.8), [Vector2(1.0, 0), Vector2(0.75, 0.8), Vector2(0.85, 1.4), Vector2(1.75, 2.0), Vector2(1.95, 2.8), Vector2(1.45, 3.5), Vector2(0, 3.8)], Color("5f9497"))
			knob.rotation.x = PI * 0.5
	# On top: a few picture books, a globe night-light and a potted cactus.
	var covers := [Color("c4574a"), Color("e3b04c"), Color("4f86a0"), Color("7fa06a")]
	for i in 4:
		var book := Node3D.new()
		root.add_child(book)
		book.position = Vector3(-14 + (i % 2) * 0.8, 69.4 + i * 1.75, 2)
		book.rotation.y = [0.12, -0.06, 0.24, 0.02][i]
		soft_box(book, Vector3.ZERO, Vector3(15.5 - i, 1.65, 11.5 - i * 0.6), 0.22, TownProps.material(covers[i]))
		soft_box(book, Vector3(0.35, 0, 0.35), Vector3(15.2 - i, 1.15, 11.4 - i * 0.6), 0.1, TownProps.material(Color("f3ead6")))
	TownProps.lathe(root, Vector3(13.5, 68.6, -1), [Vector2(0, 0), Vector2(4.2, 0), Vector2(4.4, 0.7), Vector2(3.0, 1.3), Vector2(1.6, 2.2), Vector2(1.4, 3.6), Vector2(2.6, 4.4), Vector2(0, 4.4)], Color("b98f63"))
	_dressed(TownProps.ball(root, Vector3(13.5, 78.0, -1), Vector3.ONE * 12.5, Color("ffe7ae")), TownProps.lamp_glow())

static func chair(room: Node3D, at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.name = "ReadingChair"
	room.add_child(root)
	root.position = at
	root.rotation.y = yaw
	var beech := Color("bf9466")
	var weave := cloth(Color("4e7f8e"), 0, 1.0)
	var seat := cloth(Color("6fa5b1"), 0, 1.0)
	var piping := TownProps.material(Color("e8dcc3"))
	for x in [-20, 20]:
		for z in [-18, 18]:
			var leg := TownProps.lathe(root, Vector3(x, 0, z), [Vector2(0, 0), Vector2(1.5, 0), Vector2(1.7, 0.5), Vector2(2.9, 24), Vector2(3.1, 27), Vector2(0, 27)], beech)
			leg.material_override = wood(beech, 0.2 + x * 0.004 + z * 0.01, true)
			leg.rotation = Vector3(signf(z) * -0.06, 0, signf(x) * 0.06)
	soft_box(root, Vector3(0, 31, 0), Vector3(49, 9, 46), 3.2, weave)
	soft_box(root, Vector3(0, 38.6, 2.5), Vector3(42, 8.0, 41), 3.4, seat, 1.6)
	# Raised piping follows the seams of both cushions.
	for y in [36.4, 40.8]: _loop(root, Vector3(0, y, 2.5), Vector2(41.6, 40.6), 3.4, 0.36, piping, Basis.IDENTITY)
	var back := Node3D.new()
	root.add_child(back)
	back.position = Vector3(0, 34, -20)
	back.rotation.x = -0.10
	soft_box(back, Vector3(0, 27, 0), Vector3(48, 58, 8.5), 3.8, weave)
	soft_box(back, Vector3(0, 30.5, 5.6), Vector3(40, 43, 6.5), 3.0, seat, 1.7)
	_loop(back, Vector3(0, 30.5, 7.7), Vector2(39.4, 42.4), 3.2, 0.36, piping, Basis(Vector3.RIGHT, PI * 0.5))
	for x in [-9, 9]:
		for y in [22, 38]: TownProps.ball(back, Vector3(x, y, 9.9), Vector3(2.1, 2.1, 1.1), Color("e8dcc3"))
	for x in [-1, 1]:
		var arm := soft_box(root, Vector3(x * 25.4, 49, 0.5), Vector3(5.6, 3.6, 45), 1.7, wood(beech, 0.5 + x * 0.2))
		arm.rotation.x = 0.03
		for z in [-15, 17]: soft_box(root, Vector3(x * 25.4, 40, z), Vector3(3.2, 17, 3.6), 1.0, wood(beech, 0.44 + x * 0.1 + z * 0.01, true))
	# A knitted cushion, dropped into the corner.
	var pillow := soft_box(root, Vector3(-9.5, 50.5, -6.5), Vector3(21, 20, 6.5), 3.0, cloth(Color("d9a441"), 1, 1.25), 2.6)
	pillow.rotation = Vector3(-0.38, 0.30, 0.16)

static func _loop(parent: Node3D, at: Vector3, size: Vector2, round_by: float, radius: float, paint: Material, turn: Basis) -> void:
	var points: Array = []
	for corner in 4:
		var middle := Vector2((size.x * 0.5 - round_by) * (1 if corner in [0, 3] else -1), (size.y * 0.5 - round_by) * (1 if corner < 2 else -1))
		for k in 4:
			var a := corner * PI * 0.5 + k * PI / 6
			points.append(at + turn * Vector3(middle.x + cos(a) * round_by, 0, middle.y + sin(a) * round_by))
		# The cushion bulges between its corners, and the piping goes with it.
		var way := Vector2.UP.rotated(PI * 0.5 * (corner + 2))
		for t in [0.5, 0.0, -0.5]:
			var half := size * 0.5
			var spot: Vector2 = Vector2(way.x * half.x, way.y * half.y) + way * 1.1 * (1 - t * t) - way.orthogonal() * (half.y if absf(way.x) > 0.5 else half.x) * t
			points.append(at + turn * Vector3(spot.x, 0, spot.y))
	points.append(points[0])
	_cord(parent, points, radius, Color.WHITE, paint)

static func basketball(room: Node3D, at: Vector3) -> void:
	var ball := MeshInstance3D.new()
	ball.name = "Basketball"
	var globe := SphereMesh.new()
	globe.radius = 12
	globe.height = 24
	globe.radial_segments = 64
	globe.rings = 32
	ball.mesh = globe
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/basketball.gdshader")
	ball.material_override = paint
	var holder := Node3D.new()
	room.add_child(holder)
	holder.position = at
	holder.add_child(ball)
	ball.rotation = Vector3(0.45, 0.35, 0.7)

# --- Sneakers. One surface runs from the welt up to the ankle opening, and the
# toe cap, laces and stripes are all placed on that same surface.
static func _welt(a: float) -> Vector3:
	return Vector3(cos(a) * 13.7 + 0.2, 2.5, sin(a) * (5.15 + 0.85 * cos(a) - 0.5 * cos(a) * cos(a)))

static func _upper(a: float, v: float) -> Vector3:
	var front := pow(maxf(0, cos(a)), 1.5)
	var heel := pow(maxf(0, -cos(a)), 2.0)
	var low := _welt(a) * Vector3(0.97, 1, 0.97)
	var high := Vector3(-5.0 + cos(a) * 7.2, 8.7 + 1.9 * heel + 0.5 * front, sin(a) * 3.35)
	var swell := low + Vector3(cos(a) * 0.3, 3.0 + front * 0.6, sin(a) * 0.55)
	var over := high + Vector3(front * 5.6 - heel * 0.9, -1.0 - front * 1.0 - heel * 1.4, sin(a) * 1.5)
	return low.bezier_interpolate(swell, over, high, v)

static func _upper_out(a: float, v: float) -> Vector3:
	var across := _upper(a + 0.02, v) - _upper(a - 0.02, v)
	var up := _upper(a, minf(1, v + 0.02)) - _upper(a, maxf(0, v - 0.02))
	return up.cross(across).normalized()

static func _patch(parent: Node3D, from: Vector2, to: Vector2, lift: float, steps: Vector2i, paint: Material, edge: Callable = Callable()) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for i in steps.x + 1:
		var row: Array = []
		for j in steps.y + 1:
			var a := lerpf(from.x, to.x, float(i) / steps.x)
			var t := float(j) / steps.y
			var v := lerpf(from.y, edge.call(a) if edge.is_valid() else to.y, t)
			# Thick in the middle, tucked in all round.
			var rim := minf(1.0, minf(minf(i, steps.x - i) / 1.0, minf(j if from.y > 0.01 else 9, steps.y - j) / 1.0))
			row.append(_upper(a, v) + _upper_out(a, v) * lerpf(-0.12, lift, rim))
		grid.append(row)
	for i in steps.x:
		for j in steps.y:
			for p in [grid[i][j], grid[i + 1][j], grid[i][j + 1], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]: tool.add_vertex(p)
	tool.index()
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = paint
	parent.add_child(node)

static func _ring_skin(parent: Node3D, rows: Array, paint: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows.size() - 1:
		var count: int = rows[r].size()
		for i in count:
			var j := (i + 1) % count
			for p in [rows[r][i], rows[r][j], rows[r + 1][i], rows[r][j], rows[r + 1][j], rows[r + 1][i]]: tool.add_vertex(p)
	tool.index()
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = paint
	parent.add_child(node)

static func sneaker(room: Node3D, at: Vector3, yaw: float, title: String, color: Color, mirror: int) -> void:
	var shoe := Node3D.new()
	shoe.name = title
	room.add_child(shoe)
	shoe.position = at
	shoe.rotation.y = yaw
	var rubber := Color("efe6d3")
	var segs := 72
	# Rubber sole with a rolled edge, a coloured foxing line and a flat inside.
	var rows: Array = []
	for layer in [Vector2(0.05, 0.93), Vector2(0.45, 1.03), Vector2(1.2, 1.055), Vector2(2.3, 1.055), Vector2(2.75, 1.03), Vector2(2.85, 0.98), Vector2(2.7, 0.93)]:
		var row: Array = []
		for i in segs:
			var p := _welt(i * TAU / segs)
			# The tip of the sole springs up a little.
			row.append(Vector3(p.x * layer.y, layer.x + pow(maxf(0, (p.x - 6) / 8), 2) * 0.9, p.z * layer.y))
		rows.append(row)
	_ring_skin(shoe, rows, TownProps.material(rubber))
	var band: Array = []
	for layer in [Vector2(1.25, 1.052), Vector2(1.4, 1.068), Vector2(1.85, 1.068), Vector2(2.0, 1.052)]:
		var row: Array = []
		for i in segs:
			var p := _welt(i * TAU / segs)
			row.append(Vector3(p.x * layer.y, layer.x + pow(maxf(0, (p.x - 6) / 8), 2) * 0.9, p.z * layer.y))
		band.append(row)
	_ring_skin(shoe, band, TownProps.material(Color("c4574a")))
	# Canvas outside, a padded lip, then the lining down to the insole.
	rows = []
	for r in 13:
		var row: Array = []
		for i in segs: row.append(_upper(i * TAU / segs, r / 12.0))
		rows.append(row)
	_ring_skin(shoe, rows, cloth(color, 3, 0.62))
	rows = []
	for ring in [[1.0, 0.0], [1.03, 0.38], [0.94, 0.62], [0.84, 0.42], [0.80, -0.4], [0.84, -3.0], [0.90, -5.6], [0.0, -5.7]]:
		var row: Array = []
		for i in segs:
			var top := _upper(i * TAU / segs, 1.0)
			row.append(Vector3(-5.0 + (top.x + 5.0) * ring[0], top.y + ring[1] if ring[1] > -2 else 8.7 + ring[1], top.z * ring[0]))
		rows.append(row)
	_ring_skin(shoe, rows, cloth(color.darkened(0.30), 3, 0.62))
	_patch(shoe, Vector2(-1.02, 0), Vector2(1.02, 0.40), 0.16, Vector2i(30, 8), TownProps.material(rubber), func(a: float) -> float: return 0.40 - 0.22 * pow(absf(a) / 1.02, 3))
	_patch(shoe, Vector2(PI - 0.42, 0), Vector2(PI + 0.42, 0.95), 0.18, Vector2i(10, 12), cloth(Color("c4574a"), 3, 0.62), func(a: float) -> float: return 0.93 - 0.25 * absf(a - PI))
	for side in [-1.0, 1.0]:
		for n in 2: _patch(shoe, Vector2(side * (1.72 + n * 0.30) - 0.07, 0.05), Vector2(side * (1.72 + n * 0.30) + 0.07, 0.80), 0.10, Vector2i(4, 14), TownProps.material(Color("f3ead6")))
	# The tongue rises out of the opening behind the laces.
	var tongue: Array = []
	for r in 9:
		var t := r / 8.0
		var middle := Vector3(4.6, 7.4, 0).bezier_interpolate(Vector3(2.4, 9.3, 0), Vector3(1.0, 10.6, 0), Vector3(-0.4, 13.0, 0), t)
		var wide := lerpf(2.2, 3.1, t) * (1.0 if r < 8 else 0.86)
		var row: Array = []
		for k in 22:
			var a := -k * TAU / 22
			var bend := cos(a) * wide
			row.append(middle + Vector3(-absf(bend) * 0.14 + sin(a) * 0.36, sin(a) * 0.22 - bend * bend * 0.045, bend))
		tongue.append(row)
	var cap: Array = []
	for k in 22: cap.append(Vector3(-0.4, 12.95, 0))
	tongue.append(cap)
	_ring_skin(shoe, tongue, cloth(color.lightened(0.14), 3, 0.62))
	# Eyelets run up both edges of the front, and one lace zigzags through them.
	var lace := TownProps.material(Color("f8f1e2"))
	var holes: Array = []
	for n in 5:
		var pair: Array = []
		for side in [-1.0, 1.0]:
			var a: float = side * lerpf(0.52, 0.86, n / 4.0)
			var v := lerpf(0.60, 0.93, n / 4.0)
			var out := _upper_out(a, v)
			var spot := _upper(a, v) + out * 0.10
			var eye := ToyModels._torus(shoe, spot, 0.20, 0.42, Color("d6dadb"))
			eye.quaternion = Quaternion(Vector3.UP, out)
			pair.append(spot + out * 0.22)
		holes.append(pair)
	for n in 5:
		for side in 2:
			var a: Vector3 = holes[n][side]
			var b: Vector3 = holes[mini(n + 1, 4)][1 - side]
			if n == 4 and side == 1: continue
			_cord(shoe, [a, a.lerp(b, 0.25) + Vector3.UP * 0.75, a.lerp(b, 0.5) + Vector3(0.1, 1.0 + side * 0.24, 0), a.lerp(b, 0.75) + Vector3.UP * 0.75, b], 0.27, Color.WHITE, lace)
	var knot: Vector3 = (holes[4][0] + holes[4][1]) * 0.5 + Vector3(0.5, 1.5, 0)
	TownProps.ball(shoe, knot, Vector3(1.0, 0.85, 1.1), Color("f8f1e2"))
	for side in [-1.0, 1.0]:
		_cord(shoe, [knot, knot + Vector3(1.0, 0.9, side * 1.6), knot + Vector3(1.7, -0.1, side * 4.0), knot + Vector3(2.4, -0.9, side * 3.4), knot + Vector3(1.2, 0.0, side * 1.2), knot], 0.25, Color.WHITE, lace)
		_cord(shoe, [knot, knot + Vector3(1.5, 0.2, side * 1.0), knot + Vector3(3.0, -1.3, side * (2.2 + mirror * 0.4)), knot + Vector3(3.8, -3.0, side * (3.9 + mirror * 0.5))], 0.23, Color.WHITE, lace)

static func basket(room: Node3D, at: Vector3) -> void:
	var bin := Node3D.new()
	bin.name = "OpenWastepaperBasket"
	room.add_child(bin)
	bin.position = at
	var sage := Color("7f988f")
	# Double-walled, so the inside is a real surface too.
	TownProps.lathe(bin, Vector3.ZERO, [Vector2(0, 0), Vector2(9.2, 0), Vector2(9.7, 0.5), Vector2(12.0, 27.2), Vector2(12.7, 27.6), Vector2(12.9, 28.3), Vector2(12.4, 28.9), Vector2(11.7, 28.6), Vector2(11.4, 27.4), Vector2(9.2, 1.2), Vector2(0, 1.2)], sage)
	for y in [3.2, 24.4]: TownProps.lathe(bin, Vector3(0, y, 0), [Vector2(9.65 + y * 0.085, -0.7), Vector2(10.15 + y * 0.085, -0.5), Vector2(10.2 + y * 0.085, 0.5), Vector2(9.75 + y * 0.085, 0.7)], Color("e2cf9f"))
	for i in 28:
		var a := i * TAU / 28
		_rod(bin, Vector3(cos(a) * 9.95, 4.0, sin(a) * 9.95), Vector3(cos(a) * 11.72, 23.6, sin(a) * 11.72), 0.24, Color("94aba2"))
	for i in 5:
		var ball := crumpled(bin, Vector3([-4.5, 3.8, 0.2, -2.0, 5.0][i], [18.5, 19.5, 23.0, 15, 15][i], [-2.5, -3.4, 3.2, 5.0, 4.0][i]), [4.7, 4.5, 4.8, 4.5, 4.5][i], [Color("f4ecda"), Color("f4ecda"), Color("cfe0e4"), Color("f1d9a8"), Color("f4ecda")][i], i)
		ball.rotation = Vector3(i, i * 2.1, i * 0.7)
	var missed := crumpled(room, at + Vector3(15.5, 3.5, 12), 3.9, Color("f4ecda"), 7)
	missed.rotation = Vector3(0.6, 1.1, 0.2)

# A sheet squashed into a ball: flat facets that meet in sharp creases.
static func crumpled(parent: Node3D, at: Vector3, radius: float, color: Color, variant: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + variant
	var folds: Array[Vector3] = []
	for i in 26: folds.append(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized())
	var globe := SphereMesh.new()
	globe.radial_segments = 22
	globe.rings = 12
	var arrays := globe.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		var way := points[index].normalized()
		# The two nearest folds decide the height: high on one, creased between.
		var near := -1.0
		var next := -1.0
		for fold in folds:
			var d := way.dot(fold)
			if d > near:
				next = near
				near = d
			elif d > next: next = d
		tool.add_vertex(way * radius * (0.84 + 0.75 * minf(near - next, 0.22) + 0.03 * sin(way.x * 9 + way.y * 7)))
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = TownProps.material(color)
	parent.add_child(node)
	node.position = at
	return node

static func pull_train(room: Node3D) -> void:
	var red := Color("c4574a")
	var blue := Color("4f86a0")
	var yellow := Color("dba943")
	var beech := Color("cf9f6b")
	for i in 3:
		var toy := Node3D.new()
		toy.name = "WoodenPullTrain" + str(i + 1)
		room.add_child(toy)
		toy.position = Vector3(-118, 0, -74 + i * 23)
		toy.rotation.y = PI * 0.5
		soft_box(toy, Vector3(0, 5.6, 0), Vector3(20, 3.4, 10.4), 1.1, wood(beech, 0.2 + i * 0.31, false, false, 0.7))
		for x in [-6, 6]:
			_rod(toy, Vector3(x, 3.2, -6.4), Vector3(x, 3.2, 6.4), 0.55, Color("d9b98d"))
			for z in [-1, 1]:
				var wheel := TownProps.lathe(toy, Vector3(x, 3.2, z * 5.5), [Vector2(0, 0), Vector2(2.9, 0), Vector2(3.2, 0.35), Vector2(3.2, 1.35), Vector2(2.9, 1.7), Vector2(2.3, 1.7), Vector2(2.2, 1.45), Vector2(1.1, 1.45), Vector2(1.0, 1.95), Vector2(0, 2.05)], [red, blue, yellow][i])
				wheel.rotation.x = z * PI * 0.5
				TownProps.ball(toy, Vector3(x, 3.2, z * 7.5), Vector3(1.2, 1.2, 0.7), Color("f1e3c4"))
		# A cord with a bead between the waggons.
		if i < 2:
			_cord(toy, [Vector3(-10, 5.0, 0), Vector3(-11.6, 4.2, 0), Vector3(-13, 5.0, 0)], 0.3, Color("efe2c8"))
			TownProps.ball(toy, Vector3(-11.6, 4.3, 0), Vector3.ONE * 1.5, red)
		if i == 0:
			var boiler := TownProps.lathe(toy, Vector3(-2.2, 11.0, 0), [Vector2(0, 0), Vector2(3.7, 0), Vector2(3.9, 0.3), Vector2(3.9, 10.6), Vector2(3.5, 11.2), Vector2(2.2, 11.6), Vector2(0, 11.8)], blue)
			boiler.rotation.z = -PI * 0.5
			boiler.material_override = wood(blue, 0.4, true, true, 0.7)
			for x in [1.6, 6.4]:
				var hoop := TownProps.lathe(toy, Vector3(x, 11.0, 0), [Vector2(3.8, 0), Vector2(4.1, 0.1), Vector2(4.1, 0.9), Vector2(3.8, 1.0)], yellow)
				hoop.rotation.z = -PI * 0.5
			soft_box(toy, Vector3(-6.0, 12.2, 0), Vector3(7.2, 10.2, 9.4), 0.9, wood(red, 0.66, true, true, 0.7))
			soft_box(toy, Vector3(-6.0, 18.0, 0), Vector3(9.4, 1.6, 11.2), 0.7, wood(yellow, 0.12, false, true, 0.7))
			for z in [-1, 1]: TownProps.ball(toy, Vector3(-6.0, 13.8, z * 4.6), Vector3(3.6, 3.6, 0.9), Color("f1e3c4"))
			TownProps.lathe(toy, Vector3(6.0, 14.2, 0), [Vector2(0, 0), Vector2(1.5, 0), Vector2(1.4, 3.4), Vector2(2.4, 5.4), Vector2(2.3, 6.0), Vector2(1.6, 6.0), Vector2(1.4, 5.0), Vector2(0, 5.0)], yellow)
			TownProps.ball(toy, Vector3(1.6, 15.2, 0), Vector3(2.4, 2.2, 2.4), red)
			# The pull string trails away over the floor.
			_cord(toy, [Vector3(10, 5.6, 0), Vector3(14, 3.0, 0.8), Vector3(19, 0.45, 3.0), Vector3(25, 0.4, 0.6), Vector3(30, 0.4, 5.0), Vector3(27, 0.4, 9.6)], 0.34, Color("efe2c8"))
			TownProps.ball(toy, Vector3(26.6, 1.3, 10.2), Vector3.ONE * 2.6, red)
		else:
			for side in [-1, 1]:
				soft_box(toy, Vector3(0, 9.0, side * 4.6), Vector3(19, 3.6, 1.1), 0.4, wood([red, blue, yellow][i], 0.3 + side * 0.2, false, true, 0.7))
				soft_box(toy, Vector3(side * 9.0, 9.0, 0), Vector3(1.1, 3.6, 8.2), 0.4, wood([red, blue, yellow][i], 0.7 + side * 0.2, false, true, 0.7))
			if i == 1:
				for spec in [[-5.0, -1.9, red], [-5.0, 2.1, yellow], [0.2, 0.0, Color("7fa06a")], [5.2, -1.6, blue], [5.4, 2.2, red]]:
					var peg := TownProps.lathe(toy, Vector3(spec[0], 7.3, spec[1]), [Vector2(0, 0), Vector2(1.6, 0), Vector2(1.7, 0.4), Vector2(1.35, 4.2), Vector2(0.9, 4.8), Vector2(0, 4.8)], spec[2])
					peg.rotation.y = spec[0]
					TownProps.ball(toy, Vector3(spec[0], 13.1, spec[1]), Vector3.ONE * 3.0, Color("e9c79c"))
			else:
				for spec in [[-4.8, 9.6, 0.0, 0.1, red], [0.6, 9.6, 0.4, -0.12, Color("7fa06a")], [5.6, 9.6, -0.2, 0.2, blue], [-1.8, 14.6, 0.2, 0.5, yellow]]:
					var block := soft_box(toy, Vector3(spec[0], spec[1] + 0.2, spec[2]), Vector3(4.8, 4.8, 4.8), 0.6, wood(spec[4], 0.2 + absf(spec[0]) * 0.1, false, true, 0.7))
					block.rotation.y = spec[3]

static func teddy(room: Node3D, at: Vector3, yaw: float) -> void:
	var bear := Node3D.new()
	bear.name = "Teddy"
	room.add_child(bear)
	bear.position = at
	bear.rotation.y = yaw
	var fur := cloth(Color("ad7c4c"), 2, 1.5)
	var pale := cloth(Color("dcbd8e"), 2, 1.3)
	var thread := Color("4b382c")
	# Stitches lie on the cloth: these give the surface of the muzzle and tummy.
	var muzzle := func(p: Vector2) -> Vector3: return Vector3(p.x, p.y, 5.65 + 2.8 * sqrt(maxf(0, 1 - pow(p.x / 3.7, 2) - pow((p.y - 19.4) / 2.8, 2))))
	var tummy := func(p: Vector2) -> Vector3: return Vector3(p.x, p.y, 2.25 + 4.2 * sqrt(maxf(0, 1 - pow(p.x / 4.7, 2) - pow((p.y - 8.8) / 6.25, 2))))
	_dressed(TownProps.ball(bear, Vector3(0, 9.2, 0), Vector3(14.0, 17.5, 11.5), Color.WHITE), fur)
	_dressed(TownProps.ball(bear, Vector3(0, 8.8, 2.2), Vector3(9.4, 12.5, 8.4), Color.WHITE), pale)
	_dressed(TownProps.ball(bear, Vector3(0, 21.6, 0.6), Vector3(14.6, 13.0, 12.4), Color.WHITE), fur)
	for side in [-1, 1]:
		_dressed(TownProps.ball(bear, Vector3(side * 5.6, 27.2, 0), Vector3(5.8, 5.8, 3.4), Color.WHITE), fur)
		_dressed(TownProps.ball(bear, Vector3(side * 5.6, 27.1, 1.0), Vector3(3.6, 3.6, 2.2), Color.WHITE), pale)
		var arm := _dressed(TownProps.ball(bear, Vector3(side * 7.8, 11.8, 2.0), Vector3(5.0, 11.6, 5.4), Color.WHITE), fur)
		arm.rotation = Vector3(-0.45, 0, side * 0.42)
		var leg := _dressed(TownProps.ball(bear, Vector3(side * 5.6, 3.3, 6.0), Vector3(6.2, 6.4, 13.0), Color.WHITE), fur)
		leg.rotation.y = side * 0.26
		var pad := _dressed(TownProps.ball(bear, Vector3(side * 7.15, 3.4, 11.5), Vector3(4.6, 5.0, 2.0), Color.WHITE), pale)
		pad.rotation.y = side * 0.26
		TownProps.ball(bear, Vector3(side * 2.9, 22.9, 6.25), Vector3(1.5, 1.7, 1.0), Color("2b2624"))
		TownProps.ball(bear, Vector3(side * 2.9 + 0.32, 23.3, 6.72), Vector3.ONE * 0.38, Color("ffffff"))
		_cord(bear, [Vector2(0, 18.5), Vector2(side * 0.7, 18.0), Vector2(side * 1.5, 18.0), Vector2(side * 2.1, 18.6)].map(muzzle), 0.16, thread)
	_dressed(TownProps.ball(bear, Vector3(0, 19.4, 5.6), Vector3(7.4, 5.6, 5.6), Color.WHITE), pale)
	TownProps.ball(bear, Vector3(0, 20.6, 8.25), Vector3(2.7, 1.9, 1.3), thread)
	_cord(bear, [Vector2(0, 20.0), Vector2(0, 19.2), Vector2(0, 18.5)].map(muzzle), 0.16, thread)
	# Mended tummy, and a ribbon tied under the chin.
	_cord(bear, [Vector2(0, 5.0), Vector2(0, 8.0), Vector2(0, 11.4)].map(tummy), 0.11, thread)
	for i in 5: _cord(bear, [Vector2(-0.8, 5.6 + i * 1.3), Vector2(0, 5.7 + i * 1.3), Vector2(0.8, 5.6 + i * 1.3)].map(tummy), 0.14, thread)
	var red := Color("c4574a")
	var collar := ToyModels._torus(bear, Vector3(0, 15.9, 0.6), 3.9, 5.1, red)
	collar.scale = Vector3(1, 1.2, 0.86)
	for side in [-1, 1]:
		var bow := TownProps.ball(bear, Vector3(side * 2.4, 15.4, 5.8), Vector3(4.2, 2.8, 1.5), red)
		bow.rotation = Vector3(0, side * 0.3, side * 0.28)
		var tail := TownProps.ball(bear, Vector3(side * 1.3, 13.2, 6.0), Vector3(1.5, 4.2, 0.6), red)
		tail.rotation.z = side * 0.30
	TownProps.ball(bear, Vector3(0, 15.4, 6.3), Vector3(1.8, 1.8, 1.4), red)

# Drawing things, left where someone was lying on the floor.
static func crayons(room: Node3D, at: Vector3) -> void:
	var sheet := soft_box(room, at + Vector3(0, 0.12, 0), Vector3(25, 0.16, 18), 0.05, TownProps.material(Color("f7f1e4")))
	sheet.rotation.y = 0.32
	var turn := Basis(Vector3.UP, 0.32)
	# The drawing: a house, a sun and some grass, in thick crayon lines.
	for spec in [[[Vector2(-7, 5), Vector2(-7, -1), Vector2(-1, -1), Vector2(-1, 5), Vector2(-7, 5)], Color("4f86a0")], [[Vector2(-8, -0.6), Vector2(-4, -5), Vector2(0, -0.6)], red_crayon()], [[Vector2(-10, 5.6), Vector2(-3, 5.3), Vector2(4, 5.8), Vector2(10, 5.4)], Color("7fa06a")], [[Vector2(6, -2.5), Vector2(8.2, -4), Vector2(6.4, -6), Vector2(4.4, -4.4), Vector2(6, -2.5)], Color("e3b04c")]]:
		var line: Array = []
		for p: Vector2 in spec[0]:
			line.append(at + turn * Vector3(p.x, 0.22, p.y))
			if spec[0].size() < 6 and p != spec[0][-1]: line.append(at + turn * Vector3(p.lerp(spec[0][spec[0].find(p) + 1], 0.5).x, 0.22, p.lerp(spec[0][spec[0].find(p) + 1], 0.5).y))
		_cord(room, line, 0.32, spec[1])
	for i in 4:
		var color: Color = [red_crayon(), Color("4f86a0"), Color("e3b04c"), Color("7fa06a")][i]
		var stick := Node3D.new()
		room.add_child(stick)
		stick.position = at + Vector3([17, 19.5, -17, -3][i], 1.05, [-3, 5, 7, 17][i])
		stick.rotation = Vector3(0, [0.5, 2.2, 1.2, 2.9][i], PI * 0.5)
		TownProps.lathe(stick, Vector3(0, -5, 0), [Vector2(0, 0), Vector2(1.0, 0), Vector2(1.0, 8.4), Vector2(0.85, 8.6), Vector2(0.35, 10.3), Vector2(0, 10.4)], color)
		TownProps.lathe(stick, Vector3(0, -3.6, 0), [Vector2(0.98, 0), Vector2(1.06, 0.05), Vector2(1.06, 5.6), Vector2(0.98, 5.65)], color.lightened(0.45))

static func red_crayon() -> Color:
	return Color("c4574a")
