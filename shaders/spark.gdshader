shader_type spatial;
// A glowing spark printed as one of four small shapes: dot, star, diamond, drop.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
instance uniform float opacity = 1.0;
varying flat float shape;
void vertex() { shape=floor(COLOR.r*3.0+.5); }
void fragment() {
	vec2 p=(UV*2.0-1.0)*vec2(1.0,-1.0);
	float d;
	if(shape<.5) d=length(p)-.20;
	else if(shape<1.5) {
		// Four soft points with hollow sides.
		vec2 q=abs(p);
		d=(pow(pow(q.x,.62)+pow(q.y,.62),1.0/.62)-.46)*.55;
	}
	else if(shape<2.5) d=(abs(p.x)*1.5+abs(p.y)-.36)*.62;
	else {
		float h=clamp((p.y+.30)/.72,0.0,1.0);
		d=max(abs(p.x)-.44*sqrt(h+.0004)*(1.0-h),abs(p.y-.06)-.36);
	}
	float soft=max(fwidth(d),.015);
	float body=1.0-smoothstep(-soft,soft,d);
	float glow=pow(clamp(1.0-length(p),0.0,1.0),2.2)*.55;
	// Fresh sparks are pale gold; they redden as they cool and fade.
	vec3 heat=mix(vec3(1.0,.30,.05),vec3(1.0,.80,.26),opacity);
	ALBEDO=mix(vec3(1.0,.42,.08),heat*1.15,body);
	ALPHA=max(body,glow)*opacity;
}
