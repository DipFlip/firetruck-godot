shader_type spatial;
render_mode diffuse_burley;
// Pebbled rubber with one set of moulded channels, all drawn on the ball itself.
uniform vec3 rubber : source_color = vec3(.80,.43,.21);
varying vec3 spot;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void vertex(){spot=VERTEX;}
float pebble(vec2 p){
	vec2 cell=floor(p);
	float nearest=1.0;
	for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++){
		vec2 c=vec2(float(x),float(y));
		vec2 seed=cell+c;
		vec2 d=c+.5+.28*(vec2(hash(seed),hash(seed+31.0))-.5)*2.0-(p-cell);
		nearest=min(nearest,dot(d,d));
	}
	return 1.0-smoothstep(.02,.24,nearest);
}
void fragment(){
	vec3 n=normalize(spot);
	// Two rings that cross, and the pair of bowed channels beside them.
	float bow=abs(abs(n.z)-(.62-.20*n.x*n.x+.12*n.y*n.y));
	float line=min(min(abs(n.x),abs(n.y)),bow*.86);
	float edge=max(fwidth(line),.0008);
	float channel=1.0-smoothstep(.016-edge*.5,.024+edge,line);
	vec3 side=pow(abs(n),vec3(8.0)); side/=side.x+side.y+side.z;
	float bumps=pebble(n.zy*34.0)*side.x+pebble(n.xz*34.0)*side.y+pebble(n.xy*34.0)*side.z;
	float fine=1.0-smoothstep(.25,.9,length(fwidth(n*34.0)));
	bumps=mix(.45,bumps,fine);
	ALBEDO=mix(rubber*(.86+.26*bumps),vec3(.085,.060,.050),channel);
	vec3 slope=dFdx(VERTEX)*dFdx(bumps)+dFdy(VERTEX)*dFdy(bumps);
	NORMAL=normalize(NORMAL-slope*fine*(1.0-channel)*.9/max(dot(dFdx(VERTEX),dFdx(VERTEX)),1e-6)*.05);
	// Shade baked in with the rest of the playroom set.
	ALBEDO*=mix(vec3(.30,.21,.19),vec3(1.0),smoothstep(.0,.95,COLOR.a));
	ROUGHNESS=mix(.62,.80,channel);
	SPECULAR=.30;
}
