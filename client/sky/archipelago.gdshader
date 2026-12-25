shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform float radius_m;
uniform vec3 sun;
varying vec3 place;
varying vec3 pos;
varying vec3 smooth_normal;
void vertex() {
	place = VERTEX;
	VERTEX.y -= dot(VERTEX.xz,VERTEX.xz)/(2.0*radius_m);
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	smooth_normal = mat3(MODEL_MATRIX)*NORMAL;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(pos),dFdy(pos)));
	if (n.y < 0.0) n = -n;
	n = normalize(mix(n,smooth_normal,0.82));
	float dist = length(CAMERA_POSITION_WORLD-pos);
	float grain = texture(weather,place.xz * 0.0092).r;
	float growth = texture(weather,place.xz * 0.00094).r;
	float strata = texture(weather,place.xz * vec2(0.008,0.009)+place.y*vec2(0.002,0.013)).r;
	vec3 rock = mix(vec3(0.105,0.136,0.147),vec3(0.677,0.511,0.402),strata);
	vec3 moss = mix(vec3(0.016,0.124,0.118),vec3(0.591,0.765,0.189),growth*growth + grain*0.23);
	vec3 ridge = mix(rock,moss,smoothstep(0.69,0.92,n.y + 0.39*(growth-0.5) + 0.20*(strata-0.5)));
	float beach = 1.0 - smoothstep(1.7,7.8,place.y + grain*6.8 - 3.4);
	ridge = mix(ridge,vec3(0.98,0.864,0.621),beach);
	ridge *= (0.53 + 0.84*max(0.0,dot(n,sun))) * (0.63 + 0.74*grain);
	ridge = mix(ridge,vec3(0.86,0.969,0.932),1.0-smoothstep(0.0,1.44,place.y));
	vec3 haze = mix(vec3(0.54,0.79,0.921),vec3(0.674,0.873,0.969),smoothstep(3100.0,11000.0,dist));
	ALBEDO = mix(ridge,haze,1.0-exp(-dist*0.00033))*mix(0.085,1.0,smoothstep(-0.15,0.34,sun.y));
}
