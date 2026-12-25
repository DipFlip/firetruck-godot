extends SceneTree
# Washing Biscuit is cheap and June never gets in the way of it; a lap warns
# before it stops counting; and the motorway drive takes a fifth less time.
var game: Node3D
var failures:=0
func _initialize() -> void: call_deferred("run")
func frames(n: int) -> void:
	for i in n: await physics_frame
func check(ok: bool, words: String) -> void:
	print(("PASS: " if ok else "FAIL: ")+words)
	if not ok: failures+=1
func wash(from: Vector3, aim: Vector3) -> Dictionary:
	game.dog_progress=0
	game.truck.position=TownLayout.DOG+from
	game.truck.linear_velocity=Vector3.ZERO
	game.truck.automated_aim=aim
	game.truck.automated_spray=false
	await frames(20)
	game.dog_progress=0
	game.truck.water=100
	game.truck.automated_spray=true
	var june: Node3D=game.town.people[2]
	var result:={"done":false,"wet":false,"left":100.0}
	for i in 420:
		await physics_frame
		if game.spray_reactions.active.has(june): result.wet=true
		# Stop just short, so that the thank-you scene does not begin.
		if game.dog_progress>.95:
			result.done=true
			break
	result.left=game.truck.water
	game.dog_progress=0
	game.truck.automated_spray=false
	await frames(40)
	return result
func run() -> void:
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.intro.finish()
	game.call_timer=0
	game.stage=4
	game.truck.use_automation=true
	Input.action_press("brake")
	game.proximity_latches[2]=true
	await frames(5)
	var june: Vector3=game.town.people[2].global_position
	var most:=0.0
	var washed:=0
	var wet:=0
	var tries:=0
	for from in [Vector3(0,1,7),Vector3(6.5,1,4),Vector3(4,1,6.5),Vector3(-3,1,7.5)]:
		for aim in [TownLayout.DOG+Vector3.UP*.7,TownLayout.DOG.lerp(june,.45)+Vector3.UP*.7]:
			var result:=await wash(from,aim)
			tries+=1
			washed+=int(result.done)
			wet+=int(result.wet)
			most=maxf(most,100-result.left)
			print("  from ",from," aim ",aim," ",result)
	check(washed==tries,"Every way of aiming at Biscuit, even halfway to June, washes him (%d of %d)"%[washed,tries])
	check(wet==0,"June stays out of the water while he is washed (%d times wet)"%wet)
	check(most<20,"One wash takes less than a fifth of the tank (%.1f)"%most)
	if "limit" in ToyRaceTrack.new():
		check(RaceLimit.warning(RaceLimit.TRUCK_WIDTH*3)==0 and RaceLimit.warning(RaceLimit.TRUCK_WIDTH*2.4)>.15 and RaceLimit.warning(RaceLimit.TRUCK_WIDTH*1.5)==1,"The off-limits pattern appears about two and a half truck widths before it")
		check(is_equal_approx(ToyRaceTrack.LAP_LIMIT-RaceCourse.HALF_WIDTH,13*.85),"Eleven metres of grass beside the road still count as the lap")
		var zone: ArrayMesh=game.travel.race.limit.mesh
		var spots:=zone.surface_get_arrays(0)
		var marks: PackedVector2Array=spots[Mesh.ARRAY_TEX_UV]
		var faces: PackedInt32Array=spots[Mesh.ARRAY_INDEX]
		var right:=true
		var painted:=0.0
		for n in spots[Mesh.ARRAY_VERTEX].size():
			var at: Vector3=spots[Mesh.ARRAY_VERTEX][n]
			right=right and absf(marks[n].x-(RaceCourse.distance_to_track(Vector2(at.x,at.z))-ToyRaceTrack.LAP_LIMIT))<.01
		for n in range(0,faces.size(),3):
			if marks[faces[n]].x>0 and marks[faces[n+1]].x>0 and marks[faces[n+2]].x>0: painted+=RaceLimit.STEP*RaceLimit.STEP*.5
		check(right and painted>2000,"The pattern fills the whole area beyond the limit (%d square metres)"%painted)
		check(PlayMatTravel.RACE_INTRO_PACE>=1.24,"The motorway drive runs a fifth shorter")
	Input.action_release("brake")
	game.queue_free()
	print("DOG AND LIMIT: ",failures," FAILURES")
	quit(failures)
