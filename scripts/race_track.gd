class_name ToyRaceTrack
extends Node3D

const ORIGIN:=Vector3(400,0,0)
const SPAWN:=Vector3(0,.855,-73)
const WEST_STAND:=Vector3(-52,0,15)
const BROADCAST_POINT:=Vector3(-39,0,14)
const LAP_LIMIT:=RaceCourse.HALF_WIDTH*2.7 # 11 m of grass beyond either edge of the road.
# Only the road this far behind and ahead of the truck counts, so another part
# of the lap that happens to lie close by is no shortcut.
const REACH_BEHIND:=30.0
const REACH_AHEAD:=30.0
# Times run from the grid's GO, so flying-start laps from v2 are kept apart.
const SAVE_PATH:="user://race_record_v3.cfg"
static var GATES: Array[Vector2]:
	get:
		var result: Array[Vector2]=[]
		for i in 4:
			var p:=RaceCourse.gate_position(i)
			result.append(Vector2(p.x,p.z))
		return result
var game: Node3D
var challenge: RaceChallenge
var mat: RollingMat
var active:=false
var running:=false
var lap_time:=0.0
var last_time:=0.0
var best_time:=0.0
var checkpoint:=0
var progress:=0.0 # Metres around the lap.
var previous:=Vector2.ZERO
var billboard: Label3D
var timer_label: Label
var checkpoint_flag: Node3D
var limit: RaceLimit
var jobs: Array[Dictionary]=[]
var hydrant: BreakableProp
var status_clock:=0.0
var previous_height:=.82
var props: Array[BreakableProp]=[]
var suspended_bodies: Array[Dictionary]=[]
var gates: Array[Node3D]=[]
var people: Array[Node3D]=[]
var spectators: Array[Node3D]=[]
var walkers: Array[Dictionary]=[]
var chatter_latches: Dictionary={}
var animation_clock:=0.0
var grill_fire: ToyFire
var ducks: Array[Node3D]=[]
var duck_states: Array[Dictionary]=[]
var audience_states: Array[Dictionary]=[]
var actor_rigs: Dictionary={}
var pond_wet:=false
var pond_splash_clock:=0.0
var crowd_index:=0
var broadcast_head: Node3D
var camera_operator: Node3D
var broadcast_pan:=PI
const CROWD_SKIN_TONES: Array[Color]=[Color("edc6a5"),Color("d9a17b"),Color("b88160"),Color("986747"),Color("744c36"),Color("543c31")]
const CROWD_HAIR_TONES: Array[Color]=[Color("4b3830"),Color("302c29"),Color("694f3f"),Color("99523b"),Color("292826"),Color("c8c6b4")]
const BRIDGE_SAFETY_LAYER:=64
const BRIDGE_RAIL_OFFSET:=8.15
const BRIDGE_RAIL_HALF_THICKNESS:=.12
const BRIDGE_RAIL_BOTTOM:=.62
const BRIDGE_RAIL_TOP:=.82
const NAMES: Array[String]=["KIT","SAMI","NORA","QUINN","PIPER"]
const TIMEKEEPER_POINT:=Vector3(10,0,-64)
const HYDRANT_POINT:=Vector3(-12,0,-68)

func _ready() -> void:
	name="ToyRaceTrack"
	position=ORIGIN
	var saved:=ConfigFile.new()
	if saved.load(SAVE_PATH)==OK:
		var record: Variant=saved.get_value("race","best_seconds",0.0)
		if record is float or record is int:
			if is_finite(float(record)) and float(record)>0: best_time=float(record)
	var room_floor:=MeshInstance3D.new()
	room_floor.name="RacePlayroomFloor"
	var floor_plane:=PlaneMesh.new()
	floor_plane.size=Vector2(800,800)
	room_floor.mesh=floor_plane
	room_floor.material_override=Playroom.wood_finish(Color("c6a47e"),true)
	room_floor.material_override.set_shader_parameter("floor_origin",Vector2(ORIGIN.x,ORIGIN.z))
	room_floor.material_override.set_shader_parameter("pond_hole",Vector4(RaceCourse.POND_CENTRE.x,RaceCourse.POND_CENTRE.y,RaceCourse.POND_RADIUS.x,RaceCourse.POND_RADIUS.y))
	room_floor.material_override.set_shader_parameter("cut_pond",true)
	room_floor.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(room_floor)
	room_floor.position.y=-1.03
	Playroom.make_room_props(self)
	mat=RollingMat.new()
	add_child(mat)
	mat.show_mat(true,0)
	mat.position=Vector3(0,.03,0)
	mat.finish.set_shader_parameter("printed_toys",false)
	_build_pond_ground()
	_build_course()
	_build_boundary()
	var buildings:=Node3D.new()
	buildings.name="ToyBuildings"
	add_child(buildings)
	_build_paddock(buildings)
	_make_breakable_scenery(buildings)
	for i in 4: _make_gate(buildings,i)
	var board:=TownProps.toy_group(buildings,Vector3(18,0,-68),"drop","RecordBoard")
	TownProps.box(board,Vector3(0,3.4,0),Vector3(14,5,.65),Color("426674"),true)
	for x in [-5,5]: TownProps.box(board,Vector3(x,1.4,0),Vector3(.4,2.8,.4),Color("c9a978"))
	billboard=TownProps.label(board,Vector3(0,3.7,.4),"",40)
	billboard.billboard=BaseMaterial3D.BILLBOARD_DISABLED
	billboard.pixel_size=.025
	billboard.font=preload("res://assets/fonts/Nunito.ttf")
	_update_billboard()
	# Optional hose jobs share the truck's existing hit and aiming paths.
	var spill:=TownProps.box(self,Vector3(58,.045,7),Vector3(7,.025,5),Color("765d4b"))
	jobs.append({"title":"Rinse the pit-lane spill","point":Vector3(58,.06,7),"radius":4.5,"progress":0.0,"mesh":spill,"done":false})
	grill_fire=ToyFire.new()
	grill_fire.name="FoodCourtFire"
	grill_fire.game=game
	grill_fire.water_required=1.0/.35
	var grill: BreakableProp=props.filter(func(prop): return prop.kind=="race_grill")[0]
	grill.add_child(grill_fire)
	jobs.append({"title":"Cool the food-stand flare-up","point":Vector3(62,1.9,16),"radius":2.6,"progress":0.0,"mesh":grill_fire,"fire":grill_fire,"done":false})
	var dirt:=TownProps.box(self,Vector3(43,1.8,50.97),Vector3(5.6,1.8,.03),Color("8d765d"))
	jobs.append({"title":"Wash the dusty camper","point":Vector3(43,1.8,51),"radius":3.8,"progress":0.0,"mesh":dirt,"done":false})
	_make_hydrant(HYDRANT_POINT)
	limit=RaceLimit.new(self)
	add_child(limit)
	checkpoint_flag=Node3D.new()
	add_child(checkpoint_flag)
	checkpoint_flag.hide()
	# Batch only fixed decoration; mission overlays and record text stay separate.
	var fixed: Array[Node]=buildings.find_children("*","MeshInstance3D",true,false)
	for mesh_node in fixed:
		if mesh_node is MeshInstance3D and mesh_node.get_child_count()==0: mesh_node.set_meta("batch_static",true)
	# Nested building meshes are already combined by the imported toy assets.
	TownProps.merge_fixed_geometry(buildings,[broadcast_head],"race_paddock")
	TownProps.merge_fixed_geometry(broadcast_head,[],"broadcast_camera_head")
	timer_label=Label.new()
	timer_label.add_theme_font_override("font",preload("res://assets/fonts/Nunito.ttf"))
	timer_label.add_theme_font_size_override("font_size",23)
	timer_label.add_theme_color_override("font_color",Color("fff3d4"))
	timer_label.add_theme_color_override("font_outline_color",Color("294653"))
	timer_label.add_theme_constant_override("outline_size",7)
	timer_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	timer_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	game.hud.add_child(timer_label)
	timer_label.hide()
	challenge=RaceChallenge.new()
	challenge.race=self
	challenge.game=game
	add_child(challenge)
	hide()
	process_mode=Node.PROCESS_MODE_DISABLED

func _food_stand(parent: Node3D, at: Vector3) -> void:
	parent=TownProps.toy_group(parent,at,"grow","SnackShack")
	at=Vector3.ZERO
	TownProps.box(parent,at+Vector3.UP*1.3,Vector3(7,2.6,5),Color("edb472"),true)
	TownProps.box(parent,at+Vector3.UP*3.5,Vector3(8,.4,7),Color("cd7058"))
	for side in [-1,1]:
		TownProps.box(parent,at+Vector3(0,2.25,side*2.55),Vector3(5.7,1.1,.10),Color("526a6b"))
		TownProps.box(parent,at+Vector3(0,1.75,side*3),Vector3(6,.25,1.2),Color("eee0bb"))
		for x in [-3,3]: TownProps.cylinder(parent,at+Vector3(x,2.4,side*3),.10,3.4,Color("ead2a3"))
		for x in [-1.6,0,1.6]:
			TownProps.cylinder(parent,at+Vector3(x,2.1,side*3),.18,.4,Color("e0a162"))
			TownProps.ball(parent,at+Vector3(x,2.33,side*3),Vector3(.4,.12,.4),Color("9faa78"))
	for i in 8:
		TownProps.box(parent,at+Vector3(-3.5+i,3.72,0),Vector3(.5,.06,6.8),Color("efdab0"))
	TownProps.box(parent,at+Vector3(-3.6,1.6,.3),Vector3(.12,2,1.7),Color("6198a4"))

