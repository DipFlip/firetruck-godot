shader_type spatial;
render_mode diffuse_burley, cull_disabled, depth_draw_opaque, shadows_disabled;
// Moulded sheets and arcs of water. UV.y runs along the flow in metres, UV.x
// around it; the shape stays put while bright streaks travel down it.
varying float along;
float hash(float n){return fract(sin(n*91.7)*4375.5);}
void vertex(){
	along=UV.y;
	float swell=sin(UV.y*9.0-TIME*9.0+UV.x*12.566)*.010;
	VERTEX+=NORMAL*swell;
}
void fragment(){
	float lanes=UV.x*14.0;
	float lane=floor(lanes);
	float seed=hash(lane);
	float across=abs(fract(lanes)-.5)*2.0;
	float run=fract(UV.y*(.7+seed*.35)-TIME*(1.25+seed*.35)+seed*7.0);
	float streak=smoothstep(.0,.25,run)*(1.0-smoothstep(.45,.95,run))*(1.0-smoothstep(.35,.95,across));
	float rim=1.0-abs(dot(NORMAL,VIEW));
	ALBEDO=mix(vec3(.20,.60,.70),vec3(.80,.95,.97),clamp(streak*.85+rim*rim*.65,0.0,1.0));
	ALPHA=clamp(.42+streak*.42+rim*.30,0.0,.94)*COLOR.a;
	ROUGHNESS=.12;
	SPECULAR=.6;
}
