shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform float clock_s;
uniform float heat;
uniform float vacuum;
uniform bool shield;

void fragment() {
	float t = UV.y;
	float center = abs(dot(NORMAL, VIEW));
	float swirl = UV.x * 6.283 + sin(t * 3.1 + clock_s) * 0.11;
	float flicker = 0.09 * sin(13.0 * swirl + clock_s * 14.0 - 4.0 * t)
		+ 0.11 * sin(7.0 * swirl - clock_s * 8.0 - t * 9.0);
	float shock = pow(0.5 + 0.5 * cos(t * 28.0 + clock_s * 1.6), 3.0);
	float glow = max(0.0, 1.0 - t + flicker * t * 1.8);
	vec3 flame = mix(vec3(1.0, 0.37, 0.051), vec3(0.39, 0.58, 1.0), vacuum);
	float core = smoothstep(0.21, 0.91, center - 0.72 * t + shock * 0.27 + flicker);
	vec3 fire = mix(flame, vec3(1.0, 0.95, 0.79), core);
	glow *= smoothstep(0.0, 0.57, center) + 0.16;
	if (shield) {
		fire = mix(vec3(1.0, 0.23, 0.035), vec3(1.0, 0.77, 0.31), shock * 0.7);
		float feather = smoothstep(0.0, 0.48, center);
		glow = pow(1.0 - t, 3.25) * (1.0 + 1.8 * flicker) * (1.0 - center * 0.91) * feather;
	}
	ALBEDO = fire;
	ALPHA = clamp(glow * heat, 0.0, 1.0);
}