func _camper(parent: Node3D, at: Vector3, colour: Color) -> void:
	parent=TownProps.toy_group(parent,at,"drop","Camper")
	parent.set_meta("bake_variant",colour.to_html(false))
	at=Vector3.ZERO
	TownProps.box(parent,at+Vector3.UP*1.8,Vector3(7,3.0,6),colour,true)
	TownProps.box(parent,at+Vector3.UP*3.4,Vector3(7.2,.3,6.2),Color("eee3c8"))
	for side in [-1,1]:
		TownProps.box(parent,at+Vector3(0,1.05,side*3.06),Vector3(6.6,.28,.08),Color("f3dfb9"))
		for x in [-2,2]:
			TownProps.box(parent,at+Vector3(x,2.3,side*3.07),Vector3(1.6,1.05,.10),Color("e5d9bd"))
			TownProps.box(parent,at+Vector3(x,2.3,side*3.14),Vector3(1.35,.8,.04),Color("91bdc3"))
			TownProps.box(parent,at+Vector3(x,2.3,side*3.18),Vector3(.06,.8,.04),Color("eee3c8"))
		TownProps.box(parent,at+Vector3(side*3.55,2.4,-1.5),Vector3(.08,1,1.8),Color("a4c7c9"))
		for z in [-1.8,1.8]:
			var wheel:=TownProps.cylinder(parent,at+Vector3(side*3.6,.65,z),.65,.4,Color("3b5159"))
			wheel.rotation.z=PI/2
			var hub:=TownProps.cylinder(parent,at+Vector3(side*3.83,.65,z),.28,.08,Color("d9ccb0"))
			hub.rotation.z=PI/2
	TownProps.box(parent,at+Vector3(0,1.65,3.08),Vector3(1.2,2.35,.12),Color("eee3c8"))
	TownProps.box(parent,at+Vector3(0,2.15,3.17),Vector3(.8,.8,.06),Color("91bdc3"))
	TownProps.ball(parent,at+Vector3(.4,1.5,3.21),Vector3.ONE*.14,Color("97775a"))
	TownProps.box(parent,at+Vector3(0,.28,3.7),Vector3(1.8,.5,1),Color("d6bd95"))
	TownProps.box(parent,at+Vector3(0,3.0,4.7),Vector3(7,.15,3),colour.lightened(.2))
	for x in [-3,3]: TownProps.cylinder(parent,at+Vector3(x,1.5,6),.07,3,Color("e6d2a9"))
	TownProps.box(parent,at+Vector3(.7,3.85,-.5),Vector3(2.5,.65,2.2),Color("ad8f6a"))
	for x in [-1.8,1.8]: TownProps.box(parent,at+Vector3(x,3.7,0),Vector3(.09,.16,5),Color("927556"))

func _make_hydrant(at: Vector3) -> void:
	hydrant=FireHydrant.spawn(self,game,to_global(at))
	props.append(hydrant)

func driving_surface(at: Vector3) -> Dictionary:
	return RaceCourse.surface_at(at-ORIGIN)

func activate() -> void:
	game.truck.drive_surface=driving_surface
	game.truck.surface_sample.clear()
	resume_bodies()
	active=true
	process_mode=Node.PROCESS_MODE_INHERIT
	show()
	previous=Vector2(SPAWN.x,SPAWN.z)
	status_clock=0

func deactivate() -> void:
	challenge.cancel()
	game.truck.drive_surface=Callable()
	game.truck.surface_sample.clear()
	suspend_bodies()
	active=false
	running=false
	checkpoint=0
	checkpoint_flag.hide()
	timer_label.hide()
	hide()
	process_mode=Node.PROCESS_MODE_DISABLED

# Follows the truck around the lap and tells how much room it has left before
# the lap stops counting.
func lap_room(point: Vector2) -> float:
	progress=RaceCourse.nearest_on_stretch(point,progress-8,progress+REACH_AHEAD).y
	return LAP_LIMIT-RaceCourse.nearest_on_stretch(point,progress-REACH_BEHIND,progress+REACH_AHEAD).x

static func track_distance(point: Vector2) -> float:
	return RaceCourse.distance_to_track(point)

static func crosses(from: Vector2, to: Vector2, index: int) -> bool:
	var gate:=GATES[index]
	var direction:=RaceCourse.gate_direction(index)
	var a:=(from-gate).dot(direction)
	var b:=(to-gate).dot(direction)
	if a>=0 or b<0: return false
	var crossing:=from.lerp(to,-a/maxf(.00001,b-a))
	return absf((crossing-gate).dot(Vector2(-direction.y,direction.x)))<RaceCourse.HALF_WIDTH

static func crosses_pose(from: Vector3, to: Vector3, index: int) -> bool:
	if not crosses(Vector2(from.x,from.z),Vector2(to.x,to.z),index): return false
	var direction:=RaceCourse.gate_direction(index)
	var a:=(Vector2(from.x,from.z)-GATES[index]).dot(direction)
	var b:=(Vector2(to.x,to.z)-GATES[index]).dot(direction)
	var height:=lerpf(from.y,to.y,-a/maxf(.00001,b-a))
	return absf(height-(RaceCourse.gate_position(index).y+.82))<2.5

func _physics_process(dt: float) -> void:
	if not active or game.paused or game.travel.active: return
	challenge.update(dt)
	if challenge.controls_locked():
		timer_label.hide()
		limit.update(INF,dt)
		return
	var p:=Vector2(game.truck.global_position.x-ORIGIN.x,game.truck.global_position.z)
	var room:=lap_room(p) if running else INF
	limit.update(room,dt)
	if running and room<0:
		if challenge.active: challenge.left_course()
		running=false
		checkpoint=0
		checkpoint_flag.hide()
		lap_time=0
		timer_label.text=""
		timer_label.hide()
		if challenge.result_open: return
	if running: lap_time+=dt
	var next:=checkpoint if running else 0
	# Only a race or time trial started from the grid is timed.
	if challenge.active and crosses_pose(Vector3(previous.x,previous_height,previous.y),game.truck.global_position-ORIGIN,next):
		if not running:
			running=true
			lap_time=0
			checkpoint=1
			progress=RaceCourse.gate_distance(0)
		elif checkpoint==0:
			_complete_lap()
		else:
			progress=RaceCourse.gate_distance(checkpoint)
			checkpoint=(checkpoint+1)%4
		checkpoint_flag.position=RaceCourse.gate_position(checkpoint)
		checkpoint_flag.visible=running
	previous=p
	previous_height=game.truck.global_position.y
	var source: BreakableProp=hydrant if is_instance_valid(hydrant) and game.truck.global_position.distance_to(hydrant.home.origin)<6.75 and game.truck.water<game.truck.tank_capacity else null
	game.refill_hose.update(source,dt)
	if game.refill_hose.active: game.truck.water=minf(game.truck.tank_capacity,game.truck.water+game.refill_hose.refill_rate()*dt)
	_update_pond(dt)
	# The clock follows every 60 Hz race tick; layout does not need that rate.
	timer_label.text=("TIME TRIAL  "+format_time(challenge.elapsed) if challenge.solo else "RACE  "+format_time(challenge.elapsed)+"  ·  "+("QUINN FINISHED" if challenge.rival_finish>=0 else "CHASE QUINN!")) if challenge.active else ""
	timer_label.visible=challenge.active and not game.dialogue_active
	status_clock+=dt
	if status_clock>.1:
		status_clock=0
		var font_size:=17 if game.hud.touch_mode else 23
		if timer_label.get_theme_font_size("font_size")!=font_size:
			timer_label.add_theme_font_size_override("font_size",font_size)
		timer_label.position=Vector2(12,83)
		timer_label.size=Vector2(game.hud.size.x-24,36)

func _complete_lap() -> void:
	# Both race and trial times run from GO, matching the on-screen clock.
	last_time=challenge.elapsed
	var record:=best_time<=0 or last_time<best_time
	if record:
		best_time=last_time
		var saved:=ConfigFile.new()
		saved.set_value("race","best_seconds",best_time)
		if saved.save(SAVE_PATH)!=OK: game.toast("Lap complete: "+format_time(last_time)+" · record could not be saved")
	_update_billboard()
	challenge.finish_player(record)

