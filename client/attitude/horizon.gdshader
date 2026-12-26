shader_type canvas_item;
render_mode unshaded;

// Exact front intersection for an orthographic unit sphere. Vectors are
// expressed in the aircraft frame so all overlaid cues use the same map.
uniform vec3 up;
uniform vec3 north;
uniform vec3 east;

float line(float phase, float weight) {
	float delta = max(fwidth(phase), 0.0001);
	float d = abs(fract(phase + 0.5) - 0.5);
	return (1.0 - smoothstep(0.0, delta * weight, d)) * (1.0 - smoothstep(0.15, 0.4, delta));
}

void fragment() {
	vec2 xy = UV * 2.0 - 1.0;
	float depth = sqrt(max(1.0 - dot(xy, xy), 0.0));
	vec3 direction = vec3(xy.x, depth, -xy.y);
	float z = clamp(dot(direction, up), -1.0, 1.0);
	float latitude = asin(z);
	float bearing = atan(dot(direction, east), dot(direction, north));
	float warm = smoothstep(-0.006, 0.006, z);
	vec3 sky = mix(vec3(0.17, 0.54, 0.69), vec3(0.04, 0.18, 0.38), pow(abs(z), 0.76));
	vec3 ground = mix(vec3(0.67, 0.38, 0.19), vec3(0.27, 0.13, 0.16), pow(abs(z), 0.78));
	vec3 base = mix(ground, sky, warm);
	float minor = max(line(bearing * (12.0 / PI), 0.92), line(latitude * (12.0 / PI), 0.92));
	float major = max(line(bearing * (6.0 / PI), 1.2), line(latitude * (6.0 / PI), 1.2));
	float compass = line(bearing * (2.0 / PI), 1.3);
	base = mix(base, vec3(0.78, 0.94, 1.0), minor * 0.19 + major * 0.30 + compass * 0.16);
	base *= 0.48 + 0.47 * sqrt(depth) + 0.12 * dot(direction, normalize(vec3(-0.4, 0.0, 1.0)));
	float horizon = 1.0 - smoothstep(0.4, 1.5, abs(z) / max(fwidth(z), 0.001));
	base = mix(base, vec3(1.0, 0.93, 0.79), horizon * 0.95);
	float reflection = max(dot(direction, normalize(vec3(-0.33, 1.0, 0.63))), 0.0);
	base += vec3(0.09, 0.12, 0.15) * pow(reflection, 10.0);
	base += vec3(0.14, 0.21, 0.29) * pow(1.0 - depth, 4.0);
	COLOR = vec4(base, 1.0 - smoothstep(0.991, 1.0, length(xy)));
}
