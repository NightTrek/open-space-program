shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float metalness : hint_range(0.0, 1.0);
uniform float roughness : hint_range(0.0, 1.0);

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = metalness;
	ROUGHNESS = roughness;
	SPECULAR = 0.5;
}
