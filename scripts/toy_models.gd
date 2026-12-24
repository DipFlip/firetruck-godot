class_name ToyModels
extends RefCounted

# Sculpted toy upgrades for characters, pets, birds, ducks and winter animals.
# Keeps the chunky painted-wood / satin-vinyl aesthetic, existing joint names,
# and ToyBlendRig compatibility (via blend_accessory metadata).

static var capsule_meshes: Dictionary = {}
static var torus_meshes: Dictionary = {}
static var cloth_meshes: Dictionary = {}
static var cloth_paint: Dictionary = {}

static func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color) -> MeshInstance3D:
	var key := Vector2(radius, height)
	if not capsule_meshes.has(key):
		var mesh := CapsuleMesh.new()
		mesh.radius = radius
		mesh.height = height
		mesh.radial_segments = 16
		mesh.rings = 6
		capsule_meshes[key] = mesh
	var node := MeshInstance3D.new()
	node.mesh = capsule_meshes[key]
	node.material_override = TownProps.material(color)
	parent.add_child(node)
	node.position = pos
	return node

static func _torus(parent: Node3D, pos: Vector3, inner: float, outer: float, color: Color) -> MeshInstance3D:
	var key := Vector2(inner, outer)
	if not torus_meshes.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 48 if outer > 0.4 else 24
		mesh.ring_segments = 10
		torus_meshes[key] = mesh
	var node := MeshInstance3D.new()
	node.mesh = torus_meshes[key]
	node.material_override = TownProps.material(color)
	parent.add_child(node)
	node.position = pos
	return node

static func _clear_mesh_children(root: Node3D) -> void:
	for child in root.get_children():
		if child is MeshInstance3D or child.get_meta("toy_sculpt", false):
			root.remove_child(child)
			child.queue_free()

static func _mark_accessory(node: Node3D) -> Node3D:
	node.set_meta("blend_accessory", true)
	node.set_meta("toy_sculpt", true)
	return node

