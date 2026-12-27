shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// The ghost of the best run: only its outline glows, and it fades when it would cover the real ball.
uniform vec4 tint : source_color = vec4(0.75, 0.8, 1.0, 1.0);
uniform float strength = 1.0;

void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = tint.rgb * (0.12 + rim) * strength;
}
