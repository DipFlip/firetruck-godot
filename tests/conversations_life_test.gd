extends SceneTree
var game: Node3D
var failures:=0
func _initialize() -> void: call_deferred("run")
func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame
func check(ok: bool, description: String) -> void:
	print(("PASS: " if ok else "FAIL: ")+description)
	if not ok: failures+=1
func press_space() -> void:
	var event:=InputEventAction.new()
	event.action="jump"
	event.pressed=true
	game._unhandled_input(event)
func click(point: Vector2, touch: bool=false) -> void:
	if touch:
		var event:=InputEventScreenTouch.new()
		event.position=point
		event.pressed=true
		game._unhandled_input(event)
	else:
		var event:=InputEventMouseButton.new()
		event.position=point
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=true
		game._unhandled_input(event)
func run() -> void:
	root.size=Vector2i(1280,800)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.call_timer=0
	game.stage=1
	game.truck.freeze=true
	game.truck.use_automation=true
	game.life.set_physics_process(false)
	game.truck.position=TownLayout.MAYA+Vector3(0,1,5)
	game.camera_focus=game.truck.position
	game.proximity_latches[0]=true
	await frames(3)
	check(game.hud.prompt_label.text.is_empty() and not game.hud.prompt_panel.visible,"No ladder hint before speaking to Maya, even beside the cat mission")
	press_space()
	check(game.dialogue_active and game.dialogue_actor==game.town.people[0] and game.truck.charge==0,"Space starts a nearby NPC conversation without winding up a jump")
	await frames(3)
	check(not game.hud.prompt_panel.visible,"Ladder hint stays hidden while Maya is talking")
	var message: String=game.hud.dialogue_text
	check(game.hud.full_text==message and game.hud.dialogue_pages.size()==1,"The entire instruction is one message")
	check(game.dialogue_control.interrupting and game.hud.char_count<message.length(),"The first mission briefing interrupts control and types out its words")
	click(game.hud.dialogue_panel.position+game.hud.dialogue_panel.size*.5)
	check(game.dialogue_active and game.hud.char_count==message.length(),"The first click reveals the whole briefing without closing it")
	click(game.hud.dialogue_panel.position+game.hud.dialogue_panel.size*.5)
	check(not game.dialogue_active,"Clicking acknowledges the complete mission briefing")
	await frames(3)
	check(game.hud.prompt_label.text=="Press E to extend the ladder" and game.hud.prompt_panel.visible,"After Maya's briefing the desktop hint only explains how to extend the ladder")
	game.hud.touch_mode=true
	await frames(3)
	check(game.hud.prompt_label.text=="Press 'ladder' to extend the ladder","Touch hint names the ladder button instead of a keyboard key")
	game.hud.touch_mode=false
	game.controls.set_mode(ControlPrompts.Mode.GAMEPAD)
	await frames(2)
	check(game.hud.prompt_label.text=="Press B to extend the ladder" and game.hud.prompt_rich.text.contains("pad_east.svg"),"Gamepad hint shows the east face-button glyph for the ladder")
	game.controls.set_mode(ControlPrompts.Mode.KEYBOARD)
	game.truck.extend_ladder()
	await frames(3)
	check(game.hud.prompt_label.text.is_empty(),"An extended ladder needs no extra approach/status hint")
	game.truck.retract_ladder()
	game.rescue_running=true
	await frames(3)
	check(game.hud.prompt_label.text.is_empty(),"Cat climbing animation does not use the hint area for updates")
	game.rescue_running=false
	await frames(65)
	var actor: Node3D=game.town.people[0]
	var at: Vector2=game.camera.unproject_position(actor.global_position+Vector3.UP*1.3)
	click(at,true)
	check(game.dialogue_active and game.dialogue_actor==actor,"Tapping the neighbour starts another conversation after the proximity latch")
	check(not game.dialogue_control.interrupting,"Repeat conversation permits driving")
	click(game.hud.dialogue_panel.position+game.hud.dialogue_panel.size*.5)
	check(game.dialogue_active and game.hud.char_count==game.hud.full_text.length(),"Clicking the repeat bubble reveals all words")
	game.truck.position=TownLayout.MAYA+Vector3(0,1,12)
	game.truck.reset_physics_interpolation()
	await frames(120)
	check(game.npc_in_view(actor) and game.dialogue_active,"Driving beyond the old nine-meter cutoff keeps a visible neighbour talking")
	game.truck.position=TownLayout.MAYA+Vector3(0,1,45)
	game.truck.reset_physics_interpolation()
	await frames(120)
	check(not game.dialogue_active and not game.npc_in_view(actor),"Conversation closes only after the entire neighbour leaves the view")
	game.set_process(false)
	for screen in [Vector2i(390,564),Vector2i(320,330),Vector2i(844,390),Vector2i(1440,900)]:
		root.size=screen
		game.hud.touch_mode=screen.x<1100
		await frames(3)
		game.hud.begin_dialogue("MAYA",message)
		await frames(3)
		check(game.hud.full_text==message and game.hud.dialogue_pages.size()==1,"Complete message on "+str(screen))
		check(game.hud.dialogue_label.get_minimum_size().y<=game.hud.dialogue_label.size.y+.1,"All wrapped rows fit in their label on "+str(screen))
		check(game.hud.dialogue_panel.size.y<game.hud.size.y-20,"Full message bubble fits the available screen on "+str(screen))
	game.end_dialogue()
	game.hud.dialogue_text=""
	game.life.set_physics_process(true)
	var bird: Dictionary=game.life.ground_birds[0]
	game.truck.position=bird.home+Vector3(0,1,4)
	await frames(60)
	check(bird.mode=="flee" and bird.node.position.y>2,"Ground birds take flight when the truck approaches")
	game.truck.position=Vector3(70,1,70)
	await frames(440)
	check(bird.mode=="ground" and bird.node.position.distance_to(bird.home)<.05,"Birds return to the ground after the truck leaves")
	for car in game.life.cars: car.node.freeze=true
	game.life.set_physics_process(false)
	# Half a second of water is insufficient; a full second reaches the
	# threshold once, and continued spray cannot repeat the honk immediately.
	for car in game.life.cars:
		for i in 35:
			game._water_hit(car.node.to_global(Vector3(.8,.9,0)),.018)
			game.life._physics_process(1.0/60)
		check(car.honk_count==0,"Car does not honk prematurely")
		for i in 30:
			game._water_hit(car.node.to_global(Vector3(.8,.9,0)),.018)
			game.life._physics_process(1.0/60)
		check(car.honk_count==1 and not game.rewards.sparkles.is_empty(),"Each town car honks and sparkles after about one second of water")
		for i in 60:
			game._water_hit(car.node.to_global(Vector3(.8,.9,0)),.018)
			game.life._physics_process(1.0/60)
		check(car.honk_count==1,"Continuous spray has a cooldown instead of honking every frame")
	var washed: Dictionary=game.life.cars[0]
	washed.node.position=Vector3(-60,.12,-48)
	washed.node.rotation=Vector3.ZERO
	washed.wet_age=10.0
	washed.wash_time=0.0
	washed.wash_cooldown=0.0
	washed.honk_count=0
	game.truck.position=Vector3(-60,.85,-40)
	# The fixture keeps the chassis frozen; explicitly enable its hose after
	# the interrupting briefing restored that original frozen state.
	game.truck.enabled=true
	game.truck.automated_aim=washed.node.position+Vector3.UP*.9
	game.truck.automated_spray=true
	game.truck.reset_physics_interpolation()
	for i in 135:
		await physics_frame
		game.life._physics_process(1.0/60)
		for car in game.life.cars: car.node.freeze=true
	check(washed.honk_count==1 and game.truck.water<99,"Actual hose droplets collide with a car and trigger its wash reaction")
	game.truck.automated_spray=false
	# Town pedestrians steer around talkers and never dodge onto an active speaker.
	var june: Node3D=game.town.people[2]
	game.truck.position=june.position+Vector3(0,1,-6)
	game.truck.reset_physics_interpolation()
	game.talk("JUNE","Thanks for stopping by!",4,true)
	var june_walker: Dictionary=game.life.walkers[5]
	june_walker.node.position=Vector3(-53,.16,-7)
	june_walker.next=4
	june_walker.hop=1.0
	june_walker.cooldown=0.0
	var closest_to_talker:=INF
	for i in 450:
		game.life._physics_process(1.0/60)
		closest_to_talker=minf(closest_to_talker,june_walker.node.global_position.distance_to(june.global_position))
	check(closest_to_talker>=2.25 and june_walker.node.position.x>-46,"A displaced town walker detours around the active talker instead of walking through them")
	june_walker.node.position=june.position+Vector3(0,.16,2.4)
	june_walker.hop=1.0
	june_walker.cooldown=0.0
	game.life._begin_dodge(june_walker,{"vehicle":game.truck,"velocity":Vector3(0,0,-8),"offset":Vector3(0,0,-2)})
	for i in 35:
		game.life._physics_process(1.0/60)
		closest_to_talker=minf(closest_to_talker,june_walker.node.global_position.distance_to(june.global_position))
	check(closest_to_talker>=2.25,"Vehicle dodges never hop a bystander into the NPC being spoken to")
	game.end_dialogue()
	var south_walker: Dictionary=game.life.walkers[4]
	south_walker.node.position=south_walker.path[0]
	south_walker.next=1
	south_walker.hop=1.0
	for i in 2400: game.life._physics_process(1.0/60)
	check(south_walker.next!=2 or south_walker.node.position.x>20,"South-block walker circulates cleanly past the relocated pool and Oliver")
	game._water_hit(TownLayout.FIRE+Vector3.UP*1.8,20)
	game._water_hit(TownLayout.DOG+Vector3.UP*.7,20)
	game._water_hit(TownLayout.POOL+Vector3.UP*game.town.pool_water.position.y,20)
	game.stage=3
	game.fire_feedback=1
	game.truck.position=TownLayout.FIRE+Vector3(0,1,3)
	game._process(0)
	check(game.hud.prompt_label.text.is_empty(),"Fire cooling feedback does not become a hint banner")
	game.stage=4
	game.dog_done=false
	game.truck.position=TownLayout.JUNE+Vector3(0,1,3)
	game.proximity_latches[2]=true
	game._process(0)
	check(game.hud.prompt_label.text.is_empty(),"Dog wash percentage does not become a hint banner")
	check(game.hud.toast_label.text.is_empty(),"Mission completion uses sparkles and thanks without a banner")
	check(game.rewards.sound.stream.data.decode_s16(game.rewards.sound.stream.data.size()-2)==0,"Reward chime ends in silence without an abrupt cutoff")
	game.queue_free()
	await process_frame
	await process_frame
	print("CONVERSATION / LIFE CHECKS: ","ALL PASS" if failures==0 else str(failures)+" failed")
	quit(0 if failures==0 else 1)
