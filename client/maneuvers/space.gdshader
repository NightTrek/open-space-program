shader_type canvas_item;
render_mode unshaded;
uniform vec2 canvas;
uniform vec2 pole;
uniform float edge_pixels;
uniform float air_pixels;

float hash(vec2 p) {
	vec3 v = fract(p.xyx*vec3(0.103,0.129,0.117));
	v += dot(v,v.zyx+18.73);
	return fract(v.x*v.z+v.y);
}

float stars(vec2 p) {
	vec2 cell = floor(p);
	float value = hash(cell);
	vec2 center = mix(vec2(0.05),vec2(0.95),vec2(hash(cell+171.0),hash(cell+36.3)));
	float r = length(fract(p)-center);
	return smoothstep(0.68,0.98,value)*(1.0-smoothstep(0.0,0.092,r));
}

void fragment() {
	vec2 p = UV*canvas;
	float shade = 1.0-smoothstep(0.18,0.71,length(UV-0.5));
	vec3 c = vec3(0.012,0.029,0.062) + vec3(0.018,0.052,0.074)*shade;
	c += (stars(p/17.0)*0.84+stars(p/11.2)*0.43)*vec3(0.52,0.68,0.91);
	vec2 grid = abs(fract((p-pole)/49.0-0.5)-0.5)*49.0;
	c += vec3(0.027,0.051,0.081)*(1.0-smoothstep(0.0,1.4,min(grid.x,grid.y)));
	c += vec3(0.031,0.068,0.089)*(1.0-smoothstep(0.2,2.4,max(grid.x,grid.y)));
	float d = abs(length(p-pole)-edge_pixels);
	c += vec3(0.043,0.27,0.49)*exp(-d*0.165);
	c += vec3(0.28,0.54,0.65)*exp(-d*0.87);
	if (air_pixels>0.0) {
		c += vec3(0.087,0.178,0.229)*(1.0-smoothstep(0.0,1.46,abs(d-air_pixels)));
	}
	COLOR = vec4(c,1.0);
}
