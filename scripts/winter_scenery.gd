class_name WinterScenery
extends RefCounted

# Everything that makes Frostpine Hollow look snowed in and lived in: ploughed
# roads and their banks, laden roofs, pines, the kiosk, the market, the pond.
# None of it takes part in a mission; ToyWinterVillage owns those.

# Middle and half size of every road, in the village's own space.
const ROADS: Array[Vector4] = [
	Vector4(-12, 0, 68, 4.4), Vector4(8, 0, 4.2, 38), Vector4(-42, 0, 4.0, 36),
	Vector4(38, 0, 4.0, 34), Vector4(-2, -34, 44, 3.8), Vector4(-2, 34, 44, 3.8)]
# Trodden paths from the doors to the road: points, then half the width.
const PATHS: Array = [
	[[Vector2(48, -40.2), Vector2(48, -35.4), Vector2(41.5, -34)], 0.75],
	[[Vector2(-52, -30.2), Vector2(-52, -26.5), Vector2(-45.5, -26.5)], 0.75],
	[[Vector2(-56, 23.8), Vector2(-56, 27.5), Vector2(-45.5, 27.5)], 0.75],
	[[Vector2(56, 15.8), Vector2(56, 19.5), Vector2(41.5, 19.5)], 0.75],
	[[Vector2(-14, 59.8), Vector2(-14, 63.5), Vector2(-6.5, 63.5), Vector2(-6.5, 37.5)], 0.75],
	[[Vector2(20, -50.2), Vector2(20, -37.5)], 0.75],
	[[Vector2(-18, -24), Vector2(4.5, -24)], 3.1],
	[[Vector2(-15.5, 24.0), Vector2(-15.5, 30.5)], 1.3],
	[[Vector2(45.0, -16.4), Vector2(41.5, -16.4)], 1.4],
	[[Vector2(22, 24.0), Vector2(22, 30.5)], 1.2]]
const PATH_STONES := 6
const STALLS: Array[Vector3] = [Vector3(-19.5, 0, 20.5), Vector3(-11.5, 0, 20.5)]
const VILLAGE_TREE := Vector3(22, 0, 18)
const COCOA_KIOSK := Vector3(48.4, 0, -19.4)
const POND := Vector3(-60, 0, 45)
const WELL := Vector3(-50.6, 0, 11)
const FORT := Vector3(-19, 0, 10.5)
# Middle of each sledding hill, with its reach in y.
const HILLS: Array[Vector3] = [
	Vector3(68, 9.5, -66), Vector3(-4, 9, -69), Vector3(-34, 8.5, -68), Vector3(-71, 9.5, -54),
	Vector3(15, 10.5, 71), Vector3(68, 11, 62), Vector3(-37, 9, 72), Vector3(-73, 9, 68), Vector3(70, 8, -20)]
const SNOW := Color("f1f6fa")
const PLANK := Color("a9744f")
const PALE_PLANK := Color("d9b98d")
# Raise this when the lie of the snow changes without its positions changing.
const SNOW_VERSION := 6

static var pine_meshes: Dictionary = {}
static var roof_meshes: Array[Mesh] = []
static var hill_mesh: Mesh
static var bead_mesh: SphereMesh
static var stick_meshes: Dictionary = {}

# Snow falls away as steeply below an edge as it rises above it. The grid then
# finds the edge between two corners exactly, instead of in steps.
static func road_distance(p: Vector2) -> float:
	var best := 1e6
	for road in ROADS:
		var q := (p - Vector2(road.x, road.y)).abs() - Vector2(road.z, road.w) + Vector2.ONE * 2.6
		var far := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0) - 2.6
		# Blended together, so junctions open up in a curve.
		var h := maxf(4.0 - absf(best - far), 0.0) / 4.0
		best = minf(best, far) - h * h
	return best

static func path_distance(p: Vector2) -> float:
	var best := 1e6
	for path in PATHS:
		for i in path[0].size() - 1:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, path[0][i], path[0][i + 1])) - path[1])
	return best

static func pond_distance(p: Vector2) -> float:
	var off := p - Vector2(POND.x, POND.z)
	var turn := off.angle()
	return off.length() - (5.6 + sin(turn * 2.0 + 0.7) * 0.9 + sin(turn * 3.0) * 0.45)

static func _block_distance(p: Vector2, block: Vector4) -> float:
	var q := (p - Vector2(block.x, block.y)).abs() - Vector2(block.z, block.w)
	return Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0)

# The big quilt of banks and drifts takes a while to work out, so it is baked
# with the rest of the scenery.
# A rounded edge that crosses zero at an even slope: anything steeper turns
# into little stairs wherever an edge runs across the grid of the sheet.
static func _shoulder(t: float) -> float:
	var near := clampf(t, -1.0, 1.0)
	return near * (2.0 - absf(near))

