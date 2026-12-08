// Cel shading for flying gibs, bones and blood drops: three flat light bands
// from a fixed sun direction and a dark rim. Colour comes from the instance.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.16, 0.09, 0.19, 1.0);
uniform float rim = 0.32;

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = dot(n, normalize(VIEW));
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float l = dot(wn, normalize(vec3(0.45, 0.79, 0.42)));
	vec3 c = COLOR.rgb;
	if (l < 0.0) {
		c *= vec3(0.6, 0.52, 0.72);
	} else if (l > 0.78) {
		c = mix(c, vec3(1.0), 0.45);
	}
	if (ndv < rim) {
		c = ink.rgb;
	}
	ALBEDO = c;
}
