shader_type canvas_item;
render_mode unshaded;
uniform vec2 canvas;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 centre;
uniform vec4 glow;
uniform vec3 tint;
uniform vec2 turn;

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(0.113,0.131,0.123));
	v += dot(v,v.zxy + 17.873);
	return fract((v.x+v.z)*v.y);
}

float stars(vec2 p) {
	vec2 cell = floor(p);
	float rank = hash(cell);
	vec2 offset = vec2(hash(cell + 53.0),hash(cell+106.0));
	float d = length(fract(p)-mix(vec2(0.12),vec2(0.88),offset));
	return (1.0-smoothstep(0.0,0.105,d))*smoothstep(0.71,0.96,rank);
}

void fragment() {
	vec2 p = UV*canvas;
	vec2 q = p + turn;
	float stars1 = stars(q/16.0);
	float stars2 = stars(q/8.0);
	vec2 st = q/980.0;
	float bank = texture(grain,st).r;
	float folds = texture(grain,st*3.1 + bank*0.1).r;
	float gas = bank*texture(grain,st*0.78+vec2(folds*0.09,0.3)).r;
	float ribbon = exp(-3.9*abs(UV.x*0.65+UV.y-0.8+(folds-0.5)*0.43));
	vec3 c = vec3(0.009,0.022,0.052) + vec3(0.026,0.055,0.102)*gas;
	c += (vec3(0.112,0.132,0.252)*gas + vec3(0.017,0.057,0.105)*folds)*ribbon;
	c += vec3(0.54,0.75,1.0)*(stars1*0.94 + stars2*0.44);
	vec2 grid = abs(fract((p-centre)/62.0-0.5)-0.5)*62.0;
	c += vec3(0.016,0.029,0.045)*(1.0-smoothstep(0.0,0.94,min(grid.x,grid.y)));
	c += vec3(0.045,0.078,0.101)*(1.0-smoothstep(0.0,2.1,max(grid.x,grid.y)));
	float d = abs(length(p - glow.xy) - glow.z);
	c += tint * glow.w * (0.32*exp(-d*0.17) + 0.075*exp(-d*0.043) + 0.62*exp(-d*0.90));
	COLOR = vec4(c,1.0);
}
