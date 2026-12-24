shader_type spatial;
render_mode diffuse_burley;
// Every surface of the sculpted playroom set (tools/build_playroom.py). COLOR is
// the dye with the baked shade in alpha; UV and UV2 run along the cloth or grain.
// 0 weave 1 knit 2 plush 3 canvas | 4 throw 5 cushion 6 stripes | 7 wood 8 painted
// 9 satin 10 gloss 11 glow 12 paper 13 wicker 14 drawing
uniform int kind = 0;
uniform sampler2D page : source_color, filter_linear_mipmap_anisotropic;
varying vec3 at;
varying vec3 facing;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p){
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
// How far the yarn stands up here, around zero, fading once it is too fine.
float woven(vec2 p,float fine){
	vec2 q=p*fine;
	vec2 cell=floor(q);
	float over=mod(cell.x+cell.y,2.0);
	vec2 inside=abs(fract(q)-.5)*2.0;
	float ridge=over>.5 ? (1.0-inside.x*inside.x)*(1.0-inside.y*.25) : (1.0-inside.y*inside.y)*(1.0-inside.x*.25);
	float tone=(hash(vec2(cell.x,over))-.5)*.25;
	return ((ridge-.58)*.9+tone)*(1.0-smoothstep(.25,.85,length(fwidth(q))));
}
float knitted(vec2 p){
	vec2 cell=vec2(p.x*1.15,p.y*1.5);
	float side=abs(fract(cell.x)-.5)*2.0;
	float stitch=fract(cell.y-side*.55);
	float ridge=sin(stitch*3.14159)*(1.0-pow(abs(side*2.0-1.0),3.0)*.55);
	float gap=smoothstep(.0,.16,side)*smoothstep(1.0,.86,side);
	return (ridge*gap-.55)*1.25*(1.0-smoothstep(.35,1.1,length(fwidth(p))*1.5));
}
float pile(vec2 p){
	float hair=noise(vec2(p.x*7.0,p.y*2.6))*.6+noise(vec2(p.x*15.0+3.0,p.y*5.5))*.4-.5;
	return hair*(1.0-smoothstep(.10,.45,length(fwidth(p))))+(noise(p*.9)-.5)*.40;
}
float yarn(vec2 p){
	if(kind==1) return knitted(p*1.5);
	if(kind==2) return pile(p);
	return woven(p,kind==3 ? 3.4 : 2.2);
}
// Distance to a five-pointed star.
float star(vec2 p,float size){
	const vec2 k1=vec2(.809016994,-.587785252),k2=vec2(-.809016994,-.587785252);
	p.x=abs(p.x);
	p-=2.0*max(dot(k1,p),0.0)*k1;
	p-=2.0*max(dot(k2,p),0.0)*k2;
	p.x=abs(p.x);
	p.y-=size;
	vec2 b=vec2(-k1.y,k1.x)*.52-vec2(0.0,1.0);
	float h=clamp(dot(p,b)/dot(b,b),0.0,size);
	return length(p-b*h)*sign(p.y*b.x-p.x*b.y);
}
void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	facing=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);
}
void fragment(){
	vec3 dye=COLOR.rgb;
	float rough=.95,shine=.10;
	float rim=1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
	vec3 side=pow(abs(normalize(facing)),vec3(6.0));
	side/=side.x+side.y+side.z;
	if(kind<=3){
		float lift=yarn(at.zy)*side.x+yarn(at.xz)*side.y+yarn(at.xy)*side.z;
		dye*=1.0+lift*(kind==2 ? .24 : kind==1 ? .30 : .20)+(noise(at.xz*.11+at.y*.07)-.5)*.08;
		dye+=COLOR.rgb*rim*rim*(kind==2 ? .45 : .12);
	}else if(kind==4){
		// A cotton throw: soft waffle squares with a few bands at either end.
		float from_end=min(UV.x,66.0-UV.x);
		float w=fwidth(UV.x)*.7+.04;
		float band=smoothstep(3.0-w,3.0+w,from_end)*(1.0-smoothstep(5.2-w,5.2+w,from_end))
			+smoothstep(9.6-w,9.6+w,from_end)*(1.0-smoothstep(11.8-w,11.8+w,from_end));
		float middle=smoothstep(6.4-w,6.4+w,from_end)*(1.0-smoothstep(8.4-w,8.4+w,from_end));
		if(UV.x+UV.y>.01) dye=mix(mix(dye,vec3(.085,.215,.270),band),vec3(.72,.40,.10),middle);
		vec2 waffle=abs(fract(UV*.8)-.5)*2.0;
		float ridge=max(waffle.x,waffle.y);
		dye*=1.0+(smoothstep(.45,.95,ridge)-.45)*.22*(1.0-smoothstep(.3,.9,length(fwidth(UV*.8))));
		dye*=1.0+woven(UV,3.0)*.10;
		dye+=COLOR.rgb*rim*rim*.10;
	}else if(kind==5){
		// A big stitched-on star.
		float d=star(UV-vec2(0.0,1.1),7.4)-.9;
		float w=fwidth(d)*.7+.02;
		float on=1.0-smoothstep(-w,w,d);
		dye*=1.0+woven(UV,2.4)*.18;
		dye=mix(dye,vec3(.74,.40,.085)*(1.0+woven(UV.yx,3.0)*.16),on);
		float seam=1.0-smoothstep(.07,.13+w,abs(d+.62));
		dye=mix(dye,vec3(.90,.76,.52),seam*step(.42,fract((UV.x+UV.y*.83)*.95)));
		dye*=1.0-.22*exp(-d*d*9.0)*step(0.0,d);
	}else if(kind==6){
		float s=abs(fract(UV.x*.30)-.5);
		float w=fwidth(UV.x)*.25+.01;
		dye=mix(dye,vec3(.50,.085,.055),1.0-smoothstep(.17-w,.17+w,s));
		dye*=1.0+woven(UV,3.4)*.14;
	}else if(kind==7||kind==8){
		// The same figure as the wooden blocks, laid along each sawn piece.
		bool coat=kind==8;
		float seed=UV2.y;
		float along=UV.x*.32+seed*317.0;
		vec2 across=vec2(UV.y,UV2.x)*.32;
		float h1=fract(sin(seed*813.0)*4375.85),h2=fract(sin(seed*291.0+7.0)*4375.85);
		vec2 pith=vec2((h1-.5)*5.0,-2.2-h2*4.0);
		float drift=(noise(vec2(along*.09,seed*41.0))-.5)*2.6+(noise(vec2(along*.37,seed*13.0+across.x*.4))-.5)*.45;
		float radius=length(across-pith)+drift*.42;
		float rings=radius*(2.4+h1*1.2);
		float t=fract(rings);
		float late=smoothstep(.55,.86,t)*(1.0-smoothstep(.93,1.0,t));
		float clear=clamp(1.0-fwidth(rings)*1.4,0.0,1.0);
		float shade=1.0-late*(coat ? .045 : .19)*clear;
		shade+=(noise(vec2(along*1.3,radius*31.0))-.5)*(coat ? .02 : .08)*clamp(1.0-fwidth(radius*31.0)*.8,0.0,1.0);
		shade+=(noise(vec2(along*.05,radius*.6)+seed*29.0)-.5)*(coat ? .03 : .09)+(seed-.5)*(coat ? .02 : .10);
		if(!coat) dye=mix(dye,dye*vec3(1.0,.86,.72),late*clear*.55);
		dye*=shade;
		rough=coat ? .42 : .52+late*.12; shine=coat ? .38 : .28;
	}else if(kind==9){rough=.42; shine=.40;
	}else if(kind==10){rough=.14; shine=.55;
	}else if(kind==11){
		// A paper lampshade with its bulb on.
		EMISSION=dye*(.32+.30*(1.0-rim));
		rough=.8;
	}else if(kind==12){rough=.88; shine=.16; dye*=1.0+(noise(at.xz*9.0+at.y*5.0)-.5)*.05;
	}else if(kind==13){
		rough=.62; shine=.24;
		dye*=1.0+(noise(vec2(atan(at.z,at.x)*60.0,at.y*9.0))-.5)*.22;
	}else if(kind==14){dye=texture(page,UV).rgb; rough=.85; shine=.14;}
	// Creases go warm and dark rather than grey.
	ALBEDO=dye*mix(vec3(.30,.21,.19),vec3(1.0),smoothstep(.0,.95,COLOR.a));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// The browser renderer takes these colours as they would be on screen.
	if(kind!=14) ALBEDO=pow(ALBEDO,vec3(1.0/2.2));
#endif
	ROUGHNESS=rough;
	SPECULAR=shine;
}
