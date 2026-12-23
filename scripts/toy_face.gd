class_name ToyFace
extends RefCounted

# Printed toy faces. Every eye, brow, smile and blush is flat ink laid on the
# curve of the head, like the pad printing on a plastic play figure. Each piece
# is one small vertex-coloured mesh, so a whole face needs only three draws.
const HEAD := Vector3(0.505, 0.535, 0.440)
const HEAD_AT := Vector3(0, 1.94, 0)
const EYES_AT := Vector3(0, 1.96, -0.413)
const EYE_X := 0.182
const INK := Color("2a1f1e")
# Ink layers sit just proud of the plastic and of each other.
const LIFT := 0.009
const LAYER := 0.0022

const LOOKS := {
	"maya": {"iris": "8a5a34", "lash": true, "freckles": true, "lips": true},
	"leo": {"iris": "6a4327", "brow": 1.35, "mouth": -0.165},
	"june": {"iris": "5d7f92", "lash": true, "lips": true, "brow": 0.8},
	"oliver": {"iris": "4f86a8"},
	"rowan": {"iris": "5b7c5e", "mouth": -0.235, "smile": 0.075},
	"quinn": {"iris": "4e8a86", "freckles": true},
	"piper": {"iris": "4f86a8", "lash": true, "lips": true},
	"nora": {"iris": "5d8a5e", "lash": true, "lips": true},
	"elsa": {"iris": "4f8fb8", "lash": true, "lips": true},
	"astrid": {"iris": "7a4a2c", "lash": true, "lips": true},
	"bram": {"iris": "5d7f92", "brow": 1.5, "mouth": -0.245, "smile": 0.07},
	"torsten": {"iris": "4f86a8", "brow": 1.2, "mouth": -0.245, "smile": 0.07},
}

static var prints: Dictionary = {}
static var ink_material: StandardMaterial3D

static func look_for(style: String) -> Dictionary:
	return LOOKS.get(style, {})

static func material() -> StandardMaterial3D:
	if ink_material == null:
		# The same satin finish as the skin around it; only the colour is printed.
		ink_material = TownProps.material(Color("d9a17b")).duplicate() as StandardMaterial3D
		ink_material.albedo_color = Color.WHITE
		ink_material.vertex_color_use_as_albedo = true
		ink_material.vertex_color_is_srgb = true
		ink_material.metallic_specular *= 0.9
		ink_material.clearcoat *= 0.9
		ink_material.set_meta("toy_finish", true)
		ink_material.set_meta("softened_toy_shine", true)
	return ink_material

# Lay a flat drawing coordinate on the front of the head.
static func on_head(p: Vector2, lift: float = 0.0) -> Vector3:
	var inside := 1.0 - pow(p.x / HEAD.x, 2) - pow(p.y / HEAD.y, 2)
	var at := Vector3(p.x, p.y, -HEAD.z * sqrt(maxf(0.0, inside)))
	return at + normal_at(at) * lift

static func normal_at(at: Vector3) -> Vector3:
	return (at / (HEAD * HEAD)).normalized()

