class_name TownAudio
extends Node

# One reusable bank for quiet, varied local Foley. No per-particle audio nodes
# or sample generation in the frame loop, including the browser build.
const LEVELS:={"bird":-25.0,"dodge":-22.0,"woof":-21.0,"meow":-23.0,"wood":-18.0,"fence":-21.0,"metal":-22.0,"brick":-19.0,"bush":-28.0,"car_bump":-20.0,"splash":-20.0,"clean":-22.0,"honk":-24.0,"chuff":-25.0,"whistle":-25.0,"refill":-29.0,"hydrant_jet":-27.0,"fire_sizzle":-24.0,"dog_wash":-25.0,"dog_jump":-24.0,"ladder_extend":-25.0,"ladder_retract":-25.0,"plastic":-23.0,"cloth":-28.0,"ceramic":-25.0,"quack":-26.0,"cheer":-27.0,"whoa":-22.0,"giggle":-24.0,"owl":-23.0,"ice_freeze":-25.0,"ice_glide":-32.0,"tire_scrub":-44.0,"block_land":-22.0,"house_grow":-26.0}
var game: Node3D
var bank: Dictionary={}
var players: Array[AudioStreamPlayer3D]=[]
var listener: AudioListener3D
var ringtone: AudioStreamPlayer
var rng:=RandomNumberGenerator.new()
var time:=0.0
var last: Dictionary={}
var counts: Dictionary={}
var was_ringing:=false
var ring_gain:=0.0
var truck_velocity:=Vector3.ZERO
var in_pool:=false
var cat_time:=4.0
var loops: Dictionary={}
var hydrant_emitters: Dictionary={}
var loop_levels: Dictionary={"refill":0.0,"fire_sizzle":0.0,"tire_scrub":0.0,"ice_glide":0.0}
var loop_active: Dictionary={"refill":false,"fire_sizzle":false,"tire_scrub":false,"ice_glide":false}
var fire_contact_until:=-1.0
var fire_contact_position:=TownLayout.FIRE+Vector3.UP*1.6
const IMPACTS:=["wood","fence","metal","brick","bush","car_bump","plastic","cloth","ceramic"]
# Sounds that would grow tiresome soonest have more takes than the usual three.
const VARIANTS:={"house_grow":6,"dodge":6,"whoa":6,"meow":6}
var last_variant: Dictionary={}

func _ready() -> void:
	name="TownAudio"
	rng.randomize()
	process_physics_priority=-30
	listener=AudioListener3D.new()
	game.add_child(listener)
	listener.make_current()
	_update_listener()
	for kind in LEVELS.keys()+["voice"]:
		var variants: Array[AudioStreamWAV]=[]
		for i in VARIANTS.get(kind,3): variants.append(load("res://assets/audio/town/%s_%d.wav" % [kind,i]))
		bank[kind]=variants
	for i in 12:
		players.append(_spatial_player())
	ringtone=AudioStreamPlayer.new()
	ringtone.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	ringtone.stream=load("res://assets/audio/town/ringtone_0.wav")
	ringtone.volume_db=-24
	add_child(ringtone)
	for kind in ["refill","fire_sizzle","tire_scrub","ice_glide"]:
		var player:=_spatial_player()
		player.volume_db=-80
		loops[kind]=player
	# Baked houses retain editable box colliders even though their art is batched.
	for building in game.town.get_children():
		for child in building.get_children():
			if child is StaticBody3D:
				for shape in child.get_children():
					if shape is CollisionShape3D and shape.shape is BoxShape3D and shape.shape.size.is_equal_approx(Vector3(8,5,6)): child.add_to_group("masonry_collision")
	game.truck.body_entered.connect(_truck_contact)

func _spatial_player() -> AudioStreamPlayer3D:
	var player:=AudioStreamPlayer3D.new()
	player.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	player.unit_size=6
	player.max_distance=80
	player.max_db=0
	add_child(player)
	return player

func _update_listener() -> void:
	var camera: Camera3D=game.camera
	var focus: Vector3=game.truck.global_position
	var cinematic: bool=game.intro and game.intro.active or game.travel and game.travel.active
	if cinematic:
		# The orthographic lens is deliberately hundreds of metres away to
		# avoid clipping furniture. Listen near its view of the mat instead.
		var depth:=camera.global_position.y/maxf(.01,camera.global_basis.z.y)
		focus=camera.global_position-camera.global_basis.z*depth
	listener.global_transform=Transform3D(camera.global_basis,focus+camera.global_basis.z*(maxf(6,camera.size*.08) if cinematic else 4.0))

