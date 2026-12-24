shader_type spatial;
render_mode diffuse_burley;
uniform float roll = 0.0;
uniform bool unfolding = true;
uniform bool race = false;
uniform bool winter = false;
uniform bool printed_toys = true;
uniform float print_opacity = 1.0;
uniform vec4 pond_hole = vec4(-29.0,40.0,13.0,10.0);
uniform vec4 felt_color : source_color = vec4(.37647,.6,.345098,1.0);
uniform vec4 winter_felt_color : source_color = vec4(.89,.94,.97,1.0);
uniform sampler2D maple_print : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D race_print : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D winter_print : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_winter_print = false;
uniform sampler2D maple_clean : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D race_clean : source_color, filter_linear_mipmap, repeat_disable;
// Linear data: R/G are the local replacement interval, B is coverage.
uniform sampler2D maple_arrival : filter_linear, repeat_disable;
uniform sampler2D race_arrival : filter_linear, repeat_disable;
uniform float arrival_progress = -1.0;
varying vec2 printed;
varying float backing;
// A continuous, thick felt sheet winds from its loose printed lip into an
// open spiral. The edge faces are the cross-section of the real sheet, rather
// than decorative rings on a filled cylinder. Evenly spaced wraps keep the
// felt thickness readable around a small, open centre.
vec3 centreline(vec3 p) {
 if(roll<.0001) return vec3(p.x,0.0,p.z);
 float spread=160.0*(1.0-roll)+12.0*roll;
 float front=80.0-spread;
 float wound=160.0-spread;
 float into=front-p.z;
 vec3 sheet=vec3(p.x,0.0,p.z);
 if(into<=0.0) {
  float s=clamp((80.0-p.z)/spread,0.0,1.0);
  float wave=sin(s*3.141593);
  // The south edge is held up while the printed fabric is shaken out. Its
  // lift tapers to zero at the moving tangent, keeping the spiral connected.
  // Gathering the mat is separate: the unwound sheet stays on the floor.
  if(unfolding) {
   float held=sin(roll*3.141593)*7.0+roll*3.0;
   float shake=1.0+.2*sin(roll*6.283185-s*4.0);
   float billow=wave*wave*sin((1.0-roll)*3.141593)*10.0*shake;
   sheet.y=(held*(1.0-s)*(1.0-s)+billow)
     *(1.0+.12*sin(p.x*.055+s*9.0));
  }
 } else {
  float pitch=1.5/6.283185;
  float core=2.35+.22*sin(p.x*.043)+.09*sin(p.x*.113);
  float outer=sqrt(core*core+2.0*pitch*wound);
  float radius=sqrt(max(core*core,outer*outer-2.0*pitch*into));
  float theta=(outer-radius)/pitch;
  float loosen=smoothstep(0.0,14.0,into);
  // Slightly flattened and uneven wraps, with a softly telescoped open end.
  float turn=theta+.045*sin(p.x*.063)*loosen;
  float ripple=.13*sin(theta*2.0+p.x*.09)*loosen;
  sheet.z=front-(radius+ripple)*sin(turn)*1.06;
  sheet.y=(outer-(radius+ripple)*cos(turn))*.86;
 }
 return sheet;
}
void vertex() {
 printed=VERTEX.xz;
 backing=step(NORMAL.y,.5);
 if(roll>.0001) {
  vec3 p=VERTEX;
  vec3 centre=centreline(p);
  vec3 dx=normalize(centreline(p+vec3(.025,0.0,0.0))-centre);
  vec3 dz=normalize(centreline(p+vec3(0.0,0.0,.025))-centre);
  vec3 cloth_normal=normalize(cross(dz,dx));
  VERTEX=centre+cloth_normal*p.y;
  NORMAL=normalize(dx*NORMAL.x+cloth_normal*NORMAL.y+dz*NORMAL.z);
 }
}
#include "res://shaders/toy_snow.gdshaderinc"
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) { vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f); return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y); }
 void fragment() {
 vec2 p=printed;
 vec3 ink=winter ? winter_felt_color.rgb : vec3(.53,.66,.45);
 if(printed_toys) {
  if(winter) {
   if(has_winter_print) ink=texture(winter_print,(p+vec2(80.0))/160.0).rgb;
   else {
    float drift=noise(p*.08)*.06+noise(p*.22)*.03;
    ink=mix(vec3(.86,.92,.96),vec3(.96,.98,1.0),clamp(.5+drift*4.0,0.0,1.0));
   }
  } else if(race) ink=texture(race_print,(p+vec2(80.0))/160.0).rgb;
  else ink=texture(maple_print,(p+vec2(80.0))/160.0).rgb;
  if(arrival_progress>=0.0 && !winter) {
   vec2 uv=(p+vec2(80.0))/160.0;
   vec3 timing=race ? texture(race_arrival,uv).rgb : texture(maple_arrival,uv).rgb;
   vec3 ground=race ? texture(race_clean,uv).rgb : texture(maple_clean,uv).rgb;
   float replacement=smoothstep(timing.r,max(timing.r+.003,timing.g),arrival_progress)*timing.b;
   ink=mix(ink,ground,replacement);
  }
 } else if(winter) {
  float drift=noise(p*.09)-.5;
  ink=mix(winter_felt_color.rgb,vec3(.96,.98,1.0),smoothstep(-.3,.4,drift));
 } else {
  ink=mix(ink,vec3(.57,.69,.47),smoothstep(-80.0,80.0,p.y));
  float picnic=step(35.0,p.x)*step(p.x,70.0)*step(30.0,p.y)*step(p.y,74.0);
  ink=mix(ink,vec3(.70,.75,.53),picnic*.65);
 }
 vec2 corner=abs(p)-vec2(75.5);
 float edge_distance=length(max(corner,vec2(0.0)))+min(max(corner.x,corner.y),0.0)-4.5;
 float border=smoothstep(-2.5,-2.0,edge_distance);
 if(race && !winter && !printed_toys && length((p-pond_hole.xy)/pond_hole.zw)<1.0) discard;
 ink=mix(ink,winter ? vec3(.43,.68,.81) : vec3(.78,.46,.33),border);
 if(backing>.5) ink=vec3(.69,.66,.57);
 vec2 yarn=p*42.0;
 vec2 filtered=sin(yarn)/(1.0+fwidth(yarn)*fwidth(yarn));
 float weave=(filtered.x+filtered.y)*.5;
 if(!printed_toys && backing<.5 && border<.5) {
  ink=winter ? mix(winter_felt_color.rgb,vec3(.95,.98,1.0),smoothstep(-.35,.45,noise(p*.09)-.5)) : felt_color.rgb;
  float grain=noise(p*9.0)-.5;
  float wide=noise(p*.24)-.5;
  float nap=noise(vec2(p.x*9.0,p.y*46.0))-.5;
  float patch=noise(p*.38+vec2(6.0))-.5;
  float mod_scale=winter ? .45 : 1.0;
  ink*=1.0+(weave*.13+nap*.16+patch*.08+grain*.05+wide*.0225)*mod_scale;
  NORMAL_MAP=vec3(.5+filtered.x*.05,.5+filtered.y*.05,1.0);
  SPECULAR=.12;
  if(winter) {
   // Snow has no weave. Match the banks that rise out of it exactly.
   ink=snow_colour((MODEL_MATRIX*vec4(p.x,0.0,p.y,1.0)).xz,.55);
   vec2 slope=snow_slope(p);
   NORMAL_MAP=vec3(.5+slope.x*.25,.5+slope.y*.25,1.0);
  }
 }
 // The print already contains the offline scene's lighting. Retain a little
 // cloth lighting during the toss without lighting the photograph twice.
 if(backing>.5) {
  ink*=1.0+(noise(p*13.0)-.5)*.12+weave*.1;
  NORMAL_MAP=vec3(.5+filtered.x*.08,.5+filtered.y*.08,1.0);
 }
 // A stitched, fuzzy binding follows the actual sheet coordinates, so the
 // orange hem keeps its yarn and nap as it curls or is carried away.
 if(border>.5 && backing<.5) {
  float along=abs(p.x)>abs(p.y) ? p.y : p.x;
  float seam=sin(along*15.0)/(1.0+pow(fwidth(along*15.0),2.0));
  ink*=1.0+weave*.15+(noise(p*18.0)-.5)*.16;
  ink=mix(ink,winter ? vec3(.75,.90,.97) : vec3(.91,.66,.45),smoothstep(.6,.9,seam)*.28);
  NORMAL_MAP=vec3(.5+filtered.x*.1,.5+filtered.y*.1,1.0);
 }
 vec3 fabric=ink*(.975+(winter ? .025 : .025*weave));
 float print_light=printed_toys && backing<.5 ? mix(.15,.65,roll) : 1.0;
 ALBEDO=fabric*print_light;
 EMISSION=printed_toys && backing<.5 ? fabric*(1.0-print_light) : vec3(0.0);
 SPECULAR=.1;
 ROUGHNESS=.94;
}
