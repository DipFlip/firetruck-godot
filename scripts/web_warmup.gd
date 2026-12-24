class_name WebWarmup
extends Node

# Draws everything once behind the loading screen, on every platform, so that
# no place or result is prepared for the first time while someone is playing.

static var web_warmed:=false
var game: Node3D
var rendered_views:=0

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS

func _draw_frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
		await get_tree().process_frame

func _warm_tour(is_race: bool) -> void:
	game.travel.begin_assembly(is_race)
	# Draw the actual close-up, shadow and fading-print paths behind the
	# loading screen, using the same materials retained for the live intro.
	for elapsed in [1.8,4.2,8.5,13.0,18.0,21.0,23.2]:
		game.travel.mat.show_mat(is_race,RollingMat.rollout_amount(elapsed-(.4 if is_race else 0.0)),ToyRaceTrack.ORIGIN if is_race else Vector3.ZERO)
		game.travel.grow_assembly(PlayMatTravel.arrival_progress(elapsed,is_race))
		game.travel.assembly_camera(elapsed,is_race)
		game.travel.mat.fade_print(1-smoothstep(PlayMatTravel.PRINT_FADE_START,PlayMatTravel.PRINT_FADE_END,elapsed))
		if elapsed>=PlayMatTravel.SCENERY_READY:
			game.travel.finish_assembly()
			var focus: Vector3=game.travel.assembly_origin+(ToyRaceTrack.SPAWN if is_race else Vector3(0,.855,12))
			game.camera.position=focus+game.gameplay_camera_offset()
			game.camera.look_at(focus)
			game.camera.size=25.8
			game.camera.far=500 if is_race else 250
			game.travel.cinematic_shadows(focus)
		await _draw_frames(2)
	game.travel.finish_assembly()

func _look_at(at: Vector3, lens: float) -> void:
	game.camera.position=at+game.gameplay_camera_offset()
	game.camera.look_at(at)
	game.camera.size=lens
	game.travel.cinematic_shadows(at)

# The finish banner, the winner's ceremony and the record board all appear in
# the very moment a lap ends.
func _warm_results() -> void:
	var race: ToyRaceTrack=game.travel.race
	var challenge: RaceChallenge=race.challenge
	var board:=race.billboard.text
	race.billboard.text="PERSONAL BEST\nBEST LAP 0123456789:.-"
	_look_at(race.billboard.global_position,25.8)
	race.limit.paint.set_shader_parameter("strength",.5)
	race.limit.show()
	race.checkpoint_flag.show()
	race.timer_label.text="TIME TRIAL  0123456789:.·"
	race.timer_label.show()
	challenge.overlay.show()
	challenge.result_panel.show()
	challenge.result_label.text="You won! Quinn wins this time!\nYour time: 0123456789:.\nCome back anytime and challenge me again!"
	challenge.result_panel.size=Vector2(420,260)
	challenge.result_label.size=Vector2(400,160)
	challenge.countdown_label.text="FINISH! 0123456789:.\nNEW BEST! GO"
	for font_size in [36,46,72]:
		challenge.countdown_label.add_theme_font_size_override("font_size",font_size)
		await _draw_frames(2)
	race.limit.hide()
	race.checkpoint_flag.hide()
	race.timer_label.text=""
	race.timer_label.hide()
	challenge.countdown_label.text=""
	challenge.result_label.text=""
	challenge.result_panel.hide()
	challenge.overlay.hide()
	race.billboard.text=board
	var awards: RaceAwards=challenge.awards
	awards.troupe.show()
	var confetti:=awards.confetti.visible
	awards.confetti.show()
	_look_at(ToyRaceTrack.ORIGIN+RaceAwards.PODIUM+Vector3(0,2,4),16)
	await _draw_frames(3)
	awards.confetti.visible=confetti
	awards.troupe.hide()

func _warm_winter() -> void:
	var winter: ToyWinterVillage=game.travel.winter
	winter.show()
	winter.mat.show()
	game.camera.far=500
	# One tile of ice, so that its clear glaze is ready for the first spray.
	var tile: MeshInstance3D=winter.rink_tiles[0].mesh
	tile.show()
	var spots: Array[Vector3]=[ToyWinterVillage.SPAWN,ToyWinterVillage.RINK_CENTER,ToyWinterVillage.BONFIRE_POS,ToyWinterVillage.OWL_TREE,ToyWinterVillage.SLED_START,Vector3(20,0,16),Vector3(-56,0,20)]
	for i in spots.size():
		_look_at(ToyWinterVillage.ORIGIN+spots[i],25.8 if i>0 else 175.0)
		await _draw_frames(2)
	_look_at(ToyWinterVillage.ORIGIN+ToyWinterVillage.SPAWN,25.8)
	await _draw_frames(2)
	tile.hide()
	winter.mat.hide()
	winter.hide()

