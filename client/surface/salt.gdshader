shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform sampler2D fissures : repeat_enable, filter_linear_mipmap;
varying vec3 world;
varying vec3 normal_world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = NORMAL;
}

void fragment() {
	float range = distance(CAMERA_POSITION_WORLD, world);
	vec2 uv = world.xz + world.y * vec2(0.37, 0.51);
	float dust = texture(field, uv * 0.014).r;
	float sand = texture(field, uv * 0.23).r;
	float grit = texture(field, uv * 2.94).r;
	float vein = texture(fissures, (uv + dust * 0.7) * 0.021).r;
	float crack = smoothstep(0.475, 0.495, vein) * (1.0 - smoothstep(5.0, 30.0, range));
	float ice = smoothstep(0.28, 0.71, dust + sand * 0.23);
	vec3 salt = mix(vec3(0.37, 0.32, 0.31), vec3(0.71, 0.71, 0.706), ice);
	salt *= 0.72 + 0.24 * sand + 0.16 * grit - crack * 0.13;
	float layer = world.y * 1.85 + dust * 6.0 + sand * 0.44;
	float striation = sin(layer * 1.67) * 0.45 + cos(layer * 4.9) * 0.15 + cos(layer * 0.62) * 0.4;
	vec3 shale = mix(vec3(0.18, 0.15, 0.185), vec3(0.54, 0.33, 0.255), 0.48 + striation * 0.23 + sand * 0.2);
	shale *= 0.61 + 0.58 * dust + sand * 0.24;
	float grade = 1.0 - normalize(normal_world).y;
	float bedrock = smoothstep(0.065, 0.34, grade + dust * 0.13 + world.y * 0.0016);
	vec3 surface = mix(salt, shale, bedrock);
	float far_tint = smoothstep(20.0, 490.0, range);
	ALBEDO = surface * (1.0 - 0.38 * far_tint);
	ROUGHNESS = 0.67 + 0.20 * sand;
	EMISSION = vec3(0.065, 0.10, 0.16) * far_tint;
}
