shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 local_p;
varying float height;
uniform bool splash;
uniform float waterline;

void vertex() {
	local_p = VERTEX;
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (splash && height < waterline - 0.025) {
		discard;
	}
	vec3 paint = COLOR.rgb;
	// Thin fabrication grain breaks up large panels without UV seams.
	float wear = fract(sin(dot(floor(local_p * 18.0), vec3(7.21, 12.89, 15.14))) * 4321.0);
	float lightness = dot(paint, vec3(0.25, 0.5, 0.25));
	ALBEDO = paint * (0.95 + 0.05 * wear);
	METALLIC = mix(0.45, 0.04, smoothstep(0.4, 0.85, lightness));
	ROUGHNESS = 0.34 + 0.12 * wear;
	if ((paint.g > 0.99 && paint.b > 0.99 && paint.r < 0.6) ||
			(paint.r > 0.99 && paint.g < 0.4)) {
		EMISSION = paint * 1.4;
	}
}
