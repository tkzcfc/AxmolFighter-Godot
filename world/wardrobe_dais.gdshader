shader_type spatial;
render_mode unshaded, fog_disabled;

varying vec3 local;
varying float top;
void vertex() {
	local = VERTEX;
	top = NORMAL.y;
}

const vec3 INK = vec3(.085,.146,.29);
const vec3 JADE = vec3(.094,.46,.5);
const vec3 GOLD = vec3(.977,.788,.453);
const vec3 IVORY = vec3(1.,.968,.84);

float rule(float d, float width) {
	float aa = max(.0001,.63*fwidth(d));
	return 1.-smoothstep(width-aa,width+aa,abs(d));
}

vec3 inlay(float r, float a) {
	vec3 shade = mix(vec3(.52,.79,.833),IVORY,smoothstep(.28,1.,r));
	float hour = abs(sin(a*12.));
	shade = mix(shade,JADE,.47*rule(r-.78,.069));
	shade = mix(shade,GOLD,rule(r-.693,.014)+rule(r-.88,.012));
	shade = mix(shade,IVORY,rule(hour,.15)*rule(r-.78,.043));
	shade = mix(shade,JADE,rule(r-.94,.009));
	shade = mix(shade,GOLD,smoothstep(.962,.982,r));
	// Soft ambient occlusion under the stance, fading before the engraved ring.
	return mix(shade,INK,.79*exp(-r*r*19.));
}

vec3 rim(float y, float a) {
	float glint = pow(.5+.5*cos(a*9.),5.);
	vec3 metal = mix(vec3(.62,.38,.17),GOLD,.54+.28*sin(5.*a)+.25*glint);
	vec3 body = mix(INK,JADE,.2+.34*glint);
	body = mix(body,metal,rule(y-.88,.086)+rule(y-.125,.047));
	body = mix(body,IVORY,rule(y-.969,.034)+.74*rule(y-.856,.015));
	body = mix(body,vec3(.37,.966,.932),rule(y-.715,.021)+rule(y-.263,.015));
	float x = abs(sin(a*12.));
	float gem = x+.85*abs(y-.49);
	body = mix(body,metal,.73*rule(y-.49,.012)+rule(gem-.165,.024));
	body = mix(body,vec3(.49,1.,.925),rule(gem,.098));
	return body;
}

void fragment() {
	float a = atan(local.z,local.x);
	if (top > .5) {
		ALBEDO = inlay(length(local.xz),a);
	} else {
		ALBEDO = rim(local.y+.5,a);
	}
}