# Browsers have their own loading page; elsewhere a plain cover does its job.
func _cover() -> CanvasLayer:
	var layer:=CanvasLayer.new()
	layer.layer=120
	add_child(layer)
	var sheet:=ColorRect.new()
	sheet.color=FireHUD.INK
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(sheet)
	var words:=Label.new()
	words.text="Unrolling the play mat…"
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	words.add_theme_font_override("font",game.hud.bold)
	words.add_theme_font_size_override("font_size",30)
	words.add_theme_color_override("font_color",FireHUD.PAPER)
	layer.add_child(words)
	return layer

func run() -> void:
	if not OS.has_feature("web"): _cover()
	# Compatibility compiles shader variants on first draw, not on resource load.
	# Keep the HTML loading screen up while the actual town and effects render.
	var tree:=get_tree()
	tree.paused=true
	game.loading=true
	# Compile the gauge's canvas path behind the loading screen too.
	game.hud.water_entrance_scale=1
	game.hud.queue_redraw()
	game.music.stream_paused=true
	game.audio.stream_paused=true
	var camera: Camera3D=game.camera
	var saved_transform:=camera.transform
	var saved_size:=camera.size
	var proxies:=Node3D.new()
	game.add_child(proxies)
	var pool_proxy:=make_pool_proxy(game.town.pool_water)
	proxies.add_child(pool_proxy)
	pool_proxy.position=Vector3(0,1.5,0)
	var sources: Array[MeshInstance3D]=[
		game.truck.pool[0],game.truck.splash_pool[0],game.truck.ring_pool[0],
		game.truck.effects.dust_pool[0],game.truck.effects.track_pool[0],
		game.atmosphere.steam_pool[0],game.rewards.star_pool[0]]
	sources.append(game.railway.smoke[0].mesh)
	sources.append(game.dog_puddle.surfaces[1])
	# Include the transparent fade path used when a tree/prop is knocked loose.
	for prop in game.interactions.props:
		if prop.kind=="tree":
			for mesh in prop.meshes:
				if mesh is MeshInstance3D: sources.append(mesh)
			break
	for i in sources.size():
		var source:=sources[i]
		var proxy:=MeshInstance3D.new()
		proxy.mesh=source.mesh
		proxy.material_override=source.material_override
		for surface in source.mesh.get_surface_count():
			proxy.set_surface_override_material(surface,source.get_surface_override_material(surface))
		proxy.cast_shadow=source.cast_shadow
		proxies.add_child(proxy)
		proxy.position=Vector3((i%4-1.5)*2,2,float(i/4)*2)
		if i>=7: proxy.transparency=.5
		if proxy.material_override is ShaderMaterial: TownProps.effect_opacity(proxy,.6)
	# The live spray uses instancing/vertex colours, not the individual pool.
	var water_sample:=MultiMesh.new()
	water_sample.transform_format=MultiMesh.TRANSFORM_3D
	water_sample.use_colors=true
	water_sample.mesh=game.truck.water_batch.multimesh.mesh
	water_sample.instance_count=1
	water_sample.set_instance_transform(0,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.4),Vector3.ZERO))
	water_sample.set_instance_color(0,FireEngine.WATER_COLORS[0])
	var water_proxy:=MultiMeshInstance3D.new()
	water_proxy.multimesh=water_sample
	water_proxy.material_override=game.truck.water_batch.material_override
	water_proxy.cast_shadow=game.truck.water_batch.cast_shadow
	proxies.add_child(water_proxy)
	water_proxy.position=Vector3(2,3,0)
	# Render the opaque refill shader before the first hydrant connection.
	var hose_proxy:=MeshInstance3D.new()
	hose_proxy.mesh=game.refill_hose.segments[0].mesh
	hose_proxy.material_override=game.refill_hose.segments[0].material_override
	proxies.add_child(hose_proxy)
	hose_proxy.position=Vector3(0,2,0)
	hose_proxy.scale=Vector3(.12,1,.12)
	# Warm the instanced, vertex-coloured broken-hydrant water path too.
	# A visible sample avoids a first-impact shader hitch with the jets hidden.
	for effect in game.interactions.ground_effects:
		if not effect.water: continue
		var sample:=MultiMesh.new()
		sample.transform_format=MultiMesh.TRANSFORM_3D
		sample.use_colors=true
		sample.mesh=effect.water.multimesh.mesh
		sample.instance_count=1
		sample.set_instance_transform(0,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.4),Vector3.ZERO))
		sample.set_instance_color(0,FireEngine.WATER_COLORS[0])
		var proxy:=MultiMeshInstance3D.new()
		proxy.multimesh=sample
		proxy.material_override=effect.water.material_override
		proxy.cast_shadow=effect.water.cast_shadow
		proxies.add_child(proxy)
		proxy.position=Vector3(0,3,0)
		break
	var views: Array[Vector3]=[Vector3.ZERO,Vector3(-36,0,-36),Vector3(36,0,-36),Vector3(-36,0,36),Vector3(36,0,36),TownLayout.FIRE,TownLayout.POOL,TownLayout.DOG,game.railway.engine.position,Vector3.ZERO]
	for i in views.size():
		camera.size=165 if i==0 else (55 if i<5 else 26)
		camera.position=views[i]+game.camera_offset
		camera.look_at(views[i])
		proxies.position=views[i]
		for proxy in proxies.get_children():
			if proxy is MeshInstance3D and proxy.mesh is QuadMesh: proxy.look_at(camera.global_position)
		await _draw_frames(3)
		rendered_views+=1
		if OS.has_feature("web"): JavaScriptBridge.eval("window.firetruckWarmup(%f)" % (float(i+1)/views.size()))
	game.pool_shader_warmed=true
	# Draw the new mat, track and changing billboard before gameplay too.
	game.travel.race.show()
	game.travel.race.mat.show()
	camera.position=ToyRaceTrack.ORIGIN+Vector3(90,130,115)
	camera.look_at(ToyRaceTrack.ORIGIN)
	camera.size=180
	game.travel.mat.show_mat(false,.5,ToyRaceTrack.ORIGIN)
	await _draw_frames(3)
	game.travel.mat.show_mat(true,0,ToyRaceTrack.ORIGIN)
	game.travel.mat.fade_print(.5)
	await _draw_frames(3)
	await _warm_tour(true)
	await _warm_results()
	game.travel.race.hide()
	await _warm_winter()
	await _warm_tour(false)
	game.travel.mat.hide()
	proxies.queue_free()
	camera.transform=saved_transform
	camera.size=saved_size
	# Populate the portrait/font shader paths before the first incoming call.
	for speaker in ["DISPATCH","MAYA","LEO","JUNE","OLIVER","ROWAN","ELSA","BRAM","ASTRID","TORSTEN"]:
		game.hud.begin_dialogue(speaker,"ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz 0123456789.,!? ' · ›")
		game.hud.dialogue_panel.modulate.a=1
		game.hud.dialogue_label.visible_characters=-1
		await _draw_frames(2)
	game.hud.dialogue_panel.hide()
	game.hud.bubble_position_ready=false
	game.hud.full_text=""
	game.hud.dialogue_text=""
	# Prepare the opening frame while simulation is still paused. The shell
	# may finish loading long before the user presses Start.
	game.intro.start()
	await _draw_frames(1)
	web_warmed=true
	game.camera.far=250
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.firetruckReady()")
		while not bool(JavaScriptBridge.eval("window.firetruckStarted === true")):
			await tree.process_frame
	game.music.stream_paused=game.music_muted
	game.audio.stream_paused=false
	game.loading=false
	tree.paused=false
	queue_free()

static func make_pool_proxy(source: MeshInstance3D) -> MeshInstance3D:
	# Visibility and depth are presentation only; never mutate mission progress.
	var proxy:=MeshInstance3D.new()
	proxy.name="PoolWaterWarmup"
	proxy.mesh=source.mesh
	proxy.scale=source.scale
	proxy.cast_shadow=source.cast_shadow
	proxy.material_override=source.material_override.duplicate()
	proxy.material_override.set_shader_parameter("depth",.5)
	return proxy
