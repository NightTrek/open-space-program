shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
varying vec3 local_p;

void vertex() {
	local_p = VERTEX;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float grain = fract(sin(dot(floor(local_p * 42.0), vec3(7.21, 12.89, 15.14))) * 4321.0);
	ALBEDO = paint * (0.965 + grain * 0.035);
	ROUGHNESS = 0.38 + grain * 0.09;
	METALLIC = 0.09;
	if (paint.r < 0.1 && paint.b > 0.43 && paint.g < 0.34) {
		vec3 reflected = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL), 0.0)).xyz;
		float fresnel = 1.0 - abs(dot(VIEW, NORMAL));
		EMISSION = vec3(0.23,0.56,0.81) * (smoothstep(-0.2,0.2,reflected.y) * 0.35 + fresnel * fresnel * 0.32);
		ROUGHNESS = 0.12;
		METALLIC = 0.5;
	}
	if ((paint.g > 0.99 && paint.b > 0.99 && paint.r < 0.6) ||
			(paint.r > 0.99 && paint.g < 0.4)) {
		EMISSION = paint * 1.3;
	}
}
