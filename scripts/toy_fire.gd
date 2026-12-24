class_name ToyFire
extends Node3D

# One fire effect and water response for every map. Water amounts are the
# existing droplet budget; only water_required varies between emergencies.
@export var water_required:=.60/.22
# Where the fire sits, and how large it burns, within its grill or log pile.
@export var seat:=Vector3(0,1.5,0)
@export var burn_size:=Vector3.ONE
var game: Node3D
var flames: Array[MeshInstance3D]=[]
var smoke: Array[MeshInstance3D]=[]
var embers: Array[MeshInstance3D]=[]
var sparks: Array[Dictionary]=[]
var spark_rng:=RandomNumberGenerator.new()
static var spark_quads: Array[Mesh]=[]
var steam_pool: Array[MeshInstance3D]=[]
var steam: Array[Dictionary]=[]
var fire_light: OmniLight3D
var time:=0.0
var feedback:=0.0
var steam_clock:=0.0
var intensity:=1.0
var progress:=0.0:
	set(value):
		progress=clampf(value,0,1)
		intensity=1-progress

func _ready() -> void:
	set_meta("assembly_ignore",true)
	add_to_group("toy_fires")
	# One body replaces the separate cones, including those saved in Maple Bay.
	# The array stays shared with the town, whose intro hides the fire by it.
	for flame in flames:
		if not is_instance_valid(flame): continue
		# Leave the town at once, before its fixed scenery is gathered up.
		if flame.get_parent(): flame.get_parent().remove_child(flame)
		flame.queue_free()
	flames.clear()
	flames.append(_fire_body())
	for i in 12: smoke.append(_puff(preload("res://shaders/smoke.gdshader")))
	for i in 24:
		var puff:=_puff(preload("res://shaders/steam.gdshader"))
		puff.hide()
		steam_pool.append(puff)
	spark_rng.seed=71
	for i in 14:
		var spark:=_puff(preload("res://shaders/spark.gdshader"))
		spark.mesh=_spark_quad(i%4)
		embers.append(spark)
		sparks.append({})
		_launch_spark(i)
		# Start mid-flight, so the first moments are not one big burst.
		sparks[i].age=sparks[i].life*spark_rng.randf()
	fire_light=OmniLight3D.new()
	add_child(fire_light)
	fire_light.position=Vector3.UP*2
	fire_light.light_color=Color("ffb660")
	fire_light.omni_range=5
	fire_light.light_energy=.5

func _fire_body() -> MeshInstance3D:
	var body:=MeshInstance3D.new()
	body.name="FireBody"
	var bounds:=BoxMesh.new()
	bounds.size=Vector3(2.0,3.1,2.0)
	# The shader works from the fire's foot, so the box reaches up from there.
	var mesh:=ArrayMesh.new()
	var arrays:=bounds.get_mesh_arrays()
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size(): vertices[i].y+=1.45
	arrays[Mesh.ARRAY_VERTEX]=vertices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	body.mesh=mesh
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://shaders/flame.gdshader")
	# Smoke and steam drift in front of the fire, never behind it.
	paint.render_priority=-1
	body.material_override=paint
	body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	body.position=seat
	body.scale=burn_size
	return body

func _puff(shader: Shader) -> MeshInstance3D:
	var puff:=MeshInstance3D.new()
	puff.mesh=QuadMesh.new()
	puff.material_override=TownProps.effect_instance(TownProps.effect_material(shader))
	puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puff)
	return puff

# Four small printed shapes; a corner colour tells the shader which to draw.
static func _spark_quad(shape: int) -> Mesh:
	if spark_quads.is_empty():
		for i in 4:
			var arrays:=QuadMesh.new().get_mesh_arrays()
			var ink:=PackedColorArray()
			for corner in arrays[Mesh.ARRAY_VERTEX].size(): ink.append(Color(i/3.0,0,0))
			arrays[Mesh.ARRAY_COLOR]=ink
			var mesh:=ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			spark_quads.append(mesh)
	return spark_quads[shape]