static func format_time(seconds: float) -> String:
	var centiseconds:=int(round(seconds*100))
	return "%d:%02d.%02d" % [centiseconds/6000,(centiseconds/100)%60,centiseconds%100]

func _update_billboard() -> void:
	billboard.text="PERSONAL BEST\n"+(format_time(best_time) if best_time>0 else "SET YOUR FIRST LAP!")

func water_hit(point: Vector3, amount: float) -> bool:
	var local:=point-ORIGIN
	for job in jobs:
		if job.has("fire"): job.point=job.fire.global_position-ORIGIN+Vector3.UP*1.8
		if job.done or local.distance_to(job.point)>job.radius: continue
		if job.has("camera_interest"): job.camera_interest.engage()
		if job.has("fire"):
			if not job.fire.apply_water(amount): return false
			job.progress=job.fire.progress
		else:
			job.progress=minf(1,job.progress+amount*.35)
			if not job.has("original_scale"): job.original_scale=job.mesh.scale
			job.mesh.scale=job.original_scale*Vector3(1,maxf(.015,1-job.progress),1)
		if job.progress>=1:
			job.done=true
			if not job.has("fire"): job.mesh.hide()
			var camper: bool=job==jobs[2]
			game.rewards.celebrate("race_"+job.title,ORIGIN+job.point,"NORA" if camper else "SAMI","Thank you! Our camper is ready for another race weekend!" if camper else "Thank you for helping! The pit lane and sandwiches are in good hands.")
		return true
	return false

func aim_target(origin: Vector3, requested: Vector3) -> Variant:
	var aim:=Vector3(requested.x-origin.x,0,requested.z-origin.z).normalized()
	var best: Variant=null
	var score:=INF
	for job in jobs:
		if job.has("fire"): job.point=job.fire.global_position-ORIGIN+Vector3.UP*1.8
		if job.done: continue
		var target: Vector3=ORIGIN+job.point
		var planar:=Vector3(target.x-origin.x,0,target.z-origin.z)
		var ahead:=planar.dot(aim)
		if ahead<=0 or planar.length()>FireEngine.AIM_RANGE or planar.normalized().dot(aim)<.75: continue
		var error:=(planar-aim*ahead).length()
		if error>job.radius+1.2 or error>=score or not game.truck.shot_is_clear(origin,target): continue
		score=error
		best=target
	return best

func _build_pond_ground() -> void:
	# Collision floor stops at the elliptical rim; no hidden flat slab fills it.
	var c:=RaceCourse.POND_CENTRE
	var r:=RaceCourse.POND_RADIUS
	# The slabs start a truck's reach beyond it, so nobody on the slope can
	# catch their front supports on a square edge.
	var lawn:=r+Vector2.ONE*3
	for rect in [Rect2(-80,-80,c.x-lawn.x+80,160),Rect2(c.x+lawn.x,-80,80-c.x-lawn.x,160),Rect2(c.x-lawn.x,-80,lawn.x*2,c.y-lawn.y+80),Rect2(c.x-lawn.x,c.y+lawn.y,lawn.x*2,80-c.y-lawn.y)]:
		TownProps.collider(self,Vector3(rect.get_center().x,-.5,rect.get_center().y),Vector3(rect.size.x,1,rect.size.y)).add_to_group("race_grass")
	var soil:=SurfaceTool.new()
	soil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ground_faces:=PackedVector3Array()
	var lawn_faces:=PackedVector3Array()
	# Rings outside the ellipse reach that rectangle to close the gaps
	# between the bowl and four surrounding collision slabs.
	for ring in 24:
		for i in 96:
			var corners: Array[Vector3]=[]
			for sample in [Vector2(ring,i),Vector2(ring+1,i),Vector2(ring,i+1),Vector2(ring+1,i+1)]:
				var angle: float=sample.y*TAU/96
				var direction:=Vector2(cos(angle),sin(angle))
				var point: Vector2=c+direction*r*minf(1,sample.x/22.0)
				if sample.x>22: point=point.lerp(c+direction*lawn/maxf(absf(direction.x),absf(direction.y)),(sample.x-22)/2)
				var surface:=RaceCourse.pond_surface(point)
				corners.append(Vector3(point.x,surface.height,point.y))
			for index in [1,3,2] if ring==0 else [0,1,2,1,3,2]:
				if ring>=22: lawn_faces.append(corners[index])
				else:
					ground_faces.append(corners[index])
					soil.set_normal(RaceCourse.pond_surface(Vector2(corners[index].x,corners[index].z)).normal)
					soil.add_vertex(corners[index])
	soil.index()
	var basin:=MeshInstance3D.new()
	basin.name="SmoothPondBasin"
	basin.mesh=soil.commit()
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://shaders/ground.gdshader")
	paint.set_shader_parameter("base_color",Color("b9b98a"))
	paint.set_shader_parameter("meadow",true)
	basin.material_override=paint
	basin.set_meta("assembly_group",2)
	add_child(basin)
	# The truck follows pond_surface() instead of these faces. Its level chassis
	# rests on two spheres, and the uphill one used to wedge into the bank.
	for part in [["PondBasinCollision",ground_faces],["PondLawnCollision",lawn_faces]]:
		var body:=StaticBody3D.new()
		body.name=part[0]
		basin.add_child(body)
		var shape:=CollisionShape3D.new()
		var terrain:=ConcavePolygonShape3D.new()
		terrain.set_faces(part[1])
		shape.shape=terrain
		body.add_child(shape)
		game.truck.add_collision_exception_with(body)
		if part[0]=="PondLawnCollision": body.add_to_group("race_grass")
	# Transparent shallow water allows the slope and submerged truck to show.
	var water:=SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 96:
		var points: Array[Vector3]=[Vector3(c.x,-.32,c.y)]
		for angle in [float(i)*TAU/96,float(i+1)*TAU/96]:
			points.append(Vector3(c.x+cos(angle)*r.x*.87,-.32,c.y+sin(angle)*r.y*.87))
		for point in points: water.add_vertex(point)
	water.generate_normals()
	var surface:=MeshInstance3D.new()
	surface.name="PondWater"
	surface.mesh=water.commit()
	var water_paint:=ShaderMaterial.new()
	water_paint.shader=preload("res://shaders/basin_water.gdshader")
	water_paint.set_shader_parameter("depth",.3)
	surface.material_override=water_paint
	surface.set_meta("assembly_group",2)
	add_child(surface)

func _build_course() -> void:
	var existing:=get_children()
	RaceCourse.points()
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://shaders/race_road.gdshader")
	paint.set_shader_parameter("start_distance",RaceCourse.distances[RaceCourse.GATE_INDICES[0]*RaceCourse.STEPS])
	var road:=RaceCourse.ribbon(-RaceCourse.HALF_WIDTH,RaceCourse.HALF_WIDTH,0,paint)
	road.name="RibbonRoadAndBridge"
	road.set_meta("assembly_group",2)
	add_child(road)
	var body:=StaticBody3D.new()
	body.collision_layer=8
	road.add_child(body)
	var collision:=CollisionShape3D.new()
	collision.shape=road.mesh.create_trimesh_shape()
	body.add_child(collision)
	var curb:=paint.duplicate() as ShaderMaterial
	curb.set_shader_parameter("curb",true)
	for side in [-1,1]:
		var edge:=RaceCourse.ribbon(-7.1 if side<0 else 6.5,-6.5 if side<0 else 7.1,.025,curb,true)
		edge.name="StripedRaisedCurbWest" if side<0 else "StripedRaisedCurbEast"
		edge.set_meta("assembly_group",2)
		add_child(edge)
		var edge_body:=StaticBody3D.new()
		edge_body.collision_layer=8
		edge.add_child(edge_body)
		var edge_shape:=CollisionShape3D.new()
		edge_shape.shape=edge.mesh.create_trimesh_shape()
		edge_body.add_child(edge_shape)
	# One continuous deck and rail ribbon follows the same curve as the road.
	# The arch posts stand on its widened shoulders, not on empty air.
	_build_bridge()
	_build_bridge_shade()
	# The road, deck, supports and rails rise together from the printed bridge.
	for piece in get_children():
		if piece.has_meta("assembly_group"):
			piece.set_meta("toy_pivot",Vector3(0,0,4))
			if not piece in existing: piece.set_meta("mat_print_replacement",true)
	var entrance:=TownProps.box(self,Vector3(0,.025,-66.75),Vector3(10,.05,21.5),Color("738888"))
	entrance.name="EntranceRoadInsideHem"
	for z in range(-76,-56,4): TownProps.box(self,Vector3(0,.07,z),Vector3(.13,.02,1.5),Color("f1dcaa"))
	TownProps.box(self,Vector3(-28,.035,-67),Vector3(43,.06,8),Color("899793"))
	TownProps.box(self,Vector3(57,.035,22),Vector3(10,.06,45),Color("899793"))

