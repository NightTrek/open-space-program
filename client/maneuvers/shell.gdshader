shader_type spatial;
render_mode unshaded;

uniform sampler2D crust : repeat_enable, filter_linear_mipmap;
uniform mat3 to_fixed;
uniform vec3 sun;

varying vec3 world_dir;

void vertex() {
	world_dir = VERTEX;
}

float feed(vec3 p, vec3 w) {
	return dot(w,vec3(texture(crust,p.yz).r,texture(crust,p.xz).r,texture(crust,p.xy).r));
}

float line(float u) {
	float step_px = max(0.00001,fwidth(u));
	float dist = abs(fract(u-0.5)-0.5)/step_px;
	return (1.0-smoothstep(0.05,0.92,dist))*(1.0-smoothstep(0.029,0.13,step_px));
}

void fragment() {
	vec3 unit = normalize(world_dir);
	vec3 n = to_fixed*unit;
	vec3 w = pow(abs(n),vec3(6.0));
	w /= w.x+w.y+w.z;
	vec3 warp = n + vec3(0.06,0.12,0.16)*feed(n*0.94,w);
	float volcanic = feed(warp*0.34+vec3(0.591,0.186,0.637),w);
	float ridge = feed(n*1.248+volcanic*0.11,w);
	float detail = feed(n*4.041,w);
	float relief = 0.735*volcanic+0.185*ridge+0.080*detail;
	relief -= (1.0-smoothstep(0.01,0.051,length(n-vec3(0.0,1.0,0.0))))*0.5;
	float coast = smoothstep(0.549,0.562,relief);
	float shelf = smoothstep(0.45,0.565,relief);
	float shine = 1.0-smoothstep(0.001,0.012,abs(relief-0.555));
	vec3 sea = mix(vec3(0.022,0.114,0.239),vec3(0.047,0.382,0.486),shelf);
	vec3 surface = mix(vec3(0.111,0.357,0.312),vec3(0.54,0.68,0.48),smoothstep(0.55,0.723,relief));
	vec3 albedo = mix(sea,surface,coast)+vec3(0.071,0.137,0.151)*shine;
	float latitude = asin(clamp(-n.x,-1.0,1.0));
	float longitude = atan(-n.z,n.y);
	float stream = sin(latitude*8.0+ridge*0.57)*0.12;
	vec3 field = vec3(n.x,n.y*cos(stream)-n.z*sin(stream),n.y*sin(stream)+n.z*cos(stream));
	float layer = feed(field*0.937,w)*0.74+feed(field*3.133,w)*0.26;
	albedo = mix(albedo,vec3(0.657,0.802,0.902),smoothstep(0.522,0.744,layer)*0.77);
	float light = dot(unit,sun);
	float lit = smoothstep(-0.15,0.27,light);
	vec3 color = mix(vec3(0.012,0.034,0.082)+albedo*0.14,albedo,lit);
	float step_ll = 0.5235987756;
	float grid = max(line(latitude/step_ll),line(longitude/step_ll));
	color += vec3(0.057,0.162,0.228)*grid;
	color += vec3(0.10,0.194,0.272)*line(latitude*0.15915);
	color += vec3(0.204,0.135,0.078)*(1.0-smoothstep(0.0,0.079,abs(light)));
	float rim = 1.0-clamp(NORMAL.z,0.0,1.0);
	color += vec3(0.065,0.256,0.388)*rim*rim;
	color += vec3(0.172,0.375,0.46)*pow(rim,11.0);
	ALBEDO = color;
}
