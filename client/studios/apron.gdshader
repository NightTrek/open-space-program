shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Polished concrete, metrology lines, yellow equipment borders and guiding
// chevrons. Keep the centre muted so control surfaces read at small sizes.
varying vec2 tile;

void vertex() {
	tile = VERTEX.xz;
}

float line(float at, float width, float footprint) {
	return 1.0-smoothstep(width-footprint, width+footprint, abs(at));
}

void fragment() {
	vec2 f = abs(fract(tile*0.386)-0.5);
	float footprint = max(0.001,length(fwidth(tile))*0.30);
	float joint = smoothstep(0.497-footprint*0.23,0.497+footprint*0.23,max(f.x,f.y));
	float dust = fract(sin(dot(floor(tile*58.0),vec2(21.381,41.49)))*4976.527);
	float grate = abs(abs(tile.x)-11.782);
	float edge = max(abs(tile.x)-9.041,abs(tile.y)-6.72);
	float approach = smoothstep(9.7,16.3,abs(tile.y));
	vec3 dark = vec3(0.102,0.146,0.188);
	vec3 steel = vec3(0.243,0.311,0.372);
	vec3 chalk = vec3(0.621,0.725,0.754);
	vec3 yellow = vec3(0.96,0.534,0.106);
	vec3 color = mix(steel, dark, 0.36*step(0.0,edge)+0.36*approach);
	color *= 1.0 - 0.35*joint*min(1.0,0.018/footprint);
	color *= 0.90 + dust*0.09;
	if (grate<0.212) {
		color = mix(dark, steel, smoothstep(0.26,0.51,fract(tile.y*7.0))*0.74);
	}
	float dash = smoothstep(0.42,0.48,fract(tile.y*0.72));
	float strobe = line(tile.x,0.075,footprint)*dash;
	color = mix(color, chalk, strobe*0.65);
	color = mix(color, chalk, line(edge,0.043,footprint));
	color = mix(color, yellow, line(edge-0.288,0.079,footprint));
	color = mix(color, yellow, line(abs(tile.x)-12.291,0.059,footprint));
	float radius = length(tile);
	float marker = line(radius - 4.941,0.032,footprint);
	color = mix(color, chalk, marker*0.72);
	float stops = line(abs(tile.x)-2.52,0.073,footprint) * smoothstep(5.8,6.1,abs(tile.y));
	color = mix(color, yellow, stops);
	if (abs(tile.x)<1.213 && abs(tile.y)>6.63) {
		float chevron = fract((abs(tile.y) + abs(tile.x) * 0.581)*0.46);
		color = mix(color, chalk, (1.0-smoothstep(0.05,0.08,chevron))*0.67);
	}
	// Banks of hard light streaming through the side glazing.
	float bar = smoothstep(0.11,0.15,fract((tile.y+tile.x*0.438)*0.198));
	float daylight = smoothstep(7.0,13.3,-tile.x) * bar;
	color *= 0.92 + 0.41*daylight + 0.32*approach;
	color *= 0.46 + 0.54*smoothstep(0.0,4.0,length(tile*vec2(1.04,0.75)));
	ALBEDO = color;
	METALLIC = 0.091;
	ROUGHNESS = 0.58+dust*0.05;
}