func _build_bridge_shade() -> void:
	# A soft contact shade on both felt and lower asphalt makes the elevated
	# deck's separation readable even with the browser's modest shadow budget.
	var path:=RaceCourse.points()
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(16*RaceCourse.STEPS,22*RaceCourse.STEPS):
		for corner in [Vector2i(i,-1),Vector2i(i+1,-1),Vector2i(i,1),Vector2i(i,1),Vector2i(i+1,-1),Vector2i(i+1,1)]:
			var p:=path[corner.x]
			var edge: Vector3=p+_road_side(path,corner.x)*corner.y*10.0
			tool.set_uv(Vector2(p.y,corner.y*10.0))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(edge.x,.096,edge.z))
	var shade:=MeshInstance3D.new()
	shade.name="BridgeGroundShade"
	shade.mesh=tool.commit()
	var finish:=ShaderMaterial.new()
	finish.shader=preload("res://shaders/bridge_shade.gdshader")
	shade.material_override=finish
	shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.set_meta("assembly_group",2)
	add_child(shade)

func _build_boundary() -> void:
	var blocks:=Node3D.new()
	blocks.name="BoundaryBlocks"
	add_child(blocks)
	var rng:=RandomNumberGenerator.new()
	rng.seed=7314
	var finishes: Array[ShaderMaterial]=[]
	for tone in ["dcbd8c","c79b67","d8b07c","c96959","598eab","699b86"]:
		finishes.append(Playroom.wood_finish(Color(tone),false,finishes.size()>2))
	for side in [-1,1]:
		for axis in 2:
			var at:=-82.0
			while at<82:
				if axis==1 and side==-1 and at>=-8 and at<8: at=8
				var end:=-8.0 if axis==1 and side==-1 and at< -8 else 82.0
				var length:=minf(rng.randf_range(5,11),end-at)
				var height:=rng.randf_range(2.6,4.2)
				var p:=Vector3(side*81,height*.5,at+length*.5) if axis==0 else Vector3(at+length*.5,height*.5,side*81)
				var dimensions:=Vector3(3,height,length-.1) if axis==0 else Vector3(length-.1,height,3)
				var block:=TownProps.box(blocks,p,dimensions,Color.WHITE)
				block.material_override=finishes[rng.randi_range(0,finishes.size()-1)]
				block.rotation.y=rng.randf_range(-.025,.025)
				block.set_meta("batch_static",true)
				at+=length
			if axis==0: _boundary_collider(Vector3(side*81,3,0),Vector3(3,6,164))
			elif side==1: _boundary_collider(Vector3(0,3,81),Vector3(164,6,3))
			else:
				for x in [-44,44]: _boundary_collider(Vector3(x,3,-81),Vector3(72,6,3))
	TownProps.batch_decorations(blocks)

func _boundary_collider(at: Vector3, dimensions: Vector3) -> void:
	var body:=StaticBody3D.new()
	body.collision_layer=Playroom.WALL_LAYER
	body.add_to_group("wooden_boundary")
	add_child(body)
	body.position=at
	var collision:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=dimensions
	collision.shape=box
	body.add_child(collision)

func _make_gate(parent: Node3D, index: int) -> void:
	var gate:=Node3D.new()
	gate.set_meta("toy_arrival","drop")
	gate.name="StartFinishArch" if index==0 else "CheckpointArch%d" % index
	parent.add_child(gate)
	gate.position=RaceCourse.gate_position(index)+Vector3.UP*(.055 if index==3 else 0)
	var forward:=RaceCourse.gate_direction(index)
	gate.rotation.y=atan2(-forward.x,-forward.y)
	var color: Color=[Color("cd7058"),Color("6c9eaf"),Color("dcab54"),Color("79a994")][index]
	for x in [-7.6,7.6]:
		TownProps.box(gate,Vector3(x,3.1,0),Vector3(.55,6.2,.65),Color("e2c398"),true)
		TownProps.box(gate,Vector3(x,.25,0),Vector3(1.1,.5,1.1),color)
	TownProps.box(gate,Vector3(0,6.2,0),Vector3(15.8,1,.7),color)
	for i in 16:
		TownProps.box(gate,Vector3(-7.5+i,6.25,.38),Vector3(.55,.55,.06),Color("f4e5be") if i%2==0 else Color("405b67"))
	gates.append(gate)

