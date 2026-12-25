shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 truck;
uniform float strength=0.0;
uniform float progress=0.0;
uniform float lap=500.0;
// The road near the truck: xy is a spot on it, z the clear width beside it.
uniform vec3 stretch[31];
varying vec3 world;
varying float beyond; // Metres past the limit.
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	if(UV2.x<0.0){
		beyond=1000.0;
		for(int i=0;i<30;i++){
			vec2 a=stretch[i].xy;
			vec2 link=stretch[i+1].xy-a;
			float t=clamp(dot(VERTEX.xz-a,link)/max(dot(link,link),.001),0.0,1.0);
			beyond=min(beyond,distance(VERTEX.xz,a+link*t)-min(stretch[i].z,stretch[i+1].z));
		}
	}else{
		// The bridge is only clear while it lies on the way.
		float ahead=mod(UV2.x-progress+lap*.5,lap)-lap*.5;
		beyond=max(-40.0-ahead,ahead-60.0);
	}
}
void fragment(){
	float sharp=max(fwidth(beyond),.001);
	float inside=smoothstep(-sharp,sharp,beyond);
	float near=1.0-smoothstep(21.0,31.0,distance(world.xz,truck.xz));
	// Broad hazard stripes painted across the whole forbidden area.
	float slide=(world.x+world.z)*.30-TIME*.10;
	float soft=max(fwidth(slide),.001)*1.5;
	float stripe=smoothstep(.5-soft,.5+soft,abs(fract(slide)-.5)*2.0);
	float rim=1.0-smoothstep(.45-sharp,.45+sharp,beyond);
	vec3 colour=mix(vec3(1.0,.95,.86),vec3(.90,.16,.07),stripe);
	colour=mix(colour,vec3(.90,.16,.07),rim);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	colour=pow(colour,vec3(2.2)); // Desktop lights linear colours.
#endif
	ALBEDO=colour;
	ALPHA=mix(mix(.34,.66,stripe),.92,rim)*inside*near*strength;
}