func play(kind: String, at: Vector3, strength: float=1.0, cooldown: float=.18, pitch: float=1.0) -> bool:
	if game.paused or game.loading or not bank.has(kind): return false
	_update_listener()
	var perimeter: bool=kind=="block_land" and (game.intro and game.intro.active or game.travel and game.travel.active)
	var reach:=240.0 if perimeter else 80.0
	if listener.global_position.distance_to(at)>reach or time-float(last.get(kind,-100))<cooldown: return false
	last[kind]=time
	counts[kind]=int(counts.get(kind,0))+1
	var variant:=rng.randi_range(0,bank[kind].size()-1)
	if VARIANTS.has(kind):
		# Never the same take twice in a row.
		if last_variant.has(kind):
			variant=rng.randi_range(0,bank[kind].size()-2)
			if variant>=last_variant[kind]: variant+=1
		last_variant[kind]=variant
	if DisplayServer.get_name()=="headless": return true
	for player in players:
		if player.playing: continue
		player.global_position=at
		player.stream=bank[kind][variant]
		# The tour hears the entire wooden cascade. Inverse-distance plus
		# max-distance fading made the southern edge effectively silent. Keep
		# its stereo direction but use a consistent, quiet cinematic level.
		player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED if perimeter else AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.max_distance=0 if perimeter else reach
		player.unit_size=6
		player.pitch_scale=pitch*rng.randf_range(.94,1.06)
		player.volume_db=float(LEVELS[kind])+(-6.0 if perimeter else 0.0)+linear_to_db(clampf(strength,.2,1.2))
		if kind in IMPACTS: player.volume_db+=linear_to_db(.85)
		player.play()
		return true
	return false

func prop_impact(kind: String, at: Vector3, speed: float) -> void:
	var sound: String={"tree":"wood","bench":"wood","fence":"fence","lamp":"metal","rail_sign":"wood","hydrant":"metal","bush":"bush","planter":"ceramic","flower_pot":"ceramic","traffic_cone":"plastic","tent":"cloth","tire_stack":"plastic","parked_racer":"plastic","snowman":"bush","snow_fence":"fence","cocoa_table":"wood","snow_sign":"wood"}.get(kind,"wood")
	# A hedge can contain five adjacent bodies: one quiet rustle covers the pass.
	if kind=="bush":
		play(sound,at,clampf(speed/12,.35,.70),.85)
	else: play(sound,at,clampf(speed/10,.45,1.1))

func _truck_contact(body: Node) -> void:
	var speed:=Vector2(truck_velocity.x,truck_velocity.z).length()
	if speed<2.0: return
	if body is BreakableProp:
		if not body.loose: prop_impact(body.kind,body.global_position,speed)
	elif body is RigidBody3D and body.name.begins_with("NeighbourCar"):
		var delta: Vector3=truck_velocity-body.linear_velocity
		if delta.length()>2:
			play("car_bump",body.global_position,clampf(delta.length()/12,.4,1.0),.4)
			play("honk",body.global_position,.7,1.8)
			for car in game.life.cars:
				if car.node==body: car.coast=maxf(car.coast,.8)
	elif body.is_in_group("wooden_boundary"):
		play("wood",game.truck.global_position,clampf(speed/14,.4,.8),.65)
	elif body.is_in_group("masonry_collision"):
		play("brick",game.truck.global_position,clampf(speed/12,.4,1.1),.5)

func _physics_process(_dt: float) -> void:
	if not game.paused: truck_velocity=game.truck.linear_velocity

