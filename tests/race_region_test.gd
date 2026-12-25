extends SceneTree
# The ground that counts as the lap travels with the truck: every line around
# the circuit stays allowed, and crossing to another stretch ends the lap.
var game: Node3D
var failures:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, words: String) -> void:
	print(("PASS: " if ok else "FAIL: ")+words)
	if not ok: failures+=1
func beside(along: float, offset: float) -> Vector2:
	var way:=(RaceCourse.point_at(along+.5)-RaceCourse.point_at(along-.5)).normalized()
	return RaceCourse.point_at(along)+Vector2(-way.y,way.x)*offset
# Nothing solid stands in a truck's way between two places.
func unobstructed(a: Vector2, b: Vector2) -> bool:
	var side:=(b-a).normalized().orthogonal()
	for offset: float in [-1.6,-.8,0,.8,1.6]:
		var from:=ToyRaceTrack.ORIGIN+Vector3(a.x+side.x*offset,1,a.y+side.y*offset)
		var to:=ToyRaceTrack.ORIGIN+Vector3(b.x+side.x*offset,1,b.y+side.y*offset)
		if not game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,0xFFFFFFFF,[game.truck.get_rid()])).is_empty(): return false
	return true
func run() -> void:
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.call_timer=0
	game.intro.finish()
	game.travel.start(true)
	game.travel.finish()
	game.travel.set_process(false)
	var race: ToyRaceTrack=game.travel.race
	var lap:=RaceCourse.lap_length()
	race.set_physics_process(false)
	for i in 3: await physics_frame
	var tightest:=INF
	for offset: float in [-11,-9,-6,0,6,9,11]:
		race.progress=RaceCourse.gate_distance(0)
		for metre in int(lap)+1: tightest=minf(tightest,race.lap_room(beside(RaceCourse.gate_distance(0)+metre,offset)))
	check(tightest>3,"A whole lap keeps counting on any line up to five metres into the grass (%.1f m spare)"%tightest)
	# Straight lines between two places on the lap: how much driving do they save?
	var saved:=0.0
	var saved_before:=0.0
	var shortcut:=Vector2.ZERO
	for from in range(0,int(lap),6):
		for to in range(0,int(lap),6):
			var ahead:=fposmod(to-from,lap)
			if ahead<40 or ahead>lap/2: continue
			var a:=RaceCourse.point_at(from)
			var b:=RaceCourse.point_at(to)
			var allowed:=true
			var level:=true
			for step in 31:
				var at:=a.lerp(b,step/30.0)
				allowed=allowed and RaceCourse.distance_to_track(at)<ToyRaceTrack.LAP_LIMIT
				level=level and absf(RaceCourse.surface_at(Vector3(at.x,9,at.y)).height)<.1
			if not allowed: continue
			var saving:=ahead-a.distance_to(b)
			if level and saving>saved_before and unobstructed(a,b):
				saved_before=saving
				shortcut=Vector2(from,to)
			race.progress=from
			for step in 31: allowed=allowed and race.lap_room(a.lerp(b,step/30.0))>0
			if allowed and absf(wrapf(race.progress-to,-lap/2,lap/2))<8: saved=maxf(saved,saving)
	check(saved_before>80 and saved<45,"Cutting across saves %.0f m at most, where a fixed region allowed %.0f m on open ground alone"%[saved,saved_before])
	# The real truck, in a real trial, takes that best old shortcut.
	var goal:=RaceCourse.point_at(shortcut.y)
	var start:=RaceCourse.point_at(shortcut.x)
	race.challenge.active=true
	race.challenge.solo=true
	race.running=true
	race.checkpoint=1
	race.progress=shortcut.x
	race.previous=start
	race.previous_height=.82
	race.set_physics_process(true)
	game.truck.use_automation=true
	game.truck.global_position=ToyRaceTrack.ORIGIN+Vector3(start.x,.85,start.y)
	game.truck.linear_velocity=Vector3.ZERO
	game.truck.reset_physics_interpolation()
	game.truck.drive_guide=func(_v,_dt):
		var here: Vector3=game.truck.global_position-ToyRaceTrack.ORIGIN
		return Vector3(goal.x-here.x,0,goal.y-here.z).normalized()
	var warned:=0.0
	for i in 600:
		await physics_frame
		if not race.running: break
		warned=race.limit.strength
	var end: Vector3=game.truck.global_position-ToyRaceTrack.ORIGIN
	print("  from ",start," towards ",goal," stopped counting at ",end)
	check(not race.running and Vector2(end.x,end.z).distance_to(goal)>8,"Driving the old best shortcut ends the lap before it pays off")
	check(warned>.6,"The stripes show before that happens (strength %.2f)"%warned)
	game.truck.drive_guide=Callable()
	print("RACE REGION: ",failures," FAILURES")
	game.queue_free()
	await process_frame
	quit(failures)
