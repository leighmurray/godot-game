shader_type spatial;
// The course floor. Lit by hand, because full lighting on every floor pixel is too much for a phone:
// one fixed light, the ball's own pink light, and a round shadow straight below the ball, which also
// shows where it will come down.
render_mode unshaded, cull_disabled, shadows_disabled;

global uniform vec3 ball_position;
uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lines : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 line_color : source_color;
uniform bool boxed = false;                       // boxes take their texture position from their own shape

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (boxed) {
		vec3 n = abs(NORMAL);
		UV = (n.y > 0.5 ? VERTEX.xz : (n.x > 0.5 ? VERTEX.zy : VERTEX.xy)) * 0.5;
	}
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 light = vec3(0.05, 0.06, 0.22) + vec3(0.24, 0.27, 0.6) * max(dot(n, vec3(0.179, 0.906, 0.383)), 0.0);
	vec3 to_ball = ball_position - world;
	float near = max(1.0 - length(to_ball) / 4.5, 0.0);
	light += vec3(1.0, 0.2, 0.55) * near * near * 1.6;
	vec3 color = texture(tiles, UV).rgb * light + texture(lines, UV).rgb * line_color;
	float shadow = to_ball.y > 0.0 ? 1.0 - smoothstep(0.2, 0.55 + to_ball.y * 0.04, length(to_ball.xz)) : 0.0;
	ALBEDO = color * (1.0 - 0.8 * shadow * exp(-to_ball.y * 0.05));
}