# Dress any person with expressive eyebrows/cheeks/reaction mouth, collars/cuffs
# and character-specific hair, glasses, hats or scarves.
static func dress_person(person: Node3D, style: String = "default", accent: Color = Color.TRANSPARENT) -> void:
	if not is_instance_valid(person) or person.has_node("OutfitDetails"): return
	var head_parent: Node3D = person.get_node_or_null("HeadPivot")
	var head_offset := Vector3(0, 1.94, 0) - (head_parent.position if head_parent else Vector3.ZERO)
	if head_parent == null: head_parent = person

	var head_details := _mark_accessory(Node3D.new())
	head_details.name = "HeadDetails"
	head_parent.add_child(head_details)
	head_details.position = head_offset

	var outfit := _mark_accessory(Node3D.new())
	outfit.name = "OutfitDetails"
	person.add_child(outfit)

	# Detect base colours from the person's existing parts.
	var shirt := Color("ecb354")
	var skin := Color("d9a17b")
	var hair := Color("694f3f")
	var inv := person.global_transform.affine_inverse()
	for part: MeshInstance3D in person.find_children("*", "MeshInstance3D", true, false):
		var mat := part.get_active_material(0) as StandardMaterial3D
		if not mat: continue
		var at: Vector3 = inv * part.global_position
		if at.distance_to(Vector3(0, 1.03, 0)) < 0.05: shirt = mat.albedo_color
		elif part.name == "Head": skin = mat.albedo_color
		elif part.name == "Hair" or at.distance_to(Vector3(0, 2.29, 0.06)) < 0.05: hair = mat.albedo_color
	if accent.a <= 0.0: accent = shirt.lightened(0.22)

	# Printed eyes, brows, blush and smile, plus a hidden reaction mouth.
	ToyFace.personalise(person, head_details, style, skin, hair)

	ToyClothes.print_on(person, shirt, style)

	# Soft elliptical collar / neck transition so the head sits naturally on the torso.
	var collar := _torus(outfit, Vector3(0, 1.49, 0), 0.175, 0.275, accent if style not in ["elsa", "astrid", "nora", "winter_skater", "winter_villager"] else Color("f0e6d2"))
	collar.scale = Vector3(1.0, 0.92, 0.84)
	# Molded flat rubber boot soles and trim sleeve cuffs.
	for side in [-1, 1]:
		var leg_parent: Node3D = person.get_node_or_null("LegLeft" if side < 0 else "LegRight")
		var boot_rim := _mark_accessory(TownProps.molded_limb(leg_parent if leg_parent else outfit, Vector3(0 if leg_parent else side * 0.22, -0.685 if leg_parent else 0.035, -0.10), 0.185, 0.285, 0.07, Color("4f4239"), 0.02, 0.024, 0.96, 1.0))
		boot_rim.name = "BootSole" + ("L" if side < 0 else "R")
		var arm: Node3D = person.get_node_or_null("ArmLeft" if side < 0 else "ArmRight")
		if arm:
			var cuff := _mark_accessory(_torus(arm, Vector3(0, -0.495, 0), 0.122, 0.146, shirt.lightened(0.14)))
			cuff.name = "SleeveCuff"

	# Style-specific sculpted single-piece hairpieces, headgear, glasses and snug clothes.
	match style:
		"maya":
			# Single-piece molded auburn bob; her raincoat pockets are printed.
			TownProps.molded_hair(head_details, Vector3.ZERO, hair, "bob")
		"leo":
			# Round dark glasses, single-piece molded curly hair, neat sculpted beard and snug barbecue apron.
			_add_glasses(head_details, Color("3c474d"))
			TownProps.molded_hair(head_details, Vector3.ZERO, hair, "curly")
			ToyFace.beard(head_details, hair)
			_add_apron(outfit, Color("c96f55"))
		"june":
			# Round green glasses; her pearls are printed (June's sleek bun hair is built into person_bun).
			_add_glasses(head_details, Color("5a8d73"))
			var band := _torus(head_details, Vector3(0, 0.555, 0.10), 0.115, 0.185, Color("d9b579"))
			band.rotation.x = 0.16
		"oliver":
			# Single-piece sculpted sandy wave hair; the cream lapels are printed.
			TownProps.molded_hair(head_details, Vector3.ZERO, hair, "wavy")
		"rowan":
			# Molded brass collar kerchief and moustache (Rowan's cap lives on northline_railway.gd).
			ToyFace.moustache(head_details, Color("694f3f"))
			TownProps.cap_strap(head_details, 0.70, 0.045, Color("d9b579"))
			var kerchief := _torus(outfit, Vector3(0, 1.46, 0), 0.185, 0.285, Color("d9b579"))
			kerchief.scale = Vector3(1.0, 0.92, 0.84)
		"kit":
			_add_cap(head_details, Color("d47157"), Color("f3e5c7"))
		"sami":
			_add_cap(head_details, Color("eee2c5"), Color("c86b56"))
			_add_apron(outfit, Color("f1e6cd"))
		"nora":
			_add_beanie(head_details, Color("c5807b"), Color("f3e8d2"))
			_add_scarf(outfit, Color("e6c17b"))
		"quinn":
			_add_cap(head_details, Color("cd7058"), Color("f4e5be"))
			_add_goggles(head_details, Color("3c5664"), Color("f4e5be"), Color("8cc4d6"))
		"piper":
			_add_cap(head_details, Color("405b67"), Color("f4e5be"))
			var trim := _torus(outfit, Vector3(0, 1.44, 0), 0.18, 0.28, Color("cd7058"))
			trim.scale = Vector3(1.0, 0.92, 0.84)
		"elsa":
			# Single-piece bob flowing cleanly out from underneath the molded knit beanie!
			TownProps.molded_hair(head_details, Vector3.ZERO, hair, "under_beanie")
			_add_beanie(head_details, Color("4f949a"), Color("f4ebd8"))
			_add_scarf(outfit, Color("d97762"))
		"bram":
			ToyFace.beard(head_details, Color("c5c3b8"), 0.10)
			# It catches light the beard does not, so a flatter, deeper tone matches them.
			ToyFace.moustache(head_details, Color("a5a39a"), 0.22, 0.046, 0.042)
			var neck_trim := _torus(outfit, Vector3(0, 1.47, 0), 0.19, 0.30, Color("b84b44"))
			neck_trim.scale = Vector3(1.0, 0.92, 0.84)
		"astrid":
			TownProps.molded_hair(head_details, Vector3.ZERO, hair, "long")
			_add_earmuffs(head_details, Color("d9a34a"), Color("b88233"))
			_add_scarf(outfit, Color("efe3c9"))
		"torsten":
			_add_beanie(head_details, Color("354c63"), Color("354c63"), false)
			ToyFace.moustache(head_details, Color("cfa060"))
			var fur_collar := _torus(outfit, Vector3(0, 1.47, 0), 0.195, 0.33, Color("f3ead6"))
			fur_collar.scale = Vector3(1.0, 0.92, 0.84)
		"winter_skater", "winter_villager":
			if int(absf(person.position.x * 7 + person.position.z * 13)) % 2 == 0:
				_add_beanie(head_details, accent, Color("f4ecd8"))
			else:
				_add_earmuffs(head_details, accent, accent.darkened(0.22))
			_add_scarf(outfit, accent.lightened(0.18))
			if style == "winter_skater":
				_add_ice_skates(person)
		"spectator":
			var variant := int(absf(person.position.x * 11 + person.position.z * 5)) % 4
			if variant == 0: _add_cap(head_details, Color("d47157"), Color("f3e5c7"))
			elif variant == 1: _add_cap(head_details, Color("5c8fa3"), Color("f3e5c7"))
			elif variant == 2:
				TownProps.molded_hair(head_details, Vector3.ZERO, hair, "bob")
		"operator":
			_add_cap(head_details, Color("3b525c"), Color("3b525c"))
			_add_earmuffs(head_details, Color("3a474f"), Color("2a343b"))
		_:
			var variant := int(absf(person.position.x * 9 + person.position.z * 7)) % 4
			if variant == 0: _add_cap(head_details, shirt.darkened(0.18), Color("f1e5ca"))
			elif variant == 1: _add_scarf(outfit, shirt.lightened(0.24))
			elif variant == 2:
				TownProps.molded_hair(head_details, Vector3.ZERO, hair, "bob")

	TownProps.soften_toy_shine(head_details)
	TownProps.soften_toy_shine(outfit)

static func _waist_band(outfit: Node3D, y: float, rx: float, rz: float, height: float, color: Color) -> MeshInstance3D:
	return TownProps.molded_limb(outfit, Vector3(0, y, 0), rx, rz, height, color, height * 0.42, height * 0.42)

