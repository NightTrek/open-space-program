shader_type spatial;
uniform float radius_m;
void vertex() {
	VERTEX.y -= dot(VERTEX.xz,VERTEX.xz)/(2.0*radius_m);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.16;
	ROUGHNESS = 0.41;
	if ((COLOR.g > 0.97 && COLOR.b > 0.97 && COLOR.r < 0.6) || (COLOR.r > 0.99 && COLOR.g < 0.4)) {
		EMISSION = COLOR.rgb * 1.4;
	}
}
