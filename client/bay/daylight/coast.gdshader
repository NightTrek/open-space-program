shader_type sky;

// A procedural marine horizon. Nearby structures and service lanes belong
// to the 3D apron, so they move with parallax against the distant coast.
float grain(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1231, 0.1317, 0.1943));
	v += dot(v, v.yzx + 19.17);
	return fract((v.x + v.y) * v.z);
}

float noise2(vec2 p) {
	vec2 a = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(a), grain(a + vec2(1.0, 0.0)), f.x),
		mix(grain(a + vec2(0.0, 1.0)), grain(a + 1.0), f.x), f.y);
}

float relief(vec2 p) {
	return 0.56 * noise2(p) + 0.26 * noise2(p * 2.17)
		+ 0.12 * noise2(p * 4.31) + 0.06 * noise2(p * 9.58);
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y + 0.04;
	vec3 haze = vec3(0.78, 0.883, 0.937);
	vec3 col = mix(haze, vec3(0.18, 0.482, 0.73), smoothstep(0.0, 0.34, h));
	if (h > 0.0) {
		vec2 bearing = normalize(d.xz + 0.0001);
		vec2 cell = 2.14 * d.xz / (h + 0.073);
		float cover = relief(cell);
		float cloud = smoothstep(0.459, 0.609, cover) * smoothstep(0.015, 0.115, h);
		col = mix(col, mix(vec3(0.79, 0.862, 0.898), vec3(1.0, 0.995, 0.96),
			smoothstep(0.43, 0.72, cover + h * 0.39)), cloud);
		// Two weathered profiles separated by sea haze.
		float ridge = 0.003 + 0.156 * pow(relief(bearing * 7.5), 2.4);
		float headland = 0.085 * relief(bearing * 12.0 + 2.15) - 0.027;
		float strata = relief(bearing * 76.0 + vec2(h * 68.0, h * 34.0));
		vec3 far = vec3(0.448, 0.611, 0.693) + 0.117 * strata;
		vec3 near = vec3(0.168, 0.347, 0.393) + 0.135 * strata;
		col = mix(col, far, smoothstep(-0.001, 0.001, ridge - h));
		col = mix(col, near, smoothstep(-0.001, 0.001, headland - h));
	} else {
		float ripples = noise2(d.xz * vec2(7.0, 17.0) / (0.017 - h));
		col = mix(vec3(0.369, 0.694, 0.755), vec3(0.093, 0.382, 0.473), smoothstep(0.0, 0.14, -h));
		col += (ripples - 0.5) * 0.086 + smoothstep(0.81, 1.0, ripples) * 0.18;
	}
	COLOR = col;
}
