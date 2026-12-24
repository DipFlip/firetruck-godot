// Clear toy water shared by the pool, the pond and the park fountain:
// soft moving light on the bottom, small ripples, and a bright line at the rim.
vec3 water_ripple(vec2 p,float t) {
	// Gradient of a few crossing swells; xy is the slope, z the height.
	vec3 sum=vec3(0.0);
	vec2 way=vec2(.83,.56);
	float scale=2.3;
	float size=.50;
	for(int i=0;i<4;i++) {
		float phase=dot(p,way)*scale+t*(1.1+float(i)*.35)+sin(dot(p,vec2(-way.y,way.x))*scale*.6+t*.7)*.8;
		sum+=vec3(way*cos(phase)*scale,sin(phase))*size;
		way=vec2(way.x*-.36-way.y*.93,way.x*.93-way.y*.36);
		scale*=1.45;
		size*=.52;
	}
	return sum;
}
vec2 water_hash(vec2 p) {
	p=vec2(dot(p,vec2(127.1,311.7)),dot(p,vec2(269.5,183.3)));
	return fract(sin(p)*43758.5453);
}
// The net of light that sun draws on a pool floor: slowly drifting rounded
// cells whose shared borders glow.
float water_net(vec2 p,float t) {
	p+=vec2(sin(p.y*1.7+t*.6),cos(p.x*1.5-t*.5))*.16;
	vec2 cell=floor(p);
	vec2 f=p-cell;
	float near=8.0;
	float next=8.0;
	for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++) {
		vec2 at=vec2(float(x),float(y));
		vec2 seed=water_hash(cell+at);
		vec2 d=at+.5+.38*sin(seed*6.2831+t*(.5+seed.yx*.5))-f;
		float far=dot(d,d);
		if(far<near) { next=near; near=far; } else if(far<next) next=far;
	}
	float gap=sqrt(next)-sqrt(near);
	return 1.0-smoothstep(.02,.26,gap);
}
