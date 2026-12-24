// One snow for the lawn cloth, the ploughed banks and the roofs.
float snow_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float snow_noise(vec2 p){
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(snow_hash(i),snow_hash(i+vec2(1,0)),f.x),mix(snow_hash(i+vec2(0,1)),snow_hash(i+vec2(1,1)),f.x),f.y);
}
// The browser renderer has harder contrast and cooler shade, so the same snow
// needs lighter, warmer paint there to end up looking alike.
vec3 snow_light(vec3 paint){
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return vec3(.945,.985,1.0)*pow(paint,vec3(.26,.36,.36));
#else
	return paint;
#endif
}
vec3 snow_colour(vec2 p,float shade){
	float broad=snow_noise(p*.16)*.6+snow_noise(p*.45+7.0)*.4;
	float grain=snow_noise(p*5.0)*.6+snow_noise(p*11.0)*.4;
	float hollow=clamp((broad-.40)*1.5+(grain-.5)*.22,0.0,1.0)*shade;
	vec3 colour=mix(vec3(.600,.665,.735),vec3(.430,.535,.665),hollow);
	// A few glints, only while a pixel is small enough to hold one.
	vec2 cell=floor(p*7.0);
	vec2 spot=fract(p*7.0)-vec2(.3)-.4*vec2(snow_hash(cell+3.1),snow_hash(cell+8.7));
	float glint=step(.965,snow_hash(cell))*(1.0-smoothstep(.05,.13,length(spot)))*(1.0-smoothstep(.03,.08,length(fwidth(p))));
	return snow_light(colour)+glint*.22;
}
vec2 snow_slope(vec2 p){
	float e=.06;
	return vec2(snow_noise((p+vec2(e,0))*3.2)-snow_noise((p-vec2(e,0))*3.2),snow_noise((p+vec2(0,e))*3.2)-snow_noise((p-vec2(0,e))*3.2))*(1.0-smoothstep(.04,.12,length(fwidth(p))));
}