# Cloth wrapped on the torso between two heights. Width is a half angle at each
# height; every edge rounds down onto the coat, so nothing hangs in the air.
static func _torso_cloth(outfit: Node3D, key: String, top: float, bottom: float, width: Callable, middle: Callable, lift: float, color: Color) -> void:
	if not cloth_meshes.has(key):
		var rows := 28
		var columns := 36
		var grid: Array = []
		for r in rows + 1:
			var row: Array = []
			var v := float(r) / rows
			# Closer rows near the hems keep their rounding smooth.
			v = lerpf(v, 0.5 - 0.5 * cos(v * PI), 0.8)
			var y := lerpf(top, bottom, v)
			for c in columns + 1:
				var u := lerpf(-1.0, 1.0, float(c) / columns)
				u = lerpf(u, sin(u * PI * 0.5), 0.8)
				var half: float = width.call(y)
				var edge := minf((1.0 - absf(u)) * half * 0.40, minf(top - y, y - bottom))
				var round_over := clampf(edge / 0.030, 0.0, 1.0)
				row.append(ToyClothes.on_coat(float(middle.call(y)) + u * half, y, lerpf(-0.012, lift, sqrt(1.0 - pow(1.0 - round_over, 2.0)))))
			grid.append(row)
		cloth_meshes[key] = ToyFace.patch(grid)
	var node := MeshInstance3D.new()
	node.mesh = cloth_meshes[key]
	# Cloth stays matt, so its hems do not flash white like plastic edges.
	var paint_key := "cloth_" + str(color)
	if not cloth_paint.has(paint_key):
		var paint := TownProps.material(color).duplicate() as StandardMaterial3D
		paint.clearcoat_enabled = false
		paint.roughness = 0.75
		paint.metallic_specular = 0.25
		cloth_paint[paint_key] = paint
	node.material_override = cloth_paint[paint_key]
	outfit.add_child(node)

# Cook's apron: a bib that flares into a skirt round the hips, a neck strap over
# each shoulder, one wide pocket, and ties that knot behind.
static func _add_apron(outfit: Node3D, color: Color) -> void:
	var centred := func(_y: float) -> float: return 0.0
	for side in [-1, 1]:
		_torso_cloth(outfit, "apron_strap_%d" % side, 1.52, 1.29, func(_y: float) -> float: return 0.10, func(y: float) -> float: return side * lerpf(0.50, 0.66, (y - 1.29) / 0.23), 0.030, color.darkened(0.16))
	_waist_band(outfit, 0.99, 0.482, 0.330, 0.075, color.darkened(0.16))
	_torso_cloth(outfit, "apron", 1.41, 0.60, func(y: float) -> float: return lerpf(1.16, 0.62, smoothstep(0.96, 1.20, y)), centred, 0.078, color)
	ToyClothes.apron_pocket(outfit, color, 0.078)
	for side in [-1, 1]:
		var loop := TownProps.ball(outfit, Vector3(side * 0.095, 1.0, 0.345), Vector3(0.19, 0.11, 0.07), color.darkened(0.16))
		loop.rotation.z = side * 0.35
		var tie := TownProps.molded_limb(outfit, Vector3(side * 0.055, 0.87, 0.345), 0.032, 0.018, 0.24, color.darkened(0.16), 0.016, 0.016)
		tie.rotation.z = side * 0.22
	TownProps.ball(outfit, Vector3(0, 1.0, 0.355), Vector3(0.08, 0.09, 0.08), color)

static func _add_glasses(head: Node3D, frame_color: Color) -> void:
	for side in [-1, 1]:
		var rim := _torus(head, Vector3(side * 0.205, 0.04, -0.435), 0.095, 0.125, frame_color)
		rim.rotation.x = PI * 0.5
	var bridge := _capsule(head, Vector3(0, 0.04, -0.44), 0.017, 0.14, frame_color)
	bridge.rotation.z = PI * 0.5

static func _add_cap(head: Node3D, crown: Color, trim: Color) -> void:
	# Brim and crown share one colour, so they read as a single molded cap.
	TownProps.molded_hat(head, Vector3.ZERO, crown, "cap")
	TownProps.molded_hat(head, Vector3.ZERO, crown, "cap_visor")
	TownProps.ball(head, Vector3(0, 0.70, 0), Vector3(0.12, 0.06, 0.12), trim)

# One wide racing lens in a soft frame, molded to the crown it rests on.
static func _add_goggles(head: Node3D, frame: Color, strap: Color, lens: Color) -> void:
	TownProps.cap_strap(head, 0.86, 0.080, strap)
	TownProps.cap_print(head, "goggle_frame", 0.86, Vector2(0.98, 0.250), -0.02, 0.110, frame, 3.2)
	TownProps.cap_print(head, "goggle_lens", 0.86, Vector2(0.80, 0.165), 0.04, 0.066, lens, 3.2)

static func _add_beanie(head: Node3D, knit: Color, pom: Color, with_pom: bool = true) -> void:
	TownProps.molded_hat(head, Vector3.ZERO, knit, "beanie")
	TownProps.molded_hat(head, Vector3.ZERO, knit.lightened(0.12), "beanie_cuff")
	if with_pom:
		TownProps.ball(head, Vector3(0, 0.74, 0.04), Vector3.ONE * 0.25, pom)

static func _add_earmuffs(head: Node3D, fluff: Color, band: Color) -> void:
	var arch := _torus(head, Vector3(0, 0.07, 0.01), 0.555, 0.608, band)
	arch.rotation.x = PI * 0.5
	arch.scale = Vector3(1.0, 0.96, 1.0)
	for side in [-1, 1]:
		TownProps.ball(head, Vector3(side * 0.58, 0.0, 0.01), Vector3(0.24, 0.29, 0.27), fluff)

static func _add_scarf(outfit: Node3D, color: Color) -> void:
	var ring := _torus(outfit, Vector3(0, 1.48, 0), 0.195, 0.34, color)
	ring.scale = Vector3(1.0, 0.95, 0.84)
	var tail := TownProps.molded_limb(outfit, Vector3(0.16, 1.18, -0.322), 0.095, 0.042, 0.46, color, 0.04, 0.04)
	tail.rotation.z = 0.12
	var tail2 := TownProps.molded_limb(outfit, Vector3(-0.04, 1.24, -0.332), 0.085, 0.038, 0.34, color.darkened(0.08), 0.036, 0.036)
	tail2.rotation.z = -0.08

