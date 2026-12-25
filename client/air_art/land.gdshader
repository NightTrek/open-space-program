shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec3 sun;
varying vec3 world;
varying vec3 smooth_normal;

void vertex() {
	smooth_normal = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(world),dFdy(world)));
	if (n.y < 0.0) n = -n;
	n = normalize(mix(n,smooth_normal,0.68));
	vec2 p = world.xz;
	float dist = length(CAMERA_POSITION_WORLD-world);
	float grain = texture(weather,p * 0.0092).r;
	float growth = texture(weather,p * 0.00094).r;
	float striae = texture(weather,p * vec2(0.016,0.013) + world.y * vec2(0.009,0.012)).r;
	vec3 rock = mix(vec3(0.134,0.173,0.186),vec3(0.645,0.547,0.418),striae);
	vec3 moss = mix(vec3(0.018,0.138,0.151),vec3(0.612,0.709,0.27),growth * growth + grain * 0.27);
	float slope = smoothstep(0.68,0.915,n.y + 0.36 * (growth - 0.5) + 0.17 * (striae - 0.5));
	vec3 land = mix(rock,moss,slope);
	float beach = 1.0 - smoothstep(1.7,7.8,world.y + grain*6.8 - 3.4);
	land = mix(land,vec3(0.98,0.864,0.621),beach);
	land *= (0.55 + 0.83*max(0.0,dot(n,sun))) * (0.66 + 0.68*grain);
	land = mix(land,vec3(0.86,0.969,0.932),1.0-smoothstep(0.0,1.44,world.y));
	vec3 haze = mix(vec3(0.554,0.816,0.928),vec3(0.811,0.917,0.967),smoothstep(3100.0,11800.0,dist));
	ALBEDO = mix(land,haze,1.0-exp(-dist*0.00023));
}
