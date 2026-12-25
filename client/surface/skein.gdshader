shader_type canvas_item;
render_mode unshaded;

// The sky uses the inspection camera's ray basis. No scrolling screen-space stars.
uniform vec3 forward;
uniform vec3 up;
uniform vec3 right;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;

float cloud(vec2 p) {
	return texture(field, p).r;
}

float stars(vec2 p) {
	vec2 cell = floor(p);
	vec3 x = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	x += dot(x, x.yzx + 33.33);
	vec3 r = fract((x.xxy + x.yzz) * x.zyx);
	float d = length(fract(p) - 0.15 - r.xy * 0.7);
	return (1.0 - smoothstep(0.01, 0.096, d)) * smoothstep(0.66, 0.99, r.z);
}

vec3 vela(vec3 p) {
	vec2 uv = vec2(p.x, p.y + sin(p.x * 2.6) * 0.12);
	float coast = cloud(uv * 0.61 + 0.33) * 0.78 + cloud(uv * 1.73) * 0.22;
	vec3 sea = mix(vec3(0.014, 0.102, 0.25), vec3(0.016, 0.48, 0.60), smoothstep(0.3, 0.57, coast));
	vec3 land = mix(vec3(0.63, 0.55, 0.35), vec3(0.18, 0.32, 0.18), smoothstep(0.55, 0.69, coast));
	vec3 col = mix(sea, land, smoothstep(0.553, 0.57, coast));
	// Spiral banks around a weather system over the ocean.
	vec2 center = uv - vec2(-0.31, 0.07);
	float radius = length(center);
	float a = 4.0 * exp(-radius * 4.5);
	vec2 cyclone = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * center;
	vec2 bands = cyclone * vec2(0.62, 1.35);
	float weather = cloud(bands) * 0.64 + cloud(bands * 2.5) * 0.24 + cloud(bands * 7.0) * 0.12;
	float front = smoothstep(0.49, 0.65, weather + 0.08 * exp(-radius * 3.0));
	col *= 1.0 - 0.42 * smoothstep(0.48, 0.56, cloud(bands + 0.013));
	col = mix(col, vec3(0.90, 0.96, 1.0), front);
	float light = dot(p, normalize(vec3(-0.91, 0.44, 0.07)));
	float day = smoothstep(-0.12, 0.49, light);
	vec3 night = vec3(0.012, 0.036, 0.080);
	col = mix(night, col * (0.32 + 0.78 * max(light, 0.0)), day);
	float limb = pow(1.0 - p.z, 3.1);
	return col + vec3(0.22, 0.68, 0.99) * (limb * 1.48 + 0.08) * (0.22 + 0.78 * day);
}

void fragment() {
	vec2 xy = (UV - vec2(0.5)) * vec2(2.0, -2.0);
	vec3 ray = normalize(forward + xy.x * right + xy.y * up);
	vec2 atlas = vec2(atan(ray.x, -ray.z), asin(clamp(ray.y, -1.0, 1.0)));
	float milky = exp(-abs(ray.y + ray.x * 0.41 - 0.20) * 7.0);
	float veil = cloud(atlas * 0.6) * 0.58 + cloud(atlas * 1.5) * 0.42;
	vec3 space = vec3(0.009, 0.020, 0.062) + vec3(0.035, 0.05, 0.105) * (1.0 - abs(ray.y));
	space += milky * smoothstep(0.24, 0.68, veil) * vec3(0.105, 0.135, 0.23);
	space += vec3(0.85, 0.92, 1.0) * stars(atlas * 74.0);
	space += vec3(0.49, 0.59, 0.84) * stars(atlas * 130.0 + 1.0);
	vec3 center = normalize(vec3(-0.37, 0.194, -1.0));
	vec3 axis = normalize(cross(center, vec3(0.0, 1.0, 0.0)));
	vec2 disk = vec2(dot(ray, axis), dot(ray, cross(axis, center))) / 0.120;
	float r = length(disk);
	if (dot(ray, center) > 0.0) {
		space += vec3(0.054, 0.27, 0.54) * exp(-abs(r - 1.0) * 13.0) * (1.0 - disk.x * 0.49);
		if (r < 1.0) {
			vec3 sphere = vec3(disk, sqrt(1.0 - r*r));
			space = mix(space, vela(sphere), 1.0 - smoothstep(0.987, 1.0, r));
		}
	}
	float star = distance(ray, normalize(vec3(-0.86, 0.42, 0.28)));
	space += vec3(1.0, 0.73, 0.54) * (0.18 * exp(-star * 2.8) + 0.56 * exp(-star * 17.0));
	space += vec3(1.0) * (1.0 - smoothstep(0.014, 0.016, star));
	COLOR = vec4(space, 1.0);
}
