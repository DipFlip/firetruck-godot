class_name NorthlineRailway
extends Node3D

const TRACK_Z:=-63.0
const START_X:=0.0
const ENGINE_HALF_LENGTH:=4.4
const LEFT_END:=-130.0
const RIGHT_END:=130.0
const RESISTANCE:=67.0
const PUSH_SECONDS:=2.8
const CAB_STANDING_POSE:=Vector3(-2.8,1.0,.50)
const BOARDING_TAKEOFF:=.2
const BOARDING_FLIGHT:=2.45
var game: Node3D
var engine: RigidBody3D
var roof_hinge: Node3D
var driver: Node3D
var driver_guard: PersonalSpace
var wheels: Array[Node3D]=[]
var wheel_rods: Array[MeshInstance3D]=[]
var smoke: Array[Dictionary]=[]
var sound: AudioStreamPlayer3D
var started:=false
var boarded:=false
var briefed:=false
var pushed_once:=false
var push_locked:=false
var push_release_time:=0.0
var hint_pending:=false
var hint_sent:=false
var assist_time:=0.0
var boarding_time:=0.0
var driver_from:=Vector3.ZERO
var driver_from_yaw:=0.0
var wait:=0.0
var direction:=1.0
var clock:=0.0
var puff_clock:=0.0
var chuff_clock:=0.0
var crossings: Array[MeshInstance3D]=[]
var signs: Array[BreakableProp]=[]
var gates: Array[ToyRailGate]=[]
var offstage:=false
var turns:=0
var last_crossing:=99

