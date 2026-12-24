class_name TownProps
extends RefCounted

static var materials: Dictionary = {}
static var rounded_mesh: Mesh
static var sphere_mesh: SphereMesh
static var cylinder_meshes: Dictionary = {}
static var molded_meshes: Dictionary = {}
static var effect_shaders: Dictionary = {}
static var bake_scenery:=false
static var baked_files: Dictionary={}
static var toy_materials: Dictionary={}
static var softened_materials: Dictionary={}
static var welded_meshes: Dictionary={}
static var welded_finishes: Dictionary={}

static func model(path: String, parent: Node3D) -> Node3D:
	var optimized: String="res://assets/scenery/"+path.get_file().get_basename()+".scn"
	var source_path:=optimized if path.get_file().begins_with("tree_") and ResourceLoader.exists(optimized) else path
	var node: Node3D=load(source_path).instantiate()
	apply_toy_finish(node)
	if path.get_file().begins_with("tree_"): soften_toy_shine(node)
	parent.add_child(node)
	return node

static func collider(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	parent.add_child(body)
	body.position=pos
	var c:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	c.shape=shape
	body.add_child(c)
	return body

static func material(color: Color, glow: bool = false) -> StandardMaterial3D:
	var key := str(color) + str(glow)
	if materials.has(key): return materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	var dark:=maxf(color.r,maxf(color.g,color.b))<.26
	m.roughness = .72 if dark else .38
	m.metallic_specular = 0.42
	m.clearcoat_enabled = not dark and not glow
	m.clearcoat = 0.28
	m.clearcoat_roughness = 0.30
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.4
	m.set_meta("toy_finish",true)
	materials[key] = m
	return m

# Share the same satin plastic palette across imported and procedural art.
# Surface overrides preserve source GLBs and keep colour batching available.
static func toy_finish(source: StandardMaterial3D) -> StandardMaterial3D:
	if source.get_meta("toy_finish",false): return source
	if toy_materials.has(source): return toy_materials[source]
	var paint:=source.duplicate() as StandardMaterial3D
	var dark:=maxf(source.albedo_color.r,maxf(source.albedo_color.g,source.albedo_color.b))<.26 and not source.vertex_color_use_as_albedo
	paint.roughness=.72 if dark else .34
	paint.metallic=minf(source.metallic,.12)
	paint.metallic_specular=.28 if dark else .42
	paint.clearcoat_enabled=not dark and not source.emission_enabled
	paint.clearcoat=.30
	paint.clearcoat_roughness=.28
	paint.set_meta("toy_finish",true)
	toy_materials[source]=paint
	return paint

static func apply_toy_finish(root: Node) -> void:
	if root is MeshInstance3D and root.mesh:
		if root.material_override is StandardMaterial3D:
			root.material_override=toy_finish(root.material_override)
		elif root.material_override==null:
			for surface in root.mesh.get_surface_count():
				var source: Material=root.get_active_material(surface)
				if source is StandardMaterial3D: root.set_surface_override_material(surface,toy_finish(source))
	for child in root.get_children(): apply_toy_finish(child)

# Trees and people retain the toy finish with ten percent gentler highlights.
static func soften_toy_shine(root: Node) -> void:
	if root is MeshInstance3D and root.mesh:
		for surface in root.mesh.get_surface_count():
			var source: Material=root.get_active_material(surface)
			if not source is StandardMaterial3D or source.get_meta("softened_toy_shine",false): continue
			if not softened_materials.has(source):
				var paint:=source.duplicate() as StandardMaterial3D
				paint.metallic_specular*=.9
				paint.clearcoat*=.9
				paint.set_meta("softened_toy_shine",true)
				softened_materials[source]=paint
			if root.material_override is StandardMaterial3D: root.material_override=softened_materials[source]
			else: root.set_surface_override_material(surface,softened_materials[source])
	for child in root.get_children(): soften_toy_shine(child)

static func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if rounded_mesh==null:
		var source: Node3D=load("res://assets/models/rounded_cube.glb").instantiate()
		rounded_mesh=source.get_child(0).mesh
		source.free()
	node.mesh = rounded_mesh
	node.scale=size
	node.material_override = material(color)
	parent.add_child(node)
	node.position = pos
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = Vector3.ONE
		shape.shape = bounds
		body.add_child(shape)
		node.add_child(body)
	return node

static func ball(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if sphere_mesh==null:
		sphere_mesh=SphereMesh.new()
		sphere_mesh.radial_segments=20
		sphere_mesh.rings=12
	node.mesh=sphere_mesh
	node.material_override = material(color)
	parent.add_child(node)
	node.position = pos
	node.scale = size
	return node

static func cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, top: float = -1) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var key:=Vector3(radius,height,top)
	if not cylinder_meshes.has(key):
		var mesh:=CylinderMesh.new()
		mesh.top_radius=radius if top<0 else top
		mesh.bottom_radius=radius
		mesh.height=height
		# Wide drums show their facets, so only they get a finer rim.
		mesh.radial_segments=40 if maxf(mesh.top_radius,radius)>=.45 else 20
		mesh.rings=0
		cylinder_meshes[key]=mesh
	node.mesh=cylinder_meshes[key]
	node.material_override = material(color)
	parent.add_child(node)
	node.position = pos
	return node

# Injection-molded toy limb / torso: straight or gently tapered cylindrical
# walls that keep full thickness toward the ends before rounding off cleanly
# with distinct top and bottom fillet radii (no sharp box corners or footballs).
static func molded_limb(parent: Node3D, pos: Vector3, rx: float, rz: float, height: float, color: Color, top_fillet: float = 0.08, bottom_fillet: float = 0.045, top_taper: float = 1.0, bottom_taper: float = 1.0, segments: int = 24) -> MeshInstance3D:
	var key := "%.4f_%.4f_%.4f_%.4f_%.4f_%.4f_%.4f_%d" % [rx, rz, height, top_fillet, bottom_fillet, top_taper, bottom_taper, segments]
	if not molded_meshes.has(key):
		var half_h := height * 0.5
		var tf := minf(top_fillet, minf(half_h * 0.85, minf(rx, rz) * top_taper * 0.92))
		var bf := minf(bottom_fillet, minf(half_h * 0.85, minf(rx, rz) * bottom_taper * 0.92))
		var profile: Array[Vector3] = [] # (radius_scale_x, y, radius_scale_z)
		var ring_normals: Array[Vector2] = [] # (radial_n, y_n)
		# Bottom center -> bottom fillet -> straight wall -> top fillet -> top center.
		profile.append(Vector3(0.0, -half_h, 0.0))
		ring_normals.append(Vector2(0.0, -1.0))
		var fillet_steps := 5
		var b_flat_x := maxf(0.002, rx * bottom_taper - bf)
		var b_flat_z := maxf(0.002, rz * bottom_taper - bf)
		for s in fillet_steps + 1:
			var a := -PI * 0.5 + (PI * 0.5) * float(s) / float(fillet_steps)
			var ca := cos(a)
			var sa := sin(a)
			profile.append(Vector3(b_flat_x + bf * ca, -half_h + bf + bf * sa, b_flat_z + bf * ca))
			ring_normals.append(Vector2(ca, sa))
		var t_flat_x := maxf(0.002, rx * top_taper - tf)
		var t_flat_z := maxf(0.002, rz * top_taper - tf)
		for s in fillet_steps + 1:
			var a := (PI * 0.5) * float(s) / float(fillet_steps)
			var ca := cos(a)
			var sa := sin(a)
			profile.append(Vector3(t_flat_x + tf * ca, half_h - tf + tf * sa, t_flat_z + tf * ca))
			ring_normals.append(Vector2(ca, sa))
		profile.append(Vector3(0.0, half_h, 0.0))
		ring_normals.append(Vector2(0.0, 1.0))

		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings := profile.size()
		for r in rings:
			var p := profile[r]
			var rn := ring_normals[r]
			for i in segments:
				var ang := float(i) * TAU / float(segments)
				var cx := cos(ang)
				var sz := sin(ang)
				var normal := Vector3(cx * rn.x / maxf(0.001, rx), rn.y, sz * rn.x / maxf(0.001, rz)).normalized()
				st.set_normal(normal)
				st.add_vertex(Vector3(p.x * cx, p.y, p.z * sz))
		for r in rings - 1:
			var row0 := r * segments
			var row1 := (r + 1) * segments
			for i in segments:
				var j := (i + 1) % segments
				var a := row0 + i
				var b := row0 + j
				var c := row1 + i
				var d := row1 + j
				if r > 0:
					st.add_index(a); st.add_index(b); st.add_index(c)
				if r < rings - 2:
					st.add_index(b); st.add_index(d); st.add_index(c)
		molded_meshes[key] = st.commit()
	var node := MeshInstance3D.new()
	node.mesh = molded_meshes[key]
	node.material_override = material(color)
	node.set_meta("sdf_kind", "cylinder")
	parent.add_child(node)
	node.position = pos
	return node

# Single-piece injection-molded toy hair shell (Lego/Playmobil style) that wraps
# smoothly outside the Head ellipsoid (0.505, 0.535, 0.440) with a rounded lip
# tucked cleanly inside the skull so zero skin or forehead horns ever poke out.
static func molded_hair(parent: Node3D, pos: Vector3, color: Color, style: String = "classic") -> MeshInstance3D:
	var key := "hair_" + style
	if not molded_meshes.has(key):
		const RX := 0.505
		const RY := 0.535
		const RZ := 0.440
		const SEG := 96
		const DOME_RINGS := 20
		const LIP_STEPS := 4
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var ring_pts: Array = []
		var total_rings := DOME_RINGS + LIP_STEPS + 2 # crown + dome + rounded lip + inner seal
		for r in total_rings:
			ring_pts.append([])

		for i in SEG:
			var phi := float(i) * TAU / float(SEG)
			var ang := wrapf(phi, -PI, PI) # 0 = front (-Z), +-PI/2 = sides, +-PI = back (+Z)
			var aabs := absf(ang)
			var sx := sin(phi)
			var sz := -cos(phi)

			var rim_alpha := 0.52
			var t_base := 0.11
			var flare_amp := 0.0
			var flip_y := 0.0
			var back_t := smoothstep(1.15, 2.05, aabs)
			# Combed locks: how many, how deep, and how strongly they wave.
			var locks := 18
			var groove := 0.022
			var wave := 0.35
			var ripple := 0.0
			var tips := 0.020
			match style:
				"classic", "bun":
					rim_alpha = lerpf(0.54, 0.27, smoothstep(0.35, 1.15, aabs))
					rim_alpha = lerpf(rim_alpha, -0.42, back_t)
					if style == "classic":
						rim_alpha -= 0.065 * sin(ang - 0.45) * exp(-ang * ang * 2.2)
					t_base = 0.112
					if style == "bun":
						# Combed up toward the bun.
						locks = 24
						wave = 0.0
						tips = 0.0
				"bob":
					# Continuous wrap-around molded bob framing cheeks and full back.
					rim_alpha = lerpf(0.45, -0.48, smoothstep(0.48, 1.12, aabs))
					rim_alpha = lerpf(rim_alpha, -0.54, smoothstep(1.40, 2.25, aabs))
					rim_alpha -= 0.055 * sin(ang - 0.48) * exp(-ang * ang * 2.6)
					t_base = 0.165
					flare_amp = 0.115 * smoothstep(0.65, 1.35, aabs)
					flip_y = -0.025 * smoothstep(0.75, 1.45, aabs)
					locks = 15
					groove = 0.105
					wave = 1.25
					ripple = 0.050
					tips = 0.095
				"long":
					# Smooth shoulder-length molded shell; gently tapered at temples for earmuffs.
					rim_alpha = lerpf(0.46, -0.60, smoothstep(0.50, 1.18, aabs))
					rim_alpha = lerpf(rim_alpha, -0.68, smoothstep(1.45, 2.30, aabs))
					rim_alpha -= 0.045 * sin(ang - 0.4) * exp(-ang * ang * 2.4)
					t_base = 0.158
					flare_amp = 0.095 * smoothstep(0.80, 1.65, aabs)
					locks = 18
					groove = 0.080
					wave = 0.9
					ripple = 0.030
					tips = 0.070
				"under_beanie":
					# Fits snugly under a beanie crown (t_base=0.125 < beanie 0.215) and flows
					# cleanly out around the cheeks and back below the beanie cuff!
					rim_alpha = lerpf(0.48, -0.50, smoothstep(0.60, 1.22, aabs))
					rim_alpha = lerpf(rim_alpha, -0.58, smoothstep(1.50, 2.25, aabs))
					t_base = 0.122
					flare_amp = 0.13 * smoothstep(0.72, 1.35, aabs)
					locks = 16
					groove = 0.080
					wave = 1.2
					ripple = 0.034
					tips = 0.075
				"curly":
					rim_alpha = lerpf(0.49, 0.30, smoothstep(0.35, 1.15, aabs))
					rim_alpha = lerpf(rim_alpha, -0.44, back_t)
					t_base = 0.165
					groove = 0.0
					tips = 0.0
				"wavy":
					rim_alpha = lerpf(0.50, 0.24, smoothstep(0.35, 1.15, aabs))
					rim_alpha = lerpf(rim_alpha, -0.43, back_t)
					rim_alpha -= 0.08 * sin(ang - 0.35) * exp(-ang * ang * 2.0)
					t_base = 0.145
					locks = 14
					groove = 0.042
					wave = 0.9
					tips = 0.045

			var turn := phi * locks * 0.5
			# Shorter over the brow, so the fringe stays tidy above the eyes.
			var fringe := smoothstep(0.35, 1.0, aabs)
			rim_alpha -= tips * lerpf(0.45, 1.0, fringe) * (_lock(turn, 1.0, wave) - 0.55)
			var rim_scale := 1.0
			for r in DOME_RINGS + 1:
				var u := float(r) / float(DOME_RINGS)
				var alpha := lerpf(PI * 0.5, rim_alpha, u)
				var ca := cos(alpha)
				var sa := sin(alpha)
				var t := t_base * (0.93 + 0.09 * sin(u * PI))
				if style == "bob" or style == "long" or style == "under_beanie":
					# Flare only below the upper crown so beanie/earmuffs fit cleanly above.
					var low_u := smoothstep(0.45, 1.0, u)
					t += flare_amp * low_u * low_u
				if style == "curly":
					# Rounded curls in staggered rows, fading out where they meet at the crown.
					var row := u * 6.0
					var stagger := PI * 0.5 * float(int(row) % 2)
					var curl := pow(absf(sin(phi * 6.0 + stagger)), 0.7) * pow(sin(fposmod(row, 1.0) * PI), 0.6)
					t += 0.090 * curl * smoothstep(0.10, 0.34, u)
				elif style == "wavy":
					var crest := exp(-pow(ang - 0.32, 2.0) * 3.8) * exp(-pow(u - 0.68, 2.0) * 7.5)
					t += 0.105 * crest
				if groove > 0.0:
					var body := smoothstep(0.06, 0.42, u)
					var fold := _lock(turn, u, wave)
					var fine := absf(sin((turn + wave * sin(u * 5.2)) * 3.0 + 0.7))
					t += groove * body * ((fold - 0.65) + 0.14 * (fine - 0.6))
					# Neighbouring locks swell at different heights, like loose curls.
					t += ripple * smoothstep(0.35, 0.75, u) * sin(u * 11.0 + floorf((turn + wave * sin(u * 5.2)) / PI) * 2.1) * fold
				var scale_r := 1.0 + t
				rim_scale = scale_r
				var px := RX * scale_r * ca * sx
				var py := RY * scale_r * sa + flip_y * smoothstep(0.65, 1.0, u)
				var pz := RZ * scale_r * ca * sz
				if style == "wavy":
					py += 0.055 * exp(-pow(ang - 0.32, 2.0) * 3.8) * exp(-pow(u - 0.68, 2.0) * 7.5)
				ring_pts[r].append(Vector3(px, py, pz))

			# Smooth rounded plastic lip rolling inward inside the head ellipsoid.
			var outer_scale := rim_scale
			var inner_scale := 0.93
			var mid_scale := (outer_scale + inner_scale) * 0.5
			var half_thick := (outer_scale - inner_scale) * 0.5
			for s in range(1, LIP_STEPS + 1):
				var la := float(s) * PI / float(LIP_STEPS)
				var alpha := rim_alpha - 0.048 * sin(la)
				var ca := cos(alpha)
				var sa := sin(alpha)
				var sr := mid_scale + half_thick * cos(la)
				var px := RX * sr * ca * sx
				var py := RY * sr * sa + flip_y * (0.5 + 0.5 * cos(la))
				var pz := RZ * sr * ca * sz
				ring_pts[DOME_RINGS + s].append(Vector3(px, py, pz))

			# Close underside cleanly inside head center.
			ring_pts[DOME_RINGS + LIP_STEPS + 1].append(Vector3(0.0, 0.06, 0.02))

		_emit_lathed_grid(st, ring_pts, SEG)

		# For June's bun style, integrate a smooth molded bun lobe right into the hair mesh!
		if style == "bun":
			_append_ellipsoid(st, Vector3(0.0, 0.655, 0.12), Vector3(0.235, 0.205, 0.235), 48, 18, 7)

		st.index()
		st.generate_normals()
		# Fine locks are only needed up close.
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		importer.generate_lods(60, 25, [])
		molded_meshes[key] = importer.get_mesh()

	var node := MeshInstance3D.new()
	node.mesh = molded_meshes[key]
	node.material_override = material(color)
	node.set_meta("no_sdf_blend", true)
	parent.add_child(node)
	node.position = pos
	return node

# A lock's rounded back (1) and the crease beside it (0), waving along its length.
static func _lock(turn: float, u: float, wave: float) -> float:
	return pow(absf(sin(turn + wave * sin(u * 5.2))), 0.65)

# Single-piece injection-molded cap or beanie dome strictly outside base hair
# (t_base = 0.205..0.215 vs base hair 0.112) so zero hair ever pokes through!
static func molded_hat(parent: Node3D, pos: Vector3, color: Color, style: String = "cap") -> MeshInstance3D:
	var key := "hat_" + style
	if not molded_meshes.has(key):
		const RX := 0.505
		const RY := 0.535
		const RZ := 0.440
		const SEG := 40
		const DOME_RINGS := 14
		const LIP_STEPS := 4
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		if style == "cap_visor":
			molded_meshes[key] = _cap_visor_mesh()
		else:
			var ring_pts: Array = []
			var total_rings := DOME_RINGS + LIP_STEPS + 2
			for r in total_rings:
				ring_pts.append([])
			var is_beanie := style == "beanie"
			var is_beanie_cuff := style == "beanie_cuff"
			for i in SEG:
				var phi := float(i) * TAU / float(SEG)
				var ang := wrapf(phi, -PI, PI)
				var aabs := absf(ang)
				var sx := sin(phi)
				var sz := -cos(phi)
				var rim_alpha := cap_rim(ang) if not is_beanie and not is_beanie_cuff else lerpf(0.33, -0.05, smoothstep(0.45, 2.4, aabs))
				var top_alpha := PI * 0.5 if not is_beanie_cuff else rim_alpha + 0.30
				var t_base := 0.21 if style == "cap" else (0.22 if is_beanie else 0.275)
				for r in DOME_RINGS + 1:
					var u := float(r) / float(DOME_RINGS)
					var alpha := lerpf(top_alpha, rim_alpha, u)
					var ca := cos(alpha)
					var sa := sin(alpha)
					var t := t_base
					if is_beanie:
						t += 0.03 * (1.0 - u)
					elif is_beanie_cuff:
						# Softly rounded folded knit cuff band around the beanie rim!
						t = 0.21 + 0.068 * sin(u * PI)
					elif style == "cap":
						# Crisp domed baseball/conductor crown.
						t += 0.045 * pow(1.0 - u, 1.4)
					var sr := 1.0 + t
					var py_lift := 0.035 if is_beanie else (0.025 if style == "cap" else 0.0)
					ring_pts[r].append(Vector3(RX * sr * ca * sx, RY * sr * sa + py_lift, RZ * sr * ca * sz))

				var outer_scale := 1.0 + (0.21 if is_beanie_cuff else t_base)
				var inner_scale := 0.96
				var mid_scale := (outer_scale + inner_scale) * 0.5
				var half_thick := (outer_scale - inner_scale) * 0.5
				for s in range(1, LIP_STEPS + 1):
					var la := float(s) * PI / float(LIP_STEPS)
					var alpha := rim_alpha - 0.04 * sin(la)
					var ca := cos(alpha)
					var sa := sin(alpha)
					var sr := mid_scale + half_thick * cos(la)
					var py_lift := 0.035 if is_beanie else (0.025 if style == "cap" else 0.0)
					ring_pts[DOME_RINGS + s].append(Vector3(RX * sr * ca * sx, RY * sr * sa + py_lift, RZ * sr * ca * sz))
				ring_pts[DOME_RINGS + LIP_STEPS + 1].append(Vector3(0.0, 0.20, 0.0))

			_emit_lathed_grid(st, ring_pts, SEG)
			st.index()
			st.generate_normals()
			molded_meshes[key] = st.commit()

	var node := MeshInstance3D.new()
	node.mesh = molded_meshes[key]
	node.material_override = material(color)
	node.set_meta("no_sdf_blend", true)
	parent.add_child(node)
	node.position = pos
	return node

# One cap: a domed crown whose brim grows out of it in a smooth fold. Goggles,
# badges and stripes use cap_point, so they always lie on the crown.
static func cap_rim(ang: float) -> float:
	return lerpf(0.50, 0.13, smoothstep(0.60, 2.2, absf(ang)))

static func cap_point(ang: float, alpha: float, lift: float = 0.0) -> Vector3:
	var rim := cap_rim(ang)
	var u := clampf((PI * 0.5 - alpha) / (PI * 0.5 - rim), 0.0, 1.0)
	var s := 1.21 + 0.045 * pow(1.0 - u, 1.4) + lift
	return Vector3(0.505 * s * cos(alpha) * sin(ang), 0.535 * s * sin(alpha) + 0.025, -0.440 * s * cos(alpha) * cos(ang))

static func _cap_visor_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 36
	var half := 1.16
	var grid: Array = []
	for i in segs + 1:
		var ang := lerpf(-half, half, float(i) / segs)
		var plan := pow(maxf(0.0, cos(ang / half * PI * 0.5)), 0.55)
		# Mostly forward, so the brim projects instead of flaring round the ears.
		var out := Vector3(sin(ang) * 0.42, 0, -1.0)
		var rim := cap_point(ang, cap_rim(ang))
		# Leave the crown tangentially above its rim, then sweep forward.
		var root := cap_point(ang, cap_rim(ang) + 0.20 * plan, -0.004)
		var tip := rim + out * 0.225 * plan + Vector3.DOWN * (0.022 * plan)
		var bend := rim + out * 0.030 * plan + Vector3.UP * 0.022 * plan
		var column: Array = []
		for k in 8:
			var t := float(k) / 7.0
			column.append(root.lerp(bend, t).lerp(bend.lerp(tip, t), t))
		# Rounded lip, then the underside back to the rim.
		var thick := 0.042 * plan
		column.append(tip + out * 0.014 * plan + Vector3.DOWN * thick * 0.30)
		column.append(tip + out * 0.012 * plan + Vector3.DOWN * thick * 0.72)
		column.append(tip + Vector3.DOWN * thick)
		column.append(rim.lerp(tip, 0.5) + Vector3.DOWN * thick * 0.85)
		column.append(rim - out * 0.05 + Vector3.DOWN * thick * 0.4)
		grid.append(column)
	for i in segs:
		for k in grid[i].size() - 1:
			var a: Vector3 = grid[i][k]
			var b: Vector3 = grid[i + 1][k]
			var c: Vector3 = grid[i][k + 1]
			var d: Vector3 = grid[i + 1][k + 1]
			for point in [a, b, c, b, d, c]: st.add_vertex(point)
	st.index()
	st.generate_normals()
	return st.commit()

# A flat or gently domed shape lying on the crown, outlined in its own angles.
static func cap_print(head: Node3D, key: String, middle: float, reach: Vector2, lift: float, puff: float, color: Color, power: float = 2.0) -> MeshInstance3D:
	if not molded_meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings := 12
		var segs := 80
		var grid: Array = []
		for r in rings + 1:
			var row: Array = []
			var k := float(r) / rings
			for i in segs:
				var a := i * TAU / segs
				var corner := Vector2(signf(cos(a)) * pow(absf(cos(a)), 2.0 / power), signf(sin(a)) * pow(absf(sin(a)), 2.0 / power)) * k
				# Round over quickly at the edge and tuck it just under the crown.
				var rise := sqrt(maxf(0.0, 1.0 - pow(k, 5.0))) if puff > 0.0 else 1.0
				row.append(cap_point(corner.x * reach.x, middle + corner.y * reach.y, lift + puff * rise))
			grid.append(row)
		for r in rings:
			for i in segs:
				var j := (i + 1) % segs
				var a: Vector3 = grid[r][i]
				var b: Vector3 = grid[r][j]
				var c: Vector3 = grid[r + 1][i]
				var d: Vector3 = grid[r + 1][j]
				if r > 0: for point in [a, c, b]: st.add_vertex(point)
				for point in [b, c, d]: st.add_vertex(point)
		st.index()
		st.generate_normals()
		molded_meshes[key] = st.commit()
	var node := MeshInstance3D.new()
	node.mesh = molded_meshes[key]
	node.material_override = material(color)
	head.add_child(node)
	return node

# An elastic strap running round the crown.
static func cap_strap(head: Node3D, middle: float, half: float, color: Color) -> MeshInstance3D:
	var key := "cap_strap_%s_%s" % [middle, half]
	if not molded_meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rows: Array = []
		for r in 7:
			var row: Array = []
			var v := lerpf(1.0, -1.0, r / 6.0)
			for i in 48:
				var ang := wrapf(i * TAU / 48, -PI, PI)
				row.append(cap_point(ang, middle - 0.34 * smoothstep(0.6, 2.4, absf(ang)) + v * half, lerpf(-0.01, 0.026, sqrt(1.0 - v * v))))
			rows.append(row)
		for r in 6:
			for i in 48:
				var j := (i + 1) % 48
				for point in [rows[r][i], rows[r + 1][i], rows[r][j], rows[r][j], rows[r + 1][i], rows[r + 1][j]]: st.add_vertex(point)
		st.index()
		st.generate_normals()
		molded_meshes[key] = st.commit()
	var node := MeshInstance3D.new()
	node.mesh = molded_meshes[key]
	node.material_override = material(color)
	head.add_child(node)
	return node

static func _emit_lathed_grid(st: SurfaceTool, ring_pts: Array, segs: int) -> void:
	var rings := ring_pts.size()
	for r in rings - 1:
		var row0: Array = ring_pts[r]
		var row1: Array = ring_pts[r + 1]
		for i in segs:
			var j := (i + 1) % segs
			var a: Vector3 = row0[i]
			var b: Vector3 = row0[j]
			var c: Vector3 = row1[i]
			var d: Vector3 = row1[j]
			if r > 0:
				st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
			if r < rings - 2:
				st.add_vertex(b); st.add_vertex(c); st.add_vertex(d)

static func _append_ellipsoid(st: SurfaceTool, center: Vector3, radii: Vector3, segs: int, rings: int, coils: int = 0) -> void:
	var grid: Array = []
	for r in rings + 1:
		var row: Array = []
		var alpha := lerpf(PI * 0.5, -PI * 0.5, float(r) / float(rings))
		var ca := cos(alpha)
		var sa := sin(alpha)
		for i in segs:
			var phi := float(i) * TAU / float(segs)
			# Optional twist of grooves, for hair wound into a bun.
			var wound := 1.0 if coils == 0 else 1.0 + 0.085 * (_lock(phi * coils * 0.5 + alpha * 1.6, 0.0, 0.0) - 0.7) * ca
			row.append(center + Vector3(radii.x * ca * sin(phi), radii.y * sa, -radii.z * ca * cos(phi)) * wound)
		grid.append(row)
	_emit_lathed_grid(st, grid, segs)

# Five petals melted into one soft blossom, about one unit across. Its colour
# comes from the material or from the instance that draws it.
static func blossom_mesh() -> Mesh:
	if not molded_meshes.has("blossom"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings := 5
		var segs := 40
		var top: Array = []
		var under: Array = []
		for r in rings + 1:
			var k := float(r) / rings
			var upper: Array = []
			var lower: Array = []
			for i in segs:
				var a := i * TAU / segs
				var petal := absf(cos(a * 2.5))
				var reach := 0.5 * (0.60 + 0.40 * pow(petal, 0.75))
				var across := k * reach
				# Petals puff up and cup slightly; the folds between them stay low.
				var puff := sqrt(maxf(0.0, 1.0 - pow(k, 3.0))) * lerpf(0.10, 0.15 + 0.05 * petal, smoothstep(0.1, 0.6, k))
				var cup := 0.10 * k * k
				upper.append(Vector3(cos(a) * across, cup + puff, sin(a) * across))
				lower.append(Vector3(cos(a) * across, cup - puff * 0.55, sin(a) * across))
			top.append(upper)
			under.append(lower)
		for r in rings:
			for i in segs:
				var j := (i + 1) % segs
				for face in [[top, false], [under, true]]:
					var g: Array = face[0]
					var quad := [g[r][i], g[r][j], g[r + 1][i], g[r + 1][j]]
					var order := [0, 1, 2, 1, 3, 2] if face[1] else [0, 2, 1, 1, 2, 3]
					for n in ([order.slice(3)] if r == 0 else [order.slice(0, 3), order.slice(3)]):
						for corner in n: st.add_vertex(quad[corner])
		st.index()
		st.generate_normals()
		molded_meshes["blossom"] = st.commit()
	return molded_meshes["blossom"]

static func label(parent: Node3D, pos: Vector3, words: String, size: int = 40) -> Label3D:
	var l := Label3D.new()
	parent.add_child(l)
	l.position = pos
	l.text = words
	l.font_size = size
	l.pixel_size = 0.025
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color("fff3d4")
	l.outline_modulate = Color("253e47")
	return l

# Turned toy parts: bowls, lids and rims. The outline runs up the outside and
# back down the inside, so both faces of a hollow part look right.
static func lathe(parent: Node3D, pos: Vector3, outline: Array, color: Color) -> MeshInstance3D:
	var key := "lathe_" + str(outline)
	if not molded_meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 56
		# Corners stay firm but not knife sharp: each one is cut by a small bevel.
		var line: Array[Vector2] = [outline[0]]
		for n in range(1, outline.size() - 1):
			var corner: Vector2 = outline[n]
			for next: Vector2 in [outline[n - 1], outline[n + 1]]:
				line.append(corner.move_toward(next, minf(0.012, corner.distance_to(next) * 0.3)))
		line.append(outline[outline.size() - 1])
		for r in line.size() - 1:
			for i in segs:
				var points: Array = []
				for step in [Vector2i(r, i), Vector2i(r, i + 1), Vector2i(r + 1, i), Vector2i(r + 1, i + 1)]:
					var a: float = (step.y % segs) * TAU / segs
					points.append(Vector3(cos(a) * line[step.x].x, line[step.x].y, sin(a) * line[step.x].x))
				if line[r].x > 0.0001: for k in [0, 1, 2]: st.add_vertex(points[k])
				if line[r + 1].x > 0.0001: for k in [1, 3, 2]: st.add_vertex(points[k])
		st.index()
		st.generate_normals()
		molded_meshes[key] = st.commit()
	var node := MeshInstance3D.new()
	node.mesh = molded_meshes[key]
	node.material_override = material(color)
	parent.add_child(node)
	node.position = pos
	return node

# One unit-sized body whose distance from its middle comes from `reach`.
static func _sculpt(key: String, segs: int, rings: int, reach: Callable) -> Mesh:
	if not molded_meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var grid: Array = []
		for r in rings + 1:
			var row: Array = []
			var up := PI * r / rings
			for i in segs:
				var a := i * TAU / segs
				var way := Vector3(sin(up) * cos(a), cos(up), sin(up) * sin(a))
				row.append(way * float(reach.call(way)))
			grid.append(row)
		for r in rings:
			for i in segs:
				var j := (i + 1) % segs
				if r > 0: for point in [grid[r][i], grid[r + 1][i], grid[r][j]]: st.add_vertex(point)
				if r < rings - 1: for point in [grid[r][j], grid[r + 1][i], grid[r + 1][j]]: st.add_vertex(point)
		st.index()
		st.generate_normals()
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		importer.generate_lods(60, 25, [])
		molded_meshes[key] = importer.get_mesh()
	return molded_meshes[key]

# Snow laid over whatever is below it. `depth` gives its thickness at a spot in
# the parent's space and may go negative, where the sheet simply dives under the
# ground, so every edge comes out as one clean rounded line. `ground` is the
# height it lies on there. `lawn` says where the edge should melt into snow
# that is already on the ground instead of showing as a line.
static func snow_sheet(parent: Node3D, area: Rect2, step: float, depth: Callable, ground: Callable, lawn: Callable = Callable()) -> MeshInstance3D:
	var columns := maxi(2, ceili(area.size.x / step))
	var rows := maxi(2, ceili(area.size.y / step))
	var points := PackedVector3Array()
	var thick := PackedFloat32Array()
	for r in rows + 1:
		for c in columns + 1:
			var at := area.position + Vector2(area.size.x * c / columns, area.size.y * r / rows)
			var deep: float = depth.call(at)
			thick.append(deep)
			points.append(Vector3(at.x, float(ground.call(at)) + clampf(deep, -0.25, 9.0), at.y))
	var normals := PackedVector3Array()
	var tones := PackedColorArray()
	for r in rows + 1:
		for c in columns + 1:
			var i := r * (columns + 1) + c
			var across := points[i + (1 if c < columns else 0)] - points[i - (1 if c > 0 else 0)]
			var along := points[i + (columns + 1 if r < rows else 0)] - points[i - (columns + 1 if r > 0 else 0)]
			normals.append(along.cross(across).normalized())
			tones.append(Color(smoothstep(-0.02, 0.20, thick[i]), 0, 1))
	var index := PackedInt32Array()
	for r in rows:
		for c in columns:
			var i := r * (columns + 1) + c
			var j := i + columns + 1
			if maxf(maxf(thick[i], thick[i + 1]), maxf(thick[j], thick[j + 1])) <= -0.04: continue
			index.append_array([i, i + 1, j, i + 1, j + 1, j])
	# Keep only the corners that some face still uses.
	var place := PackedInt32Array()
	place.resize(points.size())
	place.fill(-1)
	var kept_points := PackedVector3Array()
	var kept_normals := PackedVector3Array()
	var kept_tones := PackedColorArray()
	for i in index.size():
		var old := index[i]
		if place[old] < 0:
			place[old] = kept_points.size()
			kept_points.append(points[old])
			kept_normals.append(normals[old])
			kept_tones.append(tones[old] if not lawn.is_valid() else Color(tones[old].r, float(lawn.call(Vector2(points[old].x, points[old].z))), 1))
		index[i] = place[old]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = kept_points
	arrays[Mesh.ARRAY_NORMAL] = kept_normals
	arrays[Mesh.ARRAY_COLOR] = kept_tones
	arrays[Mesh.ARRAY_INDEX] = index
	var sheet := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	if not index.is_empty(): mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	sheet.mesh = mesh
	sheet.material_override = snow_paint()
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sheet)
	return sheet

static func snow_paint() -> ShaderMaterial:
	if not materials.has("snow_paint"):
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://shaders/snow.gdshader")
		materials["snow_paint"] = paint
	return materials["snow_paint"]

# A plump cap of snow for a box-shaped top: roofs, walls, benches, signs.
static func snow_cap(parent: Node3D, at: Vector3, size: Vector3, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cap := box(parent, at, size, Color("f3f7fb"))
	cap.rotation = turn
	return cap

# A soft garden bush, moulded like the tree crowns: rounded lumps of leaves
# pressed together, with a gentle fold where two of them meet.
static func bush(parent: Node3D, pos: Vector3, size: Vector3, color: Color, variant: int = 0) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41 + variant * 17
	var lumps: Array[Vector4] = [Vector4(0, -0.05, 0, 0.35)]
	for ring in [[5, -0.17, 0.235, 0.255], [3, 0.10, 0.185, 0.245], [1, 0.22, 0.05, 0.235]]:
		var turn := rng.randf_range(0, TAU)
		for i in int(ring[0]):
			var a: float = turn + i * TAU / ring[0] + rng.randf_range(-0.22, 0.22)
			var out: float = ring[2] * rng.randf_range(0.90, 1.10)
			lumps.append(Vector4(cos(a) * out, float(ring[1]) + rng.randf_range(-0.035, 0.035), sin(a) * out, float(ring[3]) * rng.randf_range(0.88, 1.12)))
	var leaves := FastNoiseLite.new()
	leaves.seed = variant
	leaves.frequency = 5.2
	leaves.fractal_octaves = 1
	var node := MeshInstance3D.new()
	node.mesh = _sculpt("bush_%d" % variant, 42, 26, func(way: Vector3) -> float:
		var best := 0.05
		for lump in lumps:
			var middle := Vector3(lump.x, lump.y, lump.z)
			var ahead := way.dot(middle)
			var inside := lump.w * lump.w - middle.length_squared() + ahead * ahead
			if inside <= 0.0: continue
			var reach := ahead + sqrt(inside)
			var h := maxf(0.070 - absf(best - reach), 0.0) / 0.070
			best = maxf(best, reach) + h * h * 0.070 * 0.25
		best += leaves.get_noise_3dv(way) * 0.006
		# A flat foot, so it sits on the lawn.
		return minf(best, 0.47 / -way.y) if way.y < -0.05 else best)
	node.material_override = material(color)
	node.set_meta("toy_bush", true)
	parent.add_child(node)
	node.position = pos
	node.scale = size
	node.rotation.y = variant * 2.1 + pos.x * 1.7 + pos.z
	return node

# Frosted glass with a warm light inside: bright, but never bleached white.
static func lamp_glow() -> StandardMaterial3D:
	if materials.has("lamp_glow"): return materials["lamp_glow"]
	var glass := material(Color("ffdf9c")).duplicate() as StandardMaterial3D
	glass.emission_enabled = true
	glass.emission = Color("ffb648")
	glass.emission_energy_multiplier = 0.38
	materials["lamp_glow"] = glass
	return glass

# A turned park lantern: flared foot, slim post, frosted globe and a small cap.
static func street_lamp(parent: Node3D, pos: Vector3, snowy: bool = false) -> Node3D:
	var lamp := Node3D.new()
	lamp.name = "StreetLamp"
	lamp.set_meta("toy_arrival", "drop")
	parent.add_child(lamp)
	lamp.position = pos
	var iron := Color("3f5963")
	lathe(lamp, Vector3.ZERO, [Vector2(0.27, 0), Vector2(0.27, 0.10), Vector2(0.20, 0.16), Vector2(0.17, 0.30), Vector2(0.105, 0.40), Vector2(0.085, 0.72), Vector2(0.115, 0.78), Vector2(0.115, 0.84), Vector2(0.072, 0.90), Vector2(0.060, 3.10), Vector2(0.095, 3.16), Vector2(0.095, 3.22), Vector2(0.062, 3.28), Vector2(0.075, 3.38), Vector2(0.23, 3.50), Vector2(0.27, 3.60), Vector2(0.23, 3.62), Vector2(0, 3.62)], iron)
	var globe := ball(lamp, Vector3(0, 3.89, 0), Vector3(0.68, 0.74, 0.68), Color("ffe7ae"))
	globe.material_override = lamp_glow()
	lathe(lamp, Vector3.ZERO, [Vector2(0.24, 4.14), Vector2(0.29, 4.16), Vector2(0.28, 4.21), Vector2(0.17, 4.30), Vector2(0.07, 4.36), Vector2(0.05, 4.42), Vector2(0.075, 4.47), Vector2(0.05, 4.53), Vector2(0, 4.545)], iron)
	if snowy:
		ball(lamp, Vector3(0, 4.27, 0), Vector3(0.60, 0.22, 0.60), Color("f4f8fb"))
	return lamp

# Joins rings that run upward and outward-facing, as one smooth piece.
static func _shell(st: SurfaceTool, rows: Array, smooth: int) -> void:
	st.set_smooth_group(smooth)
	for r in rows.size() - 1:
		var count: int = rows[r].size()
		for i in count:
			var j := (i + 1) % count
			for point in [rows[r][i], rows[r][j], rows[r + 1][i]]: st.add_vertex(point)
			if r < rows.size() - 2: for point in [rows[r][j], rows[r + 1][j], rows[r + 1][i]]: st.add_vertex(point)

# Field stones: broad worn faces with chipped edges and a little grain.
static func rock(parent: Node3D, pos: Vector3, size: Vector3, color: Color, variant: int = 0) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 907 + variant * 31
	var faces: Array[Vector4] = []
	for i in 15:
		# Spread evenly round the stone, then knocked out of order.
		var y := 1.0 - 2.0 * (i + 0.5) / 15.0
		var a := i * 2.39996 + rng.randf_range(-0.45, 0.45)
		var n := Vector3(sqrt(1.0 - y * y) * cos(a), y + rng.randf_range(-0.2, 0.2), sqrt(1.0 - y * y) * sin(a)).normalized()
		faces.append(Vector4(n.x, n.y, n.z, rng.randf_range(0.36, 0.47)))
	var grain := FastNoiseLite.new()
	grain.seed = variant
	grain.frequency = 2.6
	var mesh := _sculpt("rock_%d" % variant, 40, 24, func(way: Vector3) -> float:
		var best := 0.52
		for face in faces:
			var facing := way.dot(Vector3(face.x, face.y, face.z))
			if facing <= 0.05: continue
			var reach := face.w / facing
			var h := maxf(0.035 - absf(best - reach), 0.0) / 0.035
			best = minf(best, reach) - h * h * 0.035 * 0.25
		return best + grain.get_noise_3dv(way) * 0.030)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(color)
	parent.add_child(node)
	node.position = pos
	node.scale = size
	return node

static func toy_group(parent: Node3D, at: Vector3, arrival: String, title: String) -> Node3D:
	var toy:=Node3D.new()
	toy.name=title
	toy.set_meta("toy_arrival",arrival)
	toy.set_meta("toy_kind",title)
	parent.add_child(toy)
	toy.position=at
	return toy

static func tree(parent: Node3D, pos: Vector3, size: float = 1.0) -> Node3D:
	var root:=Node3D.new()
	root.name="GardenTree"
	root.set_meta("toy_kind","GardenTree")
	root.set_meta("toy_arrival","drop")
	parent.add_child(root)
	root.position=pos
	var art:=model("res://assets/models/tree_%d.glb" % (1 if pos.x<0 and pos.z>0 else 0),root)
	art.scale=Vector3.ONE*size
	art.rotation.y=pos.x*0.3
	collider(root,Vector3(0,1.25,0),Vector3(0.48,2.5,0.48)*size)
	return root

static func traffic_cone(parent: Node3D, at: Vector3) -> Node3D:
	var cone:=toy_group(parent,at,"drop","TrafficCone")
	var orange:=Color("ed9560")
	# Three touching frusta keep the white band flush with the tapered cone,
	# with no overlaid surfaces to flicker or form a raised white ring.
	cylinder(cone,Vector3.UP*.265,.50,.53,orange,.288)
	cylinder(cone,Vector3.UP*.62,.288,.18,Color("f5f1df"),.216)
	cylinder(cone,Vector3.UP*.855,.216,.29,orange,.10)
	box(cone,Vector3.UP*.05,Vector3(1.1,.1,1.1),orange)
	return cone

static func house(parent: Node3D, pos: Vector3, color: Color, title: String, height: float = 5.0) -> void:
	var root:=Node3D.new()
	root.name=title.to_pascal_case()
	root.set_meta("toy_arrival","grow")
	parent.add_child(root)
	root.position=pos
	var file:="cottage"
	if title.contains("STATION"): file="station"
	elif title.contains("BAKERY"): file="bakery"
	elif color.r>color.g: file="peach_house"
	model("res://assets/models/"+file+".glb",root)
	collider(root,Vector3(0,2.5,0),Vector3(8,5,6))

static func bench(parent: Node3D, pos: Vector3, yaw: float=0.0) -> Array[Node3D]:
	var basis:=Basis(Vector3.UP,yaw)
	var parts: Array[Node3D]=[]
	parts.append(box(parent,pos+basis*Vector3(0,0.65,0),Vector3(2.8,0.2,0.7),Color("b88058")))
	parts.append(box(parent,pos+basis*Vector3(0,1.1,0.3),Vector3(2.8,0.8,0.12),Color("b88058")))
	for x in [-1,1]: parts.append(box(parent,pos+basis*Vector3(x,0.3,0),Vector3(0.15,0.6,0.5),Color("47616a")))
	for part in parts: part.rotation.y=yaw
	return parts

static func person(parent: Node3D, pos: Vector3, shirt: Color, skin_tone: Color=Color.TRANSPARENT, hair_tone: Color=Color.TRANSPARENT) -> Node3D:
	var p:=Node3D.new()
	p.name="Neighbour"
	p.set_meta("toy_arrival","drop")
	p.set_meta("omit_mat_print",true)
	parent.add_child(p)
	p.position=pos
	var skin:=Color("d9a17b")
	var hair:=Color("694f3f")
	if shirt==Color("ecb354"): hair=Color("99523b"); skin=Color("dfac81")
	if shirt==Color("6d9cb2"): skin=Color("b88160"); hair=Color("4b3f37")
	if shirt==Color("b88ca1"): hair=Color("c8c6b4"); skin=Color("d1a888")
	if skin_tone.a>0: skin=skin_tone
	if hair_tone.a>0: hair=hair_tone
	for x in [-0.22,0.22]:
		molded_limb(p,Vector3(x,0.42,0),0.145,0.16,0.68,Color("465967"),0.11,0.045,1.02,0.96)
		molded_limb(p,Vector3(x,0.11,-0.10),0.175,0.275,0.22,Color("775d4a"),0.105,0.032,0.90,1.04)
	molded_limb(p,Vector3(0,1.03,0),0.45,0.30,1.00,shirt,0.145,0.10,0.94,1.04)
	ball(p,Vector3(0,1.94,0),Vector3(1.01,1.07,0.88),skin).name="Head"
	var hair_mesh := molded_hair(p,Vector3(0,1.94,0),hair,"bun" if shirt==Color("b88ca1") and hair_tone.a<=0 else "classic")
	hair_mesh.name="Hair"
	for side in [-1,1]:
		ball(p,Vector3(side*0.47,1.92,0),Vector3(0.18,0.28,0.2),skin)
		var arm:=Node3D.new()
		p.add_child(arm)
		arm.name="ArmLeft" if side<0 else "ArmRight"
		arm.position=Vector3(side*0.445,1.32,0)
		arm.rotation.z=side*0.065
		# Injection-molded single-axis toy arm: sits flush against the torso shoulder
		# with an internal shoulder pin bridging seamlessly across rotation.x swings.
		var pin := molded_limb(arm,Vector3(-side*0.055,-0.065,0),0.095,0.105,0.18,shirt,0.055,0.055)
		pin.rotation.z = PI * 0.5
		pin.set_meta("no_sdf_blend", true)
		molded_limb(arm,Vector3(0,-0.25,0),0.135,0.145,0.58,shirt,0.10,0.04,0.96,1.0)
		molded_limb(arm,Vector3(0,-0.58,0),0.102,0.11,0.18,skin,0.042,0.082)
	# Eyes and smile are printed on the head; the Eyes node still blinks.
	ToyFace.print_on(p,skin)
	ToyClothes.print_on(p,shirt)
	soften_toy_shine(p)
	return p

# Optional head joint for lively toy crowds. Keep every facial feature, hair
# piece and ear under the same pivot; blinking remains a separate small batch.
static func articulate_head(person: Node3D) -> Node3D:
	var pivot:=Node3D.new()
	pivot.name="HeadPivot"
	person.add_child(pivot)
	pivot.position=Vector3(0,1.55,0)
	for child in person.get_children():
		if child==pivot: continue
		if child is MeshInstance3D and child.position.y>=1.6 or child.name in ["Eyes","FacePrint","HeadDetails"]: child.reparent(pivot)
	return pivot

static func walking_legs(person: Node3D) -> Array[Node3D]:
	var legs: Array[Node3D]=[]
	for side in [-1,1]:
		var pivot:=Node3D.new()
		pivot.name="LegLeft" if side<0 else "LegRight"
		person.add_child(pivot)
		pivot.position=Vector3(side*.22,.72,0)
		for child in person.get_children():
			if child is MeshInstance3D and absf(child.position.x-side*.22)<.01 and child.position.y<.75:
				child.reparent(pivot)
		legs.append(pivot)
	return legs

# Shared Maple Bay gait. Return the small footfall bob for the caller's terrain.
static func pose_walk(person: Node3D, legs: Array[Node3D], phase: float, moving: bool=true) -> float:
	var step:=sin(phase)*(.45 if moving else .03)
	legs[0].rotation.x=step
	legs[1].rotation.x=-step
	person.get_node("ArmLeft").rotation.x=-step
	person.get_node("ArmRight").rotation.x=step
	person.get_node("ArmLeft").rotation.z=-.065
	person.get_node("ArmRight").rotation.z=.065
	return absf(cos(phase))*.035 if moving else 0.0

# Compatibility/WebGL has a much smaller instance-uniform buffer. Particle
# pools use separate material parameters there so trails never exhaust it.
static func effect_material(shader: Shader) -> ShaderMaterial:
	var material:=ShaderMaterial.new()
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":
		if not effect_shaders.has(shader.resource_path):
			var web_shader:=Shader.new()
			web_shader.code=shader.code.replace("instance uniform", "uniform")
			effect_shaders[shader.resource_path]=web_shader
		material.shader=effect_shaders[shader.resource_path]
	else: material.shader=shader
	return material

static func effect_instance(material: ShaderMaterial) -> ShaderMaterial:
	return material.duplicate() as ShaderMaterial if RenderingServer.get_current_rendering_method()=="gl_compatibility" else material

static func effect_opacity(mesh: MeshInstance3D, value: float) -> void:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":
		(mesh.material_override as ShaderMaterial).set_shader_parameter("opacity",value)
	else: mesh.set_instance_shader_parameter("opacity",value)

# Merge opt-in, static decoration after collision surfaces and breakable props
# have been registered. Small spatial groups preserve neighbourhood culling.
static func batch_decorations(root: Node3D) -> int:
	var groups: Dictionary={}
	var count:=0
	for child in root.get_children():
		if not child is MeshInstance3D or not child.get_meta("batch_static",false): continue
		var cell:=Vector2i(floori(child.position.x/16),floori(child.position.z/16))
		var key:="%s/%s/%s" % [child.mesh.get_rid(),child.material_override.get_rid(),cell]
		if not groups.has(key): groups[key]=[]
		groups[key].append(child)
	for meshes in groups.values():
		if meshes.size()<2:
			lock_wood_grain(meshes[0])
			continue
		var batch:=MultiMeshInstance3D.new()
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.use_custom_data=true
		instances.mesh=meshes[0].mesh
		instances.instance_count=meshes.size()
		batch.multimesh=instances
		batch.material_override=meshes[0].material_override
		root.add_child(batch)
		var pivots: Array[Vector3]=[]
		for i in meshes.size():
			instances.set_instance_transform(i,meshes[i].transform)
			pivots.append(meshes[i].get_meta("toy_pivot",Vector3.INF))
			var size: Vector3=meshes[i].basis.get_scale().abs()
			instances.set_instance_custom_data(i,Color(size.x,size.y,size.z,grain_seed(meshes[i].position)))
			meshes[i].hide()
			meshes[i].queue_free()
			count+=1
		batch.set_meta("toy_pivots",pivots)
	return count

# Store a rest-pose seed, never a moving world-space origin. MultiMeshes use
# custom data; the few single wooden pieces keep their own material values.
static func grain_seed(at: Vector3) -> float:
	return fposmod(at.dot(Vector3(17.13,39.71,53.27))*.0137,1.0)

static func lock_wood_grain(node: MeshInstance3D) -> void:
	var paint:=node.material_override as ShaderMaterial
	if not paint or paint.shader!=preload("res://shaders/wood.gdshader"): return
	paint=paint.duplicate()
	paint.set_shader_parameter("grain_seed",grain_seed(node.position))
	paint.set_shader_parameter("rest_dimensions",node.basis.get_scale().abs())
	node.material_override=paint

# Find the whole authored toy, so its windows, wheels and eyes arrive together.
# Imported editable town scenes also predate the explicit arrival metadata.
static func assembly_owner(node: Node3D, limit: Node3D) -> Node3D:
	var owner: Node3D
	var ancestor: Node3D=node
	while ancestor:
		if ancestor.has_meta("toy_arrival") or ancestor is RigidBody3D or ancestor.name=="GardenTree" or ancestor.name=="Neighbour": owner=ancestor
		for child in ancestor.get_children() if ancestor.get_child_count()<8 else []:
			if child is Node3D and child.scene_file_path.get_file().get_basename() in ["cottage","peach_house","station","bakery"]:
				ancestor.set_meta("toy_arrival","grow")
				owner=ancestor
		if ancestor==limit: break
		ancestor=ancestor.get_parent() as Node3D
	return owner

# Bounds of a complete toy rather than a single petal/window in that toy.
static func visual_bounds(toy: Node3D) -> AABB:
	var bounds:=AABB()
	var first:=true
	var inverse:=toy.global_transform.affine_inverse()
	for node in toy.find_children("*","GeometryInstance3D",true,false):
		var part: AABB=(inverse*node.global_transform)*node.get_aabb()
		bounds=part if first else bounds.merge(part)
		first=false
	return bounds

static func small_arrival(node: Node3D, size: Vector3) -> bool:
	if node.has_meta("assembly_group") or node.get_meta("toy_arrival","")=="grow": return false
	if node.name=="Neighbour" or node.get_meta("toy_kind","") in ["GardenTree","Animal"]: return false
	if node is BreakableProp and node.kind=="tree": return false
	# Bushes and larger toys keep their tumble; details below 1.7m sprout in place.
	return size.abs().x<1.7 and size.abs().y<1.7 and size.abs().z<1.7

static func assembly_ink(node: MeshInstance3D, root: Node3D) -> Vector3:
	var owner:=assembly_owner(node,root)
	var subject: Node3D=owner if owner else node
	var at:=Vector3.ZERO if subject==root else placement(subject,root).origin
	var size: Vector3=node.global_basis*node.mesh.get_aabb().size
	if node.has_meta("toy_pivot"): at=node.get_meta("toy_pivot")
	var kind:=2 if owner and owner.get_meta("toy_arrival","")=="grow" or node.has_meta("assembly_group") else 3
	if not owner and not node.has_meta("toy_pivot") and absf(size.y)<.35: kind=1
	if owner:
		if not owner.has_meta("arrival_bounds"): owner.set_meta("arrival_bounds",owner.global_basis*visual_bounds(owner).size)
		if small_arrival(owner,owner.get_meta("arrival_bounds")): kind=4
	elif small_arrival(node,size): kind=4
	return Vector3(at.x,at.z,kind)

# Bake fixed geometry into small material groups. Original nodes remain as
# collision/query references; actors and shader-driven geometry are excluded.
static func merge_fixed_geometry(root: Node3D, excluded: Array[Node3D], cache_name: String="") -> int:
	var meshes: Array[MeshInstance3D]=[]
	_collect_fixed(root,excluded,meshes)
	if cache_name.is_empty(): cache_name=root.get_script().resource_path.get_file().get_basename()
	var cache_path: String="res://assets/scenery/"+cache_name+".scn"
	var signature: Array=["toy-arrival-vertices-v9"]
	for node in meshes:
		var palette: Array=[]
		for surface in node.mesh.get_surface_count():
			var paint: Material=node.get_active_material(surface)
			palette.append([paint.albedo_color,paint.roughness,paint.metallic,paint.transparency] if paint is StandardMaterial3D else paint.resource_path if paint else "")
		signature.append([node.mesh.resource_path,str(node.mesh.get_aabb()),str(palette),node.cast_shadow,_rounded(placement(node,root)),(assembly_ink(node,root)*100).round()+Vector3.ZERO])
	var fingerprint:=var_to_bytes(signature).hex_encode().sha256_text()
	if not bake_scenery and ResourceLoader.exists(cache_path):
		var cached: Node3D=load(cache_path).instantiate()
		if cached.get_meta("fingerprint","")==fingerprint:
			root.add_child(cached)
			var indices: Array=cached.get_meta("sources",[])
			for index in indices:
				meshes[index].layers=0
				meshes[index].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return indices.size()
		cached.free()
	var batches: Array[MeshInstance3D]=[]
	var groups: Dictionary={}
	var converted: Dictionary={}
	var tinted: Dictionary={}
	var material_keys: Dictionary={}
	var tinted_materials: Dictionary={}
	for node in meshes:
		var source: ArrayMesh
		if node.mesh is ArrayMesh: source=node.mesh
		elif node.mesh is PrimitiveMesh:
			if not converted.has(node.mesh):
				var array_mesh:=ArrayMesh.new()
				array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,node.mesh.surface_get_arrays(0))
				converted[node.mesh]=array_mesh
			source=converted[node.mesh]
		else: continue
		var transform:=placement(node,root)
		var p:=transform.origin
		var cell:=Vector2i(floori(p.x/16),floori(p.z/16))
		for surface in node.mesh.get_surface_count():
			var material: Material=node.material_override
			if not material: material=node.get_surface_override_material(surface)
			if not material: material=node.mesh.surface_get_material(surface)
			if not material is StandardMaterial3D: continue
			if source.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES: continue
			var surface_mesh:=source
			var surface_index:=surface
			# Bake opaque, untextured palette colours into vertices. Materials
			# that differ only in paint colour can then share one draw call.
			if material.albedo_texture==null and not material.vertex_color_use_as_albedo and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.albedo_color.a==1:
				var tint_key:="%s/%s/%s" % [source.get_rid(),surface,material.albedo_color]
				if not tinted.has(tint_key):
					var arrays:=source.surface_get_arrays(surface)
					var colors:=PackedColorArray()
					colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
					colors.fill(material.albedo_color)
					arrays[Mesh.ARRAY_COLOR]=colors
					var colored:=ArrayMesh.new()
					colored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
					tinted[tint_key]=colored
				if not tinted_materials.has(material):
					var painted:=material.duplicate() as StandardMaterial3D
					painted.albedo_color=Color.WHITE
					painted.vertex_color_use_as_albedo=true
					painted.vertex_color_is_srgb=true
					tinted_materials[material]=painted
				surface_mesh=tinted[tint_key]
				surface_index=0
				material=tinted_materials[material]
			if not material_keys.has(material): material_keys[material]=_material_signature(material)
			var plain:=_untextured(material)
			var key:="%s/%s/%s/%s" % [material_keys[material],"plain" if plain else str(surface_mesh.surface_get_format(surface_index)),node.cast_shadow,cell]
			if not groups.has(key): groups[key]={"material":material,"shadow":node.cast_shadow,"plain":plain,"parts":[]}
			groups[key].parts.append({"node":node,"mesh":surface_mesh,"surface":surface_index,"original_surface":surface,"transform":transform,"ink":assembly_ink(node,root)})
	var merged: Dictionary={}
	var eligible: Dictionary={}
	for group in groups.values():
		for part in group.parts: eligible[part.node]=eligible.get(part.node,0)+1
	for group in groups.values():
		var parts: Array=group.parts.filter(func(part: Dictionary): return eligible.get(part.node,0)==part.node.mesh.get_surface_count())
		if parts.is_empty(): continue
		var builder:=SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in parts: _append_transformed(builder,part.mesh,part.surface,part.transform,part.ink,group.plain)
		builder.set_material(group.material)
		var batch:=MeshInstance3D.new()
		batch.name="FixedSceneryBatch"
		batch.set_meta("assembly_vertices",true)
		var importer:=ImporterMesh.new()
		var joined:=builder.commit_to_arrays()
		if bake_scenery:
			var expected:=0
			for part in parts:
				var corners: int=part.mesh.surface_get_array_index_len(part.surface)
				expected+=corners if corners>0 else part.mesh.surface_get_array_len(part.surface)
			var kept: int=joined[Mesh.ARRAY_INDEX].size() if joined[Mesh.ARRAY_INDEX] else joined[Mesh.ARRAY_VERTEX].size()
			if kept!=expected: push_error("%s lost %d triangles while joining toys"%[cache_name,(expected-kept)/3])
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES,joined,[],{},group.material)
		importer.generate_lods(60,25,[])
		batch.mesh=_packed(importer,group.plain)
		batch.cast_shadow=group.shadow
		root.add_child(batch)
		batches.append(batch)
		for part in parts:
			if not merged.has(part.node): merged[part.node]=[]
			merged[part.node].append(part.original_surface)
	# Only suppress an original once all its surfaces have a replacement.
	for node in merged:
		if merged[node].size()==node.mesh.get_surface_count():
			node.layers=0
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if bake_scenery:
		DirAccess.make_dir_recursive_absolute("res://assets/scenery")
		var baked:=Node3D.new()
		baked.name="BakedScenery"
		baked.set_meta("fingerprint",fingerprint)
		var indices: Array=[]
		for node in merged: indices.append(meshes.find(node))
		baked.set_meta("sources",indices)
		for batch in batches:
			var copy:=batch.duplicate()
			baked.add_child(copy)
			copy.owner=baked
		var scene:=PackedScene.new()
		scene.pack(baked)
		var error:=ResourceSaver.save(scene,cache_path,ResourceSaver.FLAG_COMPRESS)
		assert(error==OK,"Could not bake scenery: "+cache_path)
		if baked_files.has(cache_path) and baked_files[cache_path]!=fingerprint: push_warning("Two different toys share the batch "+cache_name)
		baked_files[cache_path]=fingerprint
		baked.free()
	return merged.size()

