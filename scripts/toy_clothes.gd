class_name ToyClothes
extends RefCounted

# Printed clothing. Buttons, seams, pockets, belts and lapels are flat ink on the
# coat, in the same way ToyFace prints a face. One small mesh covers a person.
# Drawing coordinates are metres around the coat from its front, and height.
const INK := Color("33291f")
const CREAM := Color("f1e4c6")
const BRASS := Color("e3b657")
static var prints: Dictionary = {}
static var turns := PackedFloat32Array()
# Coats differ mostly in colour, so worked-out points are shared between them.
static var spots: Dictionary = {}
const TAILORED := ["maya", "leo", "sami", "june", "oliver", "rowan", "kit", "bram", "torsten", "quinn"]

# A point just off the molded coat; the angle runs from the front (-Z).
static func on_coat(angle: float, y: float, lift: float) -> Vector3:
	var grow := lerpf(1.04, 0.94, clampf((y - 0.63) / 0.755, 0.0, 1.0))
	var inset := 0.0
	if y > 1.385: inset = 0.145 * (1.0 - sqrt(maxf(0.0, 1.0 - pow((y - 1.385) / 0.145, 2))))
	elif y < 0.63: inset = 0.10 * (1.0 - sqrt(maxf(0.0, 1.0 - pow((0.63 - y) / 0.10, 2))))
	return Vector3(sin(angle) * (0.45 * grow + lift - inset), y, -cos(angle) * (0.30 * grow + lift - inset))

static func normal_at(angle: float, y: float) -> Vector3:
	var across := on_coat(angle + 0.01, y, 0.0) - on_coat(angle - 0.01, y, 0.0)
	var up := on_coat(angle, minf(1.52, y + 0.005), 0.0) - on_coat(angle, y - 0.005, 0.0)
	return up.cross(across).normalized()

# Distance walked around the oval coat, turned back into an angle.
static func angle_at(walk: float) -> float:
	if turns.is_empty():
		var total := 0.0
		turns.append(0.0)
		for i in 180:
			total += (on_coat((i + 1) * PI / 180, 1.0, 0.0) - on_coat(i * PI / 180, 1.0, 0.0)).length()
			turns.append(total)
	var far := absf(walk)
	var i := clampi(turns.bsearch(far) - 1, 0, 179)
	return signf(walk) * (i + clampf((far - turns[i]) / (turns[i + 1] - turns[i]), 0.0, 1.0)) * PI / 180

static func half_way_round() -> float:
	angle_at(0.0)
	return turns[180]

