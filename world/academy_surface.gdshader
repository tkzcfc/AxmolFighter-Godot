shader_type spatial;
render_mode unshaded, cull_disabled;

uniform int finish;
varying vec3 world;

float grain(vec2 p) {
	vec3 t = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	t += dot(t, t.yzx + 33.33);
	return fract((t.x + t.y) * t.z);
}

float wash(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(grain(i),grain(i+vec2(1,0)),f.x),mix(grain(i+vec2(0,1)),grain(i+1.0),f.x),f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 ink = COLOR.rgb;
	vec3 n = normalize(cross(dFdx(world),dFdy(world)));
	vec3 eye = normalize(CAMERA_POSITION_WORLD-world);
	n *= sign(dot(n,eye));
	float h = world.y;
	vec2 uv = world.xz + h*vec2(0.64,0.84);
	float paper = wash(uv*4.0)*0.06 + wash(uv*26.0)*0.034 - 0.047;
	float d = distance(world, CAMERA_POSITION_WORLD);
	float rim = pow(1.0-clamp(dot(n,eye),0.0,1.0),3.0);
	float u = (abs(n.x)>0.72 ? world.z : world.x);
	if (finish==1) {
		// Reflections on the ribbed curtain wall: two slanting bands of late sun.
		float a = u - h*0.69 + eye.x*1.24;
		float glint = pow(max(0.0,cos(1.41*a+1.02)),4.0);
		float key = smoothstep(1.0,3.5,h)*(1.0-0.55*smoothstep(4.0,4.7,h));
		ink = mix(ink*vec3(0.68,0.73,0.93),vec3(0.92,0.85,0.93),key*0.64);
		ink += (glint*0.34 + rim*0.12)*key + 0.055*sin(3.2*h+eye.y*6.0);
		ink += vec3(0.13,0.14,0.18)*smoothstep(0.85,0.96,cos(a*1.41+0.56))*key;
	} else if (finish==6) {
		float band = cos((u-h*0.54+eye.x)*1.82);
		ink = mix(ink,vec3(0.63,0.64,0.74),0.34*smoothstep(1.6,5.1,h));
		ink += 0.06*band+0.075*pow(max(band,0.0),7.0)+0.072*rim;
	} else if (finish==2) {
		float t = clamp(h/1.85,0.0,1.0);
		float cells = length(fract(vec2(u*23.0,h*23.0))-0.5);
		ink = mix(vec3(0.22,0.25,0.34),vec3(0.39,0.51,0.63),t);
		ink += vec3(0.035,0.107,0.114)*smoothstep(0.05,0.45,t)*(1.0-smoothstep(0.46,0.65,t));
		ink += 0.028*sin(9.6*h+eye.y*3.0) + 0.023*sin(2.3*u+eye.x*3.0);
		ink -= 0.066*(1.0-smoothstep(0.18,0.35,cells))*(1.0-smoothstep(11.0,16.0,d));
		ink += 0.012*sin(h*137.0);
		ink += vec3(0.094,0.16,0.18)*pow(t,8.0);
	} else if (finish==3) {
		float leaf = wash(uv*9.0) + 0.6*wash(uv*31.0);
		ink *= 0.67+0.15*n.y+0.24*leaf;
		ink += (0.117*smoothstep(1.0,1.27,leaf)+paper)*vec3(1.0,0.93,0.73);
	} else if (finish==5) {
		float ripple = wash(world.xz*vec2(1.9,12.0));
		ink = mix(ink*vec3(0.61,0.79,0.89), vec3(0.95,0.87,0.87), 0.32*rim+0.13*ripple);
	} else {
		float lit = smoothstep(0.05,3.45,h+0.28*cos(1.7*u));
		ink *= mix(vec3(0.57,0.61,0.72), vec3(1.08,1.04,1.02), lit);
		float shine = h+eye.y*1.1 + 0.2*cos(u*2.3);
		if (finish==4) {
			ink += vec3(1.0,0.86,0.77)*(0.24*pow(max(0.0,cos(shine*3.2)),7.0)+0.16*rim);
			ink += 0.045*cos(shine*14.0)*smoothstep(0.3,0.8,ink.b);
		} else {
			ink *= 1.0-0.038*wash(uv*1.32);
			float flash = pow(max(0.0,cos((u-h*0.71)*1.48+eye.x)),9.0);
			ink += vec3(1.0,0.86,0.74)*flash*lit*0.16;
			ink += 0.085*rim;
		}
		ink += 0.36*paper;
	}
	ink = mix(ink,vec3(0.88,0.83,0.85),smoothstep(9.0,59.0,d)*0.69);
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(max(ink,vec3(0.0)),vec3(2.2));
}