# A part's place inside its toy. Going through world coordinates instead adds
# rounding noise that varies with where the toy stands, so copies of one toy
# never matched each other's prebuilt batch.
static func placement(node: Node3D, root: Node3D) -> Transform3D:
	var result:=node.transform
	var ancestor:=node.get_parent() as Node3D
	while ancestor and ancestor!=root:
		result=ancestor.transform*result
		ancestor=ancestor.get_parent() as Node3D
	return result

static func _rounded(place: Transform3D) -> Array:
	# Adding zero turns -0 into 0, which would print differently.
	return [(place.basis.x*1000).round()+Vector3.ZERO,(place.basis.y*1000).round()+Vector3.ZERO,(place.basis.z*1000).round()+Vector3.ZERO,(place.origin*1000).round()+Vector3.ZERO]

# Small moving toys (birds, butterflies, cars) are sculpted from many pieces,
# and each piece costs a draw plus another for its shadow. Weld the pieces that
# never move against each other; colours go into the vertices, so one pivot
# needs one draw per finish. Toys built alike share the welded mesh.
static func weld_parts(root: Node3D, apart: Array[Node3D]=[]) -> void:
	var groups: Dictionary={}
	_gather_parts(root,Transform3D.IDENTITY,apart,groups)
	for group in groups.values():
		if group.parts.size()<2: continue
		var key:=""
		for part in group.parts: key+="%d/%s/%s;"%[part.node.mesh.get_instance_id(),part.color.to_html(),_rounded(part.place)]
		if not welded_meshes.has(key): welded_meshes[key]=_weld(group.parts)
		var welded:=MeshInstance3D.new()
		welded.name="WeldedParts"
		welded.mesh=welded_meshes[key]
		welded.material_override=group.material
		welded.cast_shadow=group.shadow
		root.add_child(welded)
		for part in group.parts:
			part.node.mesh=null
			part.node.layers=0
		for part in group.parts:
			if is_instance_valid(part.node) and part.node.find_children("*","Node3D",true,false).all(func(child): return child is MeshInstance3D and child.mesh==null): part.node.free()