func _build_paddock(parent: Node3D) -> void:
	# Three distinct little neighbourhoods, built from the same toys as Maple Bay.
	TownProps.house(parent,Vector3(-27,0,-71),Color("bd6252"),"PIT STATION",5)
	_food_stand(parent,Vector3(65,0,24))
	var grill:=TownProps.toy_group(parent,Vector3(62,0,16),"drop","RaceGrill")
	TownProps.cylinder(grill,Vector3(0,.7,0),.6,1.2,Color("465763"))
	TownProps.lathe(grill,Vector3.ZERO,[Vector2(0,1.2),Vector2(.80,1.22),Vector2(.98,1.34),Vector2(1.0,1.575),Vector2(.94,1.575),Vector2(.93,1.42),Vector2(0,1.42)],Color("a65043"))
	Barbecue.cooking_grate(grill,1.535,.93)
	# Loose shore clusters leave broad, smooth routes into the recessed pond.
	var rng_shore:=RandomNumberGenerator.new()
	rng_shore.seed=3187
	for j in 23:
		var angle:=rng_shore.randf_range(0,TAU)
		# Leave two open beaches, rather than fencing the water with a stone ring.
		if absf(angle-1.5)<.4 or absf(angle-4.5)<.35: continue
		var radial:=rng_shore.randf_range(.95,1.06)
		var at:=RaceCourse.POND_CENTRE+Vector2(cos(angle),sin(angle))*RaceCourse.POND_RADIUS*radial
		var rock:=TownProps.rock(parent,Vector3(at.x,.18,at.y),Vector3(rng_shore.randf_range(.5,1.3),rng_shore.randf_range(.3,.7),rng_shore.randf_range(.45,.95)),Color("b3ad92"),j%5)
		rock.rotation.y=rng_shore.randf_range(0,TAU)
	for i in 3:
		var duck:=ToyModels.build_duck(self,Vector3(-29+i,-.27,40),i)
		ducks.append(duck)

	_camper(parent,Vector3(43,0,54),Color("d2a774"))
	_camper(parent,Vector3(60,0,51),Color("7facab"))
	_camper(parent,Vector3(60,0,65),Color("cb8a87"))
	_prize_podium(parent,Vector3(-43,0,-4))
	TownProps.box(parent,Vector3(58,.031,49),Vector3(27,.002,36),Color("c4cd9b"))
	for at in [Vector3(61,0,39),Vector3(71,0,41),Vector3(35,0,67),Vector3(-54,0,-19)]:
		_picnic_table(parent,at)
	for at in [Vector3(-65,0,-24),Vector3(-66,0,-10),Vector3(-58,0,3)]:
		_tent(parent,at,Color("d5a969") if at.x< -30 else Color("81aca6"))
	# Low awnings, flower pots, parked toy cars and equipment make the pit lane legible.
	for x in [-35,-20]:
		var car:=TownProps.toy_group(parent,Vector3(x,0,-63),"drop","ParkedRacer")
		car.set_meta("bake_variant","gold" if x< -30 else "blue")
		TownProps.box(car,Vector3(0,.9,0),Vector3(4,1.3,2.2),Color("d49a5c") if x< -30 else Color("79a6b8"))
		TownProps.box(car,Vector3(0,1.7,0),Vector3(2,1.0,2),Color("c5d9d8"))
		for dx in [-1.25,1.25]:
			for z in [-64,-62]:
				var wheel:=TownProps.cylinder(car,Vector3(dx,.55,z+63),.45,.35,Color("3d5058"))
				wheel.rotation.x=PI/2
	for p in [Vector3(-44,0,-61),Vector3(-14,0,-63),Vector3(67,0,18),Vector3(68,0,26),Vector3(37,0,48)]:
		var tires:=TownProps.toy_group(parent,p,"drop","TireStack")
		for n in 3: TownProps.cylinder(tires,Vector3.UP*(.25+n*.45),.8,.4,Color("42515b"))
	for p in [Vector3(48,0,11),Vector3(65,0,11),Vector3(-13,0,-61),Vector3(-41,0,-62)]:
		TownProps.traffic_cone(parent,p)
	var path:=RaceCourse.points()
	for knot in [3,4,6,10,11,12,13,14,16,23]:
		var index: int=knot*RaceCourse.STEPS
		var direction: Vector3=(path[index+1]-path[index-1]).normalized()
		var outer:=Vector3(direction.z,0,-direction.x).normalized()
		var at: Vector3=path[index]+outer*(RaceCourse.HALF_WIDTH+2.8)
		if ((Vector2(at.x,at.z)-RaceCourse.POND_CENTRE)/RaceCourse.POND_RADIUS).length()<1.12:
			at=path[index]-outer*(RaceCourse.HALF_WIDTH+2.8)
		at.y=0
		TownProps.traffic_cone(parent,at)
	for p in [Vector3(-47,0,-10),Vector3(-38,0,-10),Vector3(60,0,28),Vector3(71,0,28),Vector3(37,0,50),Vector3(47,0,50)]:
		var planter:=TownProps.toy_group(parent,p,"drop","FlowerPot")
		TownProps.cylinder(planter,Vector3.UP*.4,.65,.8,Color("c98b65"),.8)
		for j in 5: TownProps.ball(planter,Vector3(sin(j*2.4)*.6,1.1,cos(j*2.4)*.6),Vector3(.45,.7,.45),Color("ecbc73") if j%2 else Color("bc809b"))
	# Woodland follows empty grass; it never obstructs the driving ribbon.
	var rng:=RandomNumberGenerator.new()
	rng.seed=731
	var tree_count:=0
	for i in 150:
		var p:=Vector3(rng.randf_range(-73,73),0,rng.randf_range(-73,73))
		if RaceCourse.distance_to_track(Vector2(p.x,p.z))<12 or absf(p.x)<8 and p.z< -52: continue
		if p.distance_to(WEST_STAND)<14 or p.distance_to(BROADCAST_POINT)<6: continue
		if p.distance_to(Vector3(53,0,46))<29 or p.distance_to(Vector3(-26,0,-67))<23 or p.distance_to(Vector3(-43,0,-4))<16: continue
		if p.x< -58 and p.z>27 and p.z<55 or p.x>58 and p.z> -37 and p.z< -8: continue
		if ((Vector2(p.x,p.z)-RaceCourse.POND_CENTRE)/(RaceCourse.POND_RADIUS+Vector2(3,3))).length()<1: continue
		var clear_site:=true
		for toy in parent.get_children():
			if not toy is Node3D or not toy.has_meta("toy_arrival"): continue
			if toy.get_meta("toy_kind","")=="GardenTree": continue
			if p.distance_to(toy.position)<6.5: clear_site=false; break
		if not clear_site: continue
		TownProps.tree(parent,p,rng.randf_range(.9,1.5))
		tree_count+=1
		if tree_count>=38: break
	for side in [-1,1]:
		var stands:=Node3D.new()
		stands.name="WestAudiencePlatform" if side<0 else "EastAudiencePlatform"
		parent.add_child(stands)
		stands.position=WEST_STAND if side<0 else Vector3(73,0,-22)
		stands.rotation.y=PI if side<0 else PI/2
		for row in 3:
			TownProps.box(stands,Vector3(0,.45+row*.7,row*1.4),Vector3(12,.5,1.8),Color("cfa77b"),true)
			TownProps.box(stands,Vector3(0,1.3+row*.7,row*1.4+.6),Vector3(12,.6,.16),Color("b37f59"))
			for seat in 3:
				var person:=_person(self,stands.position+stands.basis*Vector3(-4+seat*4,.7+row*.7,row*1.4),Color("dcaa60") if (row+seat)%2 else Color("8daeb5"),false,false,true)
				person.rotation.y=stands.rotation.y
				ToyModels.dress_person(person,"spectator")
				spectators.append(person)
	_bunting(parent,Vector3(56,0,33),Vector3(74,0,33))
	_bunting(parent,Vector3(-48,0,-61),Vector3(-12,0,-61))
	people.append(_person(self,Vector3(-17,0,-71),Color("ecb354"),false,false,false,true))
	people.append(_person(self,Vector3(65,0,29),Color("6d9cb2"),false,false,false,true))
	people.append(_person(self,Vector3(38,0,55),Color("b88ca1"),false,false,false,true))
	people.append(_person(self,Vector3(-37,0,-3),Color("cd7058"),false,false,false,true))
	for i in people.size():
		people[i].name=NAMES[i]
		ToyModels.dress_person(people[i],NAMES[i].to_lower())
		PersonalSpace.protect(people[i],game.truck)
	var welcome:=SPAWN-people[0].position
	people[0].rotation.y=atan2(-welcome.x,-welcome.z)
	for i in 4:
		var start:=Vector3(50+i*2,0,41+i*2)
		var angle:=i*1.7
		var actor:=_person(self,start+Vector3(sin(angle)*3,0,cos(angle)*2),Color("81a99c") if i%2 else Color("ca8c80"),true)
		ToyModels.dress_person(actor,"default")
		var legs: Array[Node3D]=[actor.get_node("LegLeft"),actor.get_node("LegRight")]
		walkers.append({"actor":actor,"start":start,"phase":i*1.7,"route_angle":i*1.7,"legs":legs})
	# Built last so the earlier crowd keeps its palettes and baked batches.
	var timekeeper:=_person(self,TIMEKEEPER_POINT,Color("e9d9b4"),false,false,false,true)
	timekeeper.name=NAMES[4]
	ToyModels.dress_person(timekeeper,"piper")
	var toward_start:=RaceCourse.gate_position(0)-TIMEKEEPER_POINT
	timekeeper.rotation.y=atan2(-toward_start.x,-toward_start.z)
	_chequered_flag(actor_rigs[timekeeper].left)
	PersonalSpace.protect(timekeeper,game.truck)
	people.append(timekeeper)

func _chequered_flag(hand: Node3D) -> void:
	var flag:=Node3D.new()
	flag.name="ChequeredFlag"
	# Held props stay separate from the blended body, like spectators' snacks.
	flag.set_meta("blend_accessory",true)
	hand.add_child(flag)
	# The arm is raised to the side, so the pole continues past the hand.
	hand.rotation=Vector3(0,0,-2.3)
	flag.position=Vector3(0,-.62,0)
	TownProps.cylinder(flag,Vector3(0,-.45,0),.035,1.2,Color("6f5a46"))
	for row in 3:
		for column in 4:
			TownProps.box(flag,Vector3(-.07-column*.14,-.72-row*.14,0),Vector3(.14,.14,.03),Color("f4e5be") if (row+column)%2==0 else Color("405b67"))
	TownProps.merge_fixed_geometry(flag,[],"race_timekeeper_flag")

func _picnic_table(parent: Node3D, at: Vector3) -> void:
	parent=TownProps.toy_group(parent,at,"drop","PicnicTable")
	at=Vector3.ZERO
	TownProps.box(parent,at+Vector3.UP*1.3,Vector3(4,.25,2),Color("d9b682"),true)
	for side in [-1,1]:
		TownProps.box(parent,at+Vector3(0,.7,side*1.6),Vector3(4,.2,.7),Color("bb8c62"))
		for x in [-1.3,1.3]: TownProps.box(parent,at+Vector3(x,.5,side*.6),Vector3(.2,1,.2),Color("bb8c62"))
	for x in [-.7,.7]: TownProps.cylinder(parent,at+Vector3(x,1.6,0),.14,.35,Color("f0cf8c"))

func _tent(parent: Node3D, at: Vector3, color: Color) -> void:
	parent=TownProps.toy_group(parent,at,"drop","Tent")
	parent.set_meta("bake_variant",color.to_html(false))
	at=Vector3.ZERO
	TownProps.box(parent,Vector3.UP*.09,Vector3(6,.18,5),Color("ddbc86"))
	var canvas:=SurfaceTool.new()
	canvas.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Flat canvas panels: shared normals smeared the light across the ridge.
	canvas.set_smooth_group(-1)
	var a:=Vector3(-3,.15,-2.5)
	var b:=Vector3(3,.15,-2.5)
	var c:=Vector3(0,3.2,-2.5)
	var d:=Vector3(-3,.15,2.5)
	var e:=Vector3(3,.15,2.5)
	var f:=Vector3(0,3.2,2.5)
	for point in [a,b,c,d,f,e,a,c,d,c,f,d,b,e,c,c,e,f]: canvas.add_vertex(point)
	canvas.generate_normals()
	var shell:=MeshInstance3D.new()
	shell.mesh=canvas.commit()
	shell.material_override=TownProps.material(color)
	parent.add_child(shell)
	# A dark, triangular doorway and parted canvas make these readable tents.
	var door:=SurfaceTool.new()
	door.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in [Vector3(-1.1,.18,2.53),Vector3(0,2.5,2.53),Vector3(1.1,.18,2.53)]: door.add_vertex(point)
	door.generate_normals()
	var opening:=MeshInstance3D.new()
	opening.mesh=door.commit()
	opening.material_override=TownProps.material(Color("43575d"))
	parent.add_child(opening)
	for side in [-1,1]:
		var flap:=TownProps.box(parent,Vector3(side*1.0,1.22,2.63),Vector3(.32,2.5,.14),color.lightened(.18))
		flap.rotation.z=side*.42
		for z in [-2.4,2.4]:
			var start:=Vector3(side*2.6,.65,z)
			var end:=Vector3(side*3.7,.08,z)
			var cord:=TownProps.cylinder(parent,(start+end)*.5,.025,start.distance_to(end),Color("eee0b8"))
			cord.quaternion=Quaternion(Vector3.UP,(end-start).normalized())
			TownProps.cylinder(parent,end,.07,.3,Color("916e4c"))

