shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;

uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform float clock_s;
uniform float power;
varying float age;

void vertex() {
	// Stable cohorts drift radially over the deck. Their apparent size follows
	// perspective but each lit vapor puff keeps its own profile facing the camera.
	age = fract(clock_s * 0.62 + COLOR.r);
	vec3 origin = VERTEX * (0.055 + age * 0.73);
	origin.y += 0.06 * age + age * age * 0.15 - 0.040;
	VERTEX = (MODELVIEW_MATRIX * vec4(origin, 1.0)).xyz;
	float width = (0.086 + age * 0.41) * length(MODEL_MATRIX[0].xyz);
	VERTEX.xy += (UV - 0.5) * width * vec2(1.0, 0.77);
}

void fragment() {
	vec2 uv = UV * 0.32 + COLOR.gb + vec2(0.0, -clock_s * 0.015);
	float vapor = texture(weather, uv).r;
	float cloud = smoothstep(0.06, 0.34, 0.50 - length(UV - 0.5) + (vapor - 0.5) * 0.27);
	vec3 cold = mix(vec3(0.42, 0.50, 0.61), vec3(1.0, 0.97, 0.90),
		smoothstep(0.15, 0.95, UV.y - 0.24 + 0.7 * vapor));
	ALBEDO = mix(vec3(1.0, 0.71, 0.31), cold, smoothstep(0.0, 0.41, age));
	ALPHA = cloud * power * (1.0 - smoothstep(0.42, 1.0, age)) * smoothstep(0.0, 0.1, age);
}