static func _add_ice_skates(person: Node3D) -> void:
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color("dde8f0")
	blade_mat.metallic = 0.72
	blade_mat.roughness = 0.18
	blade_mat.metallic_specular = 0.92
	blade_mat.set_meta("toy_finish", true)
	for side in [-1, 1]:
		var leg_parent: Node3D = person.get_node_or_null("LegLeft" if side < 0 else "LegRight")
		var parent_node: Node3D = leg_parent if leg_parent else person
		var y_off: float = -0.72 if leg_parent else 0.0
		var x_off: float = 0.0 if leg_parent else float(side) * 0.22
		var skate := _mark_accessory(Node3D.new())
		skate.name = "IceSkateL" if side < 0 else "IceSkateR"
		skate.position = Vector3(x_off, y_off, 0.0)
		parent_node.add_child(skate)
		# Crisp white skate boot upper + dark midsole.
		TownProps.molded_limb(skate, Vector3(0, 0.12, -0.10), 0.188, 0.29, 0.23, Color("f4f1e8"), 0.095, 0.03, 0.92, 1.03)
		TownProps.molded_limb(skate, Vector3(0, 0.02, -0.10), 0.192, 0.295, 0.055, Color("3c4c57"), 0.015, 0.015)
		# Two metallic blade stanchions underneath the boot.
		for sz in [-0.24, 0.04]:
			var post := TownProps.molded_limb(skate, Vector3(0, -0.04, sz), 0.032, 0.048, 0.09, Color("c2d2dc"), 0.012, 0.012)
			post.material_override = blade_mat
		# Gleaming steel runner blade + upturned front toe-pick curl!
		var runner := TownProps.box(skate, Vector3(0, -0.092, -0.12), Vector3(0.042, 0.062, 0.64), Color("dde8f0"))
		runner.material_override = blade_mat
		var toe_curl := TownProps.box(skate, Vector3(0, -0.068, -0.43), Vector3(0.042, 0.052, 0.13), Color("dde8f0"))
		toe_curl.rotation.x = 0.58
		toe_curl.material_override = blade_mat

# Upgrade legacy baked Maple Bay people (in maple_bay.tscn) so Original (0%)
# mode also gets the injection-molded single-piece hair, flush shoulders, and limbs.
static func upgrade_baked_person_limbs(person: Node3D) -> void:
	if not is_instance_valid(person) or person.get_meta("limbs_upgraded", false): return
	person.set_meta("limbs_upgraded", true)
	var found_hair_color := Color.TRANSPARENT
	var has_bun := false
	var shirt := Color("ecb354")
	for child in person.get_children():
		if not child is MeshInstance3D: continue
		var mat := child.get_active_material(0) as StandardMaterial3D
		if not mat: continue
		var p: Vector3 = child.position
		if absf(absf(p.x) - 0.22) < 0.02 and absf(p.y - 0.40) < 0.05:
			var leg := TownProps.molded_limb(person, Vector3(p.x, 0.42, 0), 0.145, 0.16, 0.68, mat.albedo_color, 0.11, 0.045, 1.02, 0.96)
			leg.name = child.name
			child.queue_free()
		elif absf(absf(p.x) - 0.22) < 0.02 and absf(p.y - 0.10) < 0.04:
			var shoe := TownProps.molded_limb(person, Vector3(p.x, 0.11, -0.10), 0.175, 0.275, 0.22, mat.albedo_color, 0.105, 0.032, 0.90, 1.04)
			shoe.name = child.name
			child.queue_free()
		elif p.distance_to(Vector3(0, 1.03, 0)) < 0.03:
			var torso := TownProps.molded_limb(person, Vector3(0, 1.03, 0), 0.45, 0.30, 1.00, mat.albedo_color, 0.145, 0.10, 0.94, 1.04)
			torso.name = child.name
			shirt = mat.albedo_color
			child.queue_free()
		elif p.distance_to(Vector3(0, 2.29, 0.06)) < 0.05:
			found_hair_color = mat.albedo_color
			child.queue_free()
		elif absf(absf(p.x) - 0.34) < 0.04 and absf(p.y - 2.32) < 0.05:
			child.queue_free()
		elif p.distance_to(Vector3(0, 2.57, 0.10)) < 0.05:
			has_bun = true
			child.queue_free()
	if found_hair_color.a > 0.0:
		var hair_node := TownProps.molded_hair(person, Vector3(0, 1.94, 0), found_hair_color, "bun" if has_bun else "classic")
		hair_node.name = "Hair"
	for side_idx in 2:
		var side := -1 if side_idx == 0 else 1
		var arm: Node3D = person.get_node_or_null("ArmLeft" if side < 0 else "ArmRight")
		if not arm: continue
		arm.position = Vector3(side * 0.445, 1.32, 0)
		arm.rotation.z = side * 0.065
		for child in arm.get_children():
			if not child is MeshInstance3D or child.get_meta("blend_accessory", false): continue
			var mat := child.get_active_material(0) as StandardMaterial3D
			if not mat: continue
			if absf(child.position.y + 0.28) < 0.06:
				var pin := TownProps.molded_limb(arm, Vector3(-side * 0.055, -0.065, 0), 0.095, 0.105, 0.18, mat.albedo_color, 0.055, 0.055)
				pin.rotation.z = PI * 0.5
				var sleeve := TownProps.molded_limb(arm, Vector3(0, -0.25, 0), 0.135, 0.145, 0.58, mat.albedo_color, 0.10, 0.04, 0.96, 1.0)
				sleeve.name = child.name
				child.queue_free()
			elif absf(child.position.y + 0.62) < 0.06:
				var hand := TownProps.molded_limb(arm, Vector3(0, -0.58, 0), 0.102, 0.11, 0.18, mat.albedo_color, 0.042, 0.082)
				hand.name = child.name
				child.queue_free()
	var head := person.get_node_or_null("Head") as MeshInstance3D
	if head == null:
		for child in person.get_children():
			if child is MeshInstance3D and child.position.distance_to(ToyFace.HEAD_AT) < 0.02 and child.mesh is SphereMesh: head = child
	ToyFace.print_on(person, (head.get_active_material(0) as StandardMaterial3D).albedo_color if head else Color("d9a17b"))
	ToyClothes.print_on(person, shirt)
	TownProps.soften_toy_shine(person)