class Sheet:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var origin := Vector3.ZERO

	func triangle(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color, lift: float) -> void:
		# Godot's front faces wind clockwise as seen from outside the head.
		if (b - a).cross(c - a) < 0:
			var p := b; b = c; c = p
			var q := cb; cb = cc; cc = q
		for corner in [[a, ca], [b, cb], [c, cc]]:
			var at := ToyFace.on_head(corner[0], lift)
			points.append(at - origin)
			normals.append(ToyFace.normal_at(at))
			colours.append(corner[1])

	# A filled outline, with a middle ring so it follows the curved plastic.
	func blob(centre: Vector2, outline: PackedVector2Array, inner: Color, outer: Color, layer: int = 0) -> void:
		var lift := ToyFace.LIFT + layer * ToyFace.LAYER
		var middle := inner.lerp(outer, 0.5)
		for i in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			var am := centre.lerp(a, 0.55)
			var bm := centre.lerp(b, 0.55)
			triangle(centre, am, bm, inner, middle, middle, lift)
			triangle(am, a, b, middle, outer, outer, lift)
			triangle(am, b, bm, middle, outer, middle, lift)

	func oval(centre: Vector2, radii: Vector2, inner: Color, outer: Color = Color.TRANSPARENT, layer: int = 0, tilt: float = 0.0) -> void:
		var ring := PackedVector2Array()
		for i in 28: ring.append(centre + (Vector2(cos(i * TAU / 28), sin(i * TAU / 28)) * radii).rotated(tilt))
		blob(centre, ring, inner, outer if outer.a > 0 else inner, layer)

	# A pen stroke that swells in the middle and tapers to rounded ends.
	func stroke(from: Vector2, bend: Vector2, to: Vector2, width: float, colour: Color, layer: int = 0, taper: float = 0.5) -> void:
		var lift := ToyFace.LIFT + layer * ToyFace.LAYER
		var steps := 16
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in steps + 1:
			var t := float(i) / steps
			var at := from.lerp(bend, t).lerp(bend.lerp(to, t), t)
			var along := (bend - from).lerp(to - bend, t).normalized()
			var half := width * 0.5 * pow(maxf(0.0, 1.0 - pow(absf(t * 2.0 - 1.0), 2.6)), taper)
			left.append(at + along.orthogonal() * half)
			right.append(at - along.orthogonal() * half)
		for i in steps:
			triangle(left[i], left[i + 1], right[i], colour, colour, colour, lift)
			triangle(right[i], left[i + 1], right[i + 1], colour, colour, colour, lift)

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

static func place(parent: Node3D, label: String, mesh: Mesh) -> MeshInstance3D:
	var node: MeshInstance3D = parent.get_node_or_null(label)
	if node == null:
		node = MeshInstance3D.new()
		node.name = label
		node.material_override = material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("blend_accessory", true)
		parent.add_child(node)
	node.mesh = mesh
	return node

static func _eyes(look: Dictionary) -> Mesh:
	var iris := Color(str(look.get("iris", "5a3b28")))
	var lash: bool = look.get("lash", false)
	var key := "eyes_%s_%s" % [iris.to_html(), lash]
	if prints.has(key): return prints[key]
	var ink := Sheet.new()
	ink.origin = EYES_AT - HEAD_AT
	for side in [-1.0, 1.0]:
		var at := Vector2(side * EYE_X, 0.02)
		ink.oval(at, Vector2(0.060, 0.090), INK)
		# The coloured part brightens toward its lower edge.
		ink.oval(at + Vector2(0, -0.016), Vector2(0.044, 0.062), iris.darkened(0.45), iris.darkened(0.08), 1)
		ink.oval(at + Vector2(0, -0.004), Vector2(0.027, 0.043), INK, Color.TRANSPARENT, 2)
		ink.oval(at + Vector2(-0.018, 0.036), Vector2(0.019, 0.023), Color("fffaf0"), Color.TRANSPARENT, 3)
		ink.oval(at + Vector2(0.019, -0.040), Vector2(0.009, 0.011), Color("fffaf0"), Color.TRANSPARENT, 3)
		if lash:
			for n in 2:
				var root := at + Vector2(side * (0.046 - n * 0.014), 0.050 + n * 0.022)
				var tip := root + Vector2(side * (0.050 - n * 0.013), 0.030 + n * 0.013)
				ink.stroke(root - (tip - root) * 0.3, root.lerp(tip, 0.6) + Vector2(side * 0.006, -0.008), tip, 0.019, INK, 0, 0.8)
	prints[key] = ink.finish()
	return prints[key]

static func _brows(look: Dictionary, hair: Color) -> Mesh:
	var weight: float = look.get("brow", 1.0)
	var key := "brows_%s_%s" % [hair.to_html(), weight]
	if prints.has(key): return prints[key]
	var ink := Sheet.new()
	for side in [-1.0, 1.0]:
		ink.stroke(Vector2(side * 0.105, 0.160), Vector2(side * 0.185, 0.215), Vector2(side * 0.265, 0.150), 0.034 * weight, hair.darkened(0.18), 0, 0.6)
	prints[key] = ink.finish()
	return prints[key]