func _ready() -> void:
	name="NorthlineRailway"
	_clear_corridor()
	var tracks:=Node3D.new()
	tracks.name="TownRailTracks"
	add_child(tracks)
	# Ballast stops at the asphalt; the steel rails run through every crossing.
	for ends in [Vector2(-80,-40.3),Vector2(-31.7,-4.3),Vector2(4.3,31.7),Vector2(40.3,80)]:
		var length: float=ends.y-ends.x
		var centre: float=(ends.x+ends.y)*.5
		# Square ends meet the crossings; a stretched rounded box tapers to a point.
		var bed:=MeshInstance3D.new()
		var bed_mesh:=BoxMesh.new()
		bed_mesh.size=Vector3(length,.08,3.4)
		bed.mesh=bed_mesh
		bed.material_override=TownProps.material(Color("9e9d87"))
		tracks.add_child(bed)
		bed.position=Vector3(centre,.045,TRACK_Z)
	for z in [-.98,.98]: TownProps.box(tracks,Vector3(0,.13,TRACK_Z+z),Vector3(160,.12,.13),Color("667d83"))
	for x in range(-78,79,2):
		if absf(x)<4.3 or absf(x-36)<4.3 or absf(x+36)<4.3: continue
		TownProps.box(tracks,Vector3(x,.085,TRACK_Z),Vector3(.30,.09,2.7),Color("857461"))
	var crossing_slab:=BoxMesh.new()
	crossing_slab.size=Vector3(8.6,.055,3.4)
	var crossing_material:=TownProps.material(Color("9e9d87"))
	for x in [-36,0,36]:
		# Concrete level crossing matches the railway bed while leaving both rails clear.
		var crossing:=Node3D.new()
		crossing.name="RoadCrossing"+str(x)
		tracks.add_child(crossing)
		crossing.position=Vector3(x,0,TRACK_Z)
		var deck:=MeshInstance3D.new()
		deck.mesh=crossing_slab
		deck.material_override=crossing_material
		deck.position=Vector3(0,.0575,0)
		crossing.add_child(deck)
		for side in [-1,1]:
			var p:=Vector3(x+side*5,.0,TRACK_Z+3.0)
			var art:=Node3D.new()
			add_child(art)
			art.position=p
			TownProps.cylinder(art,Vector3.UP*1.1,.085,2.2,Color("eaf4ef"))
			var cross:=TownProps.box(art,Vector3.UP*2.2,Vector3(.12,.16,1.25),Color("eaf4ef"))
			cross.rotation.x=.65
			cross=TownProps.box(art,Vector3.UP*2.2,Vector3(.12,.16,1.25),Color("eaf4ef"))
			cross.rotation.x=-.65
			crossings.append(TownProps.ball(art,Vector3.UP*1.75,Vector3(.20,.20,.20),Color("e78970")))
			var sign: BreakableProp=game.interactions.add_prop("rail_sign",p,[art],Vector3(.26,2.7,.95),Vector3.UP*1.35,.5)
			signs.append(sign)
	_make_portals()
	for child in tracks.get_children():
		if child is MeshInstance3D: child.set_meta("batch_static",true)
	TownProps.batch_decorations(tracks)
	engine=RigidBody3D.new()
	engine.name="NorthlineLocomotive"
	engine.mass=18
	engine.gravity_scale=0
	engine.collision_layer=2
	engine.collision_mask=19
	engine.axis_lock_linear_y=true
	engine.axis_lock_linear_z=true
	engine.lock_rotation=true
	engine.can_sleep=false
	engine.contact_monitor=true
	engine.max_contacts_reported=4
	engine.continuous_cd=true
	engine.linear_damp=.25
	add_child(engine)
	engine.position=Vector3(START_X,.12,TRACK_Z)
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(ENGINE_HALF_LENGTH*2,3.1,2.5)
	shape.shape=box
	shape.position.y=1.6
	engine.add_child(shape)
	_make_engine()
	driver=TownProps.person(self,engine.position+Vector3(-2.5,-.12,5.7),Color("7199ad"))
	driver.name="RowanTheDriver"
	TownProps.molded_hat(driver,Vector3(0,1.94,0),Color("365868"),"cap").set_meta("blend_accessory",true)
	TownProps.molded_hat(driver,Vector3(0,1.94,0),Color("283c4b"),"cap_visor").set_meta("blend_accessory",true)
	TownProps.ball(driver,Vector3(0,2.64,0),Vector3(.12,.06,.12),Color("d9b579")).set_meta("blend_accessory",true)
	ToyModels.dress_person(driver,"rowan")
	TownProps.soften_toy_shine(driver)
	driver_guard=PersonalSpace.protect(driver,game.truck)
	sound=AudioStreamPlayer3D.new()
	sound.stream=load("res://assets/audio/town/chuff_0.wav")
	sound.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	sound.volume_db=-23
	sound.max_distance=50
	sound.unit_size=9
	engine.add_child(sound)
	for i in 20:
		var cloud:=MeshInstance3D.new()
		var quad:=QuadMesh.new()
		cloud.mesh=quad
		cloud.material_override=TownProps.effect_material(preload("res://shaders/smoke.gdshader"))
		cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cloud)
		cloud.hide()
		smoke.append({"mesh":cloud,"age":5.0,"velocity":Vector3.ZERO})

func _clear_corridor() -> void:
	var driver_spot:=Vector3(START_X-2.5,0,TRACK_Z+5.7)
	for prop in game.interactions.props:
		if absf(prop.position.x)>70 or (absf(prop.position.z-TRACK_Z)>4.8 and prop.position.distance_to(driver_spot)>11): continue
		# Place displaced scenery behind the line with room between canopies.
		var relocated:=false
		for attempt in 20:
			var candidate:=Vector3(-72+attempt*7.5,0,-74.5)
			var clear:=true
			# Keep the extended street ends open up to the wall.
			for road in [-36,0,36]:
				if absf(candidate.x-road)<8: clear=false
			for other in game.interactions.props:
				if other!=prop and other.position.distance_to(candidate)<6.5: clear=false; break
			if not clear: continue
			prop.position=candidate
			relocated=true
			break
		if not relocated: prop.position.z=-49
		prop.home=prop.global_transform
		prop.reset_physics_interpolation()