static func set_face_reaction(person: Node3D, active: bool, happy: bool = false) -> void:
	if is_instance_valid(person): ToyFace.react(person, active, happy)

# Sculpted toy Pippin (cat): preserves 4 MeshInstance3D paws at y=0.2 for ladder climbing.
static func upgrade_cat(cat: Node3D) -> void:
	if not is_instance_valid(cat) or cat.get_meta("toy_upgraded", false): return
	cat.set_meta("toy_upgraded", true)
	_clear_mesh_children(cat)
	var fur := Color("edc382")
	var cream := Color("f8ebd0")
	var pink := Color("e8a19c")
	var collar := Color("569da3")

	# Arched plush toy body + soft cream chest bib.
	TownProps.ball(cat, Vector3(0, 0.54, 0.04), Vector3(0.52, 0.56, 0.96), fur)
	TownProps.ball(cat, Vector3(0, 0.48, -0.34), Vector3(0.38, 0.40, 0.36), cream)
	# Rounded paws at y = 0.20 so game.gd automatically collects them into cat_paws.
	for x in [-0.17, 0.17]:
		for z in [-0.28, 0.28]:
			var paw := _capsule(cat, Vector3(x, 0.20, z), 0.095, 0.40, fur)
			paw.name = "CatPaw"
			TownProps.ball(paw, Vector3(0, -0.14, -0.04), Vector3(0.17, 0.10, 0.22), cream)

	# Collar + little gold bell.
	_torus(cat, Vector3(0, 0.67, -0.34), 0.15, 0.22, collar).rotation.x = 0.45
	TownProps.ball(cat, Vector3(0, 0.55, -0.52), Vector3.ONE * 0.12, Color("f0c659"))

	# Sculpted head, muzzle cushions, pink nose, expressive eyes and pink-lined ears.
	var head := Node3D.new()
	head.name = "CatHead"
	head.set_meta("toy_sculpt", true)
	cat.add_child(head)
	head.position = Vector3(0, 0.88, -0.42)
	TownProps.ball(head, Vector3.ZERO, Vector3(0.62, 0.56, 0.56), fur)
	for side in [-1, 1]:
		# Pointed ear + pink inner ear.
		var ear := TownProps.cylinder(head, Vector3(side * 0.20, 0.30, 0.02), 0.13, 0.26, fur, 0.02)
		ear.rotation.z = -side * 0.20
		var inner := TownProps.cylinder(head, Vector3(side * 0.19, 0.29, -0.03), 0.075, 0.18, pink, 0.015)
		inner.rotation.z = -side * 0.20
		# Glossy eye + white catchlight.
		TownProps.ball(head, Vector3(side * 0.14, 0.05, -0.25), Vector3(0.105, 0.125, 0.06), Color("283f46"))
		TownProps.ball(head, Vector3(side * 0.14 - 0.02, 0.08, -0.285), Vector3.ONE * 0.032, Color("fff5dc"))
		# Muzzle cheek cushions.
		TownProps.ball(head, Vector3(side * 0.075, -0.07, -0.25), Vector3(0.16, 0.12, 0.12), cream)
	TownProps.ball(head, Vector3(0, -0.02, -0.30), Vector3(0.08, 0.06, 0.05), pink)

	# Curved upright S-tail.
	var tail := Node3D.new()
	tail.name = "TailPivot"
	tail.set_meta("toy_sculpt", true)
	cat.add_child(tail)
	tail.position = Vector3(0, 0.62, 0.44)
	var seg1 := _capsule(tail, Vector3(0, 0.16, 0.14), 0.075, 0.42, fur)
	seg1.rotation.x = 0.72
	var seg2 := _capsule(tail, Vector3(0, 0.42, 0.24), 0.07, 0.38, fur)
	seg2.rotation.x = -0.18
	TownProps.ball(tail, Vector3(0, 0.58, 0.20), Vector3(0.14, 0.14, 0.14), cream)
	TownProps.soften_toy_shine(cat)
	TownProps.weld_parts(head)
	TownProps.weld_parts(tail)

