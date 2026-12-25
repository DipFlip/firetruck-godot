shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 truck;
uniform float strength=0.0;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	// UV.x is the distance past the limit in metres.
	float sharp=max(fwidth(UV.x),.001);
	float inside=smoothstep(-sharp,sharp,UV.x);
	float near=1.0-smoothstep(21.0,31.0,distance(world.xz,truck.xz));
	// Broad hazard stripes painted across the whole forbidden area.
	float slide=(world.x+world.z)*.30-TIME*.10;
	float soft=max(fwidth(slide),.001)*1.5;
	float stripe=smoothstep(.5-soft,.5+soft,abs(fract(slide)-.5)*2.0);
	float rim=1.0-smoothstep(.45-sharp,.45+sharp,UV.x);
	vec3 colour=mix(vec3(1.0,.95,.86),vec3(.90,.16,.07),stripe);
	colour=mix(colour,vec3(.90,.16,.07),rim);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	colour=pow(colour,vec3(2.2)); // Desktop lights linear colours.
#endif
	ALBEDO=colour;
	ALPHA=mix(mix(.34,.66,stripe),.92,rim)*inside*near*strength;
}