func _make_engine() -> void:
	var teal:=Color("528d94")
	var dark:=Color("365868")
	var brass:=Color("d9b579")
	TownProps.box(engine,Vector3(0,.56,0),Vector3(8.8,.28,2.9),dark)
	TownProps.box(engine,Vector3(1.45,.95,0),Vector3(5.9,.45,2.9),dark)
	var cab_floor:=TownProps.box(engine,Vector3(-2.8,.90,0),Vector3(2.6,.16,2.5),dark)
	cab_floor.name="CabFootwell"
	for z in [-1.28,1.28]:
		TownProps.box(engine,Vector3(-2.8,1.34,z),Vector3(2.4,.78,.18),teal)
		TownProps.box(engine,Vector3(-2.8,3.64,z),Vector3(2.4,.20,.18),teal)
		for x in [-3.9,-1.7]:
			TownProps.box(engine,Vector3(x,2.64,z),Vector3(.20,1.8,.18),teal)
	TownProps.box(engine,Vector3(-3.95,2.18,0),Vector3(.18,2.5,2.5),teal)
	TownProps.box(engine,Vector3(-1.65,1.54,0),Vector3(.18,1.2,2.5),teal)
	TownProps.box(engine,Vector3(-1.85,1.92,0),Vector3(.35,.15,1.5),dark)
	for z in [-.4,.4]:
		TownProps.cylinder(engine,Vector3(-1.96,2.08,z),.055,.3,brass)
		TownProps.ball(engine,Vector3(-1.96,2.25,z),Vector3.ONE*.18,dark)
	roof_hinge=Node3D.new()
	roof_hinge.name="HingedCabRoof"
	engine.add_child(roof_hinge)
	roof_hinge.position=Vector3(-4.25,3.82,0)
	TownProps.box(roof_hinge,Vector3(1.45,0,0),Vector3(2.9,.24,3.05),dark)
	for z in [-1,1]:
		var hinge:=TownProps.cylinder(engine,roof_hinge.position+Vector3(0,0,z),.13,.38,brass)
		hinge.rotation.x=PI/2
	var boiler:=TownProps.cylinder(engine,Vector3(.65,2.05,0),.95,4.6,teal)
	boiler.rotation.z=PI/2
	for x in [-.8,1.5]:
		var band:=TownProps.cylinder(engine,Vector3(x,2.05,0),.975,.12,brass)
		band.rotation.z=PI/2
	TownProps.cylinder(engine,Vector3(2.15,3.18,0),.25,1.2,dark,.36)
	TownProps.cylinder(engine,Vector3(-.3,3.04,0),.38,.5,brass)
	var front:=TownProps.cylinder(engine,Vector3(3.01,2.05,0),.86,.20,dark)
	front.rotation.z=PI/2
	TownProps.ball(engine,Vector3(3.2,2.5,0),Vector3(.24,.38,.38),Color("fff0ba"))
	TownProps.box(engine,Vector3(4.12,.72,0),Vector3(.65,.65,2.75),Color("cf8471"))
	TownProps.box(engine,Vector3(-4.42,.7,0),Vector3(.23,.32,2.5),Color("cf8471"))
	for z in [-.92,.92]:
		TownProps.box(engine,Vector3(-4.6,.66,z),Vector3(.22,.30,.40),brass)
	for side in [-1,1]:
		for x in [-3.2,-1.6,.4,2.4]:
			var wheel:=Node3D.new()
			engine.add_child(wheel)
			wheel.position=Vector3(x,.48,side*1.34)
			var tire:=TownProps.cylinder(wheel,Vector3.ZERO,.48,.19,dark)
			tire.rotation.x=PI/2
			var hub:=TownProps.cylinder(wheel,Vector3(0,0,side*.12),.32,.025,brass)
			hub.rotation.x=PI/2
			for a in [0,PI/3,PI*2/3]:
				var spoke:=TownProps.box(wheel,Vector3(0,0,side*.145),Vector3(.07,.70,.035),dark)
				spoke.rotation.z=a
			wheels.append(wheel)
		wheel_rods.append(TownProps.box(engine,Vector3(-.4,.5,side*1.52),Vector3(6,.10,.10),brass))
	var nameplate:=TownProps.label(engine,Vector3(-2.8,1.3,1.4),"NORTHLINE  07",48)
	nameplate.font=preload("res://assets/fonts/Nunito.ttf")
	nameplate.pixel_size=.007
	nameplate.billboard=BaseMaterial3D.BILLBOARD_DISABLED