static func _gather_parts(node: Node3D, place: Transform3D, apart: Array[Node3D], groups: Dictionary) -> void:
	for child in node.get_children():
		if not child is Node3D or child in apart or child is CollisionObject3D or not child.visible: continue
		var at: Transform3D=place*child.transform
		_gather_parts(child,at,apart,groups)
		if not child is MeshInstance3D or not child.mesh or child.layers==0 or child.mesh.get_surface_count()!=1: continue
		var paint:=child.get_active_material(0) as StandardMaterial3D
		if not paint or paint.vertex_color_use_as_albedo or paint.albedo_texture or paint.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: continue
		var finish: String=str([paint.roughness,paint.metallic,paint.metallic_specular,paint.clearcoat_enabled,paint.clearcoat,paint.clearcoat_roughness,paint.emission_enabled,paint.emission,paint.emission_energy_multiplier,paint.cull_mode,paint.shading_mode])
		if not welded_finishes.has(finish):
			var painted:=paint.duplicate() as StandardMaterial3D
			painted.albedo_color=Color.WHITE
			painted.vertex_color_use_as_albedo=true
			painted.vertex_color_is_srgb=true
			welded_finishes[finish]=painted
		var key:="%s/%d"%[finish,child.cast_shadow]
		if not groups.has(key): groups[key]={"material":welded_finishes[finish],"shadow":child.cast_shadow,"parts":[]}
		groups[key].parts.append({"node":child,"color":paint.albedo_color,"place":at})

