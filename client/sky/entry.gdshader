shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform float heat;
uniform float clock_s;

// Emissive streamlines run from the stagnation point into the wake. Fade
// both ends smoothly and feather grazing fragments at the shock boundary.
void fragment() {
	float t = clamp(UV.y,0.0,1.0);
	float theta = UV.x * 6.283185;
	float face = abs(dot(NORMAL,VIEW));
	float stream = sin(17.0*theta + 29.0*t - 12.0*clock_s);
	stream += 0.62*sin(41.0*theta - 32.0*t + 9.0*clock_s);
	float streak = 0.64 + 0.18*stream + 0.21*sin(10.0*theta + clock_s - 7.0*t);
	float core = smoothstep(0.39,0.83,1.0-t + stream*0.17);
	float wrap = smoothstep(0.012,0.4,face) * (1.11 - 0.73*face);
	float pulse = 0.76 + 0.17*cos(t*51.0-clock_s*8.0) + 0.16*streak;
	float glow = wrap*pulse*smoothstep(0.0,0.13,t)*(1.0-smoothstep(0.12,0.96,t));
	float wake = wrap*pow(clamp(streak,0.0,1.0),2.0)*pow(sin(t*3.141592),0.72);
	ALBEDO = mix(vec3(0.48,0.05,0.07),vec3(1.0,0.42,0.105),core);
	ALPHA = clamp(heat*(0.59*glow + 0.49*wake),0.0,1.0);
}
