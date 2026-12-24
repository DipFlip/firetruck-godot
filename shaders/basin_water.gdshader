shader_type spatial;
render_mode diffuse_burley, depth_draw_always;
#include "res://shaders/toy_water.gdshaderinc"
uniform float depth=0.0;
// The pool's inner size, so the water can darken toward the middle and carry
// a bright rim. Zero for shapes that fade out by themselves, like the pond.
uniform vec2 basin=vec2(0.0);
varying vec3 world;
varying vec2 inside;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	inside=VERTEX.xz;
}
void fragment(){
	vec2 p=world.xz;
	vec3 ripple=water_ripple(p,TIME);
	float net=water_net(p*1.35+ripple.xy*.02,TIME);
	float shore=1.0;
	float middle=.55;
	if(basin.x>0.0) {
		vec2 edge=(vec2(.5)-abs(inside))*basin;
		float wall=min(edge.x,edge.y);
		shore=smoothstep(.05,.15,wall+ripple.z*.012);
		middle=smoothstep(.0,1.7,wall);
	}
	vec3 shallow=vec3(.155,.560,.640);
	vec3 deep=vec3(.030,.330,.500);
	vec3 colour=mix(shallow,deep,middle*mix(.35,.75,depth));
	colour+=vec3(.11,.20,.20)*net*(1.0-.35*middle);
	colour=mix(vec3(.72,.92,.94),colour,shore);
	ALBEDO=colour;
	ALPHA=mix(mix(.58,.86,depth),.90,1.0-shore);
	vec3 up=normalize(vec3(-ripple.x*.045,1.0,-ripple.y*.045));
	NORMAL=normalize((VIEW_MATRIX*vec4(up,0.0)).xyz);
	ROUGHNESS=.10;
	SPECULAR=.55;
}