func _process(dt: float) -> void:
	for player in players: player.stream_paused=game.paused
	ringtone.stream_paused=game.paused
	for player in loops.values(): player.stream_paused=game.paused
	for emitter in hydrant_emitters.values(): emitter.player.stream_paused=game.paused
	if game.paused: return
	_update_listener()
	_update_hydrant_jets(dt)
	time+=dt
	var refilling: bool=game.refill_hose!=null and game.refill_hose.active and game.truck.water<game.truck.tank_capacity
	_update_loop("refill",refilling,game.truck.global_position,dt)
	_update_loop("fire_sizzle",time<fire_contact_until,fire_contact_position,dt)
	var tire_gain: float=game.truck.effects.tire_sound_strength if not game.loading else 0.0
	var ice_slip: float=game.truck.surface_slip if game.truck.grounded and not game.loading else 0.0
	var ice_speed:=Vector2(game.truck.linear_velocity.x,game.truck.linear_velocity.z).length()
	var ice_gain: float=clampf((ice_speed-1.4)/10.0,0.0,1.0)*ice_slip if ice_slip>.15 else 0.0
	_update_loop("tire_scrub",tire_gain>0 and ice_slip<.4,game.truck.global_position,dt,tire_gain)
	_update_loop("ice_glide",ice_gain>0.04,game.truck.global_position,dt,ice_gain)
	var ringing: bool=game.phone_ringing()
	if ringing and not was_ringing:
		counts.ringtone=int(counts.get("ringtone",0))+1
		ring_gain=1.0
		ringtone.volume_db=-24
		if DisplayServer.get_name()!="headless": ringtone.play()
	# Answering can interrupt a note before the clip's baked release. Fade
	# first, then stop below audibility instead of cutting a nonzero sample.
	if not ringing:
		ring_gain*=exp(-70*dt)
		ringtone.volume_db=-24+linear_to_db(maxf(.00001,ring_gain))
		if ring_gain<.001: ringtone.stop()
	was_ringing=ringing
	var local: Vector3=game.truck.position-TownLayout.POOL
	var inside: bool=absf(local.x)<4.4 and absf(local.z)<2.4 and game.truck.position.y<game.town.pool_water.position.y+1.1
	if inside and not in_pool and game.truck.linear_velocity.y<-.8: play("splash",game.truck.position,1.0,2.0)
	in_pool=inside
	cat_time-=dt
	if cat_time<=0:
		cat_time=rng.randf_range(9,15)
		if not game.cat_rescued and not game.rescue_running: play("meow",game.town.cat.global_position,.7,3)

func fire_hit(amount: float, at: Vector3) -> void:
	if game.paused or amount<=0: return
	# Renew a short contact window, rather than restarting audio per droplet.
	fire_contact_until=time+.12
	fire_contact_position=at

func _update_loop(kind: String, active: bool, at: Vector3, dt: float, target_gain: float=1.0) -> void:
	active=active and listener.global_position.distance_to(at)<80
	var player: AudioStreamPlayer3D=loops[kind]
	player.global_position=at
	if active and float(loop_levels[kind])<.001:
		counts[kind]=int(counts.get(kind,0))+1
		var clip: AudioStreamWAV=bank[kind][rng.randi_range(0,2)]
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_end=clip.data.size()/2
		player.stream=clip
		player.pitch_scale=rng.randf_range(.97,1.03)
		if DisplayServer.get_name()!="headless": player.play()
	loop_active[kind]=active
	var gain:=lerpf(float(loop_levels[kind]),target_gain if active else 0.0,1-exp(-10*dt))
	loop_levels[kind]=gain
	player.volume_db=float(LEVELS[kind])+linear_to_db(maxf(.00001,gain))
	if not active and gain<.001: player.stop()

func _update_hydrant_jets(dt: float) -> void:
	for source in game.get_tree().get_nodes_in_group("broken_hydrant_sources"):
		var at: Vector3=source.prop.home.origin+Vector3.UP*.4
		var active: bool=source.prop.loose and source.is_visible_in_tree() and source.can_process() and not game.loading and not game.intro.active and not game.travel.active and listener.global_position.distance_to(at)<45
		if not hydrant_emitters.has(source):
			if not active: continue
			var player:=_spatial_player()
			player.max_distance=45
			player.volume_db=-80
			var clip: AudioStreamWAV=bank.hydrant_jet[rng.randi_range(0,2)]
			clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
			clip.loop_end=clip.data.size()/2
			player.stream=clip
			player.pitch_scale=rng.randf_range(.96,1.04)
			hydrant_emitters[source]={"player":player,"gain":0.0}
		var emitter: Dictionary=hydrant_emitters[source]
		emitter.player.global_position=at
		if active and not emitter.player.playing and emitter.gain<.001:
			counts.hydrant_jet=int(counts.get("hydrant_jet",0))+1
			if DisplayServer.get_name()!="headless": emitter.player.play()
		emitter.gain=lerpf(emitter.gain,1.0 if active else 0.0,1-exp(-7*dt))
		emitter.player.volume_db=float(LEVELS.hydrant_jet)+linear_to_db(maxf(.00001,emitter.gain))
		if not active and emitter.gain<.001: emitter.player.stop()
