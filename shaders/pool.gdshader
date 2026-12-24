shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/toy_water.gdshaderinc"
// Round water in the park fountain. Rings spread from where the jets land.
uniform vec2 centre=vec2(0.0);
uniform float radius=1.9;
uniform float landing=1.45;
uniform float jets=8.0;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec2 p=world.xz-centre;
	vec3 ripple=water_ripple(p*1.2,TIME);
	float net=water_net(p*1.25+vec2(7.0,3.0),TIME);
	float out_by=length(p);
	float shore=smoothstep(.03,.10,radius-out_by+ripple.z*.010);
	// The nearest jet's landing point, found by folding the circle.
	float slice=6.2831853/jets;
	float turn=atan(p.y,p.x);
	turn=mod(turn+slice*.5,slice)-slice*.5;
	vec2 local=vec2(cos(turn),sin(turn))*out_by-vec2(landing,0.0);
	float away=length(local);
	float ring=0.0;
	for(int i=0;i<2;i++) {
		float t=fract(TIME*.75+float(i)*.5);
		ring+=(1.0-smoothstep(.0,.045,abs(away-.06-t*.46)))*(1.0-t)*(1.0-t);
	}
	float foam=(1.0-smoothstep(.06,.14,away))*.9;
	vec3 colour=mix(vec3(.155,.560,.640),vec3(.035,.360,.500),smoothstep(.0,.8,radius-out_by)*.62);
	colour+=vec3(.14,.24,.24)*net;
	colour=mix(colour,vec3(.74,.92,.94),clamp(ring*.75+foam*.9,0.0,1.0));
	ALBEDO=mix(vec3(.72,.92,.94),colour,shore);
	vec3 up=normalize(vec3(-ripple.x*.045,1.0,-ripple.y*.045));
	NORMAL=normalize((VIEW_MATRIX*vec4(up,0.0)).xyz);
	ROUGHNESS=.10;
	SPECULAR=.55;
}