# Sculpted toy Biscuit (dog) with floppy ears, wagging tail, snout and gradual mud spots.
static func upgrade_dog(dog: Node3D) -> void:
	if not is_instance_valid(dog) or dog.get_meta("toy_upgraded", false): return
	dog.set_meta("toy_upgraded", true)
	_clear_mesh_children(dog)
	var muddy := Color("876445")
	var dark_mud := Color("694b33")
	var fur_parts: Array[MeshInstance3D] = []
	var mud_parts: Array[MeshInstance3D] = []

	# Plump puppy body + chest.
	fur_parts.append(TownProps.ball(dog, Vector3(0, 0.54, 0.04), Vector3(0.84, 0.72, 1.32), muddy))
	fur_parts.append(TownProps.ball(dog, Vector3(0, 0.50, -0.46), Vector3(0.62, 0.56, 0.54), muddy))
	# Rounded stubby legs with cute paws.
	for x in [-0.24, 0.24]:
		for z in [-0.36, 0.36]:
			var leg := _capsule(dog, Vector3(x, 0.23, z), 0.125, 0.46, muddy)
			fur_parts.append(leg)
			fur_parts.append(TownProps.ball(dog, Vector3(x, 0.08, z - 0.06), Vector3(0.24, 0.14, 0.30), muddy))

	# Coral collar + gold ID tag.
	_torus(dog, Vector3(0, 0.72, -0.46), 0.21, 0.30, Color("d46b57")).rotation.x = 0.42
	TownProps.ball(dog, Vector3(0, 0.56, -0.71), Vector3.ONE * 0.14, Color("efc660"))

	# Sculpted head with snout, button nose, tiny pink tongue and floppy ears.
	var head := Node3D.new()
	head.name = "DogHead"
	head.set_meta("toy_sculpt", true)
	dog.add_child(head)
	head.position = Vector3(0, 0.90, -0.58)
	fur_parts.append(TownProps.ball(head, Vector3.ZERO, Vector3(0.68, 0.62, 0.64), muddy))
	fur_parts.append(TownProps.ball(head, Vector3(0, -0.08, -0.32), Vector3(0.38, 0.28, 0.36), muddy))
	TownProps.ball(head, Vector3(0, -0.02, -0.49), Vector3(0.16, 0.12, 0.11), Color("2d3134"))
	var tongue := TownProps.ball(head, Vector3(0, -0.19, -0.42), Vector3(0.12, 0.13, 0.06), Color("e58486"))
	tongue.rotation.x = -0.32
	for side in [-1, 1]:
		TownProps.ball(head, Vector3(side * 0.17, 0.08, -0.28), Vector3(0.11, 0.13, 0.06), Color("26353b"))
		TownProps.ball(head, Vector3(side * 0.17 - 0.02, 0.11, -0.315), Vector3.ONE * 0.036, Color("fff4db"))
		# Pivoted floppy ears.
		var ear := Node3D.new()
		ear.name = "EarLeft" if side < 0 else "EarRight"
		head.add_child(ear)
		ear.position = Vector3(side * 0.30, 0.14, 0.02)
		var flap := _capsule(ear, Vector3(side * 0.06, -0.17, 0.02), 0.12, 0.42, Color("6c4d35"))
		flap.rotation.z = side * 0.28
		flap.scale = Vector3(0.75, 1.0, 1.15)
		fur_parts.append(flap)

	# Pivoted wagging tail.
	var tail := Node3D.new()
	tail.name = "TailPivot"
	tail.set_meta("toy_sculpt", true)
	dog.add_child(tail)
	tail.position = Vector3(0, 0.72, 0.58)
	var wag := _capsule(tail, Vector3(0, 0.18, 0.16), 0.095, 0.46, muddy)
	wag.rotation.x = 0.78
	fur_parts.append(wag)

	# Mud patches that shrink away as the player washes Biscuit.
	for spec in [
		[Vector3(0.32, 0.62, 0.05), Vector3(0.28, 0.24, 0.38)],
		[Vector3(-0.30, 0.56, 0.22), Vector3(0.26, 0.24, 0.32)],
		[Vector3(0.10, 0.82, 0.14), Vector3(0.32, 0.18, 0.36)],
		[Vector3(-0.18, 0.66, -0.22), Vector3(0.26, 0.22, 0.28)],
		[Vector3(0.22, 0.32, -0.36), Vector3(0.22, 0.22, 0.22)],
		[Vector3(-0.24, 0.30, 0.36), Vector3(0.22, 0.22, 0.22)],
	]:
		var spot := TownProps.ball(dog, spec[0], spec[1], dark_mud)
		spot.set_meta("mud_base_scale", spec[1])
		mud_parts.append(spot)

	dog.set_meta("dog_fur_parts", fur_parts)
	dog.set_meta("dog_mud_parts", mud_parts)
	TownProps.soften_toy_shine(dog)

static func set_dog_clean(dog: Node3D, progress: float) -> void:
	if not is_instance_valid(dog): return
	var p := clampf(progress, 0.0, 1.0)
	var coat := Color("876445").lerp(Color("e9c58b"), p)
	var ear_coat := Color("6c4d35").lerp(Color("cf9c61"), p)
	var fur_parts: Array = dog.get_meta("dog_fur_parts", [])
	for part in fur_parts:
		if not is_instance_valid(part): continue
		var is_ear := part.get_parent() != null and str(part.get_parent().name).begins_with("Ear")
		part.material_override = TownProps.material(ear_coat if is_ear else coat)
	var mud_parts: Array = dog.get_meta("dog_mud_parts", [])
	for spot in mud_parts:
		if not is_instance_valid(spot): continue
		var base: Vector3 = spot.get_meta("mud_base_scale", Vector3.ONE * 0.2)
		spot.visible = p < 0.96
		spot.scale = base * maxf(0.01, 1.0 - p * 1.05)

