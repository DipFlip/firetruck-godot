class_name RoomProps
extends RefCounted

# The furniture and forgotten toys around the mat. tools/build_playroom.py sculpts
# and arranges them; here each surface gets its material by name.
const SURFACES := ["weave", "knit", "plush", "canvas", "throw", "cushion", "stripes", "wood", "painted", "satin", "gloss", "glow", "paper", "wicker", "drawing"]
static var soft_boxes: Dictionary = {}
static var paints: Dictionary = {}

static func furnish(room: Node3D) -> void:
	var delivery: Node3D = preload("res://assets/models/playroom_set.glb").instantiate()
	for item: Node in delivery.get_children():
		if not item is MeshInstance3D: continue
		item.owner = null
		delivery.remove_child(item)
		room.add_child(item)
		for i in item.mesh.get_surface_count():
			item.set_surface_override_material(i, _paint(item.mesh.surface_get_material(i).resource_name))
		if item.name == "FloorShade": item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	delivery.free()

static func _paint(surface: String) -> ShaderMaterial:
	if not paints.has(surface):
		var paint := ShaderMaterial.new()
		if surface == "contact": paint.shader = preload("res://shaders/room_contact.gdshader")
		elif surface == "basketball": paint.shader = preload("res://shaders/basketball.gdshader")
		else:
			paint.shader = preload("res://shaders/room_set.gdshader")
			paint.set_shader_parameter("kind", SURFACES.find(surface))
			if surface == "drawing": paint.set_shader_parameter("page", preload("res://assets/textures/kid_drawing.png"))
		paints[surface] = paint
	return paints[surface]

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

static func skirting(room: Node3D) -> void:
	for turn in 2:
		var side := Node3D.new()
		side.rotation.y = PI * 0.5 * turn
		room.add_child(side)
		var cream := Color("e9dcc2")
		soft_box(side, Vector3(0, 3.2, -136.3), Vector3(600, 6.4, 3.0), 0.5, TownProps.material(cream))
		soft_box(side, Vector3(0, 6.9, -136.8), Vector3(600, 1.3, 2.2), 0.6, TownProps.material(cream))
		soft_box(side, Vector3(0, 0.55, -134.5), Vector3(600, 1.1, 1.3), 0.5, TownProps.material(Color("dccaa8")))
