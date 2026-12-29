shader_type spatial;
render_mode unshaded, fog_disabled, cull_front;

// Distances on the painted sky are in screen heights. Anchor the star chart
// to the mannequin; leave perspective close-ups free of the dial markings.
varying vec2 pivot;
void vertex() {
	vec4 center = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0., 1.06, 0., 1.);
	pivot = center.xy * vec2(.5,-.5) / center.w;
}

const vec3 PEARL = vec3(1., .985, .865);
const vec3 GOLD = vec3(1., .835, .495);
const vec3 MINT = vec3(.53, 1., .968);

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .103, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash(i), hash(i+vec2(1.,0.)), f.x), mix(hash(i+vec2(0.,1.)), hash(i+1.), f.x), f.y);
}

float line(float d, float width, float aa) {
	return 1.-smoothstep(width-aa, width+aa, abs(d));
}

float star(vec2 p, float r, float aa) {
	vec2 q = abs(p);
	return 1.-smoothstep(r-aa, r+aa, max(q.x,q.y)+min(q.x,q.y)*3.1);
}

// Shaded banks of cumulus, with a fine sunlit lip above each blue shadow.
vec3 bank(vec3 sky, vec2 p, float seed, vec3 shadow, vec3 light) {
	float lump = noise2(p * vec2(6., 3.) + seed);
	float detail = noise2(p * 24. - seed) + .38*noise2(p * 63. + seed);
	float edge = p.y - .155*lump - .04*detail;
	float crown = edge + .045*noise2(p * vec2(11., 6.) + seed);
	float value = .32*smoothstep(-.10,-.01,crown)+.49*smoothstep(-.036,-.02,crown);
	value += .19*smoothstep(-.017,.0,edge);
	return mix(sky, mix(shadow,light,value), 1.-smoothstep(-.002,.002,edge));
}

vec3 clouds(vec3 sky, vec2 p) {
	vec2 q = vec2(p.x, p.y-.29*p.x*p.x);
	sky = bank(sky, q + vec2(0., .255), 25., vec3(.67,.823,.93), vec3(1.,.973,.86));
	sky = bank(sky, q*1.35 + vec2(0., .46), 12., vec3(.46,.662,.84), vec3(.94,.977,1.));
	sky = bank(sky, q*1.16 + vec2(0., .595), 7., vec3(.224,.395,.643), vec3(.72,.84,.967));
	return sky;
}

vec3 chart(vec3 sky, vec2 p, float aa) {
	float r = length(p);
	float a = atan(p.y, p.x);
	vec3 brass = mix(GOLD, PEARL, .5+.5*sin(a*5.));
	// Translucent enamel, double engraved rim and the graduated minute track.
	sky = mix(sky, vec3(.235,.62,.77), .16*(1.-smoothstep(.372,.376,r)));
	sky += vec3(.065,.105,.12)*exp(-95.*abs(r-.375));
	float rim = line(r-.376,.00145,aa) + .67*line(r-.367,.00052,aa);
	sky = mix(sky, brass, .88*rim);
	float major = step(.95,cos(24.*a));
	float tick = abs(fract(144.*a/TAU+.5)-.5);
	float graduations = line(tick,.032+.037*major,.052)*line(r-.356+major*.003,.0035+major*.003,aa);
	sky = mix(sky, PEARL,.82*graduations);
	sky = mix(sky,MINT,.44*line(r-.323,.00062,aa)*smoothstep(.12,.25,abs(sin(6.*a))));
	// Four small inset compass jewels, between the larger cardinal stars.
	float sector = mod(a+PI/8.,PI/4.)-PI/8.;
	vec2 local = vec2(r*cos(sector)-.376,r*sin(sector));
	float cardinal = step(0.,cos(4.*a));
	float gem = abs(local.x)+1.42*abs(local.y);
	sky = mix(sky, brass, line(gem-.014,.0012,aa));
	sky = mix(sky, MINT, 1.-smoothstep(.007,.009,gem));
	sky = mix(sky, PEARL, star(local*vec2(.72,1.),.025,aa)*cardinal);
	float arc = line(r-.412,.00062,aa)*smoothstep(-.29,.27,cos(a*12.));
	sky = mix(sky, brass, .71*arc);
	return sky;
}

void fragment() {
	float aa = .84/VIEWPORT_SIZE.y;
	vec2 aspect = vec2(VIEWPORT_SIZE.x/VIEWPORT_SIZE.y,1.);
	vec2 p = (SCREEN_UV-.5)*vec2(1.,-1.)*aspect;
	vec3 sky = mix(vec3(.14,.224,.485),vec3(.207,.649,.799),smoothstep(-.54,-.02,-p.y));
	sky = mix(sky,vec3(.89,.96,.93),smoothstep(-.05,.235,-p.y));
	float rays = (p.x-.78)/(1.25-p.y);
	sky += vec3(.043,.065,.083)*smoothstep(.19,.86,noise2(vec2(rays*16.,3.)))*(.58+p.y);
	vec2 cell = p*13.;
	float seed = hash(floor(cell));
	vec2 fleck = (fract(cell)-.15-.7*vec2(seed,hash(floor(cell)+19.)))/13.;
	float spark = star(fleck,.0013+.009*pow(seed,14.),aa);
	sky += PEARL*(.27+.55*seed)*spark;
	sky += vec3(.11,.157,.141)*exp(-4.3*length(p-vec2(.15,.11)));
	if (p.y < .27) {
		sky = clouds(sky,p);
	}
	if (PROJECTION_MATRIX[3][3] > .5) {
		vec2 q = p-pivot*aspect;
		float ecliptic = length(vec2(.95*q.x+.31*q.y,(-.31*q.x+.95*q.y)*3.3));
		sky = mix(sky,PEARL,.55*line(ecliptic-.661,.0018,aa*2.)*smoothstep(.32,.49,length(q)));
		sky = mix(sky,chart(sky,q,aa),smoothstep(-.25,-.14,p.y));
	}
	ALBEDO = sky;
}
