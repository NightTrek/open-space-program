shader_type canvas_item;
render_mode unshaded;

// A ray through the front hemisphere points right (+X), ahead (+Y),
// and up (+Z) in the vehicle frame. The sign of its radial component
// selects sky or ground, including inverted and vertical attitudes.
uniform vec3 local_up = vec3(0., 0., 1.);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float depth = sqrt(max(1.0 - dot(p, p), 0.0));
	vec3 ray = vec3(p.x, depth, -p.y);
	float h = clamp(dot(ray, local_up), -1.0, 1.0);
	vec3 sky = mix(vec3(.18, .66, .87), vec3(.045, .29, .61), h * h);
	vec3 earth = mix(vec3(.84, .49, .24), vec3(.48, .19, .12), h * h);
	float edge = max(fwidth(h), .001);
	vec3 paint = mix(earth, sky, smoothstep(-.5 * edge, .5 * edge, h));
	// Faint parallels every 30 degrees underneath the marked pitch scale.
	float band = asin(h) * 6.0 / PI;
	float distance_to_line = abs(fract(band + .5) - .5);
	float feather = max(fwidth(band), .001);
	float latitude = 1.0 - smoothstep(.0, feather, distance_to_line);
	paint = mix(paint, vec3(.92, .97, 1.), latitude * .28);
	float horizon = 1.0 - smoothstep(.4 * edge, 1.5 * edge, abs(h));
	paint = mix(paint, vec3(1., .98, .89), horizon);
	float glass = max(0.0, dot(ray, vec3(-.43, .58, .69)));
	paint = paint * (.72 + .28 * depth) + .11 * pow(glass, 9.0);
	COLOR = vec4(paint, 1.0 - smoothstep(.98, 1.0, r));
}
