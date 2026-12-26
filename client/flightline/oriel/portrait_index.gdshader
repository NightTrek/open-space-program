shader_type spatial;
render_mode unshaded;

// The tiny carriage lives on its own transparent layer. Light the facets
// in camera space without baking the bearing into a texture or recompiling
// the full lens and shadow material when the first reading arrives.
void fragment() {
	vec3 key = normalize(vec3(-0.68, 0.86, 0.57));
	vec3 fill = normalize(vec3(0.65, -0.19, 0.64));
	float light = 0.42 + 0.63 * max(dot(NORMAL, key), 0.0) + 0.22 * max(dot(NORMAL, fill), 0.0);
	float glint = pow(max(dot(NORMAL, normalize(key + VIEW)), 0.0), 26.0);
	vec3 plate = COLOR.rgb * light + vec3(0.60, 0.48, 0.26) * glint;
	ALBEDO = int(UV.x + 0.5) == 3 ? COLOR.rgb : plate;
}
