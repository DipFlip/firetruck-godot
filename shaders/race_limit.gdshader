shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 truck;
uniform float strength=0.0;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	float away=distance(world.xz,truck.xz);
	float near=1.0-smoothstep(3.0,10.5,away);
	// Slanted candy stripes, sharp at any size, that slide slowly along.
	float slide=(UV.x+UV.y*.75)*.62-TIME*.18;
	float soft=max(fwidth(slide),.001)*1.5;
	float saw=abs(fract(slide)-.5)*2.0;
	float stripe=smoothstep(.5-soft,.5+soft,saw);
	float top=1.0-smoothstep(.0,.05,abs(UV.y-.955));
	float body=mix(.62,.20,UV.y);
	vec3 colour=mix(vec3(.98,.95,.88),vec3(.93,.33,.16),stripe);
	colour=mix(colour,vec3(1.0,.97,.90),top);
	ALBEDO=colour;
	ALPHA=clamp(max(body,top*.85),0.0,1.0)*near*strength;
}