static func snow_banks(parent: Node3D, houses: Array) -> Node3D:
	var path := "res://assets/scenery/winter_snow_banks.scn"
	var fingerprint := str([SNOW_VERSION, ROADS, PATHS, POND, STALLS, COCOA_KIOSK, houses]).sha256_text()
	if not TownProps.bake_scenery and ResourceLoader.exists(path):
		var ready: Node3D = load(path).instantiate()
		if ready.get_meta("fingerprint", "") == fingerprint:
			parent.add_child(ready)
			for sheet in ready.get_children(): sheet.material_override = TownProps.snow_paint()
			return ready
		ready.free()
	var blocks: Array[Vector4] = [Vector4(ToyWinterVillage.RINK_CENTER.x, ToyWinterVillage.RINK_CENTER.z, 9.2, 7.2), Vector4(COCOA_KIOSK.x, COCOA_KIOSK.z, 2.7, 1.8), Vector4(-74.5, 6.4, 6.3, 1.4), Vector4(-74.5, -6.4, 6.3, 1.4)]
	for spec in houses: blocks.append(Vector4(spec[0].x, spec[0].z, 4.15, 3.15))
	for at in STALLS: blocks.append(Vector4(at.x, at.z, 1.5, 0.8))
	var lumps := FastNoiseLite.new()
	lumps.seed = 88
	lumps.frequency = 0.14
	lumps.fractal_octaves = 2
	var depth := func(at: Vector2) -> float:
		var road := road_distance(at)
		if road < -0.9: return -0.3
		if _block_distance(at, blocks[0]) < 0.0: return -0.3
		var rough := clampf(lumps.get_noise_2dv(at) * 0.95 + 0.5, 0.0, 1.0)
		var rise := -0.05
		if road < 6.0:
			var crest := lerpf(0.22, 0.72, rough)
			rise = crest * _shoulder(road / 0.75) * (1.0 - smoothstep(0.9, 2.4 + rough * 1.9, road))
		for block in blocks:
			var off := _block_distance(at, block)
			if off < 2.4 and road > 0.0: rise = maxf(rise, lerpf(0.10, 0.42, rough) * (1.0 - smoothstep(0.15, 1.1 + rough * 1.2, off)))
		var pond := pond_distance(at)
		if pond < 3.0:
			var brim := lerpf(0.12, 0.34, rough) * _shoulder(pond / 0.6) * (1.0 - smoothstep(0.7, 2.0 + rough, pond)) if pond > 0.0 else 0.2 * _shoulder(pond / 0.6)
			rise = brim if pond < 0.0 else maxf(rise, brim)
		var walk := path_distance(at)
		if walk < 0.5: rise = minf(rise, 0.42 * _shoulder(walk / 0.5))
		return rise - 0.02
	var ground := func(at: Vector2) -> float: return 0.056 if road_distance(at) < 0.6 else 0.044
	var lawn := func(at: Vector2) -> float: return smoothstep(0.7, 1.5, minf(minf(road_distance(at), absf(pond_distance(at)) + 0.1), path_distance(at) + 0.7))
	var quilt := Node3D.new()
	quilt.name = "SnowBanks"
	quilt.set_meta("fingerprint", fingerprint)
	for x in 5:
		for z in 5:
			var sheet := TownProps.snow_sheet(quilt, Rect2(-79 + x * 31.6, -79 + z * 31.6, 31.6, 31.6), 0.36, depth, ground, lawn)
			if sheet.mesh.get_surface_count() == 0:
				sheet.free()
				continue
			sheet.name = "Snow%d%d" % [x, z]
			sheet.owner = quilt
	if TownProps.bake_scenery:
		for sheet in quilt.get_children(): sheet.material_override = null
		var scene := PackedScene.new()
		scene.pack(quilt)
		assert(ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS) == OK, "Could not bake the snow banks")
		TownProps.baked_files[path] = fingerprint
		for sheet in quilt.get_children(): sheet.material_override = TownProps.snow_paint()
	parent.add_child(quilt)
	return quilt

static func roads(parent: Node3D) -> void:
	var bed := Node3D.new()
	bed.name = "WinterRoads"
	parent.add_child(bed)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/winter_road.gdshader")
	paint.set_shader_parameter("roads", PackedVector4Array(ROADS))
	var slabs: Array[Vector4] = ROADS.duplicate()
	# Junction corners are rounded by the snow, so the road reaches in under it.
	for across in [[8.0, 4.2], [-42.0, 4.0], [38.0, 4.0]]:
		for along in [[0.0, 4.4], [-34.0, 3.8], [34.0, 3.8]]: slabs.append(Vector4(across[0], along[0], across[1] + 3.4, along[1] + 3.4))
	for road in slabs:
		var slab := MeshInstance3D.new()
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(road.z, road.w) * 2.0
		slab.mesh = sheet
		slab.position = Vector3(road.x, 0.057, road.y)
		slab.material_override = paint
		slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bed.add_child(slab)
	# Flagstones, half dusted over, lead to every door.
	var rng := RandomNumberGenerator.new()
	rng.seed = 311
	for n in PATH_STONES:
		var points: Array = PATHS[n][0]
		for i in points.size() - 1:
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var count := roundi(a.distance_to(b) / 0.86)
			for k in count:
				var at := a.lerp(b, (k + 0.5) / count)
				if road_distance(at) < 0.35: continue
				var stone := TownProps.box(bed, Vector3(at.x + rng.randf_range(-0.05, 0.05), 0.045, at.y + rng.randf_range(-0.05, 0.05)), Vector3(rng.randf_range(0.98, 1.16), 0.07, 0.72), [Color("aeb8bf"), Color("b9c0c2"), Color("a3b0b8")][rng.randi() % 3])
				stone.rotation.y = (b - a).angle_to(Vector2.DOWN) + rng.randf_range(-0.07, 0.07)

static func _roof_snow(side: int, variant: int) -> Mesh:
	if roof_meshes.is_empty():
		for kind in 2:
			var edge := FastNoiseLite.new()
			edge.seed = 5 + kind
			edge.frequency = 0.42
			var shape := func(at: Vector2) -> float:
				# Thick at the ridge, with a soft lip that has begun to slide.
				var lower := 3.62 + edge.get_noise_1d(at.x) * 0.95
				var inside := minf(minf(at.x + 4.40, 4.40 - at.x), lower - at.y)
				if inside < 0.0: return inside
				return 0.30 * sqrt(clampf(inside / 0.34, 0.0, 1.0)) * (0.86 + 0.25 * edge.get_noise_2d(at.x * 1.4, at.y * 1.4))
			var holder := Node3D.new()
			roof_meshes.append(TownProps.snow_sheet(holder, Rect2(-4.6, -0.02, 9.2, 4.5), 0.2, shape, func(_at: Vector2) -> float: return 0.0).mesh)
			holder.free()
	return roof_meshes[(variant + (1 if side > 0 else 0)) % 2]

