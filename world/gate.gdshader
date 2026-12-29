shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;

uniform float phase;

float line(float d, float half_width, float aa) {
	return 1.-smoothstep(half_width-aa,half_width+aa,abs(d));
}

void fragment() {
	vec2 p = vec2(UV.x-.5,.5-UV.y)*vec2(2.,2.64);
	vec2 q = abs(p);
	float edge = min(min(1.-q.x,1.32-q.y),1.98-q.x-q.y);
	float aa = max(.001,.6*length(fwidth(p)));
	float scan = abs(fract(.31*p.y-phase*.18)-.5);
	float crest = exp(-21.*scan);
	float bars = .5+.5*cos(p.y*115.);
	float glass = smoothstep(.33,1.34,q.y)+.54*pow(q.x,4.);
	vec3 cobalt = mix(vec3(.102,.20,.366),vec3(.137,.538,.748),.48*glass+.28*crest);
	vec3 light = vec3(.616,.953,1.);
	float trim = line(edge-.095,.007,aa)+.49*line(edge-.138,.004,aa);
	float glow = exp(-13.*abs(edge));
	float band = .4*line(scan,.001,aa*.3)+.16*crest+.058*bars;
	// Twin ascending chevrons echo the entrance lintel. The projection is legible from both faces.
	float chevron = p.y+q.x*.83;
	float sigil = line(chevron-.26,.065,aa)*(1.-smoothstep(.379,.42,q.x));
	sigil += line(chevron-.041,.036,aa)*(1.-smoothstep(.214,.242,q.x));
	float etch = line(q.x-.679,.008,aa)*line(q.y-.59,.25,aa);
	float ink = clamp(sigil+etch+trim*.66+band+glow,0.,1.);
	ALBEDO = mix(cobalt,light,ink);
	ALPHA = smoothstep(-aa,aa,edge)*min(1.,.53+.24*glass+.65*ink);
}
