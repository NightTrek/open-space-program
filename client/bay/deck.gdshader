shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float offset_z = 0.0;
varying vec2 tile;

void vertex() {
	tile = VERTEX.xz + vec2(0.0, offset_z);
}

float grain(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1231, 0.1317, 0.1943));
	v += dot(v, v.yzx + 19.17);
	return fract((v.x + v.y) * v.z);
}

float stripe(float offset, float radius, float aa) {
	return 1.0 - smoothstep(radius - aa, radius + aa, abs(offset));
}

void fragment() {
	float aa = max(0.001, length(fwidth(tile)) * 0.32);
	float x = abs(tile.x);
	float z = tile.y;
	float r = length(tile);
	float grit = grain(floor(tile * 43.0));
	float dust = grain(floor(tile * 7.0));
	float slab = grain(floor(tile / 3.0));
	vec2 seam = 1.5 - abs(mod(tile, 3.0) - 1.5);
	float joint = stripe(min(seam.x, seam.y), 0.012, aa) * min(1.0, 0.027 / aa);
	vec3 surface = vec3(0.51, 0.498, 0.479) * (0.91 + 0.054 * slab + 0.064 * dust);
	vec3 white = vec3(0.88, 0.877, 0.823);
	vec3 gold = vec3(0.811, 0.529, 0.057);
	vec3 tar = vec3(0.147, 0.169, 0.178);

	// Safety lanes continue along the two sides of the transporter.
	surface = mix(surface, gold, stripe(x - 5.82, 0.42, aa));
	surface = mix(surface, white, stripe(x - 6.48, 0.043, aa));
	float dash = stripe(mod(z + 1.0, 2.0) - 1.0, 0.66, aa);
	surface = mix(surface, white, stripe(x - 4.96, 0.05, aa) * dash);
	float edge = stripe(x - 10.1, 3.4, aa);
	surface = mix(surface, white, edge * stripe(mod(z + 2.5, 5.0) - 2.5, 0.039, aa));

	// Flush runners and traction plates on the exposed apron.
	float track = 1.0 - smoothstep(-17.1, -16.98, z);
	float rail = stripe(x - 2.33, 0.29, aa);
	surface = mix(surface, tar, track * rail);
	surface = mix(surface, white, track * stripe(x - 2.33, 0.114, aa));
	surface = mix(surface, white, track * stripe(tile.x, 0.083, aa) * dash);
	surface = mix(surface, white, stripe(z + 16.79, 0.072, aa));

	// Turntable exclusion ring, plus a white service circle.
	float bands = smoothstep(0.43, 0.57, fract(atan(tile.y, tile.x) * 22.918 + r * 0.82));
	surface = mix(surface, mix(tar, gold, bands), stripe(r - 3.78, 0.21, aa));
	surface = mix(surface, white, stripe(r - 4.11, 0.036, aa));
	surface *= 1.0 - 0.36 * joint;

	// Static shade from the tall side walls, separate from the craft's
	// live shadow. Coordinates follow the hall scale as a single piece.
	float lane = 1.0 - smoothstep(8.85, 10.15, abs(tile.x + 0.22 * (z + 17.0)));
	float sun = max(track, lane * (1.0 - smoothstep(0.4, 5.1, z)));
	float occlusion = mix(0.34, 1.0, smoothstep(1.3, 4.12, r));
	ALBEDO = surface * (0.94 + grit * 0.087) * mix(0.68, 0.91, sun) * occlusion;
	METALLIC = 0.05 + track * rail * 0.46;
	ROUGHNESS = 0.72 + dust * 0.113;
}