static func house(parent: Node3D, pos: Vector3, color: Color, title: String, variant: int) -> void:
	TownProps.house(parent, pos, color, title, 5.0)
	var trim := TownProps.toy_group(parent, pos, "grow", "SnowyRoof")
	for side in [-1, 1]:
		var sheet := MeshInstance3D.new()
		sheet.mesh = _roof_snow(side, variant)
		sheet.material_override = TownProps.snow_paint()
		trim.add_child(sheet)
		# The same sheet lies on both slopes, turned to face the other way.
		sheet.position = Vector3(0, 6.60, 0)
		sheet.basis = Basis(Vector3.UP, 0.0 if side > 0 else PI) * Basis(Vector3.RIGHT, 0.4307)
	TownProps.ball(trim, Vector3(2.6, 7.17, -1.3), Vector3(0.98, 0.34, 1.0), SNOW)
	# Lamplight behind the panes, on the front and both ends.
	var lit := Color("ffc56a")
	for x in [-2.6, 2.6]:
		_glow(trim, Vector3(x, 2.65, 3.183), Vector3(1.56, 1.54, 0.012), lit)
		TownProps.box(trim, Vector3(x, 1.80, 3.36), Vector3(2.02, 0.20, 0.52), SNOW)
	for x in [-1, 1]:
		for z in [-1.45, 1.2]: _glow(trim, Vector3(x * 4.153, 2.6, z), Vector3(0.012, 1.44, 1.21), lit)
	TownProps.box(trim, Vector3(0, 0.38, 3.72), Vector3(2.1, 0.12, 0.86), SNOW)
	# Icicles and a string of painted lights along the front gutter.
	var rng := RandomNumberGenerator.new()
	rng.seed = 70 + variant
	var bakery := title.contains("BAKERY")
	var x := -4.2
	while x < 4.2:
		var long := rng.randf_range(0.16, 0.46)
		var drop := _stick(trim, Vector3(x, 4.78 - long * 0.5, 3.64), 0.012, long, Color("cfe6f2"), 0.055)
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		x += rng.randf_range(0.16, 0.62)
	var bulbs := [Color("d8604c"), Color("f0c24f"), Color("58a37c"), Color("4f93b8")]
	for i in 17:
		var at := Vector3(-4.24 + i * 0.53, 4.72 - absf(sin(i * PI * 0.5)) * 0.10, 3.76)
		var bulb := _bead(trim, at, Vector3(0.15, 0.19, 0.15), bulbs[i % 4])
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A wreath on the door, unless the bakery's sign and awning are there.
	if not bakery: _wreath(trim, Vector3(0, 1.98, 3.32), 0.40)
	# What people leave by the wall.
	if variant % 2 == 0: woodpile(trim, Vector3(4.62, 0, -0.9))
	else: _sledge(trim, Vector3(3.4, 0.62, 3.62), Vector3(1.32, 0, 0.10), [Color("c95b4a"), Color("4f8fae")][variant / 2 % 2])
	if variant % 3 != 1:
		for i in 2:
			var ski := TownProps.box(trim, Vector3(-3.72 + i * 0.24, 1.15, 3.40), Vector3(0.13, 2.1, 0.05), [Color("4f8fae"), Color("e0a848"), Color("c95b4a")][variant % 3])
			ski.rotation = Vector3(-0.13, 0, 0.03 - i * 0.06)
	for side in [-1, 1]: snowy_bush(parent, pos + Vector3(side * 2.75, 0.44, 4.25), 1.12, variant + side)