class Cloth extends ToyFace.Sheet:
	# Raised cloth, such as an apron, carries its own prints further out.
	var base := 0.0

	func triangle(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color, lift: float) -> void:
		if (b - a).cross(c - a) < 0:
			var p := b; b = c; c = p
			var q := cb; cb = cc; cc = q
		for corner in [[a, ca], [b, cb], [c, cc]]:
			var key := Vector3(corner[0].x, corner[0].y, lift + base)
			var spot: PackedVector3Array = ToyClothes.spots.get(key, PackedVector3Array())
			if spot.is_empty():
				var angle := ToyClothes.angle_at(key.x)
				spot = PackedVector3Array([ToyClothes.on_coat(angle, key.y, key.z), ToyClothes.normal_at(angle, key.y)])
				ToyClothes.spots[key] = spot
			points.append(spot[0])
			normals.append(spot[1])
			colours.append(corner[1])

	func band(left: float, right: float, low: float, high: float, colour: Color, layer: int = 0) -> void:
		var lift := ToyFace.LIFT + layer * ToyFace.LAYER
		var steps := maxi(1, ceili((right - left) / 0.05))
		for i in steps:
			var a := lerpf(left, right, float(i) / steps)
			var b := lerpf(left, right, float(i + 1) / steps)
			triangle(Vector2(a, low), Vector2(b, low), Vector2(a, high), colour, colour, colour, lift)
			triangle(Vector2(b, low), Vector2(b, high), Vector2(a, high), colour, colour, colour, lift)

	# An even pen line through the given points, following the cloth.
	func line(path: PackedVector2Array, width: float, colour: Color, layer: int = 0) -> void:
		var lift := ToyFace.LIFT + layer * ToyFace.LAYER
		for n in path.size() - 1:
			var step := path[n + 1] - path[n]
			var side := step.normalized().orthogonal() * width * 0.5
			var pieces := maxi(1, ceili(step.length() / 0.05))
			for i in pieces:
				var a := path[n] + step * i / pieces
				var b := path[n] + step * (i + 1) / pieces
				triangle(a + side, b + side, a - side, colour, colour, colour, lift)
				triangle(a - side, b + side, b - side, colour, colour, colour, lift)
			# Round pen tip, so corners and ends stay soft.
			for tip in [path[n], path[n + 1]]:
				for i in 8:
					triangle(tip, tip + Vector2.from_angle(i * TAU / 8) * width * 0.5, tip + Vector2.from_angle((i + 1) * TAU / 8) * width * 0.5, colour, colour, colour, lift)

	func stitches(from: Vector2, to: Vector2, colour: Color, layer: int = 0) -> void:
		var count := maxi(2, roundi(from.distance_to(to) / 0.034))
		for i in count:
			line(PackedVector2Array([from.lerp(to, (i + 0.22) / count), from.lerp(to, (i + 0.78) / count)]), 0.007, colour, layer)

	func button(at: Vector2, colour: Color, size: float = 0.036) -> void:
		oval(at + Vector2(0.004, -0.005), Vector2.ONE * size * 1.14, colour.darkened(0.55), Color.TRANSPARENT, 1)
		oval(at, Vector2.ONE * size, colour.lightened(0.25), colour, 2)
		for hole in [Vector2(-0.3, 0), Vector2(0.3, 0)]: oval(at + hole * size, Vector2.ONE * size * 0.16, colour.darkened(0.62), Color.TRANSPARENT, 3)

	func slab(centre: Vector2, half: Vector2, corner: float) -> PackedVector2Array:
		var ring := PackedVector2Array()
		for q in 4:
			var way: Vector2 = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)][q]
			var pivot := centre + Vector2(half.x - corner, half.y - corner) * way
			for i in 5: ring.append(pivot + Vector2.from_angle((q + i / 4.0) * PI * 0.5) * corner)
		return ring

	func pocket(centre: Vector2, half: Vector2, fill: Color, seam: Color, flap: bool = true, layer: int = 0) -> void:
		var ring := slab(centre, half, minf(half.x, half.y) * 0.35)
		blob(centre, ring, fill, fill, layer)
		ring.append(ring[0])
		line(ring, 0.010, seam, layer + 1)
		if flap:
			var y := centre.y + half.y * 0.38
			line(PackedVector2Array([Vector2(centre.x - half.x, y), Vector2(centre.x, y - half.y * 0.16), Vector2(centre.x + half.x, y)]), 0.010, seam, layer + 1)

	func belt(y: float, half: float, colour: Color, buckle: Color = Color.TRANSPARENT) -> void:
		var round_trip := ToyClothes.half_way_round()
		band(-round_trip, round_trip, y - half, y + half, colour, 3)
		if buckle.a <= 0.0: return
		blob(Vector2(0, y), slab(Vector2(0, y), Vector2(0.075, half * 1.45), 0.018), buckle.lightened(0.2), buckle, 4)
		blob(Vector2(0, y), slab(Vector2(0, y), Vector2(0.048, half * 0.82), 0.010), colour, colour, 5)
		line(PackedVector2Array([Vector2(-0.052, y), Vector2(0.030, y)]), 0.013, buckle, 6)

