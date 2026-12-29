shader_type spatial;
render_mode unshaded, fog_disabled, cull_front;

uniform bool storm;
uniform float phase;

float hash(vec3 p) {
	p = fract(p * vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

// Sample the unit sphere, not longitude: drifting clouds join even behind the player.
float pigment(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	vec3 x = vec3(1,0,0), y = vec3(0,1,0), z = vec3(0,0,1);
	return mix(mix(mix(hash(i),hash(i+x),f.x),mix(hash(i+y),hash(i+x+y),f.x),f.y),
		mix(mix(hash(i+z),hash(i+x+z),f.x),mix(hash(i+y+z),hash(i+1.),f.x),f.y),f.z);
}

vec2 cloudbank(vec3 ray) {
	vec3 p = ray*vec3(4.7,10.6,4.7) + vec3(2.31-.012*phase,3.4,7.6);
	float mass = pigment(p);
	p.y += mass*.74;
	float roll = pigment(p*2.14+3.);
	float brush = pigment(p*4.51-2.)*.50 + pigment(p*9.8)*.28;
	brush += pigment(p*21.4)*.15 + pigment(p*48.)*.07;
	return vec2(mass*.40+roll*.27+brush*.33,brush);
}

vec3 academy(vec3 ray, vec2 cloud) {
	float h = ray.y;
	vec3 mist = vec3(.917,.922,.953);
	vec3 sky = mix(mist,vec3(.994,.962,.925),smoothstep(-.05,.083,h));
	sky = mix(sky,vec3(.866,.758,.717),smoothstep(.065,.225,h));
	sky = mix(sky,vec3(.412,.444,.551),smoothstep(.193,.58,h));
	float strata = smoothstep(.47,.69,cloud.x+.046*sin(h*55.));
	float ceiling = smoothstep(.14,.31,h+.29*(cloud.x-.5));
	vec3 shade = mix(vec3(.626,.584,.585),vec3(.337,.36,.449),smoothstep(.10,.45,h));
	sky = mix(sky,shade+.089*(cloud.y-.5),(.23*strata+.55*ceiling)*smoothstep(.02,.114,h));
	float sun = distance(ray,normalize(vec3(.49,.225,-1.)));
	sky += vec3(1.,.89,.77)*(.17*exp(-5.*sun)+.82*exp(-19.*sun));
	return mix(vec3(.62,.64,.705),sky,smoothstep(-.22,.012,h));
}

vec3 avenue(vec3 ray, vec2 cloud) {
	// World-fixed disc, just left of the avenue's -Z vanishing point. Clouds remain visible through it.
	vec3 axis = normalize(vec3(-.121,.141,-1.));
	vec3 right = normalize(cross(axis,vec3(0,1,0)));
	vec3 up = cross(right,axis);
	// The disc occupies 70% of the radius of the outer corona.
	vec3 v = (ray-axis)/(.242*.70);
	float r = length(v);
	float h = ray.y;
	float light = exp(-.44*r);
	float fleck = cloud.y-.5;
	float density = cloud.x + .10*smoothstep(.02,.26,h) + .18*fleck;
	vec3 sky = mix(vec3(.696,.758,.854),vec3(.323,.364,.485),smoothstep(.05,.50,h));
	vec3 blue = mix(vec3(.48,.513,.596),vec3(.268,.31,.414),smoothstep(.1,.63,h));
	vec3 ash = mix(blue,vec3(.584,.53,.50),light*.72);
	vec3 lining = mix(vec3(.70,.735,.82),vec3(.93,.845,.77),min(1.,light*1.6));
	sky = mix(sky,lining,smoothstep(.32,.406,density));
	sky = mix(sky,ash,smoothstep(.405,.512,density));
	sky += .203*fleck + .049*(1.-smoothstep(.54,.68,density));
	sky += vec3(.256,.175,.137)*light;
	vec2 q = vec2(dot(v,right),dot(v,up));
	float crescent = smoothstep(-.27,.93,-dot(q,vec2(.78,.655)));
	float edge = r-1.;
	float fringe = exp(-abs(edge)*13.);
	float penumbra = exp(-abs(edge)*4.7);
	vec3 disk = mix(vec3(.331,.315,.315),sky,.225);
	disk += .057*fleck + vec3(.096,.060,.037)*(1.-smoothstep(-.88,.07,q.y));
	disk += vec3(.11,.087,.13)*penumbra;
	sky = mix(disk,sky,smoothstep(-.006,.006,edge));
	// Delicate lilac rim and broad white flare at the lower left, not a uniform neon ring.
	float curl = edge-.071-.026*sin(8.*q.x+5.*q.y+phase*.13)-.036*fleck;
	float filament = exp(-abs(curl)*102.) + .65*exp(-abs(edge-.043)*126.);
	sky += vec3(.218,.177,.259)*(.76*fringe+.59*filament+.60*exp(-abs(edge)*81.));
	sky += vec3(.715,.641,.727)*crescent*(.38*penumbra+.85*fringe)*smoothstep(-.19,.01,edge);
	sky += vec3(.37,.32,.45)*exp(-6.*length(q-vec2(-1.,-.17)))*step(0.,dot(ray,axis));
	return mix(vec3(.295,.311,.398),sky,smoothstep(-.18,.042,h));
}

void fragment() {
	vec3 view_ray = PROJECTION_MATRIX[3][3] > .5 ? normalize(vec3(VERTEX.xy,-3.6)) : -VIEW;
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX)*view_ray);
	vec2 cloud = cloudbank(ray);
	vec3 sky = storm ? avenue(ray,cloud) : academy(ray,cloud);
	ALBEDO = sky+(hash(vec3(FRAGCOORD.xy,1.))-.5)*.004;
}
