shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform float pulse;
void fragment() {
	float t = UV.y;
	float strand = 0.87 + 0.13*sin(120.0*UV.x+2.7*t+pulse);
	ALBEDO = mix(vec3(0.152,0.301,0.91),vec3(0.41,0.984,1.0),t);
	ALPHA = t*t*strand*(0.6+0.07*pulse);
}
