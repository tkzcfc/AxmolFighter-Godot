shader_type spatial;
render_mode unshaded, fog_disabled;

uniform bool storm;
uniform vec2 extent;
uniform vec2 landing;
uniform float landing_radius;

float fleck(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float wash(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(fleck(i),fleck(i+vec2(1,0)),f.x),mix(fleck(i+vec2(0,1)),fleck(i+1.),f.x),f.y);
}

float line(float d, float radius, float aa) {
	return (1.-smoothstep(radius-aa,radius+aa,abs(d)))*radius/max(radius,aa);
}

float cut(vec2 p, vec2 a, vec2 b) {
	vec2 v = b-a;
	return length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.,1.));
}

// One long shear and its splintered ends. Shared junctions stay closed under the same displacement.
float fault(vec2 p) {
	vec2 a = vec2(-4.18,-2.29), b = vec2(-2.72,-1.72), c = vec2(-.96,-1.22);
	vec2 d = vec2(1.36,-.72), e = vec2(2.56,1.55), f = vec2(3.58,.97);
	float dist = min(min(cut(p,a,b),cut(p,b,c)),min(cut(p,c,d),cut(p,d,e)));
	vec2 g = vec2(4.63,1.47);
	dist = min(dist,min(cut(p,e,f),cut(p,f,g)));
	dist = min(dist,min(cut(p,b,vec2(-4.18,-4.46)),cut(p,b,vec2(-2.52,-.14))));
	dist = min(dist,min(cut(p,d,vec2(2.54,-2.17)),cut(p,e,vec2(1.37,1.99))));
	dist = min(dist,min(cut(p,g,vec2(6.19,1.36)),cut(p,g,vec2(6.16,.066))));
	return dist;
}

vec3 avenue(vec2 p, vec2 aa, float grain, float wear, vec3 base) {
	vec2 edge = extent*.5-abs(p);
	float shoulder = 1.-smoothstep(1.28,1.36,edge.y);
	base *= 1.-.16*shoulder;
	float white = line(edge.y-1.72+.019*grain,.105,aa.y);
	float paint = smoothstep(.19,.41,wear+.4*grain);
	base = mix(base,vec3(.706,.688,.69),white*paint*.48);
	base = mix(base,vec3(.48,.416,.28),line(edge.y-.46,.057,aa.y)*paint*.61);
	vec2 warp = vec2(wash(p*3.7),wash(p*5.4+9.))-.5;
	vec2 q = p+.29*warp+.093*(wash(p*16.)-.5)+.038*grain;
	float dist = min(fault(q),fault(-q+vec2(-2.87,2.21)));
	float footprint = max(aa.x,aa.y);
	float width = .005+.009*wear;
	float depth = smoothstep(.16,.52,wear+.28*grain);
	base += vec3(.041,.032,.035)*line(dist-width*1.6,.009,footprint)*depth;
	base = mix(base,vec3(.093,.096,.166),line(dist,width,footprint)*depth*.56);
	base -= vec3(.045,.042,.037)*exp(-12.*dist)*depth;
	float shade = 1.-smoothstep(.06,2.9,min(edge.x,edge.y)+.61*wear);
	float overcast = smoothstep(-1.91,2.43,p.y+.72*wear+.18*p.x);
	base *= mix(vec3(1.),vec3(.67,.72,.765),overcast);
	return base*mix(vec3(1.),vec3(.62,.65,.72),shade);
}

vec3 academy(vec2 p, vec2 aa, float grain, float wear, vec3 base) {
	float z = abs(p.y-1.44);
	float stripe = line(z-.101+.009*grain,.052,aa.y);
	float seam = p.x+.017*grain;
	float gap = abs(mod(seam+1.82,2.33)-1.165);
	if (p.x > -6.5) {
		float skew = .45*(p.y-1.44);
		gap = min(min(abs(seam+5.35+skew),abs(seam+3.54)),min(abs(seam+1.47-skew),abs(seam-.32-skew)));
	}
	float joint = smoothstep(.077-aa.x,.103+aa.x,gap);
	float paint = stripe*joint;
	paint *= smoothstep(.13,.37,wear+.33*grain)*(1.-smoothstep(6.34,6.39,seam));
	paint *= smoothstep(landing_radius+.06,landing_radius+.24,distance(p,landing));
	base = mix(base,vec3(.72,.472,.174)+.07*grain,paint*.88);
	// Repaired corners and narrow seams, rather than a repeating paving grid.
	float patch = max(-p.y+.33,p.x+8.2-.28*p.y);
	base *= .92+.08*smoothstep(-.01,.01,patch);
	float joint_width = max(aa.x,aa.y);
	float split = min(abs(patch),cut(p,vec2(8.45,.31),vec2(9.54,1.98)));
	base -= .083*line(split,.009,joint_width);
	vec2 bough = vec2(p.x-.88+.65*p.y,p.y-.16*(p.x-.88));
	float canopy = wash(bough*.63)*.56+wash(bough*2.55)*.21+wash(bough*8.)*.15+.08*wear;
	float shadow = smoothstep(.46,.62,canopy+.13*(p.y-1.60));
	shadow = max(shadow,.82*(1.-smoothstep(-.31,.53,p.y+.22*(canopy-.5))));
	shadow = max(shadow,smoothstep(1.48,2.26,p.y+1.22*(canopy-.5))*.94);
	// Sparse loose aggregate around the kerbs, with a glint on the sunward side.
	vec2 stone = vec2(2.1*p.x,3.6*p.y+.77*p.x);
	vec2 cell = floor(stone);
	vec2 center = .19+.62*vec2(fleck(cell),fleck(cell+.7));
	float chips = smoothstep(1.91,2.5,abs(p.y))*step(.76,fleck(cell+1.4));
	vec2 offset = fract(stone)-center;
	float radius = mix(.053,.112,fleck(cell+2.1));
	float blur = max(2.1*aa.x,3.6*aa.y);
	base -= chips*.145*line(length(offset),radius,blur);
	base += chips*.234*line(length(offset+vec2(.15,.56)*radius),.72*radius,blur);
	return mix(base,base*vec3(.492,.529,.572),shadow);
}

void fragment() {
	vec2 p = (UV-.5)*extent;
	vec2 aa = max(vec2(.0007),.58*fwidth(p));
	float footprint = max(aa.x,aa.y);
	float grain = (wash(p*83.)-.5)*(1.-smoothstep(.004,.017,footprint));
	grain += .57*(wash(p*31.)-.5)*(1.-smoothstep(.01,.036,footprint));
	float wear = .55*wash(p*2.8)+.28*wash(p*7.4+9.)+.17*wash(p*16.4);
	float mottling = wash(p*vec2(.48,.93))*.59+wash(p*vec2(.91,2.02))*.41;
	vec3 base = storm ? mix(vec3(.315,.323,.411),vec3(.404,.373,.434),mottling)
		: mix(vec3(.377,.378,.429),vec3(.509,.481,.499),mottling);
	base += (wear-.5)*.066 + grain*.072;
	ALBEDO = storm ? avenue(p,aa,grain,wear,base) : academy(p,aa,grain,wear,base);
}