func talk_to_driver(manual: bool=false) -> bool:
	if boarded or boarding_time>0 or game.paused: return false
	if not manual: return false
	briefed=true
	var words:="Morning! Northline's engine has stalled. I'm blocking the Motorway passage. Could you give the back bumper a little push? The track runs east, so push me that way."
	if pushed_once:
		words="She's too heavy for driving alone. Keep pushing the rear bumper, and spray your water cannon backwards, away from the train. The recoil should give you enough extra shove!"
		hint_sent=true
	game.talk("ROWAN  /  NORTHLINE",words,game.stage,game.dialogue_control.first_briefing("train"))
	return true

func guide_push(desired: Vector3, dt: float) -> Vector3:
	push_release_time=maxf(0,push_release_time-dt)
	if started: _release_push(); return desired
	if game.paused: return desired
	var truck: FireEngine=game.truck
	var local:=truck.position-engine.position
	var behind:=local.x< -4.0 and local.x> -9.0 and absf(local.z)<3.0 and truck.grounded
	# Input is camera-relative at the controls, but the lock uses the actual
	# requested world direction. A deliberate right-angle turn releases it.
	if push_locked and desired.length()>.1 and desired.x<=.00001:
		_release_push()
		push_release_time=.6
	# A brief contact gap or suspension hop must not release the hold.
	# Recovery/teleporting elsewhere clears it without pulling the truck back.
	if push_locked and (is_nan(truck.train_push_z) or local.length()>12 or local.x> -3): _release_push()
	if not push_locked and behind and push_release_time==0 and desired.length()>.1 and desired.x>.00001 and engine.get_colliding_bodies().has(truck):
		push_locked=true
		truck.axis_lock_linear_z=true
	if not push_locked: return desired
	truck.train_push_z=engine.position.z
	truck.heading=lerp_angle(truck.heading,-PI/2,1-exp(-12*dt))
	return Vector3.RIGHT*desired.length()

func _release_push() -> void:
	if not push_locked: return
	push_locked=false
	game.truck.train_push_z=NAN
	game.truck.axis_lock_linear_z=false