func _prize_podium(parent: Node3D, at: Vector3) -> void:
	var podium:=TownProps.toy_group(parent,at,"drop","PrizePodium")
	for i in 3:
		var height: float=[1.2,1.9,.8][i]
		var x:=float(i-1)*4.0
		TownProps.box(podium,Vector3(x,height*.5,0),Vector3(4.0 if i==1 else 3.6,height,6.4 if i==1 else 4.6),Color("6f9aab") if i!=1 else Color("d0a259"),true)
		var number:=TownProps.label(podium,Vector3(x,height*.5,3.25 if i==1 else 2.35),str([2,1,3][i]),32)
		number.billboard=BaseMaterial3D.BILLBOARD_DISABLED
		number.pixel_size=.017
	TownProps.box(podium,Vector3(4,.95,-.3),Vector3(.8,.3,.8),Color("745c44"))
	TownProps.cylinder(podium,Vector3(4,1.35,-.3),.16,.6,Color("dfb65f"))
	TownProps.cylinder(podium,Vector3(4,1.9,-.3),.3,.6,Color("dfb65f"),.65)
	for sign in [-1,1]:
		var handle:=TownProps.ball(podium,Vector3(4+sign*.58,1.9,-.3),Vector3(.35,.6,.18),Color("dfb65f"))
		handle.rotation.z=sign*.3
	_broadcast_camera(parent,BROADCAST_POINT)

func _broadcast_camera(parent: Node3D, at: Vector3) -> void:
	var camera:=TownProps.toy_group(parent,at,"drop","BroadcastCamera")
	for i in 3:
		var end:=Vector3(sin(i*TAU/3)*.85,.05,cos(i*TAU/3)*.85)
		var start:=Vector3(0,1.9,0)
		var leg:=TownProps.cylinder(camera,(start+end)*.5,.055,start.distance_to(end),Color("536872"))
		leg.quaternion=Quaternion(Vector3.UP,(end-start).normalized())
	# Keep the head out of the static paddock batch so the actual visible
	# camera can pan; the tripod and road colliders remain stationary.
	broadcast_head=Node3D.new()
	broadcast_head.name="PanHead"
	camera.add_child(broadcast_head)
	broadcast_head.position=Vector3(0,2.2,0)
	broadcast_head.rotation.y=PI
	TownProps.box(broadcast_head,Vector3.ZERO,Vector3(.7,.65,1.2),Color("5b727b"))
	var lens:=TownProps.cylinder(broadcast_head,Vector3(0,0,-.8),.23,.5,Color("364c58"))
	lens.rotation.x=PI/2
	TownProps.box(broadcast_head,Vector3(-.42,.1,.45),Vector3(.25,.25,.4),Color("364c58"))
	TownProps.box(broadcast_head,Vector3(.42,-.35,.6),Vector3(.08,.08,.9),Color("536872"))
	camera_operator=_person(self,at+Vector3(0,0,-1.1),Color("6d9cb2"),false,true)
	camera_operator.name="CameraOperator"
	ToyModels.dress_person(camera_operator,"operator")
	camera_operator.rotation.y=PI
	for arm in ["ArmLeft","ArmRight"]:
		camera_operator.get_node(arm).rotation=Vector3(2.0,0,.065 if arm=="ArmRight" else -.065)

func _update_broadcast_camera(dt: float) -> void:
	if not running: return
	var toward: Vector3=game.truck.global_position-(ORIGIN+BROADCAST_POINT)
	# Film this bend as the racer passes, without following distant trucks
	# across the whole mat or tracking free driving between races.
	if Vector2(toward.x,toward.z).length()>38: return
	var yaw:=atan2(-toward.x,-toward.z)
	broadcast_pan=lerp_angle(broadcast_pan,yaw,1-exp(-7*dt))
	broadcast_head.rotation.y=broadcast_pan
	broadcast_head.rotation.x=lerpf(broadcast_head.rotation.x,clampf(atan2(toward.y-2.2,Vector2(toward.x,toward.z).length()),-.22,.22),1-exp(-5*dt))
	# The operator turns at the waist and keeps both hands on the controls.
	camera_operator.rotation.y=broadcast_pan
	actor_rigs[camera_operator].eyes.scale.y=.08 if fmod(animation_clock+.6,4.3)<.1 else 1.0

func _bunting(parent: Node3D, a: Vector3, b: Vector3) -> void:
	ToyBunting.build(parent,a,b)

func _process(dt: float) -> void:
	if not active or game.paused or game.travel.active: return
	if challenge.awards.active: return
	animation_clock+=dt
	_update_ducks(dt)
	_update_audience(dt)
	for i in people.size():
		var actor:=people[i]
		if actor.get_meta("mission_celebrating",false) or actor.get_meta("spray_reacting",false): continue
		if not TownProps.near_view(game.camera,actor.global_position,3): continue
		var rig: Dictionary=actor_rigs[actor]
		var toward: Vector3=game.truck.global_position-actor.global_position
		var greeting:=toward.length()<12
		rig.right.rotation=Vector3(2.15+sin(animation_clock*4.2+i)*.30 if greeting else .07*sin(animation_clock*.8+i),0,.065)
		_pose_idle_head(rig,i,0.0,0.0,dt)
		if greeting: actor.rotation.y=lerp_angle(actor.rotation.y,atan2(-toward.x,-toward.z),1-exp(-3*dt))
	_update_walkers(dt)
	_update_broadcast_camera(dt)

func _update_walkers(dt: float) -> void:
	for walker in walkers:
		var actor: Node3D=walker.actor
		if actor.get_meta("spray_reacting",false): continue
		var next_angle: float=walker.route_angle+dt*.35
		var next_pos: Vector3=to_global(walker.start+Vector3(sin(next_angle)*3,0,cos(next_angle)*2))
		var near_talker:=people.any(func(p: Node3D): return p.visible and next_pos.distance_to(p.global_position)<2.2)
		var moving:=actor.global_position.distance_to(game.truck.global_position)>=4.5 and not near_talker
		if moving:
			walker.route_angle=next_angle
			walker.phase+=dt*6
		var angle: float=walker.route_angle
		var bob:=TownProps.pose_walk(actor,walker.legs,walker.phase,moving)
		actor.position=walker.start+Vector3(sin(angle)*3,bob,cos(angle)*2)
		if moving:
			actor.rotation.y=lerp_angle(actor.rotation.y,atan2(-cos(angle)*3,sin(angle)*2),1-exp(-6*dt))
		if TownProps.near_view(game.camera,actor.global_position,3): _pose_idle_head(actor_rigs[actor],int(actor_rigs[actor].index),0.0,0.0,dt)

func _pose_idle_head(rig: Dictionary, index: int, glance: float, snack: float, dt: float) -> void:
	var head: Node3D=rig.head
	var desired:=Vector3(sin(animation_clock*.57+index*1.3)*.035-snack*.10,sin(animation_clock*.38+index*1.71)*.16+glance,sin(animation_clock*.43+index)*.035)
	head.rotation=head.rotation.lerp(desired,1-exp(-4*dt))
	rig.eyes.scale.y=.08 if fmod(animation_clock+index*.73,4.3)<.1 else 1.0

func _update_pond(dt: float) -> void:
	var truck: FireEngine=game.truck
	var local: Vector3=truck.global_position-ORIGIN
	var radial:=((Vector2(local.x,local.z)-RaceCourse.POND_CENTRE)/RaceCourse.POND_RADIUS).length()
	var wet:=radial<.96 and local.y<.55
	pond_splash_clock=maxf(0,pond_splash_clock-dt)
	if wet:
		truck.water=minf(truck.tank_capacity,truck.water+20*dt)
		var speed:=Vector2(truck.linear_velocity.x,truck.linear_velocity.z).length()
		if not pond_wet or speed>1.5 and pond_splash_clock<=0:
			pond_splash_clock=.16
			var side: Vector3=truck.global_basis.x
			for sign in [-1,1]:
				var splash: Vector3=truck.global_position+side*sign*.95
				splash.y=-.25
				truck._splash(splash,Vector3.UP,true)
			game.sounds.play("splash",truck.global_position,.65 if not pond_wet else .35,.65)
	pond_wet=wet

func startle_duck(index: int, away_from: Vector3) -> void:
	if index<0 or index>=ducks.size(): return
	if duck_states.is_empty():
		for duck in ducks: duck_states.append({"velocity":Vector2.ZERO,"quack_at":0.0})
	var duck:=ducks[index]
	var away:=Vector2(duck.global_position.x-away_from.x,duck.global_position.z-away_from.z)
	if away.length()<.05: away=Vector2.RIGHT.rotated(index*2.1)
	duck_states[index].velocity=away.normalized()*4.4
	duck_states[index].quack_at=animation_clock+1.8
	game.sounds.play("quack",duck.global_position,.9,.35)
	game.truck._splash(duck.global_position+Vector3.UP*.1,Vector3.UP,true)