static func _mouth(look: Dictionary, skin: Color, mood: String) -> Mesh:
	var freckles: bool = look.get("freckles", false)
	var lips: bool = look.get("lips", false)
	var y: float = look.get("mouth", -0.165)
	var wide: float = look.get("smile", 0.105)
	var key := "mouth_%s_%s_%s_%s_%s_%s" % [skin.to_html(), freckles, lips, y, wide, mood]
	if prints.has(key): return prints[key]
	var ink := Sheet.new()
	# Blush fades into the exact skin colour, so it reads as a soft airbrush.
	var blush := skin.lerp(Color("e8604f"), 0.38)
	for side in [-1.0, 1.0]:
		ink.oval(Vector2(side * 0.290, -0.105), Vector2(0.082, 0.062), blush, skin, 0, -side * 0.15)
		if freckles:
			for dot in [Vector2(-0.030, 0.012), Vector2(0.006, 0.026), Vector2(0.034, 0.004), Vector2(-0.006, -0.010)]:
				ink.oval(Vector2(side * 0.262, -0.082) + dot * Vector2(side, 1), Vector2(0.0075, 0.0075), skin.lerp(Color("7c3a20"), 0.55), Color.TRANSPARENT, 1)
	var dark := skin.lerp(Color("5a1518"), 0.78)
	if lips: dark = skin.lerp(Color("a52b32"), 0.80)
	match mood:
		"smile":
			ink.stroke(Vector2(-wide, y + 0.022), Vector2(0, y - 0.066), Vector2(wide, y + 0.022), 0.034 if lips else 0.027, dark, 1, 0.45)
		"happy":
			var grin := PackedVector2Array()
			for i in 15: grin.append(Vector2(cos(PI + i * PI / 14) * 0.115, y + 0.020 + sin(PI + i * PI / 14) * 0.105))
			ink.blob(Vector2(0, y - 0.025), grin, Color("6a1f26"), Color("6a1f26"), 1)
			ink.oval(Vector2(0, y - 0.058), Vector2(0.056, 0.024), Color("e4817a"), Color.TRANSPARENT, 2)
			ink.stroke(Vector2(-0.098, y + 0.008), Vector2(0, y + 0.004), Vector2(0.098, y + 0.008), 0.030, Color("fff8ec"), 2, 0.4)
		"startled":
			ink.oval(Vector2(0, y - 0.030), Vector2(0.056, 0.070), Color("6a1f26"), Color.TRANSPARENT, 1)
			ink.oval(Vector2(0, y - 0.066), Vector2(0.034, 0.022), Color("e4817a"), Color.TRANSPARENT, 2)
	prints[key] = ink.finish()
	return prints[key]

# Print eyes and a smile on a new person, or on one saved with solid features.
static func print_on(person: Node3D, skin: Color) -> void:
	var eyes: Node3D = person.get_node_or_null("Eyes")
	if eyes == null:
		eyes = Node3D.new()
		eyes.name = "Eyes"
		person.add_child(eyes)
	else:
		for child in eyes.get_children():
			eyes.remove_child(child)
			child.queue_free()
		for child in person.get_children():
			if child is MeshInstance3D and (child.position.distance_to(Vector3(0, 1.84, -0.455)) < 0.03 or child.position.distance_to(Vector3(0, 1.68, -0.41)) < 0.03):
				person.remove_child(child)
				child.queue_free()
	eyes.position = EYES_AT
	eyes.set_meta("blend_accessory", true)
	place(eyes, "PrintedEyes", _eyes({}))
	var face := Node3D.new()
	face.name = "FacePrint"
	face.set_meta("blend_accessory", true)
	person.add_child(face)
	face.position = HEAD_AT
	place(face, "Smile", _mouth({}, skin, "smile"))

# Give a dressed person their own eyes, brows, smile and reaction mouth.
static func personalise(person: Node3D, details: Node3D, style: String, skin: Color, hair: Color) -> void:
	var look := look_for(style)
	if look.is_empty() and int(absf(person.position.x * 3 + person.position.z * 17)) % 2 == 0: look = {"lash": true, "lips": true}
	var eyes: Node3D = person.find_child("Eyes", true, false)
	if eyes: place(eyes, "PrintedEyes", _eyes(look))
	var face: Node3D = person.find_child("FacePrint", true, false)
	if face: place(face, "Smile", _mouth(look, skin, "smile"))
	place(details, "Eyebrows", _brows(look, hair))
	var open := place(details, "MouthOpen", _mouth(look, skin, "startled"))
	open.set_meta("startled", open.mesh)
	open.set_meta("happy", _mouth(look, skin, "happy"))
	open.hide()