static func _draw(style: String, shirt: Color) -> Mesh:
	if style not in TAILORED: style = "plain"
	var key := style + shirt.to_html()
	if prints.has(key): return prints[key]
	var ink := Cloth.new()
	var seam := shirt.darkened(0.34)
	var round_trip := half_way_round()
	# Every coat has an opening and a stitched hem.
	ink.line(PackedVector2Array([Vector2(0, 0.575), Vector2(0, 1.42)]), 0.013, seam)
	ink.band(-round_trip, round_trip, 0.626, 0.635, seam)
	var buttons := Color("eedcb4")
	var slits := true
	match style:
		"maya":
			slits = false
			for side in [-1, 1]: ink.pocket(Vector2(side * 0.225, 0.775), Vector2(0.092, 0.078), shirt.darkened(0.10), seam)
		"leo", "sami":
			# The apron covers everything below the collar.
			slits = false
		"june":
			# A string of pearls resting on the cardigan.
			for i in 9:
				var x := (i - 4) * 0.056
				ink.oval(Vector2(x + 0.003, 1.383 + x * x * 1.1 - 0.004), Vector2.ONE * 0.029, seam, Color.TRANSPARENT, 1)
				ink.oval(Vector2(x, 1.383 + x * x * 1.1), Vector2.ONE * 0.026, Color("fffdf6"), Color("e6dcc8"), 2)
		"oliver":
			for side in [-1, 1]:
				var flap := PackedVector2Array([Vector2(side * 0.012, 1.425), Vector2(side * 0.030, 1.385), Vector2(side * 0.125, 1.300), Vector2(side * 0.215, 1.385), Vector2(side * 0.225, 1.440)])
				ink.blob(Vector2(side * 0.120, 1.385), flap, Color("f7efdc"), Color("f7efdc"), 1)
				ink.line(flap, 0.009, shirt.darkened(0.45), 2)
			ink.pocket(Vector2(0.185, 1.13), Vector2(0.070, 0.070), shirt.darkened(0.08), seam, false)
		"rowan":
			# Railway tunic: a double row of brass buttons and a watch chain.
			buttons = Color.TRANSPARENT
			slits = false
			for y in [0.85, 1.03, 1.21]:
				for side in [-1, 1]: ink.button(Vector2(side * 0.085, y), BRASS, 0.030)
			ink.pocket(Vector2(0.235, 0.98), Vector2(0.068, 0.062), shirt.darkened(0.10), seam)
			var chain := PackedVector2Array()
			for i in 9: chain.append(Vector2(lerpf(0.085, 0.235, i / 8.0), 1.03 - 0.045 * sin(i * PI / 8.0)))
			ink.line(chain, 0.011, BRASS, 4)
		"kit": ink.belt(0.745, 0.036, Color("4b3d33"), Color("dfe5e3"))
		"bram": ink.belt(0.745, 0.040, Color("4b3427"), BRASS)
		"torsten":
			slits = false
			ink.belt(0.690, 0.045, Color("f3ead6"))
		"quinn":
			# Racing overalls: one pale chest stripe and a zip instead of buttons.
			buttons = Color.TRANSPARENT
			ink.band(-round_trip, round_trip, 1.105, 1.185, CREAM, 1)
			ink.line(PackedVector2Array([Vector2(0, 0.60), Vector2(0, 1.40)]), 0.012, Color("56626a"), 2)
			ink.line(PackedVector2Array([Vector2(0, 1.335), Vector2(0, 1.290)]), 0.024, Color("cfd6d6"), 3)
	if slits:
		for side in [-1, 1]: ink.line(PackedVector2Array([Vector2(side * 0.185, 0.905), Vector2(side * 0.275, 0.825)]), 0.016, seam)
	if buttons.a > 0.0:
		for y in [0.85, 1.08, 1.31]: ink.button(Vector2(0, y), buttons)
	prints[key] = ink.finish()
	return prints[key]

static func print_on(person: Node3D, shirt: Color, style: String = "plain") -> void:
	# Townspeople saved with solid buttons lose them here.
	for child in person.get_children():
		if child is MeshInstance3D and absf(child.position.x) < 0.01 and child.position.z < -0.27 and child.position.z > -0.34 and child.position.y > 0.8 and child.position.y < 1.35:
			person.remove_child(child)
			child.queue_free()
	ToyFace.place(person, "ClothesPrint", _draw(style, shirt))

# One wide pocket with stitched edges, printed on the front of an apron.
static func apron_pocket(outfit: Node3D, color: Color, base: float) -> void:
	var key := "apron_" + color.to_html()
	if not prints.has(key):
		var ink := Cloth.new()
		ink.base = base
		var seam := color.darkened(0.38)
		ink.pocket(Vector2(0, 0.815), Vector2(0.185, 0.100), color.lightened(0.10), seam, false)
		ink.line(PackedVector2Array([Vector2(0, 0.720), Vector2(0, 0.910)]), 0.009, seam, 2)
		ink.stitches(Vector2(-0.168, 0.893), Vector2(-0.014, 0.893), CREAM, 2)
		ink.stitches(Vector2(0.014, 0.893), Vector2(0.168, 0.893), CREAM, 2)
		ink.stitches(Vector2(-0.180, 1.345), Vector2(0.180, 1.345), CREAM, 1)
		prints[key] = ink.finish()
	ToyFace.place(outfit, "ApronPrint", prints[key])