func _update_ducks(dt: float) -> void:
	if duck_states.is_empty():
		for duck in ducks: duck_states.append({"velocity":Vector2.ZERO,"quack_at":0.0})
	var truck: Vector3=game.truck.global_position-ORIGIN
	for i in ducks.size():
		var duck:=ducks[i]
		var state:=duck_states[i]
		var p:=Vector2(duck.position.x,duck.position.z)
		var danger:=Vector2(truck.x,truck.z)
		var away:=p-danger
		var fleeing:=away.length()<8 and truck.y<1.5
		var t:=animation_clock*.16+i*TAU/3
		var target:=RaceCourse.POND_CENTRE+Vector2(cos(t)*8,sin(t)*6)
		var desired: Vector2=(target-p).normalized()*1.15
		if fleeing:
			desired=away.normalized()*3.6 if away.length()>.01 else Vector2.RIGHT*3.6
		var rim: Vector2=(p-RaceCourse.POND_CENTRE)/RaceCourse.POND_RADIUS
		if rim.length()>.77: desired+=(RaceCourse.POND_CENTRE-p).normalized()*5
		state.velocity=state.velocity.lerp(desired,1-exp(-3*dt))
		p+=state.velocity*dt
		duck.position=Vector3(p.x,-.27+sin(animation_clock*2+i)*.025,p.y)
		if state.velocity.length()>.05: duck.rotation.y=lerp_angle(duck.rotation.y,atan2(-state.velocity.x,-state.velocity.y),1-exp(-4*dt))
		duck.rotation.z=sin(animation_clock*3+i)*.035
		if animation_clock>=state.quack_at and (fleeing or truck.distance_to(duck.position)<18):
			game.sounds.play("quack",duck.global_position,.7,1.0)
			state.quack_at=animation_clock+3+i*.75

func _update_audience(dt: float) -> void:
	if audience_states.is_empty():
		for actor in spectators: audience_states.append({"home":actor.position,"age":5.0,"next_cheer":0.0})
	for i in spectators.size():
		var actor:=spectators[i]
		if actor.get_meta("spray_reacting",false): continue
		var state:=audience_states[i]
		state.age+=dt
		if running and animation_clock>state.next_cheer and actor.global_position.distance_to(game.truck.global_position)<19:
			state.age=-float(i%3)*.08
			state.next_cheer=animation_clock+4.5
			game.sounds.play("cheer",actor.global_position,.8,1.0)
		var cheering: bool=state.age>=0 and state.age<2.0
		actor.position.y=state.home.y+(.35*absf(sin(state.age*PI*2))*(1-smoothstep(1.3,2.0,state.age)) if cheering else 0.0)
		if TownProps.near_view(game.camera,actor.global_position,3):
			var rig: Dictionary=actor_rigs[actor]
			# Different phases and pauses keep the stands from moving in unison.
			var cycle:=fposmod(animation_clock+i*2.37,20.0+(i%4)*1.7)
			var glance:=smoothstep(1.0,1.8,cycle)*(1-smoothstep(3.8,4.6,cycle))*(.55 if i%3==2 else -.55)
			var snack:=smoothstep(7.0,8.3,cycle)*(1-smoothstep(9.8,11.2,cycle)) if rig.snack!=null and not cheering else 0.0
			var idle_arm:=Vector3(.07*sin(animation_clock*.8+i),0,.065)
			var target:=Vector3(2.55+sin(state.age*12)*.25,0,.065) if cheering else idle_arm.lerp(Vector3(2.5,0,-.70),snack)
			rig.right.rotation=rig.right.rotation.lerp(target,1-exp(-9*dt))
			if rig.snack!=null:
				# The wrist keeps the cup upright, then tips it for the sip.
				rig.snack.basis=rig.right.basis.inverse()*Basis(Vector3.RIGHT,-.30*snack)
			_pose_idle_head(rig,i,0.0 if cheering else glance,snack,dt)

func proximity_talk() -> void:
	if game.dialogue_control.waiting_for_phone: return
	if running or game.dialogue_active or challenge.active or challenge.controls_locked(): return
	for i in people.size():
		if i==1 and jobs[0].done and jobs[1].done or i==2 and jobs[2].done: continue
		if game.rewards.waiting_for(NAMES[i]): continue
		var d: float=game.truck.global_position.distance_to(people[i].global_position)
		if d>11: chatter_latches.erase(i)
		if d<7.5 and not chatter_latches.has(i) and game.truck.linear_velocity.length()<5:
			if not attention_text(i).is_empty(): continue
			talk_to_person(i,false)
			break

func attention_text(index: int) -> String:
	if index<0 or index>=people.size() or game.rewards.waiting_for(NAMES[index]): return ""
	if index==4 and challenge.trial_invite: return "Another go?"
	if game.dialogue_control.has_spoken(people[index]): return ""
	if index==3: return "Fancy a race?"
	if index==4: return "Time trial?"
	if index==1 and (not jobs[0].done or not jobs[1].done) or index==2 and not jobs[2].done: return "Oh, help please!"
	return ""

func talk_to_person(index: int, manual: bool=true) -> bool:
	if index<0 or index>=people.size() or game.paused: return false
	if challenge.active or challenge.controls_locked(): return false
	if not manual and index in [1,2,3,4]: return false
	if index==3:
		challenge.offer()
		chatter_latches[index]=true
		return true
	if index==4:
		challenge.offer_trial()
		chatter_latches[index]=true
		return true
	var words: String
	match index:
		0:
			words="Welcome to "+TownTitle.RACE_NAME+"! Want a timed lap? Piper waves the chequered flag by the start arch and runs time trials through Snake Bend, Camp Corner, and over Sky Bridge! Your best time stays on that blue board. Need a top-up? Try the pond or the red hydrant beside the entrance."
		1:
			words="Snack Shack's open again! That was a very enthusiastic grill. Thank you for cooling it down. A victory sandwich is on me!" if jobs[1].done else "Race-day sandwiches! Except my grill has got a little carried away. Could you hose down that flare-up? There's a slippery spill in the pit lane too. We ought to tidy it before the next racer comes through."
		2:
			words="Look at that shine! Now our little camper's ready for the next adventure. We camp here for every race weekend. Come back any time." if jobs[2].done else "Hello! We drove down a very dusty lane to get here. Could you give our golden camper a wash? Afterwards, try the bridge! I like watching the trucks go underneath and over the top."
	game.talk(NAMES[index]+"  /  "+["PIT CREW","SNACK SHACK","RACER'S CAMP"][index],words,game.stage,(index==1 and (not jobs[0].done or not jobs[1].done) or index==2 and not jobs[2].done) and game.dialogue_control.first_briefing("race_"+NAMES[index]))
	chatter_latches[index]=true
	return true

func _person(parent: Node3D, at: Vector3, shirt: Color, walking: bool=false, working: bool=false, watching: bool=false, two_arms: bool=false) -> Node3D:
	var skin:=CROWD_SKIN_TONES[crowd_index%CROWD_SKIN_TONES.size()]
	var hair:=CROWD_HAIR_TONES[(crowd_index*5+2)%CROWD_HAIR_TONES.size()]
	crowd_index+=1
	var person:=TownProps.person(parent,at,shirt,skin,hair)
	var head:=TownProps.articulate_head(person)
	var eyes: Node3D=head.get_node("Eyes")
	var rig: Dictionary={"head":head,"eyes":eyes,"right":person.get_node("ArmRight"),"left":person.get_node("ArmLeft"),"snack":null,"index":crowd_index}
	actor_rigs[person]=rig
	if watching and crowd_index%3!=0:
		var snack:=Node3D.new()
		snack.name="Drink" if crowd_index%2==0 else "Sandwich"
		rig.right.add_child(snack)
		snack.position=Vector3(0,-.62,-.03)
		rig.snack=snack
		if snack.name=="Drink":
			TownProps.cylinder(snack,Vector3(0,.07,0),.14,.30,Color("c46f58"),.17)
			TownProps.cylinder(snack,Vector3(0,.225,0),.17,.035,Color("eee2c6"))
			TownProps.cylinder(snack,Vector3(0,.248,0),.13,.012,Color("755039"))
		else:
			for layer in 3: TownProps.box(snack,Vector3(0,.04+layer*.07,0),Vector3(.34,.065,.25),Color("e1b576") if layer!=1 else Color("91a568"))
	var moving_parts: Array[Node3D]=[rig.right,head]
	if working or two_arms: moving_parts.append(rig.left)
	if walking:
		moving_parts.append(rig.left)
		moving_parts.append_array(TownProps.walking_legs(person))
	var palette:=shirt.to_html(false)+"_"+skin.to_html(false)+"_"+hair.to_html(false)
	# Printed clothes carry their own colours, so they stay out of the plain batch.
	var apart: Array[Node3D]=moving_parts.duplicate()
	apart.append(person.get_node("ClothesPrint"))
	TownProps.merge_fixed_geometry(person,apart,"race_person_"+palette+("_walking" if walking else "_operator" if working else "_clapper" if two_arms else ""))
	# Each moving limb/face remains one small batch, rather than separate meshes
	# for hands, sleeves, shoes and eye highlights.
	for part in moving_parts:
		var key:="race_person_head_"+palette if part==head else "race_walking_leg" if part.name in ["LegLeft","LegRight"] else "race_person_%s_"%str(part.name).to_snake_case()+palette
		var excluded: Array[Node3D]=[]
		if part==head: excluded.append_array([eyes,head.get_node("FacePrint")])
		elif part==rig.right and rig.snack!=null: excluded.append(rig.snack)
		TownProps.merge_fixed_geometry(part,excluded,key)
	if rig.snack!=null: TownProps.merge_fixed_geometry(rig.snack,[],"race_snack_"+str(rig.snack.name).to_snake_case())
	return person

