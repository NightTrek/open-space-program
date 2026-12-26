shader_type canvas_item;
render_mode unshaded;

// Pinhole looking along aircraft +Y. Angles, the ground ray and the
// target strip share the same position, attitude and body-relative axes.
uniform vec2 half_size;
uniform float focal;
uniform vec3 up;
uniform vec3 right_axis;
uniform vec3 along_axis;
uniform vec2 position_m;
uniform vec2 dimensions;
uniform float radius_m;
uniform float altitude_m;
uniform bool near_site;

float band(float x, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(x));
}

float line_grid(vec2 location, vec2 aa) {
	vec2 residual = abs(fract(location + 0.5) - 0.5);
	vec2 ink = 1.0 - smoothstep(aa * 0.15, aa * 1.1, residual);
	return max(ink.x, ink.y) * (1.0 - smoothstep(0.10, 0.44, max(aa.x, aa.y)));
}

void fragment() {
	vec2 pixel = (UV - vec2(0.5)) * (2.0 * half_size);
	vec3 ray = normalize(vec3(pixel.x, focal, -pixel.y));
	float elevation = dot(up, ray);
	float h = max(0.01, altitude_m);
	float ratio = h / (radius_m + h);
	float curve = ratio * (2.0 - ratio);
	float slant = elevation * elevation - curve;
	float horizon = elevation + sqrt(curve);
	vec3 sky = mix(vec3(0.23,0.64,0.79), vec3(0.045,0.19,0.37), smoothstep(0.0,0.48,horizon));
	vec3 ground = mix(vec3(0.68,0.44,0.27), vec3(0.29,0.16,0.15), smoothstep(0.0,0.46,-horizon));
	float t = h * (2.0 - ratio) / max(0.000001, sqrt(max(slant, 0.0)) - elevation);
	vec2 point = position_m + min(t, 1.0e7) * vec2(dot(ray,right_axis), dot(ray,along_axis));
	vec2 aa = max(fwidth(point), vec2(0.001));
	float mesh = line_grid(point / 100.0, aa / 100.0);
	ground += vec3(0.16,0.14,0.08) * mesh;
	vec2 s = point / dimensions;
	float edge = band(s.x, 0.5, min(0.03, aa.x / dimensions.x)) * band(s.y - 0.5, 0.5, min(0.03, aa.y / dimensions.y));
	float near_end = min(point.y, dimensions.y - point.y);
	float half_width = 0.5 * dimensions.x;
	float x = abs(point.x);
	float detail = 1.0 - smoothstep(6.0, 25.0, max(aa.x, aa.y));
	float threshold = band(near_end - 10.0, 3.0, aa.y);
	float bars = band(mod(x, 4.0) - 2.0, 1.1, aa.x) * band(near_end - 21.0, 7.0, aa.y);
	float white = band(x - half_width * 0.78, 0.55, aa.x);
	white += band(x - half_width * 0.31, 2.8, aa.x) * band(near_end - 76.0, 8.0, aa.y);
	white += band(x, 0.35, aa.x) * band(mod(near_end + 6.0, 24.0) - 12.0, 6.0, aa.y);
	vec3 tarmac = mix(vec3(0.38,0.24,0.21), vec3(0.21,0.15,0.16), smoothstep(0.02,0.36,-horizon));
	tarmac = mix(tarmac, vec3(0.95,0.98,1.0), clamp(white + threshold + bars,0.0,1.0) * detail);
	tarmac = mix(tarmac, vec3(1.0,0.73,0.3), band(x - half_width * 0.94, 0.44, aa.x) * detail);
	float outline = max(band(x - half_width, 0.55, aa.x), band(near_end, 0.45, aa.y));
	tarmac += vec3(0.3,0.88,0.8) * outline;
	if (near_site) {
		ground = mix(ground, tarmac, edge * (1.0 - smoothstep(18000.0, 55000.0, t)));
	}
	vec3 tint = mix(ground, sky, smoothstep(-0.002,0.002,horizon));
	tint += vec3(0.14,0.18,0.16) * exp(-abs(horizon) * 87.0);
	tint *= 1.0 - dot(UV-0.5,UV-0.5) * 0.4;
	COLOR = vec4(tint,1.0);
}