# Upgraded sculpted songbird keeping exact TownLife dictionary keys and animation poses.
static func build_bird(parent: Node3D, index: int, winter: bool = false) -> Dictionary:
	var palettes: Array[Dictionary] = [
		{"back": Color("647b7c"), "belly": Color("efe6cf"), "head": Color("e6dec5"), "wing": Color("d0d6c2"), "tip": Color("475d63"), "beak": Color("d9a354")},
		{"back": Color("7d6658"), "belly": Color("e2855e"), "head": Color("70584b"), "wing": Color("9b8373"), "tip": Color("54423a"), "beak": Color("d7a14f")},
		{"back": Color("5c8294"), "belly": Color("e9d48b"), "head": Color("4b6f82"), "wing": Color("7fa5b5"), "tip": Color("3d5664"), "beak": Color("d8a457")},
	]
	if winter:
		palettes = [
			{"back": Color("c94e45"), "belly": Color("df665b"), "head": Color("bf433b"), "wing": Color("9e3833"), "tip": Color("3b3332"), "beak": Color("e8a649")},
			{"back": Color("d9e4e8"), "belly": Color("f6f9fa"), "head": Color("eef3f5"), "wing": Color("9eb4be"), "tip": Color("566e79"), "beak": Color("df9f4f")},
			{"back": Color("5e8094"), "belly": Color("f0e8d4"), "head": Color("4d6d82"), "wing": Color("7c9fb0"), "tip": Color("3a5160"), "beak": Color("e0a454")},
		]
	var pal: Dictionary = palettes[index % palettes.size()]
	var bird := Node3D.new()
	bird.set_meta("toy_arrival", "fade")
	parent.add_child(bird)
	var body := Node3D.new()
	bird.add_child(body)
	# Plump teardrop body + soft contrasting breast patch + layered fanned tail.
	TownProps.ball(body, Vector3(0, 0.175, 0.03), Vector3(0.24, 0.27, 0.39), pal.back)
	TownProps.ball(body, Vector3(0, 0.145, -0.025), Vector3(0.21, 0.22, 0.30), pal.belly)
	for side in [-1, 0, 1]:
		var tail := TownProps.ball(body, Vector3(side * 0.042, 0.16, 0.25), Vector3(0.085, 0.045, 0.22), pal.tip if side == 0 else pal.back)
		tail.rotation = Vector3(0.28, side * 0.18, 0)
	# Sculpted head with tiny crest, conical tapered beak and gleaming eyes.
	var head := Node3D.new()
	body.add_child(head)
	head.position = Vector3(0, 0.21, -0.10)
	TownProps.ball(head, Vector3(0, 0.035, -0.06), Vector3(0.195, 0.195, 0.22), pal.head)
	var crest := TownProps.cylinder(head, Vector3(0, 0.135, -0.02), 0.055, 0.09, pal.back, 0.01)
	crest.rotation.x = 0.45
	var beak := TownProps.cylinder(head, Vector3(0, 0.01, -0.185), 0.036, 0.115, pal.beak, 0.006)
	beak.rotation.x = -PI * 0.5
	for side in [-1, 1]:
		TownProps.ball(head, Vector3(side * 0.076, 0.058, -0.119), Vector3(0.038, 0.042, 0.036), Color("233742"))
		TownProps.ball(head, Vector3(side * 0.081, 0.070, -0.136), Vector3.ONE * 0.014, Color("fff7e3"))
	var legs: Array[Node3D] = []
	for side in [-1, 1]:
		var leg := Node3D.new()
		bird.add_child(leg)
		leg.position = Vector3(side * 0.055, 0.06, 0.035)
		_capsule(leg, Vector3.ZERO, 0.014, 0.10, pal.beak)
		for toe in [-0.25, 0.0, 0.25]:
			var foot := _capsule(leg, Vector3(toe * 0.05, -0.048, -0.025), 0.011, 0.065, pal.beak)
			foot.rotation = Vector3(PI * 0.5, toe, 0)
		legs.append(leg)
	var wings: Array[Node3D] = []
	var feathers: Array[MeshInstance3D] = []
	for side in [-1, 1]:
		var wing := Node3D.new()
		body.add_child(wing)
		wing.position = Vector3(side * 0.11, 0.185, 0.0)
		var feather := TownProps.ball(wing, Vector3(side * 0.20, 0, 0), Vector3(0.45, 0.05, 0.22), pal.wing)
		var tip := TownProps.ball(feather, Vector3(side * 0.26, 0.02, 0.04), Vector3(0.46, 0.92, 0.85), pal.tip)
		tip.name = "WingTip"
		feathers.append(feather)
		wings.append(wing)
	TownProps.soften_toy_shine(bird)
	# Only the head, legs, wings and wing tips move on their own.
	for leg in legs: TownProps.weld_parts(leg)
	TownProps.weld_parts(head)
	var moving: Array[Node3D] = [head]
	moving.append_array(wings)
	TownProps.weld_parts(body, moving)
	return {"node": bird, "body": body, "head": head, "legs": legs, "wings": wings, "feathers": feathers, "phase": index * 0.48, "open": 1.0}

# Folded, the dark tip covers the rear of the wing. Its flight position lies in
# almost the same surface as a folded wing, which made the two flicker together.
static func pose_wing_tip(feather: MeshInstance3D, side: float, open: float) -> void:
	var tip: MeshInstance3D = feather.get_node("WingTip")
	tip.position = Vector3(side * 0.30, -0.02, 0.20).lerp(Vector3(side * 0.26, 0.02, 0.04), open)
	tip.scale = Vector3(0.46, 0.74, 0.58).lerp(Vector3(0.46, 0.92, 0.85), open)