static func react(person: Node3D, active: bool, happy: bool) -> void:
	var smile: Node3D = person.find_child("Smile", true, false)
	var open: MeshInstance3D = person.find_child("MouthOpen", true, false)
	if open:
		open.visible = active
		open.mesh = open.get_meta("happy" if happy else "startled")
		if smile: smile.visible = not active
	var brows: Node3D = person.find_child("Eyebrows", true, false)
	# Slide up over the curve of the forehead instead of lifting off it.
	if brows: brows.rotation.x = (0.09 if happy else 0.13) if active else 0.0

# Molded beards and moustaches share the head's curve. Their edges dip under
# the skin, so they meet the face without a ledge.
static func beard(head: Node3D, colour: Color, length: float = 0.0) -> MeshInstance3D:
	var key := "beard_%s" % length
	if not prints.has(key):
		var rows := 14
		var columns := 56
		var grid: Array = []
		for r in rows + 1:
			var row: Array = []
			var v := float(r) / rows
			for c in columns + 1:
				var u := lerpf(-1.0, 1.0, float(c) / columns)
				var side := absf(u)
				var angle := u * 1.42
				# Sideburns climb to the ears; the middle leaves the smile clear.
				var top := lerpf(-0.50, 0.16, smoothstep(0.30, 0.92, side))
				var alpha := lerpf(top, -1.30, v)
				var edge := minf(minf(v * 5.0, (1.0 - side) * 7.0), (1.0 - v) * 3.0)
				var puff := lerpf(-0.03, 0.115 + length * 0.4 * (1.0 - side), sqrt(clampf(edge, 0.0, 1.0)))
				puff += 0.020 * (absf(sin(u * 15.0 + v * 1.5)) - 0.6) * clampf(edge, 0.0, 1.0)
				var at := Vector3(HEAD.x * cos(alpha) * sin(angle), HEAD.y * sin(alpha), -HEAD.z * cos(alpha) * cos(angle)) * (1.0 + puff)
				at.y -= length * smoothstep(0.2, 0.8, v) * (1.0 - side * side)
				row.append(at)
			grid.append(row)
		prints[key] = patch(grid)
	return _molding(head, prints[key], colour)

static func moustache(head: Node3D, colour: Color, wide: float = 0.21, thick: float = 0.042, lift: float = 0.070) -> MeshInstance3D:
	var key := "moustache_%s_%s_%s" % [wide, thick, lift]
	if not prints.has(key):
		var rows := 8
		var columns := 40
		var grid: Array = []
		for r in rows + 1:
			var row: Array = []
			var v := lerpf(1.0, -1.0, float(r) / rows)
			for c in columns + 1:
				var u := lerpf(-1.0, 1.0, float(c) / columns)
				var side := absf(u)
				# Two swept wings, pinched beneath the nose and turned up at the tips.
				var half := thick * (0.72 + 0.55 * sin(minf(1.0, side * 1.7) * PI * 0.5)) * pow(maxf(0.0, 1.0 - pow(side, 2.2)), 0.6)
				var middle := -0.150 - 0.050 * sin(minf(1.0, side * 1.25) * PI * 0.5) + 0.045 * smoothstep(0.65, 1.0, side)
				var dome := sqrt(maxf(0.0, 1.0 - v * v)) * pow(maxf(0.0, 1.0 - side * side), 0.35)
				row.append(on_head(Vector2(u * wide, middle + v * half), lerpf(-0.012, lift, dome) - 0.016 * exp(-side * side * 90.0)))
			grid.append(row)
		prints[key] = patch(grid)
	return _molding(head, prints[key], colour)

static func _molding(head: Node3D, mesh: Mesh, colour: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = TownProps.material(colour)
	head.add_child(node)
	return node

# Rows run downward and columns from -X to +X, both seen from inside the head.
static func patch(grid: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in grid.size() - 1:
		for c in grid[r].size() - 1:
			var a: Vector3 = grid[r][c]
			var b: Vector3 = grid[r][c + 1]
			var d: Vector3 = grid[r + 1][c]
			var e: Vector3 = grid[r + 1][c + 1]
			for point in [a, d, b, b, d, e]: st.add_vertex(point)
	st.index()
	st.generate_normals()
	return st.commit()
