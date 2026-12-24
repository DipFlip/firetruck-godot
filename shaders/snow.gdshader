shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/toy_snow.gdshaderinc"
// Banks, drifts and roof snow. COLOR.r is how far a point stands clear of the
// edge, COLOR.g is one where the snow runs out into the lawn unseen.
varying vec3 world;
varying vec2 lie;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	lie=COLOR.rg;
}
void fragment(){
	vec2 p=world.xz;
	vec3 colour=snow_colour(p,.55);
	colour=mix(snow_light(vec3(.330,.450,.590)),colour,mix(.35+.65*lie.x,1.0,lie.y));
	ALBEDO=colour;
	vec2 slope=snow_slope(p);
	NORMAL=normalize(NORMAL-(VIEW_MATRIX*vec4(slope.x,0.0,slope.y,0.0)).xyz*.30);
	ROUGHNESS=.90;
	SPECULAR=.16;
}
