shader_type spatial;
render_mode diffuse_burley, shadows_disabled;
#include "res://shaders/toy_snow.gdshaderinc"
// Round toy puffs that swell, drift and shrink away again by themselves.
void vertex(){
	float t=fract(TIME*.11+INSTANCE_CUSTOM.x);
	float size=INSTANCE_CUSTOM.y*sin(PI*sqrt(t))*(.45+.75*t);
	// Each puff has its own shape and side, so they billow instead of stacking.
	float turn=INSTANCE_CUSTOM.w;
	VERTEX*=size*vec3(1.0+.18*sin(turn),.86+.10*cos(turn*1.7),1.0+.18*cos(turn));
	VERTEX+=vec3(cos(turn),0.0,sin(turn))*.42*INSTANCE_CUSTOM.y*sqrt(t);
	VERTEX+=vec3(t*t*1.3+sin(TIME*.6+INSTANCE_CUSTOM.x*20.0)*.10*t,t*INSTANCE_CUSTOM.z,t*.25);
}
void fragment(){
	ALBEDO=snow_light(vec3(.52,.57,.62));
	ROUGHNESS=.95;
	SPECULAR=.1;
}