func _make_breakable_scenery(parent: Node3D) -> void:
	for toy in parent.get_children():
		if not toy is Node3D or not toy.has_meta("toy_arrival"): continue
		var kind: String=toy.get_meta("toy_kind",str(toy.name))
		var size:=Vector3.ZERO
		var center:=Vector3.ZERO
		match kind:
			"GardenTree":
				var tree_size: float=toy.get_child(0).scale.x
				props.append(BreakableProp.tree_from_parts(self,game,toy.global_position,[toy],tree_size))
				continue
			"Camper": size=Vector3(7,3.4,6); center=Vector3.UP*1.9
			"PicnicTable": size=Vector3(4,1.6,3.9); center=Vector3.UP*.8
			"Tent": size=Vector3(6,2.7,5); center=Vector3.UP*1.35
			"ParkedRacer": size=Vector3(4,2.2,2.8); center=Vector3.UP*1.1
			"RaceGrill": size=Vector3(2,1.6,2); center=Vector3.UP*.8
			"FlowerPot": size=Vector3(1.3,1.5,1.3); center=Vector3.UP*.75
			"TrafficCone": size=Vector3(1,1,1); center=Vector3.UP*.5
			"TireStack": size=Vector3(1.6,1.4,1.6); center=Vector3.UP*.7
			_: continue # Houses and tall flag strings stay anchored.
		TownProps.merge_fixed_geometry(toy,[],"race_toy_"+kind.to_snake_case()+str(toy.get_meta("bake_variant","")))
		var prop:=BreakableProp.from_parts(self,game,kind.to_snake_case(),toy.global_position,[toy],size,center,maxf(size.x,size.z)*.5)
		props.append(prop)

func suspend_bodies() -> void:
	if not suspended_bodies.is_empty(): return
	for body in props:
		suspended_bodies.append({"body":body,"freeze":body.freeze,"velocity":body.linear_velocity,"angular":body.angular_velocity})
		body.freeze=true

func resume_bodies() -> void:
	for saved in suspended_bodies:
		saved.body.freeze=saved.freeze
		saved.body.linear_velocity=saved.velocity
		saved.body.angular_velocity=saved.angular
	suspended_bodies.clear()

func _build_bridge() -> void:
	var path:=RaceCourse.points()
	var deck_tool:=SurfaceTool.new()
	deck_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rails: Array[SurfaceTool]=[SurfaceTool.new(),SurfaceTool.new()]
	for rail in rails: rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bridge_body:=StaticBody3D.new()
	bridge_body.name="BridgeSafetyCollision"
	bridge_body.collision_layer=BRIDGE_SAFETY_LAYER
	bridge_body.collision_mask=1
	add_child(bridge_body)
	var safety_faces:=PackedVector3Array()
	var last_post:=-10.0
	for i in range(16*RaceCourse.STEPS,22*RaceCourse.STEPS):
		var p:=path[i]
		var q:=path[i+1]
		var side_p:=_road_side(path,i)
		var side_q:=_road_side(path,i+1)
		# Solid underside and rails share the visual curve. Their upper surfaces
		# stay below the chassis riding the separately sampled driving profile.
		if maxf(p.y,q.y)>.8:
			_bridge_solid(safety_faces,p,q,side_p,side_q,-8.3,8.3,-.65,-.18)
		for lift in [-.18,-.65]:
			_bridge_quad(deck_tool,p-side_p*8.3+Vector3.UP*lift,q-side_q*8.3+Vector3.UP*lift,q+side_q*8.3+Vector3.UP*lift,p+side_p*8.3+Vector3.UP*lift)
		for sign in [-1,1]:
			# The raised timber shoulder supports each arch foot. Its surface
			# stops beside the asphalt, avoiding coplanar overlapping faces.
			_bridge_quad(deck_tool,p+side_p*sign*6.5+Vector3.UP*.055,q+side_q*sign*6.5+Vector3.UP*.055,q+side_q*sign*8.3+Vector3.UP*.055,p+side_p*sign*8.3+Vector3.UP*.055)
		for sign in [-1,1]:
			var a: Vector3=p+side_p*sign*8.3
			var b: Vector3=q+side_q*sign*8.3
			_bridge_quad(deck_tool,a+Vector3.DOWN*.65,b+Vector3.DOWN*.65,b+Vector3.UP*.055,a+Vector3.UP*.055)
			var tool: SurfaceTool=rails[0 if sign<0 else 1]
			# Render and collide with the same timber faces. Safety geometry stays
			# outside ground queries, so tires never sample a rail as driving ground.
			var rail_faces:=PackedVector3Array()
			_bridge_solid(rail_faces,p,q,side_p,side_q,sign*BRIDGE_RAIL_OFFSET-BRIDGE_RAIL_HALF_THICKNESS,sign*BRIDGE_RAIL_OFFSET+BRIDGE_RAIL_HALF_THICKNESS,BRIDGE_RAIL_BOTTOM,BRIDGE_RAIL_TOP)
			safety_faces.append_array(rail_faces)
			for vertex in rail_faces: tool.add_vertex(vertex)
		if p.y>.25 and RaceCourse.distances[i]-last_post>4:
			last_post=RaceCourse.distances[i]
			for sign in [-1,1]:
				var post:=TownProps.cylinder(self,p+side_p*sign*BRIDGE_RAIL_OFFSET+Vector3.UP*.31,.09,.85,Color("bc8b58"))
				post.set_meta("assembly_group",2)
				for vertex in post.mesh.get_faces(): safety_faces.append(post.transform*vertex)
	var collision:=CollisionShape3D.new()
	var solid:=ConcavePolygonShape3D.new()
	solid.set_faces(safety_faces)
	solid.backface_collision=true
	collision.shape=solid
	bridge_body.add_child(collision)
	var timber:=TownProps.material(Color("cead7d"))
	timber=timber.duplicate()
	timber.cull_mode=BaseMaterial3D.CULL_DISABLED
	for tool in [deck_tool,rails[0],rails[1]]:
		tool.generate_normals()
		tool.index()
		var art:=MeshInstance3D.new()
		art.name="ContinuousBridgeDeck" if tool==deck_tool else "ContinuousBridgeRail"
		art.mesh=tool.commit()
		art.material_override=timber
		art.set_meta("assembly_group",2)
		add_child(art)
	# Piers leave the full lower road clear and meet the underside exactly.
	var centre:=path[20*RaceCourse.STEPS]
	var side:=_road_side(path,20*RaceCourse.STEPS)
	for sign in [-1,1]:
		var base: Vector3=centre+side*sign*7.7
		var height:=centre.y-.65
		var pier:=TownProps.box(self,Vector3(base.x,height*.5,base.z),Vector3(1.0,height,1.0),Color("c89d6f"),true)
		pier.name="NorthBridgePier"+str(sign)
		pier.set_meta("assembly_group",2)

func _bridge_solid(faces: PackedVector3Array, p: Vector3, q: Vector3, side_p: Vector3, side_q: Vector3, inner: float, outer: float, bottom: float, top: float) -> void:
	var points:=PackedVector3Array()
	for endpoint in [0,1]:
		var at:=p if endpoint==0 else q
		var side:=side_p if endpoint==0 else side_q
		for width in [inner,outer]:
			for y in [bottom,top]: points.append(at+side*width+Vector3.UP*y)
	# One shared static collision mesh, not hundreds of individual bodies.
	# Both faces of each solid span block side/underside approaches.
	# Adjacent spans share open ends: internal caps caught the moving chassis.
	for quad in [[0,1,5,4],[2,6,7,3],[0,4,6,2],[1,3,7,5]]:
		for index in [quad[0],quad[1],quad[2],quad[0],quad[2],quad[3]]: faces.append(points[index])

func _road_side(path: PackedVector3Array, index: int) -> Vector3:
	var tangent:=path[index+1]-path[index-1]
	return Vector3(-tangent.z,0,tangent.x).normalized()

func _bridge_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a,b,c,a,c,d]: tool.add_vertex(p)
