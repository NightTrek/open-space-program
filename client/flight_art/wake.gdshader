shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform float clock_s;

void vertex() {
	VERTEX.y = 0.045 * sin(VERTEX.x * 5.0 + clock_s * 2.4) *
		cos(VERTEX.z * 8.0 + clock_s * 1.25);
}

void fragment() {
	vec2 p = (UV - 0.5) * 7.0;
	float chop = texture(weather, p * 0.51 + vec2(0.2, clock_s * 0.013)).r;
	float r = length(p) + 0.42 * (chop - 0.5);
	float wave = sin(17.0 * r - clock_s * 3.5) * (0.6 + 0.4 * chop);
	float foam = smoothstep(0.55, 1.0, wave + chop * 0.48);
	vec3 water = mix(vec3(0.02, 0.12, 0.17), vec3(0.05, 0.38, 0.45), chop);
	ALBEDO = mix(water, vec3(0.83, 0.96, 0.94), foam);
	ALPHA = 1.0 - smoothstep(1.18, 3.15, r);
}
