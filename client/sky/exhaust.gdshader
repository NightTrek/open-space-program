shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_add;

// Integrate the luminous gas through an invisible bounding volume. Viewing
// from the side or up the nozzle uses the same axial and radial profile.
// Local distances are in exit radii (x,z) and plume lengths (-y).
uniform vec4 fuel_tint : source_color;
uniform float clock_s;
uniform float heat;
uniform float vacuum;
varying vec3 entry;
varying vec3 eye;

void vertex() {
	VERTEX.y -= 0.5;
	VERTEX.xz *= 1.16 + 1.65 * vacuum;
	entry = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 ray = normalize(entry - eye);
	float span = 1.16 + 1.65 * vacuum;
	vec3 half_box = vec3(span, 0.5, span);
	vec3 offset = entry + vec3(0.0, 0.5, 0.0);
	vec3 path = (half_box - sign(ray) * offset) / max(abs(ray), vec3(1e-6));
	float step_size = max(0.0, min(min(path.x, path.y), path.z)) / 16.0;
	vec3 p = entry + ray * (step_size * 0.5);
	vec2 density = vec2(0.0);
	for (int i = 0; i < 16; ++i) {
		float t = clamp(-p.y, 0.0, 1.0);
		float cell = 0.5 + 0.5 * cos(29.0 * t + 0.09 * sin(clock_s * 8.0));
		float shock = (1.0 - vacuum) * cell * cell;
		float shear = sin(5.1 * p.x + 3.8 * p.z + 27.0 * t - 13.0 * clock_s);
		float width = mix(0.94 - 0.28 * t - 0.18 * shock, 0.95 + 1.7 * t, vacuum);
		width *= 1.0 + 0.05 * t * shear;
		float r2 = dot(p.xz, p.xz) / (width * width);
		float edge = max(0.0, 1.0 - r2);
		float fade = (1.0 - t) * (1.0 - t) / max(0.9, width * width);
		density.x += fade * edge * edge * (0.95 + 0.08 * shear);
		density.y += fade * edge * exp(-6.0 * r2) * (1.0 + 1.7 * shock);
		p += step_size * ray;
	}
	density *= step_size * length(ray * vec3(1.0, 3.4, 1.0));
	ALBEDO = fuel_tint.rgb * density.x + vec3(0.81, 0.85, 0.93) * density.y;
	ALPHA = heat * fuel_tint.a;
}
