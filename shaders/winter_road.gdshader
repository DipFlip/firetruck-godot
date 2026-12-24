shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/toy_snow.gdshaderinc"
// Ploughed asphalt: a dusting of snow that the wheels have worn away in lanes.
uniform vec4 roads[6];
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec2 p=world.xz-vec2(800.0,0.0);
	// The junction patches are square; keep to the outline the snow follows
	// (WinterScenery.road_distance), or they would peep through the lawn.
	float edge=1e6;
	for(int i=0;i<6;i++){
		vec2 q=abs(p-roads[i].xy)-roads[i].zw+2.6;
		float far=length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)-2.6;
		float h=max(4.0-abs(edge-far),0.0)/4.0;
		edge=min(edge,far)-h*h;
	}
	if(edge>.6) discard;
	float worn=0.0;
	float under=0.0;
	float wander=(snow_noise(p*.13)-.5)*.5;
	for(int i=0;i<6;i++){
		vec2 half_size=roads[i].zw;
		vec2 off=p-roads[i].xy;
		if(abs(off.x)>half_size.x || abs(off.y)>half_size.y) continue;
		under+=1.0;
		float across=abs((half_size.x>half_size.y ? off.y : off.x)+wander);
		float wheel=min(abs(across-.95),abs(across-2.75));
		worn=max(worn,1.0-smoothstep(.30,.85,wheel));
	}
	// Traffic from both ways keeps the crossings clear.
	worn=max(worn,step(1.5,under)*.85);
	float clump=snow_noise(p*.35)*.60+snow_noise(p*1.1)*.28+snow_noise(p*4.0)*.12;
	float dust=smoothstep(.36,.80,clump+.10-worn*.42);
	vec3 road=vec3(.150,.205,.250)*(1.0+(snow_noise(p*18.0)-.5)*.10);
	ALBEDO=mix(road,vec3(.430,.535,.650),dust*.46);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO=mix(road*vec3(2.75,2.30,2.08),vec3(.68,.73,.77),dust*.46);
#endif
	ROUGHNESS=mix(.62,.88,dust);
	SPECULAR=.24;
}