func _launch_spark(i: int) -> void:
	var a:=spark_rng.randf_range(0,TAU)
	var sway:=spark_rng.randf_range(0,TAU)
	sparks[i]={
		"age":0.0,
		"life":spark_rng.randf_range(1.2,3.0),
		"foot":seat+Vector3(cos(a)*.34*burn_size.x,burn_size.y*spark_rng.randf_range(.75,1.45),sin(a)*.34*burn_size.z),
		"speed":spark_rng.randf_range(.75,1.55),
		"way":Vector3(cos(sway),0,sin(sway)),
		"swing":spark_rng.randf_range(.16,.42),
		"turns":spark_rng.randf_range(.8,1.5),
		"phase":spark_rng.randf_range(0,TAU),
		"size":spark_rng.randf_range(.20,.44),
		"angle":spark_rng.randf_range(0,TAU),
		"spin":spark_rng.randf_range(-1.6,1.6),
	}

# Sparks wander upward in lazy S-curves, twinkle a little, and fade.
func _move_sparks(dt: float) -> void:
	var facing: Basis=game.camera.global_basis
	for i in embers.size():
		var spark:=sparks[i]
		spark.age+=dt
		if spark.age>=spark.life:
			_launch_spark(i)
			spark=sparks[i]
		var t: float=spark.age/spark.life
		var bend: float=sin(spark.phase+t*spark.turns*TAU)-sin(spark.phase)
		var at: Vector3=spark.foot+Vector3.UP*spark.speed*spark.age+spark.way*bend*spark.swing*smoothstep(0,.5,t)+Vector3(.25,0,.1)*t
		var size: float=spark.size*(1-.45*t)*(1+.18*sin(time*7+spark.phase))
		embers[i].global_transform=Transform3D(facing.rotated(facing.z.normalized(),spark.angle+spark.spin*spark.age).scaled(Vector3.ONE*maxf(.01,size)),to_global(at))
		TownProps.effect_opacity(embers[i],smoothstep(0,.12,t)*(1-smoothstep(.45,1,t))*minf(1,intensity*1.6))
		embers[i].visible=intensity>0

func apply_water(amount: float) -> bool:
	if amount<=0 or progress>=1 or game.paused: return false
	feedback=1
	progress+=amount/maxf(.001,water_required)
	game.sounds.fire_hit(amount,global_position+Vector3.UP*1.6)
	return true

func _process(dt: float) -> void:
	if game.paused or game.loading or (game.travel and game.travel.active): return
	time+=dt
	feedback=maxf(0,feedback-dt*2.2)
	for flame in flames:
		flame.visible=intensity>0
		var paint: ShaderMaterial=flame.material_override
		# The game's own clock drives the shader, so pausing holds the fire still.
		paint.set_shader_parameter("clock",time)
		paint.set_shader_parameter("power",intensity)
		paint.set_shader_parameter("cooling",feedback)
	steam_clock-=dt
	if feedback>.1 and steam_clock<=0:
		steam_clock=.09
		for mesh in steam_pool:
			if mesh.visible: continue
			mesh.show()
			mesh.position=Vector3(randf_range(-.65,.65),1.6,randf_range(-.65,.65))
			steam.append({"mesh":mesh,"life":1.15,"velocity":Vector3(randf_range(-.3,.3),1.7,randf_range(-.3,.3))})
			break
	for i in range(steam.size()-1,-1,-1):
		var puff:=steam[i]
		puff.life-=dt
		puff.mesh.position+=puff.velocity*dt
		puff.mesh.scale=Vector3.ONE*(.75+(1.15-puff.life)*1.5)
		puff.mesh.look_at(game.camera.global_position)
		TownProps.effect_opacity(puff.mesh,minf(1,(1.15-puff.life)*8)*maxf(0,puff.life)*.58)
		if puff.life<=0: puff.mesh.hide(); steam.remove_at(i)
	fire_light.light_energy=(.5+sin(time*14)*.1)*intensity
	# A fire burning across town keeps its smoke and sparks where they were.
	if intensity>0 and not TownProps.near_view(game.camera,global_position,14): return
	# Smoke gathers above the body, so it never greys out the flames.
	var smoke_foot:=seat.y+burn_size.y*1.5
	for i in smoke.size():
		var t:=fmod(time*.27+i/12.0,1.0)
		smoke[i].position=Vector3(t*1.2+sin(time+i)*.18,smoke_foot+t*4.5,t*.5)
		smoke[i].scale=Vector3.ONE*(.9+t*2.6)*maxf(.01,intensity)
		TownProps.effect_opacity(smoke[i],(1-t)*.48*smoothstep(0,.18,t))
		smoke[i].look_at(game.camera.global_position)
		smoke[i].visible=intensity>0
	_move_sparks(dt)