func _physics_process(dt: float) -> void:
	engine.freeze=game.paused
	sound.stream_paused=game.paused
	if game.paused or game.loading: return
	clock+=dt
	if not started:
		var toward: Vector3=game.truck.global_position-driver.global_position
		var watching: bool=toward.length()<18 or game.dialogue_actor==driver
		var gaze:=atan2(-toward.x,-toward.z) if watching else 0.0
		driver.rotation.y=lerp_angle(driver.rotation.y,gaze,1-exp(-5*dt))
		var velocity:=engine.linear_velocity.x
		engine.apply_central_force(Vector3(-signf(velocity)*minf(absf(velocity)*engine.mass/maxf(dt,.001),RESISTANCE),0,0))
		var local: Vector3=game.truck.position-engine.position
		var rear_contact:=local.x< -4.2 and local.x> -7.5 and absf(local.z)<1.55 and engine.get_colliding_bodies().has(game.truck)
		var pushing: bool=rear_contact and (game.truck.linear_velocity.x>.1 or game.truck.drive_input().length()>.2)
		if pushing:
			pushed_once=true
			if not hint_sent: hint_pending=true
		var recoil_push: bool=game.truck.spraying and game.truck.spray_direction.x<-.55
		if pushing and recoil_push and velocity>.18:
			assist_time+=dt
		else: assist_time=maxf(0,assist_time-dt*1.5)
		if hint_pending and briefed and not game.dialogue_active and not hint_sent:
			hint_pending=false
			talk_to_driver(true)
		elif hint_pending and game.dialogue_actor==driver and game.hud.char_count==game.hud.full_text.length():
			game.end_dialogue()
		if assist_time>=PUSH_SECONDS: _start_engine()
	else:
		if not boarded:
			boarding_time+=dt
			# Follow one curved hop over the side wall and into the open cab.
			# Keep the roof open until his head is safely below its closing sweep.
			roof_hinge.rotation.z=1.85*smoothstep(0,.45,boarding_time)*(1-smoothstep(2.55,3.1,boarding_time))
			var seat: Vector3=engine.position+CAB_STANDING_POSE
			driver.position=boarding_position(driver_from,seat,boarding_time)
			driver.rotation.y=lerp_angle(driver_from_yaw,-PI/2,smoothstep(.6,1.9,boarding_time))
			var lean:=smoothstep(2.3,3.1,boarding_time)
			driver.rotation.z=-.16*lean
			# The left hand reaches the controls; the right arm drapes through the
			# open side window while his face stays directed toward the boiler.
			var cheer:=smoothstep(0,.25,boarding_time)*(1-smoothstep(1.5,2.2,boarding_time))
			driver.get_node("ArmLeft").rotation=Vector3(.95*lean,0,-.065).lerp(Vector3(2.65,0,-.065),cheer)
			driver.get_node("ArmRight").rotation=Vector3(lerpf(0.0,1.25,lean),0,.065).lerp(Vector3(2.65,0,.065),cheer)
			if boarding_time>=3.15:
				boarded=true
				driver.reparent(engine,true)
				roof_hinge.rotation.z=0
		else:
			_update_route(dt)
		# Let Rowan finish thanking the player before departing. Otherwise a
		# camera that keeps the speaker visible follows the train out of town.
		var thanking: bool=game.rewards.framing_actor()==driver
		var desired:=direction*3.6 if boarded and not offstage and not thanking else 0.0
		engine.apply_central_force(Vector3((desired-engine.linear_velocity.x)*engine.mass*2.6,0,0))
		puff_clock-=dt
		if puff_clock<=0:
			puff_clock=.25 if absf(engine.linear_velocity.x)>.8 else .48
			_puff()
		chuff_clock-=dt
		if chuff_clock<=0:
			chuff_clock=.6 if absf(engine.linear_velocity.x)>.8 else 1.0
			if not offstage: game.sounds.play("chuff",engine.global_position,.9,.15)
	for gate in gates: gate.update_train(engine.position.x,started and boarded and not offstage,dt)
	for wheel in wheels: wheel.rotation.z-=engine.linear_velocity.x*direction*dt/.48
	for rod in wheel_rods:
		rod.position.x=-.4+cos(wheels[0].rotation.z)*.19
		rod.position.y=.48+sin(wheels[0].rotation.z)*.19
	for light in crossings:
		light.material_override=TownProps.material(Color("ef927b") if started and wait==0 and sin(clock*6)>0 else Color("925d53"),started and wait==0)
	for cloud in smoke:
		cloud.age+=dt
		if cloud.age>2.8: cloud.mesh.hide(); continue
		cloud.mesh.position+=cloud.velocity*dt
		cloud.mesh.look_at(game.camera.global_position)
		cloud.mesh.scale=Vector3.ONE*(.55+cloud.age*1.05)
		TownProps.effect_opacity(cloud.mesh,.64*(1-cloud.age/2.8))
		cloud.mesh.show()

