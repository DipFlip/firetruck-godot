shader_type spatial;
render_mode diffuse_burley;
// Cloth for the big things in the playroom, laid on from three sides so it
// needs no seams or texture files. 0 woven, 1 knitted, 2 plush, 3 canvas.
uniform vec3 dye : source_color = vec3(.33,.49,.55);
uniform int kind = 0;
uniform float thread = 1.0;
varying vec3 at;
varying vec3 facing;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p){
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
// How far the yarn stands up here, around zero, fading once it is too fine.
float yarn(vec2 p){
	p/=thread;
	float size=length(fwidth(p));
	if(kind==1){
		// Rows of V-shaped stitches.
		vec2 cell=vec2(p.x*1.15,p.y*1.5);
		float side=abs(fract(cell.x)-.5)*2.0;
		float stitch=fract(cell.y-side*.55);
		float ridge=sin(stitch*3.14159)*(1.0-pow(abs(side*2.0-1.0),3.0)*.55);
		float gap=smoothstep(.0,.16,side)*smoothstep(1.0,.86,side);
		return (ridge*gap-.55)*1.25*(1.0-smoothstep(.35,1.1,size*1.5));
	}
	if(kind==2){
		// Short pile brushed downward, in loose tufts.
		float pile=noise(vec2(p.x*7.0,p.y*2.6))*.6+noise(vec2(p.x*15.0+3.0,p.y*5.5))*.4-.5;
		return pile*1.1*(1.0-smoothstep(.10,.45,size))+(noise(p*.9)-.5)*.45;
	}
	float fine=kind==3 ? 3.4 : 2.0;
	vec2 q=p*fine;
	vec2 cell=floor(q);
	float over=mod(cell.x+cell.y,2.0);
	vec2 inside=abs(fract(q)-.5)*2.0;
	float ridge=over>.5 ? (1.0-inside.x*inside.x)*(1.0-inside.y*.25) : (1.0-inside.y*inside.y)*(1.0-inside.x*.25);
	float tone=(hash(vec2(cell.x,over))-.5)*.25;
	return ((ridge-.58)*.9+tone)*(1.0-smoothstep(.25,.85,size*fine));
}
void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	facing=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);
}
void fragment(){
	vec3 side=pow(abs(normalize(facing)),vec3(6.0));
	side/=side.x+side.y+side.z;
	float lift=yarn(at.zy)*side.x+yarn(at.xz)*side.y+yarn(at.xy)*side.z;
	float wear=noise(at.xz*.11+at.y*.07)-.5;
	float rim=1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
	vec3 colour=dye*(1.0+lift*(kind==2 ? .30 : kind==1 ? .34 : .22)+wear*.10);
	// Pile catches the light along its outline.
	if(kind==2) colour+=dye*rim*rim*.55;
	else colour+=dye*rim*rim*.12;
	ALBEDO=colour;
	ROUGHNESS=.96;
	SPECULAR=.10;
}
