class_name PropWatch
extends Node

# Nearly two hundred breakable toys used to check for the truck by themselves
# sixty times a second. They now rest until the truck is actually beside one.
const NAME:="PropWatch"
const SLOWEST_IMPACT:=1.5 # The lightest prop: BreakableProp's traffic cone.
var game: Node3D
var props: Array[BreakableProp]=[]

func _init() -> void:
	name=NAME
	process_physics_priority=-21

func _physics_process(dt: float) -> void:
	if game.paused or not game.truck: return
	var velocity: Vector3=game.truck.linear_velocity
	var speed:=Vector2(velocity.x,velocity.z).length()
	if speed<SLOWEST_IMPACT: return
	var place: Vector3=game.truck.global_position
	var at:=Vector2(place.x,place.z)
	var reach:=speed*dt+.10
	for prop in props:
		if speed<prop.impact_speed or at.distance_squared_to(prop.base)>(prop.sweep_radius+reach)*(prop.sweep_radius+reach): continue
		# A moving prop still runs its own clock.
		if prop.is_physics_processing() or not prop.can_process(): continue
		prop._physics_process(dt)
