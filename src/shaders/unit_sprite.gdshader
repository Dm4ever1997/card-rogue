shader_type canvas_item;

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim_color : source_color = vec4(0.95, 0.66, 0.23, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;
uniform float burn_amount : hint_range(0.0, 1.0) = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.05) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * 2.5;
		float a_l = texture(TEXTURE, UV + vec2(-px.x, 0.0)).a;
		float a_r = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
		float a_u = texture(TEXTURE, UV + vec2(0.0, -px.y)).a;
		float a_d = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
		float min_nb = min(min(a_l, a_r), min(a_u, a_d));
		float edge = clamp(1.0 - min_nb, 0.0, 1.0);

		vec3 col = tex.rgb;
		col += rim_color.rgb * edge * rim_strength * 0.85;
		float flicker = 0.65 + 0.35 * sin(TIME * 10.0);
		col += vec3(1.0, 0.42, 0.14) * edge * burn_amount * flicker;
		col = mix(col, vec3(1.0, 0.96, 0.88), flash_amount);

		COLOR = vec4(col, tex.a) * v_modulate;
	}
}