static func _weld(parts: Array) -> ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colours:=PackedColorArray()
	var indices:=PackedInt32Array()
	for part in parts:
		var arrays: Array=part.node.mesh.surface_get_arrays(0)
		var first:=vertices.size()
		var place: Transform3D=part.place
		vertices.append_array(place*(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		var normal_basis:=place.basis.inverse().transposed()
		var directions: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		for i in directions.size(): directions[i]=(normal_basis*directions[i]).normalized()
		normals.append_array(directions)
		var paint:=PackedColorArray()
		paint.resize(directions.size())
		paint.fill(part.color)
		colours.append_array(paint)
		var order: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for i in order.size(): order[i]+=first
		indices.append_array(order)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colours
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# SurfaceTool.append_from applies the same basis to normals as positions.
# Thin paving and nonuniform building parts need inverse-transpose normals.
static func _append_transformed(builder: SurfaceTool, mesh: ArrayMesh, surface: int, transform: Transform3D, ink: Vector3, plain: bool) -> void:
	var arrays:=mesh.surface_get_arrays(surface)
	if plain:
		# Without textures nothing reads tangents. The UVs go once they have
		# kept flat faces and rounded edges apart in the simplified levels.
		arrays[Mesh.ARRAY_TANGENT]=null
		if arrays[Mesh.ARRAY_TEX_UV]==null:
			var blank:=PackedVector2Array()
			blank.resize(arrays[Mesh.ARRAY_VERTEX].size())
			arrays[Mesh.ARRAY_TEX_UV]=blank
		# Hand-built canvas and ground have no triangle list. SurfaceTool drops
		# such a piece without a word when its neighbours do have one.
		if arrays[Mesh.ARRAY_INDEX]==null or arrays[Mesh.ARRAY_INDEX].is_empty(): arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(range(arrays[Mesh.ARRAY_VERTEX].size()))
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var normal_basis:=transform.basis.inverse().transposed()
	for i in vertices.size(): vertices[i]=transform*vertices[i]
	for i in normals.size(): normals[i]=(normal_basis*normals[i]).normalized()
	# UV2 carries an immutable toy pivot; opaque vertex alpha carries its type.
	# These are used only by the cinematic shader, preserving normal batching.
	var pivots:=PackedVector2Array()
	pivots.resize(vertices.size())
	pivots.fill(Vector2(ink.x,ink.y))
	arrays[Mesh.ARRAY_TEX_UV2]=pivots
	var colours: PackedColorArray=arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
	if colours.is_empty(): colours.resize(vertices.size()); colours.fill(Color.WHITE)
	for i in colours.size(): colours[i].a=ink.z/4.0
	arrays[Mesh.ARRAY_COLOR]=colours
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	if arrays[Mesh.ARRAY_TANGENT]!=null:
		var tangents: PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
		for i in range(0,tangents.size(),4):
			var tangent: Vector3=(transform.basis*Vector3(tangents[i],tangents[i+1],tangents[i+2])).normalized()
			tangents[i]=tangent.x
			tangents[i+1]=tangent.y
			tangents[i+2]=tangent.z
		arrays[Mesh.ARRAY_TANGENT]=tangents
	var transformed:=ArrayMesh.new()
	transformed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	builder.append_from(transformed,0,Transform3D.IDENTITY)

# Packed vertices are half the size, to download and to draw. Sixteen bits
# across one neighbourhood still place a vertex within 0.3 mm.
static func _packed(importer: ImporterMesh, plain: bool) -> ArrayMesh:
	var arrays:=importer.get_surface_arrays(0)
	if plain: arrays[Mesh.ARRAY_TEX_UV]=null
	var lods: Dictionary={}
	for i in importer.get_surface_lod_count(0): lods[importer.get_surface_lod_size(0,i)]=importer.get_surface_lod_indices(0,i)
	return packed_mesh(arrays,lods,importer.get_surface_material(0))

# The packed format can turn a normal that is almost, but not exactly, upright
# the wrong way round. Read the result back and keep full precision if it did.
static func packed_mesh(arrays: Array, lods: Dictionary, material: Material) -> ArrayMesh:
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods,Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	var before: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var after: PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	for i in before.size():
		if before[i].dot(after[i])>.999: continue
		mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods)
		break
	mesh.surface_set_material(0,material)
	return mesh

static func _untextured(material: StandardMaterial3D) -> bool:
	for slot in BaseMaterial3D.TEXTURE_MAX:
		if material.get_texture(slot): return false
	return not material.normal_enabled and not material.anisotropy_enabled

static func _material_signature(material: StandardMaterial3D) -> String:
	var values: Array=[]
	for property in material.get_property_list():
		var key: String=property.name
		if (property.usage&PROPERTY_USAGE_STORAGE)==0 or key.begins_with("resource_") or key.begins_with("metadata/"): continue
		var value=material.get(key)
		values.append([key,value.get_instance_id() if value is Resource else value])
	return JSON.stringify(values)

static func near_view(camera: Camera3D, point: Vector3, radius: float=3.0) -> bool:
	if not camera or camera.is_position_behind(point): return false
	var view:=camera.get_viewport().get_visible_rect()
	var padding:=radius*view.size.y/maxf(1,camera.size)+32
	return view.grow(padding).has_point(camera.unproject_position(point))

static func _collect_fixed(node: Node3D, excluded: Array[Node3D], meshes: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if not child is Node3D or child in excluded: continue
		if child is CollisionObject3D or child is MultiMeshInstance3D: continue
		if child is MeshInstance3D and child.visible and child.layers!=0 and not child.mesh is QuadMesh:
			meshes.append(child)
		_collect_fixed(child,excluded,meshes)