static func boarding_position(from: Vector3, seat: Vector3, age: float) -> Vector3:
	var t:=clampf((age-BOARDING_TAKEOFF)/BOARDING_FLIGHT,0,1)
	# One clock eases the whole flight, with zero speed and acceleration at
	# takeoff and landing. Lateral travel leads the descent for cab clearance.
	var flight:=t*t*t*(t*(t*6-15)+10)
	var across:=1-pow(1-flight,3)
	return from.lerp(seat,across)+Vector3.UP*sin(PI*flight)*4.0

func _start_engine() -> void:
	started=true
	game.sounds.play("whistle",engine.global_position,1.0,2.0)
	_release_push()
	boarding_time=.001
	driver_from=driver.position
	driver_from_yaw=driver.rotation.y
	driver_guard.enabled=false
	if game.dialogue_active and game.dialogue_actor==driver: game.end_dialogue()
	game.rewards.celebrate("train",engine.position+Vector3.UP*2,"ROWAN","There she goes! Thanks! I'll keep Northline rolling. Mind the tracks!",false)
	_puff()

func _puff() -> void:
	for cloud in smoke:
		if cloud.age<2.8: continue
		cloud.age=0
		cloud.mesh.position=engine.global_transform*Vector3(2.15,3.85,0)
		cloud.velocity=Vector3(-engine.linear_velocity.x*.15,1.2,.3)
		break

func _update_route(dt: float) -> void:
	# The train keeps moving forwards over the wooden track outside the mat.
	# Turn only after the entire engine has left the camera's view.
	engine.visible=not offstage
	if offstage:
		wait=maxf(0,wait-dt)
		# Wait outside the playable town, then re-enter with the boiler leading.
		if wait<=0 and not TownProps.near_view(game.camera,engine.position,12):
			direction=-direction
			engine.rotation.y=PI if direction<0 else 0.0
			engine.linear_velocity=Vector3.ZERO
			engine.angular_velocity=Vector3.ZERO
			engine.reset_physics_interpolation()
			offstage=false
			turns+=1
			engine.visible=TownProps.near_view(game.camera,engine.position,12)
			engine.collision_layer=2
			last_crossing=99
		return
	var passed_end:=engine.position.x>RIGHT_END if direction>0 else engine.position.x<LEFT_END
	if passed_end and not TownProps.near_view(game.camera,engine.position,12):
		offstage=true
		wait=4.5
		engine.hide()
		engine.collision_layer=0
		engine.linear_velocity=Vector3.ZERO
		return
	for crossing in [-36,0,36]:
		if absf(engine.position.x-crossing)<9 and last_crossing!=crossing:
			last_crossing=crossing
			game.sounds.play("whistle",engine.global_position,.65,3.0)

func _make_portals() -> void:
	for side in [-1,1]:
		var portal:=ToyRailGate.new()
		# Place before entering the tree so the boom's physics body starts at the arch.
		portal.position=Vector3(side*81.0,0,TRACK_Z)
		add_child(portal)
		gates.append(portal)
	# Raised wooden track beds carry the train onto the room floor without
	# leaving its wheels floating a metre above the floor outside the mat.
	var wood:=Playroom.wood_finish(Color("bda079"))
	for side in [-1,1]:
		var continuation:=TownProps.toy_group(self,Vector3(side*110,0,TRACK_Z),"grow","WoodenTrackWest" if side<0 else "WoodenTrackEast")
		var bed:=TownProps.box(continuation,Vector3(0,-.50,0),Vector3(60,1.05,3.4),Color.WHITE)
		bed.material_override=wood
		bed.set_meta("batch_static",true)
		for z in [-.98,.98]:
			var rail:=TownProps.box(continuation,Vector3(0,.13,z),Vector3(60,.12,.13),Color("667d83"))
			rail.set_meta("batch_static",true)
		for x in range(82,140,2):
			var sleeper:=TownProps.box(continuation,Vector3(side*(x-110),.085,0),Vector3(.30,.09,2.7),Color("857461"))
			sleeper.set_meta("batch_static",true)
		TownProps.batch_decorations(continuation)
