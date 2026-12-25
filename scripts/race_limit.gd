class_name RaceLimit
extends MeshInstance3D

# Warning stripes over all the ground where a lap stops counting. The allowed
# stretch of road travels with the truck. The stripes fade in around it well
# before it reaches them, and are not drawn otherwise.
const TRUCK_WIDTH:=2.4
const STEP:=2.0
const EXTENT:=80.0 # Just under the wooden blocks around the mat.
# The road itself stays clear farther along, to show where the lap leads.
const CLEAR_BEHIND:=40.0
const CLEAR_AHEAD:=60.0
const SPOTS:=31 # Matches the shader.
var race: ToyRaceTrack
var strength:=0.0
var paint:=ShaderMaterial.new()

func _init(track: ToyRaceTrack) -> void:
	race=track
	name="LapLimit"
	paint.shader=preload("res://shaders/race_limit.gdshader")
	paint.set_shader_parameter("lap",RaceCourse.lap_length())
	mesh=_sheet()
	material_override=paint
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_meta("assembly_ignore",true)
	set_meta("omit_mat_print",true)
	hide()

# How strongly to warn: nothing until the truck's side is two and a half truck
# widths from the limit, everything once it is one width away.
static func warning(room: float) -> float:
	return 1-smoothstep(TRUCK_WIDTH*1.5,TRUCK_WIDTH*3.0,room)

func update(room: float, dt: float) -> void:
	var goal:=warning(room) if race.running else 0.0
	strength=lerpf(strength,goal,1-exp(-9*dt))
	visible=strength>.01
	if not visible: return
	paint.set_shader_parameter("strength",strength)
	paint.set_shader_parameter("truck",race.game.truck.global_position)
	paint.set_shader_parameter("progress",race.progress)
	paint.set_shader_parameter("stretch",stretch(race.progress))

# The road around the truck as short straight links. z is how far to each side
# of a link the ground stays clear.
static func stretch(progress: float) -> PackedVector3Array:
	var links:=PackedVector3Array()
	for i in SPOTS:
		var ahead:=lerpf(-CLEAR_BEHIND,CLEAR_AHEAD,i/(SPOTS-1.0))
		var spot:=RaceCourse.point_at(progress+ahead)
		var counts:=ahead>=-ToyRaceTrack.REACH_BEHIND-.01 and ahead<=ToyRaceTrack.REACH_AHEAD+.01
		links.append(Vector3(spot.x,spot.y,ToyRaceTrack.LAP_LIMIT if counts else RaceCourse.HALF_WIDTH+.6))
	return links

# A sheet just above the whole mat, and another along the raised bridge. The
# bridge passes over an earlier part of the lap, so its points carry their
# place on the lap in UV2.x, where the ground has -1.
func _sheet() -> Mesh:
	var vertices:=PackedVector3Array()
	var places:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var count:=int(EXTENT*2/STEP)+1
	for z in count:
		for x in count:
			var foot:=Vector2(x,z)*STEP-Vector2.ONE*EXTENT
			vertices.append(Vector3(foot.x,minf(.03,float(RaceCourse.pond_surface(foot).height))+.08,foot.y))
			places.append(Vector2(-1,0))
			if x==count-1 or z==count-1: continue
			var n:=z*count+x
			indices.append_array([n,n+1,n+count+1,n,n+count+1,n+count])
	var path:=RaceCourse.points()
	var last:=-1
	for i in range(16*RaceCourse.STEPS,22*RaceCourse.STEPS+1,2):
		if path[i].y<.05: continue
		var tangent:=(path[i+1]-path[i-1])*Vector3(1,0,1)
		var side:=Vector3(-tangent.z,0,tangent.x).normalized()*(RaceCourse.HALF_WIDTH+.6)
		var n:=vertices.size()
		vertices.append_array([path[i]-side+Vector3.UP*.12,path[i]+side+Vector3.UP*.12])
		places.append_array([Vector2(RaceCourse.distances[i],0),Vector2(RaceCourse.distances[i],0)])
		if last>=0: indices.append_array([last,n,last+1,last+1,n,n+1])
		last=n
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_TEX_UV2]=places
	arrays[Mesh.ARRAY_INDEX]=indices
	var sheet:=ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return sheet
