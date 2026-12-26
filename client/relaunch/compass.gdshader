shader_type canvas_item;
render_mode unshaded;

// Orthographic view directly above the craft's ground point. Texture
// orientation follows the body, while the orbital plane stays inertial.
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform int world;
uniform vec3 up_axis;
uniform vec3 north_axis;
uniform vec3 east_axis;
uniform vec3 sun_vec;
uniform vec2 canvas;
uniform float planet_radius;

#include "res://client/worlds/terrain.gdshaderinc"

void fragment() {
	vec2 plane = (UV - vec2(0.5)) * canvas / planet_radius;
	float r = length(plane);
	vec3 sky = vec3(0.018, 0.045, 0.076);
	vec3 rgb = sky;
	if (r < 1.0 && world >= 0) {
		float depth = sqrt(max(1.0 - dot(plane, plane), 0.0));
		vec3 n = normalize(up_axis * depth + east_axis * plane.x - north_axis * plane.y);
		vec3 albedo = world_colour(world, n, sun_vec, 1.0 - depth);
		rgb = mix(sky, pow(albedo, vec3(0.83)), 0.85);
	}
	float limb = 1.0 - smoothstep(0.0, 0.045, abs(1.0-r));
	COLOR = vec4(rgb + vec3(0.075, 0.12, 0.17) * limb, 1.0);
}
