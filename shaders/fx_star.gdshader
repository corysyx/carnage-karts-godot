// Anime impact burst on a quad: white core, coloured spikes, ink edge.
// COLOR.a carries the progress (0 = just hit, 1 = gone): late on, the burst
// hollows out from the middle so it ends as a thin spiky outline.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform float spikes = 8.0;
uniform float sharp = 5.0;
uniform float inner = 0.26;
uniform vec4 ink : source_color = vec4(0.16, 0.09, 0.19, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = COLOR.a;
	float s = pow(abs(cos(a * spikes * 0.5)), sharp);
	// every other spike is shorter
	float alt = 0.72 + 0.28 * step(0.0, cos(a * spikes * 0.5) * sin(a * spikes * 0.25));
	float rad = mix(inner, 1.0, s * alt);
	float rr = r / rad;
	float hole = smoothstep(0.4, 1.0, t) * 1.05;
	if (rr > 1.0 || rr < hole) {
		discard;
	}
	vec3 c = rr < 0.5 ? vec3(1.0) : (rr < 0.86 ? COLOR.rgb : ink.rgb);
	ALBEDO = c;
}
