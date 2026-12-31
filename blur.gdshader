shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 0.0;
void fragment() {
 vec2 uv=SCREEN_UV;
 vec2 dir=(uv-vec2(0.5,0.45))*strength;
 vec4 c=vec4(0.0);
 for(int i=0;i<5;i++){c+=texture(screen_tex,uv-dir*float(i)/4.0);}
 COLOR=c/5.0;
}
