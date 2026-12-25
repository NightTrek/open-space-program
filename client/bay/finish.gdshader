shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Shared brushed alloy and enamel. Camera-space strips simulate the high
// clerestory reflected in the enamel without a real-time reflection probe.
uniform float picked = 0.0;
uniform float metal = 0.29;
uniform bool facility = false;
varying vec3 local_p;
varying vec3 place;

void vertex() {
	local_p = VERTEX;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 point) {
	vec3 seed = fract(point*vec3(0.103,0.109,0.113));
	seed += dot(seed,seed.zxy + 31.7);
	return fract((seed.x+seed.y)*seed.z);
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float dust = hash(floor(local_p * vec3(24.0,186.0,31.0)));
	float enamel = smoothstep(0.4,0.8,dot(paint,vec3(0.3,0.44,0.26)));
	float fresnel = pow(1.0-max(0.0,dot(NORMAL,VIEW)),3.6);
	vec3 r = reflect(-VIEW,NORMAL);
	float band = (smoothstep(0.78,0.81,r.x)-smoothstep(0.85,0.97,r.x))
		+ 0.47 * (smoothstep(-0.91,-0.87,r.x)-smoothstep(-0.85,-0.76,r.x));
	// Shadow beneath the projecting catwalks and soft shafts from the roof.
	float shade = 1.0;
	if (facility) {
		float low = smoothstep(-1.0,4.0,local_p.y);
		float repeat_y = fract((local_p.y-2.67)/5.76);
		float walk = smoothstep(0.65,0.96,repeat_y) * smoothstep(6.0,7.0,abs(local_p.x));
		float shaft = smoothstep(0.2,0.4,sin(local_p.x*0.491+local_p.y*0.284));
		shade = (0.328+0.148*low+0.14*shaft) * (1.0-0.44*walk);
	}
	ALBEDO = paint * (0.945 + dust*0.055) * shade;
	METALLIC = mix(metal,0.06,enamel);
	ROUGHNESS = mix(0.46,0.31,enamel) + 0.07*dust;
	vec3 reflection = vec3(0.4,0.663,0.987)*(band*0.19+fresnel*0.123);
	EMISSION = reflection*(facility ? 0.19 : 1.0);
	if ((paint.g > 0.99 && paint.b > 0.99 && paint.r < 0.71) ||
			(paint.r > 0.99 && paint.g < 0.81 && paint.b < 0.44)) {
		EMISSION += paint * (facility ? 0.79 : 1.12);
		if (facility && local_p.y > 15.8 && local_p.y < 21.8) {
			EMISSION *= mix(vec3(0.61,0.824,0.938),vec3(0.163,0.411,0.581),
				smoothstep(15.8,21.8,local_p.y));
		}
	}
	EMISSION += vec3(0.119,0.82,0.722)*picked*(0.046+0.74*fresnel);
}
