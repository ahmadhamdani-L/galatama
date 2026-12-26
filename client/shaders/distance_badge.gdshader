shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled;
void vertex(){
 MODELVIEW_MATRIX=mat4(vec4(1,0,0,0),vec4(0,1,0,0),vec4(0,0,1,0),MODELVIEW_MATRIX[3]);
 VERTEX.xy*=-MODELVIEW_MATRIX[3].z;
}
void fragment(){
 vec2 q=abs((UV-.5)*vec2(3.3,1.)) - vec2(1.16,0.);
 float d=length(max(q,vec2(0.)))-.48;
 ALBEDO=mix(vec3(.012,.034,.065),vec3(.11,.39,.57),smoothstep(-.08,-.03,d));
 ALPHA=.88*(1.-smoothstep(-.02,.02,d));
}
