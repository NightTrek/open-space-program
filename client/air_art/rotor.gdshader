shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float blur;
uniform float phase;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float blade = 0.5 + 0.5 * cos(4.0 * atan(p.y, p.x) + 1.2 * r + phase);
	ALBEDO = mix(vec3(0.09,0.12,0.16),vec3(1.0,0.8,0.4),smoothstep(0.9,0.93,r));
	ALPHA = blur * smoothstep(0.13,0.2,r) * (1.0 - smoothstep(0.97,1.0,r)) * (0.12 + 0.24 * blade * blade);
}