# Upgraded chunky wooden/vinyl toy pond duck with tucked wings, upturned tail and crest.
static func build_duck(parent: Node3D, at: Vector3, index: int) -> Node3D:
	var mallard := index % 3 == 1
	var body_col := Color("d6cbb4") if mallard else Color("efc86c")
	var head_col := Color("4f846b") if mallard else Color("efc86c")
	var wing_col := Color("8b7d69") if mallard else Color("e0b355")
	var bill_col := Color("e0964a")
	var duck := TownProps.toy_group(parent, at, "drop", "SwimmingDuck")
	# Plump curved body + upturned tail tuft.
	TownProps.ball(duck, Vector3(0, 0.02, 0.02), Vector3(0.86, 0.56, 1.02), body_col)
	var tail := TownProps.cylinder(duck, Vector3(0, 0.18, 0.48), 0.16, 0.30, wing_col, 0.04)
	tail.rotation.x = 0.72
	# Tucked sculpted wings on each flank.
	for side in [-1, 1]:
		var wing := TownProps.ball(duck, Vector3(side * 0.39, 0.08, 0.08), Vector3(0.22, 0.34, 0.62), wing_col)
		wing.rotation = Vector3(-0.14, side * 0.16, -side * 0.18)
	# Neck + rounded head + tiny crest + wide rounded bill + eyes with glint.
	if mallard:
		_torus(duck, Vector3(0, 0.24, -0.24), 0.12, 0.18, Color("f4efe3"))
	TownProps.ball(duck, Vector3(0, 0.36, -0.28), Vector3(0.46, 0.46, 0.48), head_col)
	TownProps.ball(duck, Vector3(0, 0.59, -0.24), Vector3(0.12, 0.12, 0.18), head_col)
	TownProps.ball(duck, Vector3(0, 0.31, -0.58), Vector3(0.28, 0.12, 0.30), bill_col)
	for side in [-1, 1]:
		TownProps.ball(duck, Vector3(side * 0.18, 0.41, -0.42), Vector3(0.085, 0.095, 0.065), Color("28383f"))
		TownProps.ball(duck, Vector3(side * 0.19, 0.435, -0.45), Vector3.ONE * 0.028, Color("fff7e3"))
	TownProps.soften_toy_shine(duck)
	return duck

# Adorable chunky toy Snowy Owl for the Frostpine Hollow ladder rescue!
static func build_owl(parent: Node3D, at: Vector3) -> Node3D:
	var owl := Node3D.new()
	owl.name = "SnowyOwl"
	owl.set_meta("toy_arrival", "drop")
	owl.set_meta("toy_kind", "Animal")
	parent.add_child(owl)
	owl.position = at
	var white := Color("f2f5f7")
	var frost := Color("d5e0e6")
	var amber := Color("e4a246")
	var scarf := Color("d46252")

	# Plump owl torso + snowy belly + little frost speckles.
	TownProps.ball(owl, Vector3(0, 0.56, 0.0), Vector3(0.68, 0.78, 0.62), white)
	TownProps.ball(owl, Vector3(0, 0.48, -0.14), Vector3(0.50, 0.56, 0.44), Color("fafcfd"))
	for speck in [Vector3(-0.14, 0.56, -0.32), Vector3(0.14, 0.54, -0.32), Vector3(0.0, 0.42, -0.34), Vector3(-0.12, 0.36, -0.30), Vector3(0.12, 0.36, -0.30)]:
		TownProps.ball(owl, speck, Vector3(0.08, 0.05, 0.04), frost)
	# Flappable tucked wings.
	for side in [-1, 1]:
		var wing := Node3D.new()
		wing.name = "WingLeft" if side < 0 else "WingRight"
		owl.add_child(wing)
		wing.position = Vector3(side * 0.31, 0.66, 0.02)
		var feather := TownProps.ball(wing, Vector3(side * 0.05, -0.18, 0.03), Vector3(0.20, 0.54, 0.44), frost)
		feather.rotation.z = side * 0.14
	# Cozy winter scarf around the owl's neck.
	_torus(owl, Vector3(0, 0.84, 0.0), 0.18, 0.30, scarf)
	var scarf_end := TownProps.box(owl, Vector3(0.18, 0.66, -0.25), Vector3(0.14, 0.32, 0.07), scarf)
	scarf_end.rotation.z = 0.20
	# Big round owl head, ear tufts, facial disc, golden-rimmed eyes and amber beak.
	TownProps.ball(owl, Vector3(0, 1.06, -0.02), Vector3(0.64, 0.54, 0.56), white)
	for side in [-1, 1]:
		var tuft := TownProps.cylinder(owl, Vector3(side * 0.24, 1.32, 0.02), 0.09, 0.18, frost, 0.015)
		tuft.rotation.z = -side * 0.35
		TownProps.ball(owl, Vector3(side * 0.15, 1.08, -0.25), Vector3(0.19, 0.19, 0.06), amber)
		TownProps.ball(owl, Vector3(side * 0.15, 1.08, -0.285), Vector3(0.115, 0.125, 0.05), Color("243038"))
		TownProps.ball(owl, Vector3(side * 0.15 - 0.025, 1.11, -0.31), Vector3.ONE * 0.036, Color("fff7e3"))
	var beak := TownProps.cylinder(owl, Vector3(0, 0.99, -0.32), 0.065, 0.14, amber, 0.01)
	beak.rotation.x = -PI * 0.44
	# Little clawed feet at y = 0.20.
	for side in [-1, 1]:
		var foot := _capsule(owl, Vector3(side * 0.15, 0.20, -0.04), 0.065, 0.20, amber)
		foot.name = "OwlFoot"
		foot.rotation.x = PI * 0.5
	var tail := TownProps.ball(owl, Vector3(0, 0.34, 0.30), Vector3(0.32, 0.12, 0.28), frost)
	tail.rotation.x = 0.45
	TownProps.soften_toy_shine(owl)
	return owl
