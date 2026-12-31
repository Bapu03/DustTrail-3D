shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D normals : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D rough : hint_default_white, repeat_enable, filter_linear_mipmap;
varying vec3 wp;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
 vec2 uv=wp.xz*0.22;
 float g=texture(grain,uv).r;
 float broad=texture(grain,wp.xz*0.012).r;
 float road=1.0-smoothstep(5.0,8.0,abs(wp.x-5.0*sin(-wp.z*0.027)));
 vec3 soil=mix(vec3(0.20,0.12,0.075),vec3(0.43,0.29,0.17),broad);
 vec3 dirt=mix(vec3(0.32,0.20,0.12),vec3(0.55,0.39,0.24),g);
 ALBEDO=mix(soil,dirt,road)*(0.78+0.32*g);
 ROUGHNESS=mix(0.72,1.0,texture(rough,uv).r);
 NORMAL_MAP=texture(normals,uv).rgb;
 NORMAL_MAP_DEPTH=0.55;
 AO=0.75+0.25*g;
}
