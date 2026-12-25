shader_type canvas_item;
render_mode unshaded;

// Inverse azimuthal equidistant projection, matched to plane.gd. Terrain
// is registered in the same body-fixed axes as the external flight view.
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform int world;
uniform vec3 up_axis;
uniform vec3 right_axis;
uniform vec3 forward_axis;
uniform vec3 sun_vec;
uniform vec2 canvas;
uniform float angle_per_pixel;

#include "res://client/worlds/terrain.gdshaderinc"

void fragment() {
	vec2 d = (UV - vec2(0.5)) * canvas;
	float radius = length(d);
	float angle = radius * angle_per_pixel;
	vec3 ink = vec3(0.020, 0.044, 0.072);
	vec3 rgb = ink;
	if (angle < PI && world >= 0) {
		vec3 tangent = (d.x * right_axis - d.y * forward_axis) / max(radius, 0.00001);
		vec3 n = normalize(up_axis * cos(angle) + tangent * sin(angle));
		vec3 reflected = world_colour(world, n, sun_vec, 0.0);
		// Boost the darker parts of the survey while keeping the night
		// side distinct. The outer falloff keeps bright lines legible.
		float shade = 0.95 - 0.29 * smoothstep(0.21, 0.71, length(UV - vec2(0.5)));
		rgb = mix(ink, pow(reflected, vec3(0.82)), shade * 0.75);
	}
	COLOR = vec4(rgb, 1.0);
}
