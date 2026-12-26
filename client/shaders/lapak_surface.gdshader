shader_type spatial;
uniform vec4 tone : source_color;
uniform bool concrete=false;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
 float grit=fract(sin(dot(floor(p*280.),vec3(17.13,55.31,39.9)))*4419.);
 float speck=(grit-.5)*(1.-smoothstep(.002,.02,length(fwidth(p))));
 float shade=0.;
 if(concrete){
  vec2 foot=vec2(abs(p.x)-.20,min(abs(p.z-.13),abs(p.z+.24)));
  shade=.32*exp(-dot(foot,foot)*100.)+.35*exp(-pow(length(p.xz-vec2(-.56,.25))/.17,2.))+.13*exp(-dot(p.xz,p.xz)*8.);
 }
 ALBEDO=tone.rgb*(1.-shade+speck*.11);ROUGHNESS=(concrete?.9:.43)+.08*speck;
}
