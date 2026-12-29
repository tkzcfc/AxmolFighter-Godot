shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// Vertex colour is the pigment, alpha is the flexibility of a leaf or grass tip.
uniform float breeze;
uniform bool woodland;
varying vec3 site;
varying vec3 direction;

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(.1031, .1030, .0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float wash(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
		mix(hash(i + vec2(0,1)), hash(i + 1.), f.x), f.y);
}

// A solid crown has no single projection plane. Interpolate between offset
// slices so turning the camera never stretches a brush fleck across a branch.
float canopy(vec3 p) {
	vec2 step_z = vec2(29.,61.);
	vec2 q = p.xy + floor(p.z) * step_z;
	float t = fract(p.z);
	return mix(wash(q),wash(q+step_z),t*t*(3.-2.*t));
}

void vertex() {
	site = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	direction = MODEL_NORMAL_MATRIX * NORMAL;
	float gust = sin(breeze * 1.7 + site.x * 1.4 + site.z) + .43 * sin(breeze * 3.7 + site.z * 2.8);
	VERTEX.xz += (1. - COLOR.a) * gust * vec2(.045, .013);
}

void fragment() {
	vec3 n = normalize(direction);
	vec2 p = site.xz + site.y * vec2(.42, -.81);
	vec2 wall = vec2(site.x + site.z,site.y);
	p = mix(p,wall,1. - smoothstep(.06,.43,abs(n.y)));
	float radius = length(site.xz);
	float light = dot(n, normalize(vec3(-.57,.76,-.33)));
	float lit = .48 * smoothstep(-.22, .08, light) + .52 * max(light,0.);
	vec3 pigment = COLOR.rgb * mix(vec3(.60,.63,.75), vec3(1.14,1.11,1.08), lit);
	float swath = wash(p * vec2(2.8,4.6));
	float rag = wash(p * 20. + swath * 2.);
	float grain = hash(floor(p * 134.));
	float streak = wash(vec2((site.x + site.z) * 8., site.y * 1.2) + .21 * rag);
	float ink = .51 * swath + .29 * rag + .20 * grain;
	pigment *= .84 + .29 * ink + .093 * smoothstep(.52,.58,ink);
	pigment *= 1. - .22 * smoothstep(.62,.77,streak) * (1. - abs(n.y));
	pigment += vec3(.055,.05,.041) * smoothstep(.68,.73,ink) * lit;
	pigment *= .82 + .18 * smoothstep(.035,.24,abs(dot(NORMAL,VIEW)));
	if (woodland) {
		float bed = canopy(site * 1.9);
		float leaf = canopy(site * 5.6 + bed * 1.2);
		float fleck = canopy(site * 13. + leaf);
		float mass = .39 * bed + .37 * leaf + .24 * fleck;
		float sun = smoothstep(-.62,.91,light);
		pigment = COLOR.rgb * (.65 + .28 * sun + .57 * (mass-.42));
		pigment *= vec3(.91,.96,1.08);
		pigment += vec3(.038,.045,.041) * smoothstep(.45,.63,mass);
		pigment += vec3(.081,.078,.044) * smoothstep(.55,.71,mass) * sun;
	}

	// The flooded streets and low storeys dissolve first, leaving rooflines sharp.
	float distant = smoothstep(15., 72., radius);
	float haze = smoothstep(13., 36., radius) * .225 + distant * .37;
	float level = site.y + 1.2 * wash(p * .23 + vec2(.028 * breeze,0.)) + .35 * swath;
	float mist = (1. - smoothstep(-5., 2. + distant * 6., level)) * smoothstep(8., 28., radius);
	vec3 air = mix(vec3(.50,.53,.63),vec3(.67,.585,.59),smoothstep(.82,1.,dot(normalize(site.xz + .001),vec2(-.13,-.99))));
	air *= .64 + .29 * smoothstep(-7., 3., site.y) + .02 * swath;
	ALBEDO = mix(pigment, air, haze + (1. - haze) * mist * .90);
}
