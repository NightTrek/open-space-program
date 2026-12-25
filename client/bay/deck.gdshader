shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec2 tile;

void vertex() {
	tile = VERTEX.xz;
}

void fragment() {
	vec2 f = fract(tile * 0.5);
	vec2 edge = abs(f-0.5);
	float footprint = max(0.001,length(fwidth(tile))*0.25);
	float joint = smoothstep(0.495-footprint,0.495+footprint,max(edge.x,edge.y));
	joint *= min(1.0,0.022/footprint);
	float pad = length(tile);
	float grime = fract(sin(dot(floor(tile * 43.0),vec2(12.32,88.18)))*3929.2);
	vec3 paint = vec3(0.137,0.177,0.219) * (0.955 + 0.045*grime);
	paint *= 1.0 - 0.38 * joint;
	paint *= 0.32 + 0.68 * smoothstep(1.1,5.1,pad);
	float stripes = step(0.5,fract(atan(tile.y,tile.x)*22.918+pad*0.82));
	if (pad > 3.57 && pad < 3.99) paint = mix(vec3(0.036,0.064,0.087),vec3(0.956,0.581,0.145),stripes);
	if (abs(pad-4.11)<0.036 || abs(abs(tile.x)-5.9)<0.056) paint = vec3(0.75,0.806,0.84);
	if (abs(abs(tile.x)-6.28)<0.041) paint = vec3(0.971,0.619,0.128);
	ALBEDO = paint;
	METALLIC = 0.32;
	ROUGHNESS = 0.41+grime*0.043;
}
