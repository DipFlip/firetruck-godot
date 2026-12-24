class_name RaceLimit
extends MeshInstance3D

# A soft striped ribbon standing where a lap stops counting. It fades in around
# the truck shortly before the truck gets there, and is not drawn otherwise.
const TRUCK_WIDTH:=2.4
const HEIGHT:=1.15
const STEP:=2.0
var race: ToyRaceTrack
var strength:=0.0
var paint:=ShaderMaterial.new()

func _init(track: ToyRaceTrack) -> void:
	race=track
	name="LapLimit"
	paint.shader=preload("res://shaders/race_limit.gdshader")
	mesh=_outline()
	material_override=paint
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_meta("assembly_ignore",true)
	set_meta("omit_mat_print",true)
	hide()

# How strongly to warn: nothing until the truck's side is one and a half truck
# widths from the limit, everything once the side is about to touch it.
static func warning(room: float) -> float:
	return 1-smoothstep(TRUCK_WIDTH*.5,TRUCK_WIDTH*2.0,room)

func update(room: float, dt: float) -> void:
	var goal:=warning(room) if race.running else 0.0
	strength=lerpf(strength,goal,1-exp(-9*dt))
	visible=strength>.01
	if not visible: return
	paint.set_shader_parameter("strength",strength)
	paint.set_shader_parameter("truck",race.game.truck.global_position)

# Follow the line that lies LAP_LIMIT from the middle of the road. Baked with
# the scenery, since it measures the distance to the track thousands of times.
func _outline() -> Mesh:
	var path:="res://assets/scenery/race_limit.res"
	var fingerprint:=str([1,RaceCourse.CONTROLS,ToyRaceTrack.LAP_LIMIT,STEP]).sha256_text()
	if not TownProps.bake_scenery and ResourceLoader.exists(path):
		var ready: Mesh=load(path)
		if ready.get_meta("fingerprint","")==fingerprint: return ready
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line in outlines():
		var along:=0.0
		for i in line.size()-1:
			var a: Vector2=line[i]
			var b: Vector2=line[i+1]
			var far:=a.distance_to(b)
			var feet: Array=[a,b]
			for corner in [[0,0],[0,1],[1,0],[1,0],[0,1],[1,1]]:
				var foot: Vector2=feet[corner[0]]
				var ground:=minf(.03,float(RaceCourse.pond_surface(foot).height))
				tool.set_uv(Vector2(along+far*corner[0],corner[1]))
				tool.add_vertex(Vector3(foot.x,ground+.02+HEIGHT*corner[1],foot.y))
			along+=far
	tool.generate_normals()
	var ribbon:=tool.commit()
	ribbon.set_meta("fingerprint",fingerprint)
	if TownProps.bake_scenery: assert(ResourceSaver.save(ribbon,path,ResourceSaver.FLAG_COMPRESS)==OK,"Could not bake the lap limit")
	return ribbon

static func outlines() -> Array[PackedVector2Array]:
	var count:=int(158/STEP)+1
	var field:=PackedFloat32Array()
	field.resize(count*count)
	for z in count:
		for x in count: field[z*count+x]=RaceCourse.distance_to_track(Vector2(x*STEP-79,z*STEP-79))-ToyRaceTrack.LAP_LIMIT
	# Marching squares: every link runs with the open side to its left.
	var next: Dictionary={}
	for z in count-1:
		for x in count-1:
			var values: Array[float]=[field[z*count+x],field[z*count+x+1],field[(z+1)*count+x+1],field[(z+1)*count+x]]
			var places: Array[Vector2]=[Vector2(x,z),Vector2(x+1,z),Vector2(x+1,z+1),Vector2(x,z+1)]
			var enter: Array=[]
			var leave: Array=[]
			for i in 4:
				var j:=(i+1)%4
				if (values[i]<0)==(values[j]<0): continue
				var at: Vector2=places[i].lerp(places[j],values[i]/(values[i]-values[j]))*STEP-Vector2.ONE*79
				if values[i]<0: leave.append(at)
				else: enter.append(at)
			for i in enter.size(): next[enter[i].snappedf(.01)]=leave[i].snappedf(.01)
	var lines: Array[PackedVector2Array]=[]
	while not next.is_empty():
		var first: Vector2=next.keys()[0]
		# Begin at an open end when the line runs off the mat.
		var ends: Dictionary={}
		for value in next.values(): ends[value]=true
		for key in next:
			if not ends.has(key): first=key; break
		var line: PackedVector2Array=[first]
		var at:=first
		while next.has(at):
			var then: Vector2=next[at]
			next.erase(at)
			at=then
			line.append(at)
		lines.append(line)
	return lines
