shader_type spatial;
// One molded-looking fire: rounded tongues melt into a single body, and small
// pieces stretch out of its top, pinch off and shrink away as they rise.
render_mode unshaded, cull_back, shadows_disabled;
uniform float power : hint_range(0.0, 1.0) = 1.0;
uniform float cooling : hint_range(0.0, 1.0) = 0.0;
uniform vec4 core : source_color = vec4(1.0, .93, .55, 1.0);
uniform vec4 warm : source_color = vec4(1.0, .74, .16, 1.0);
uniform vec4 hot : source_color = vec4(1.0, .45, .07, 1.0);
uniform vec4 tip : source_color = vec4(.90, .17, .05, 1.0);
varying vec3 local;
varying flat vec3 ray;

void vertex() {
	local=VERTEX;
	mat4 to_local=inverse(MODELVIEW_MATRIX);
	// Every game view is orthographic, so all rays share one direction.
	ray=normalize((to_local*vec4(0.0,0.0,-1.0,0.0)).xyz);
}

float join(float a,float b,float k) {
	float h=max(k-abs(a-b),0.0)/k;
	return min(a,b)-h*h*k*.25;
}

// Where each tongue stands and how tall it is right now, then its girth, how
// far it has shrunk, and the two swings of its sway. ToyFire works these out
// once a frame; working them out for every step of every ray was wasteful.
uniform vec4 feet[11];
uniform vec4 moods[11];

// Rounded foot, belly a third of the way up, and a soft pointed tip that sways.
float tongue(vec3 p,vec4 foot,vec4 mood) {
	float h=clamp((p.y-foot.y)/foot.w,0.0,1.0);
	vec2 centre=foot.xz*(1.0+.12*h-.42*h*h)+vec2(sin(mood.z-h*2.6),cos(mood.w-h*2.3))*(.13*h*h*foot.w);
	float belly=mood.x*2.6*sqrt(h+.0004)*(1.0-h);
	vec2 q=vec2(length(p.xz-centre)-belly,abs(p.y-foot.y-foot.w*.5)-foot.w*.5);
	return length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)+mood.y;
}

float fire(vec3 p) {
	float size=mix(.34,1.0,power);
	vec3 squash=vec3(size*(1.0+cooling*.10),size*(1.0-cooling*.22),size*(1.0+cooling*.10));
	p/=squash;
	float d=tongue(p,feet[0],moods[0]);
	for(int i=1;i<11;i++) {
		// A tongue well above or below adds nothing to the blend here.
		float clear=max(feet[i].y-p.y,p.y-feet[i].y-feet[i].w);
		if(clear>d+.13) continue;
		d=join(d,tongue(p,feet[i],moods[i]),.13);
	}
	return d*squash.y;
}

// How far up its own tongue a point sits, so every piece has a red tip.
float along(vec3 p) {
	p/=mix(.34,1.0,power);
	float total=.0001;
	float sum=0.0;
	for(int i=1;i<11;i++) {
		float w=exp(-max(0.0,tongue(p,feet[i],moods[i])-moods[i].y)*22.0);
		sum+=w*clamp((p.y-feet[i].y)/feet[i].w,0.0,1.0);
		total+=w;
	}
	return sum/total;
}

void fragment() {
	vec3 p=local;
	float travelled=0.0;
	float nearest=1e3;
	vec3 best=p;
	float pixel=max(length(dFdx(VERTEX.xy)),length(dFdy(VERTEX.xy)));
	for(int i=0;i<30;i++) {
		float d=fire(p);
		if(d<nearest) { nearest=d; best=p; }
		if(d<.004) break;
		travelled+=max(d*.74,.008);
		p=local+ray*travelled;
		if(p.y<-.12 || any(greaterThan(abs(p.xz),vec2(1.02))) || p.y>3.05) break;
	}
	float cover=1.0-smoothstep(.004,.004+pixel*1.5,nearest);
	if(cover<.02) discard;
	vec2 e=vec2(.012,0.0);
	float here=nearest;
	vec3 normal=normalize(vec3(fire(best+e.xyy)-here,fire(best+e.yxy)-here,fire(best+e.yyx)-here)+vec3(1e-5));
	float facing=clamp(dot(normal,-ray),0.0,1.0);
	float height=clamp(best.y/(1.75*mix(.40,1.0,power)),0.0,1.25);
	// Hot in the thick lower middle, cooler toward every edge and tip.
	float heat=facing*.46+(1.0-height)*.62+(.50-along(best))*.46-.18*cooling;
	vec3 colour=mix(tip.rgb,hot.rgb,smoothstep(.14,.46,heat));
	colour=mix(colour,warm.rgb,smoothstep(.58,.92,heat));
	colour=mix(colour,core.rgb,smoothstep(1.00,1.22,heat));
	// A small satin highlight keeps the fire in the same plastic toy box.
	float shine=pow(max(0.0,dot(normal,normalize(-ray+vec3(-.45,.75,.25)))),26.0);
	ALBEDO=colour*1.12+vec3(.22,.18,.10)*shine;
	ALPHA=cover;
	vec4 clip=PROJECTION_MATRIX*(VIEW_MATRIX*MODEL_MATRIX*vec4(best,1.0));
	float depth=clip.z/clip.w;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth=depth*.5+.5;
#endif
	DEPTH=depth;
}