# Baubles, icicles, twigs: too small on screen to need a full ball or drum.
static func _bead(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var bead := TownProps.ball(parent, at, size, color)
	if not bead_mesh:
		bead_mesh = SphereMesh.new()
		bead_mesh.radial_segments = 10
		bead_mesh.rings = 5
	bead.mesh = bead_mesh
	return bead

static func _stick(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, top: float = -1) -> MeshInstance3D:
	var stick := TownProps.cylinder(parent, at, radius, height, color)
	var key := Vector3(radius, height, top)
	if not stick_meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = radius
		mesh.top_radius = radius if top < 0 else top
		mesh.height = height
		mesh.radial_segments = 8
		mesh.rings = 0
		stick_meshes[key] = mesh
	stick.mesh = stick_meshes[key]
	return stick

static func _glow(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var pane := TownProps.box(parent, at, size, color)
	pane.material_override = _window_light()
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pane

static func _window_light() -> StandardMaterial3D:
	if not TownProps.materials.has("window_light"):
		var paint := TownProps.material(Color("f2b45c")).duplicate() as StandardMaterial3D
		paint.emission_enabled = true
		paint.emission = Color("ff9d3c")
		paint.emission_energy_multiplier = 0.45
		TownProps.materials["window_light"] = paint
	return TownProps.materials["window_light"]

static func _wreath(parent: Node3D, at: Vector3, reach: float) -> void:
	var ring := ToyModels._torus(parent, at, reach * 0.52, reach, Color("4c8560"))
	ring.rotation.x = PI * 0.5
	for i in 6:
		var a := i * TAU / 6 + 0.3
		_bead(parent, at + Vector3(cos(a), sin(a), 0) * reach * 0.76 + Vector3(0, 0, reach * 0.22), Vector3.ONE * 0.10, Color("d8604c"))
	for side in [-1, 1]:
		var bow := TownProps.ball(parent, at + Vector3(side * 0.10, -reach * 0.78, reach * 0.26), Vector3(0.22, 0.14, 0.10), Color("c94f43"))
		bow.rotation.z = side * 0.35

static func woodpile(parent: Node3D, at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = roundi(at.x * 7 + at.z * 13)
	for row in 3:
		for i in 5 - row:
			var thick := rng.randf_range(0.17, 0.195)
			var middle := at + Vector3(rng.randf_range(-0.04, 0.04), 0.20 + row * 0.33, (i - (4 - row) * 0.5) * 0.40)
			var log_mesh := TownProps.cylinder(parent, middle, thick, 0.95, [Color("7f5a43"), Color("8d6549"), Color("74523e")][rng.randi() % 3])
			log_mesh.rotation.z = PI * 0.5
			for side in [-1, 1]:
				var cut := TownProps.cylinder(parent, middle + Vector3(side * 0.476, 0, 0), thick * 0.80, 0.016, Color("ddb786"))
				cut.rotation.z = PI * 0.5
	for z in [-1.06, 1.06]: TownProps.box(parent, at + Vector3(0, 0.62, z), Vector3(0.12, 1.24, 0.12), PLANK)
	TownProps.box(parent, at + Vector3(0, 1.20, 0), Vector3(1.10, 0.24, 2.0), SNOW)

static func _sledge(parent: Node3D, at: Vector3, turn: Vector3, color: Color) -> void:
	var sledge := Node3D.new()
	parent.add_child(sledge)
	sledge.position = at
	sledge.rotation = turn
	for x in [-0.26, 0.0, 0.26]: TownProps.box(sledge, Vector3(x, 0, 0), Vector3(0.22, 0.05, 1.15), color)
	for x in [-0.30, 0.30]:
		TownProps.box(sledge, Vector3(x, -0.14, 0.02), Vector3(0.06, 0.09, 1.28), Color("d9c09d"))
		for z in [-0.4, 0.4]: TownProps.box(sledge, Vector3(x, -0.07, z), Vector3(0.06, 0.12, 0.08), Color("d9c09d"))

static func snowy_bush(parent: Node3D, at: Vector3, size: float, variant: int) -> void:
	var leaves := TownProps.bush(parent, at, Vector3(1.15, 0.95, 1.0) * size, Color("5d8d6b"), absi(variant) % 3)
	# The same lumps in white, lifted a little, lie on top like a settled fall.
	var cover := TownProps.bush(parent, at + Vector3(0, 0.15 * size, 0), leaves.scale * Vector3(0.97, 0.88, 0.97), SNOW, absi(variant) % 3)
	cover.rotation = leaves.rotation

# A pine in four skirts of drooping boughs. Snow lies on each, ending in a line
# that follows the boughs and leaves their green tips bare.
static func pine(parent: Node3D, pos: Vector3, size: float, variant: int) -> Node3D:
	var root := Node3D.new()
	root.name = "WinterPine"
	root.set_meta("toy_kind", "GardenTree")
	root.set_meta("toy_arrival", "drop")
	parent.add_child(root)
	root.position = pos
	var art := Node3D.new()
	art.scale = Vector3.ONE * size
	art.rotation.y = variant * 1.3
	root.add_child(art)
	TownProps.cylinder(art, Vector3(0, 0.85, 0), 0.27, 1.7, Color("7d5a42"), 0.20)
	for layer in 2:
		var part := MeshInstance3D.new()
		part.mesh = _pine_mesh(variant % 2, layer == 1)
		part.material_override = TownProps.material(SNOW if layer == 1 else [Color("437a63"), Color("4b8369"), Color("3d725f")][variant % 3])
		art.add_child(part)
	TownProps.soften_toy_shine(art)
	TownProps.collider(root, Vector3(0, 1.25, 0), Vector3(0.48, 2.5, 0.48) * size)
	return root

const PINE_TIERS: Array[Vector3] = [Vector3(1.30, 3.25, 1.78), Vector3(2.42, 4.15, 1.46), Vector3(3.40, 4.95, 1.12), Vector3(4.28, 5.75, 0.76)]
static func _pine_mesh(variant: int, snow: bool) -> Mesh:
	var key := Vector2i(variant, int(snow))
	if pine_meshes.has(key): return pine_meshes[key]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + variant
	for n in PINE_TIERS.size():
		var tier := PINE_TIERS[n]
		var boughs := 9 - n
		var phase := rng.randf_range(0, TAU)
		var lean := rng.randf_range(0, TAU)
		var rows: Array = []
		var segs := 54
		var steps := 9
		for r in steps + (2 if snow else 3):
			var row: Array = []
			for i in segs:
				var a := i * TAU / segs
				var wave := cos(a * boughs + phase)
				var bough := 0.5 + 0.5 * wave
				var reach := tier.z * (1.0 + 0.085 * wave + 0.05 * cos(a + lean))
				var top_line := func(t: float) -> Vector3:
					# t runs from the tip of a bough (0) up to the trunk (1).
					var out := lerpf(reach, 0.05, t)
					return Vector3(cos(a) * out, lerpf(tier.x - 0.13 * bough, tier.y, pow(t, 0.86)) + 0.07 * sin(minf(t * 5.0, PI)), sin(a) * out)
				var spot: Vector3
				if snow:
					var from := 0.20 - 0.11 * bough + 0.035 * sin(a * 5.0 + n)
					if r == 0: spot = top_line.call(from) + Vector3.DOWN * 0.03
					elif r == 1: spot = top_line.call(from - 0.02) + Vector3(cos(a) * 0.025, 0.035, sin(a) * 0.025)
					else:
						var t := float(r - 2) / (steps - 1)
						spot = top_line.call(lerpf(from + 0.03, 1.0, t)) + Vector3.UP * (0.085 - 0.02 * t)
				else:
					if r == 0: spot = Vector3(cos(a) * tier.z * 0.30, tier.x + 0.30, sin(a) * tier.z * 0.30)
					elif r == 1: spot = top_line.call(0.02) + Vector3.DOWN * 0.10
					else: spot = top_line.call(float(r - 2) / steps)
				row.append(spot)
			rows.append(row)
		for r in rows.size() - 1:
			for i in segs:
				var j := (i + 1) % segs
				for point in [rows[r][i], rows[r][j], rows[r + 1][i], rows[r][j], rows[r + 1][j], rows[r + 1][i]]: tool.add_vertex(point)
	tool.index()
	tool.generate_normals()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
	importer.generate_lods(60, 25, [])
	pine_meshes[key] = importer.get_mesh()
	return pine_meshes[key]

# The big one in the square, with its star, baubles and parcels.
static func village_tree(parent: Node3D) -> void:
	var root := pine(parent, VILLAGE_TREE, 1.62, 1)
	root.name = "VillageTree"
	var colors := [Color("d8604c"), Color("f0c24f"), Color("4f93b8"), Color("f4ead6"), Color("c98bb0")]
	for n in PINE_TIERS.size():
		var tier := PINE_TIERS[n] * 1.62
		var count := 11 - n * 2
		for i in count:
			var a := (i + n * 0.4) * TAU / count
			_bead(root, Vector3(cos(a) * tier.z * 1.0, tier.x - 0.12, sin(a) * tier.z * 1.0), Vector3.ONE * (0.40 - n * 0.03), colors[(i * 2 + n) % 5])
		# A garland dips from bough to bough.
		for i in 26 - n * 4:
			var a := i * TAU / (26 - n * 4)
			var out := tier.z * 0.66 + 0.16
			_bead(root, Vector3(cos(a) * out, lerpf(tier.x, tier.y, 0.36) + 0.10 * cos(a * 5), sin(a) * out), Vector3.ONE * 0.17, Color("f6cf6b"))
	var star := Node3D.new()
	root.add_child(star)
	star.position = Vector3(0, 9.65, 0)
	star.rotation.y = 0.5
	for i in 5:
		var ray := TownProps.cylinder(star, Vector3(sin(i * TAU / 5), cos(i * TAU / 5), 0) * 0.30, 0.19, 0.60, Color("f5c84c"), 0.015)
		ray.rotation.z = -i * TAU / 5
		ray.scale.z = 0.55
	TownProps.ball(star, Vector3.ZERO, Vector3(0.44, 0.44, 0.26), Color("f5c84c"))
	for spec in [[-2.3, 1.7, 0.95, 0.72, Color("c95b4a"), Color("f4ead6")], [-1.0, 2.7, 0.72, 0.95, Color("4f8fae"), Color("f0c24f")], [1.1, 2.8, 1.05, 0.62, Color("5c9b79"), Color("d8604c")], [2.5, 1.5, 0.75, 0.75, Color("efc35a"), Color("4f8fae")]]:
		gift(root, Vector3(spec[0], 0, spec[1]), spec[2], spec[3], spec[4], spec[5])

static func gift(parent: Node3D, at: Vector3, wide: float, high: float, paper: Color, ribbon: Color) -> void:
	var box := Node3D.new()
	parent.add_child(box)
	box.position = at
	box.rotation.y = at.x * 1.7
	TownProps.box(box, Vector3(0, high * 0.5 + 0.03, 0), Vector3(wide, high, wide * 0.86), paper)
	TownProps.box(box, Vector3(0, high * 0.5 + 0.03, 0), Vector3(wide + 0.03, high + 0.03, 0.15), ribbon)
	TownProps.box(box, Vector3(0, high * 0.5 + 0.03, 0), Vector3(0.15, high + 0.03, wide * 0.86 + 0.03), ribbon)
	for side in [-1, 1]:
		var loop := TownProps.ball(box, Vector3(side * 0.14, high + 0.12, 0), Vector3(0.30, 0.16, 0.17), ribbon)
		loop.rotation.z = side * 0.5

# Bunched stripes of cloth that slope down over a counter.
static func _awning(parent: Node3D, at: Vector3, wide: float, deep: float, slope: float, color: Color) -> void:
	var count := roundi(wide / 0.46)
	for i in count:
		var tone := color if i % 2 == 0 else Color("f6ecd8")
		var x := (i + 0.5) * wide / count - wide * 0.5
		var strip := TownProps.box(parent, at + Vector3(x, 0, 0), Vector3(wide / count + 0.004, 0.09, deep), tone)
		strip.rotation.x = slope
		var front := at + Vector3(x, -sin(slope) * deep * 0.5, cos(slope) * deep * 0.5)
		TownProps.box(parent, front + Vector3(0, -0.11, 0), Vector3(wide / count + 0.004, 0.26, 0.08), tone)

static func _mug(parent: Node3D, at: Vector3, size: float, color: Color) -> void:
	var mug := Node3D.new()
	parent.add_child(mug)
	mug.position = at
	mug.scale = Vector3.ONE * size
	TownProps.lathe(mug, Vector3.ZERO, [Vector2(0, 0), Vector2(0.36, 0), Vector2(0.44, 0.06), Vector2(0.48, 0.90), Vector2(0.46, 0.94), Vector2(0.42, 0.90), Vector2(0.41, 0.74)], color)
	TownProps.lathe(mug, Vector3.ZERO, [Vector2(0.455, 0.30), Vector2(0.480, 0.31), Vector2(0.490, 0.52), Vector2(0.465, 0.53)], Color("f6ecd8"))
	TownProps.cylinder(mug, Vector3(0, 0.77, 0), 0.42, 0.04, Color("6d4433"))
	var handle := ToyModels._torus(mug, Vector3(0.52, 0.48, 0), 0.17, 0.30, color)
	handle.rotation.x = PI * 0.5
	for spot in [Vector3(-0.13, 0.84, 0.10), Vector3(0.15, 0.83, 0.14), Vector3(0.02, 0.84, -0.17)]:
		var sweet := TownProps.box(mug, spot, Vector3(0.21, 0.18, 0.21), Color("fbf5ec"))
		sweet.rotation = Vector3(spot.z, spot.x * 5, spot.x)

static func kiosk(parent: Node3D) -> void:
	var stand := TownProps.toy_group(parent, COCOA_KIOSK, "grow", "CocoaStand")
	var red := Color("c4574a")
	TownProps.box(stand, Vector3(0, 0.10, 0.05), Vector3(5.5, 0.20, 3.7), Color("8d6348"))
	# Lapped boards at the back and sides; open above the counter in front.
	for row in 6:
		var y := 0.42 + row * 0.42
		var tone := PLANK if row % 2 == 0 else Color("b57f58")
		TownProps.box(stand, Vector3(0, y, -1.62), Vector3(5.1, 0.43, 0.16), tone)
		for side in [-1, 1]:
			TownProps.box(stand, Vector3(side * 2.5, y, -0.05), Vector3(0.16, 0.43, 3.1), tone)
			if row < 2: TownProps.box(stand, Vector3(side * 1.25, y, 1.50), Vector3(2.5, 0.43, 0.16), tone)
	for side in [-1, 1]:
		for z in [-1.62, 1.52]: TownProps.box(stand, Vector3(side * 2.52, 1.50, z), Vector3(0.24, 2.7, 0.24), PALE_PLANK)
	TownProps.box(stand, Vector3(0, 1.10, 1.62), Vector3(5.3, 0.14, 0.86), PALE_PLANK)
	TownProps.box(stand, Vector3(0, 1.72, -1.40), Vector3(4.6, 0.10, 0.36), PALE_PLANK)
	TownProps.box(stand, Vector3(0, 2.90, -0.05), Vector3(5.7, 0.20, 3.8), red)
	var cups := [Color("d8604c"), Color("4f93b8"), Color("f0c24f"), Color("5c9b79")]
	for i in 7: _mug(stand, Vector3(-1.8 + i * 0.6, 1.77, -1.36), 0.34, cups[i % 4])
	for spec in [[-1.9, 1], [-1.45, 2], [1.3, 0], [1.8, 3]]: _mug(stand, Vector3(spec[0], 1.17, 1.72), 0.40, cups[spec[1]])
	# The kettle, and a tray of gingerbread.
	TownProps.lathe(stand, Vector3(-0.35, 1.17, 1.60), [Vector2(0.24, 0), Vector2(0.30, 0.08), Vector2(0.27, 0.32), Vector2(0.12, 0.44), Vector2(0.05, 0.47), Vector2(0.05, 0.53), Vector2(0, 0.55)], Color("8fb0bb"))
	TownProps.box(stand, Vector3(0.55, 1.20, 1.66), Vector3(0.80, 0.05, 0.48), Color("8fb0bb"))
	for i in 6: _bead(stand, Vector3(0.28 + (i % 3) * 0.27, 1.25, 1.55 + (i / 3) * 0.22), Vector3(0.22, 0.09, 0.19), Color("b9763f"))
	_awning(stand, Vector3(0, 2.62, 2.35), 5.5, 1.35, 0.42, red)
	TownProps.snow_cap(stand, Vector3(0, 3.10, -0.25), Vector3(5.6, 0.40, 3.3))
	# A giant cup on the roof says what is sold here without a word.
	_mug(stand, Vector3(-0.2, 3.24, 0.1), 1.75, red)
	# Picture board on the ground.
	var board := Node3D.new()
	stand.add_child(board)
	board.position = Vector3(3.55, 0, 2.05)
	board.rotation.y = 0.35
	var face := TownProps.box(board, Vector3(0, 0.66, 0), Vector3(0.95, 1.2, 0.09), PALE_PLANK)
	face.rotation.x = -0.16
	var slate := TownProps.box(board, Vector3(0, 0.68, 0.05), Vector3(0.78, 1.0, 0.04), Color("36505a"))
	slate.rotation.x = -0.16
	TownProps.box(board, Vector3(-0.05, 0.60, 0.10), Vector3(0.30, 0.34, 0.03), Color("f4ead6")).rotation.x = -0.16
	TownProps.box(board, Vector3(0.15, 0.62, 0.10), Vector3(0.13, 0.16, 0.03), Color("f4ead6")).rotation.x = -0.16
	TownProps.box(board, Vector3(-0.05, 0.86, 0.06), Vector3(0.22, 0.09, 0.03), Color("d8604c")).rotation.x = -0.16
	# Barrels to stand at.
	for at in [Vector3(-3.5, 0, 2.6), Vector3(-4.6, 0, 1.0)]:
		barrel(stand, at, 0.95)
		_mug(stand, at + Vector3(0.10, 0.96, 0.05), 0.36, cups[2 if at.z > 2 else 1])
	TownProps.collider(stand, Vector3(0, 1.4, 0), Vector3(5.3, 2.8, 3.5))

static func barrel(parent: Node3D, at: Vector3, high: float) -> void:
	TownProps.lathe(parent, at, [Vector2(0, 0), Vector2(0.33, 0), Vector2(0.42, high * 0.5), Vector2(0.33, high), Vector2(0.29, high), Vector2(0.29, high - 0.05), Vector2(0, high - 0.05)], Color("a8744e"))
	for y in [0.16, 0.84]:
		TownProps.lathe(parent, at, [Vector2(0.36, high * y - 0.05), Vector2(0.395, high * y - 0.045), Vector2(0.395, high * y + 0.045), Vector2(0.36, high * y + 0.05)], Color("5d7680"))

static func stall(parent: Node3D, at: Vector3, color: Color, sweets: bool) -> void:
	var stand := TownProps.toy_group(parent, at, "grow", "MarketStall")
	TownProps.box(stand, Vector3(0, 0.86, 0), Vector3(3.1, 0.14, 1.5), PALE_PLANK)
	for row in 2: TownProps.box(stand, Vector3(0, 0.26 + row * 0.40, 0.62), Vector3(2.9, 0.38, 0.10), PLANK if row == 0 else Color("b57f58"))
	for x in [-1.44, 1.44]:
		for z in [-0.64, 0.64]: TownProps.box(stand, Vector3(x, 1.18, z), Vector3(0.14, 2.36, 0.14), PLANK)
	_awning(stand, Vector3(0, 2.52, 0.50), 3.4, 1.55, 0.36, color)
	_awning(stand, Vector3(0, 2.56, -0.52), 3.4, 0.9, -0.30, color)
	TownProps.snow_cap(stand, Vector3(0, 2.76, -0.20), Vector3(3.3, 0.26, 1.05))
	for i in 3:
		var x := (i - 1) * 0.95
		TownProps.box(stand, Vector3(x, 1.02, 0.28), Vector3(0.82, 0.20, 0.72), Color("9c6b49"))
		for k in 9:
			var spot := Vector3(x - 0.24 + (k % 3) * 0.24, 1.14, 0.06 + (k / 3) * 0.22)
			if sweets: _bead(stand, spot, Vector3(0.23, 0.11, 0.20), [Color("b9763f"), Color("f4ead6"), Color("d98ba0")][i])
			else: _bead(stand, spot, Vector3.ONE * 0.23, [Color("d0553f"), Color("e7973f"), Color("86ad5b")][i])
	if not sweets:
		for i in 2: _wreath(stand, Vector3(-0.8 + i * 1.6, 2.02, 0.74), 0.30)
	barrel(stand, Vector3(2.2, 0, 0.1), 0.85)
	TownProps.ball(stand, Vector3(2.2, 0.86, 0.1), Vector3(0.70, 0.24, 0.70), SNOW if sweets else Color("d0553f"))
	TownProps.collider(stand, Vector3(0, 1.25, 0), Vector3(3.3, 2.5, 1.6))

static func well(parent: Node3D) -> void:
	var root := TownProps.toy_group(parent, WELL, "grow", "FrozenWell")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for row in 3:
		for i in 11:
			var a := (i + row * 0.5) * TAU / 11
			var stone := TownProps.box(root, Vector3(cos(a) * 0.92, 0.17 + row * 0.27, sin(a) * 0.92), Vector3(0.51, 0.265, 0.34 + rng.randf_range(0, 0.06)), [Color("98a3a8"), Color("87939a"), Color("aaa9a1")][rng.randi() % 3])
			stone.rotation.y = -a + PI * 0.5
	TownProps.cylinder(root, Vector3(0, 0.62, 0), 0.80, 0.06, Color("a9d3e6"))
	for x in [-1.05, 1.05]: TownProps.box(root, Vector3(x, 1.35, 0), Vector3(0.17, 2.5, 0.17), PLANK)
	var axle := TownProps.cylinder(root, Vector3(0, 1.72, 0), 0.09, 2.2, Color("8d6348"))
	axle.rotation.z = PI * 0.5
	TownProps.cylinder(root, Vector3(0, 1.40, 0), 0.02, 0.6, Color("e4d2ac"))
	TownProps.cylinder(root, Vector3(0, 1.04, 0), 0.19, 0.34, Color("a8744e"), 0.23)
	for side in [-1, 1]:
		var slope := TownProps.box(root, Vector3(0, 2.68, side * 0.52), Vector3(2.7, 0.12, 1.30), Color("a95c4c"))
		slope.rotation.x = side * 0.62
		var cover := TownProps.box(root, Vector3(0, 2.83, side * 0.46), Vector3(2.62, 0.24, 1.08), SNOW)
		cover.rotation.x = side * 0.62
	TownProps.collider(root, Vector3(0, 0.6, 0), Vector3(2.2, 1.2, 2.0))

static func pond(parent: Node3D) -> void:
	var root := TownProps.toy_group(parent, POND, "grow", "FishingPond")
	var sheet := MeshInstance3D.new()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in 72:
		var edge: Array[Vector3] = [Vector3.ZERO]
		for k in 2:
			var a := (i + k) * TAU / 72
			var way := Vector2(cos(a), sin(a))
			var out: float = -pond_distance(Vector2(POND.x, POND.z) + way * 0.001) + 0.7
			edge.append(Vector3(way.x * out, 0, way.y * out))
		for point in edge: tool.add_vertex(point)
	sheet.mesh = tool.commit()
	var ice := TownProps.material(Color("6ba9c8")).duplicate() as StandardMaterial3D
	ice.roughness = 0.12
	ice.clearcoat = 0.9
	ice.clearcoat_roughness = 0.08
	sheet.material_override = ice
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sheet)
	sheet.position.y = 0.055
	# Curved skate marks, a cut hole, and someone's seat, rod and catch.
	for spec in [[Vector3(-2.2, 0.058, 1.0), 1.9], [Vector3(1.6, 0.058, 2.0), 1.3], [Vector3(-1.2, 0.058, -1.9), 1.0]]:
		var mark := ToyModels._torus(root, spec[0], spec[1] - 0.05, spec[1], Color("d5ecf6"))
		mark.scale.y = 0.1
	TownProps.cylinder(root, Vector3(1.5, 0.06, -0.9), 0.62, 0.03, Color("eaf4f9"))
	TownProps.cylinder(root, Vector3(1.5, 0.07, -0.9), 0.47, 0.03, Color("2f6f8e"))
	TownProps.cylinder(root, Vector3(3.0, 0.42, -1.1), 0.30, 0.10, Color("c95b4a"))
	for i in 3:
		var leg := _stick(root, Vector3(3.0 + cos(i * TAU / 3) * 0.18, 0.22, -1.1 + sin(i * TAU / 3) * 0.18), 0.035, 0.42, PALE_PLANK)
		leg.rotation = Vector3(sin(i * TAU / 3) * 0.25, 0, -cos(i * TAU / 3) * -0.25)
	var rod := _stick(root, Vector3(2.25, 0.62, -0.62), 0.028, 1.7, PLANK, 0.014)
	rod.rotation = Vector3(0, 0.2, 0.95)
	_stick(root, Vector3(1.55, 0.58, -0.75), 0.009, 1.0, Color("e8eef0"))
	TownProps.lathe(root, Vector3(3.2, 0.06, 0.1), [Vector2(0.19, 0), Vector2(0.26, 0.42), Vector2(0.22, 0.42), Vector2(0.20, 0.30), Vector2(0, 0.30)], Color("7f9aa5"))
	for i in 2:
		var fish := TownProps.ball(root, Vector3(3.14 + i * 0.13, 0.52, 0.1), Vector3(0.12, 0.44, 0.18), [Color("e58a5a"), Color("6fa3b8")][i])
		fish.rotation.z = 0.35 - i * 0.7
	# Dry reeds that poke through the rim.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 22:
		var a := rng.randf_range(2.6, 4.4)
		var way := Vector2(cos(a), sin(a))
		var out: float = -pond_distance(Vector2(POND.x, POND.z) + way * 0.001) + rng.randf_range(0.0, 0.9)
		var tall := rng.randf_range(0.8, 1.45)
		var stem := _stick(root, Vector3(way.x * out, tall * 0.5, way.y * out), 0.022, tall, Color("b99a63"))
		stem.rotation = Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
		if i % 2 == 0: _stick(root, Vector3(way.x * out, tall, way.y * out), 0.065, 0.30, Color("85593c")).rotation = stem.rotation

static func fort(parent: Node3D) -> void:
	var root := TownProps.toy_group(parent, FORT, "grow", "SnowFort")
	for row in 3:
		for i in 9:
			if row == 2 and i % 2 == 1: continue
			var a := 0.55 + (i + (row % 2) * 0.5) * 0.30
			var brick := TownProps.box(root, Vector3(cos(a) * 2.3, 0.24 + row * 0.44, -sin(a) * 1.9 + 0.5), Vector3(0.72, 0.44, 0.46), SNOW if (i + row) % 3 else Color("e2edf4"))
			brick.rotation.y = a + PI * 0.5
	for spot in [[0, 0, 0], [0.3, 0, 0], [0.15, 0, 0.26], [0.15, 0.22, 0.09]]:
		TownProps.ball(root, Vector3(0.6 + spot[0], 0.19 + spot[1], 0.6 + spot[2]), Vector3.ONE * 0.30, SNOW)
	TownProps.cylinder(root, Vector3(-1.5, 1.35, -0.7), 0.035, 1.7, PALE_PLANK)
	TownProps.box(root, Vector3(-1.13, 1.94, -0.7), Vector3(0.70, 0.44, 0.04), Color("c95b4a"))

static func mailbox(parent: Node3D, at: Vector3, yaw: float, color: Color) -> Node3D:
	var root := TownProps.toy_group(parent, at, "drop", "Mailbox")
	root.rotation.y = yaw
	TownProps.box(root, Vector3(0, 0.55, 0), Vector3(0.14, 1.1, 0.14), PLANK)
	TownProps.box(root, Vector3(0, 1.24, 0), Vector3(0.44, 0.40, 0.70), color)
	TownProps.box(root, Vector3(0, 1.22, 0.36), Vector3(0.34, 0.28, 0.03), Color("f4ead6"))
	TownProps.box(root, Vector3(0.25, 1.40, 0.05), Vector3(0.04, 0.34, 0.12), Color("f0c24f"))
	TownProps.box(root, Vector3(0, 1.49, 0), Vector3(0.48, 0.17, 0.74), SNOW)
	return root

static func hills(parent: Node3D) -> void:
	if not hill_mesh:
		var bumps := FastNoiseLite.new()
		bumps.seed = 21
		bumps.frequency = 1.1
		var holder := Node3D.new()
		hill_mesh = TownProps.snow_sheet(holder, Rect2(-1, -1, 2, 2), 0.05, func(at: Vector2) -> float:
			var out := at.length()
			return (1.0 - smoothstep(0.0, 0.96, out)) * (1.0 + bumps.get_noise_2dv(at) * 0.35) - 0.035, func(_at: Vector2) -> float: return 0.02, func(_at: Vector2) -> float: return 1.0).mesh
		holder.free()
	for i in HILLS.size():
		var spec := HILLS[i]
		var hill := TownProps.toy_group(parent, Vector3(spec.x, 0, spec.z), "grow", "SnowHill")
		var mound := MeshInstance3D.new()
		mound.mesh = hill_mesh
		mound.material_override = TownProps.snow_paint()
		hill.add_child(mound)
		mound.rotation.y = i * 1.9
		mound.scale = Vector3(spec.y, 2.0 + i % 3 * 0.5, spec.y)
		TownProps.collider(hill, Vector3(0, 0.8, 0), Vector3(spec.y * 0.9, 1.6, spec.y * 0.9)).rotation.y = i * 1.9
	# Someone left a sledge at the top, with its two long tracks.
	var top := Vector3(HILLS[4].x, 2.62, HILLS[4].z)
	var hill := TownProps.toy_group(parent, top, "drop", "HilltopSledge")
	_sledge(hill, Vector3(0.2, 0, -0.4), Vector3(0.10, 0.5, 0), Color("c95b4a"))

static func footprints(parent: Node3D) -> void:
	var walks := [
		[Vector2(-49.5, -26.5), Vector2(-49, -22), Vector2(-52.5, -17), Vector2(-52.6, -15.6)],
		[Vector2(-9, 14), Vector2(-12, 17), Vector2(-15, 23.5), Vector2(-20, 23.6)],
		[Vector2(-17.5, 13), Vector2(-15.5, 16), Vector2(-15.5, 23)],
		[Vector2(24.5, 15), Vector2(26, 20), Vector2(24, 25)], [Vector2(12.8, 9), Vector2(17, 12), Vector2(19, 17)],
		[Vector2(25, -16), Vector2(29, -19), Vector2(32.6, -24)], [Vector2(43.5, -15.8), Vector2(47.5, -15.2), Vector2(51, -15.4)],
		[Vector2(53, 20), Vector2(51.5, 26), Vector2(52, 32)], [Vector2(-52, 28.5), Vector2(-53.5, 34), Vector2(-56, 39)],
		[Vector2(-46.8, 9), Vector2(-49.2, 10)], [Vector2(-50.5, 13), Vector2(-52, 18), Vector2(-54.5, 24.5)],
		[Vector2(-5, 60), Vector2(2, 63), Vector2(9, 66)], [Vector2(22, -46), Vector2(27, -43), Vector2(33, -40.5)],
		[Vector2(-62, 6.2), Vector2(-58, 9), Vector2(-53, 10.6)], [Vector2(-60, -6), Vector2(-56, -10), Vector2(-53, -12.6)]]
	var places: Array[Transform3D] = []
	for walk in walks:
		var gone := 0.0
		var step := 0
		for i in walk.size() - 1:
			var a: Vector2 = walk[i]
			var b: Vector2 = walk[i + 1]
			var way := (b - a).normalized()
			while gone < a.distance_to(b):
				var at := a + way * gone + way.orthogonal() * (0.17 if step % 2 == 0 else -0.17)
				if road_distance(at) > 2.6: places.append(Transform3D(Basis(Vector3.UP, -way.angle() + PI * 0.5), Vector3(at.x, 0.046, at.y)))
				gone += 0.62
				step += 1
			gone -= a.distance_to(b)
	var sole := TownProps.box(parent, Vector3.ZERO, Vector3(0.23, 0.012, 0.40), Color("9fb9cc"))
	var batch := MultiMeshInstance3D.new()
	batch.name = "Footprints"
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = sole.mesh
	batch.multimesh.instance_count = places.size()
	batch.material_override = TownProps.material(Color("a9c1d3"))
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in places.size(): batch.multimesh.set_instance_transform(i, places[i] * Transform3D(Basis.from_scale(sole.scale), Vector3.ZERO))
	parent.add_child(batch)
	sole.free()

static func smoke(parent: Node3D, vents: Array) -> void:
	var batch := MultiMeshInstance3D.new()
	batch.name = "ChimneySmoke"
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.use_custom_data = true
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 20
	puff.rings = 10
	batch.multimesh.mesh = puff
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/chimney_smoke.gdshader")
	batch.material_override = paint
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh.instance_count = vents.size() * 6
	for v in vents.size():
		for i in 6:
			batch.multimesh.set_instance_transform(v * 6 + i, Transform3D(Basis.IDENTITY, vents[v][0]))
			batch.multimesh.set_instance_custom_data(v * 6 + i, Color(i / 6.0 + v * 0.137, vents[v][1], vents[v][2], i * 2.4))
	batch.custom_aabb = AABB(Vector3(-80, 0, -80), Vector3(160, 14, 160))
	parent.add_child(batch)

# The way home, on the open side of the road where nothing stands in front.
static func home_sign(parent: Node3D, at: Vector3) -> void:
	var root := TownProps.toy_group(parent, at, "drop", "MapleSignpost")
	root.rotation.y = 0.45
	for x in [-1.25, 1.25]:
		TownProps.cylinder(root, Vector3(x, 1.25, 0), 0.10, 2.5, Color("8a684b"))
		TownProps.ball(root, Vector3(x, 2.56, 0), Vector3(0.32, 0.22, 0.32), SNOW)
	TownProps.box(root, Vector3(0, 1.86, 0.06), Vector3(3.7, 0.92, 0.16), Color("f4ead6"))
	TownProps.box(root, Vector3(0, 1.86, 0.13), Vector3(3.5, 0.74, 0.06), Color("3f7f94"))
	TownProps.box(root, Vector3(0, 2.36, 0.06), Vector3(3.6, 0.19, 0.30), SNOW)
	var words := TownProps.label(root, Vector3(0, 1.85, 0.175), "← MAPLE BAY", 40)
	words.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	words.pixel_size = 0.0118
	words.modulate = Color("fdf8ec")
	words.outline_size = 0
