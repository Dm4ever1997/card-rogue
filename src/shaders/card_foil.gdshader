shader_type canvas_item;

// Balatro-inspired metallic foil & specular tilt sheen on physical card frames
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 tilt = vec2(0.0, 0.0); // -1..1
uniform vec4 sheen_color : source_color = vec4(0.96, 0.78, 0.42, 1.0);
uniform float overdrive_amount : hint_range(0.0, 1.0) = 0.0;
uniform float rarity_holo : hint_range(0.0, 1.0) = 0.0; // >0 on rare or mutated cards

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

vec3 hue_to_rgb(float h) {
	vec3 k = vec3(1.0, 2.0 / 3.0, 1.0 / 3.0);
	vec3 p = abs(fract(vec3(h) + k) * 6.0 - 3.0);
	return clamp(p - 1.0, 0.0, 1.0);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 col = tex.rgb;

	// Dynamic diagonal metallic foil sweep locked to tilt + slow idle shimmer
	float sweep_pos = tilt.x * 0.55 - tilt.y * 0.35 + sin(TIME * 0.9) * 0.12;
	float diag = (UV.x * 0.72 + UV.y * 0.48 - 0.58) - sweep_pos;
	float band_main = exp(-pow(diag * 7.5, 2.0));
	float band_edge = exp(-pow((diag + 0.16) * 14.0, 2.0));
	float brush = 0.80 + 0.20 * sin(UV.y * 140.0 + UV.x * 20.0);
	float spec_strength = mix(0.08, 0.42, hover_amount) + length(tilt) * 0.28;
	col += sheen_color.rgb * (band_main * 1.1 + band_edge * 0.5) * brush * tex.a * spec_strength;

	// Subtle prismatic holo shimmer on Rare & Mutated cards!
	if (rarity_holo > 0.01) {
		float h_phase = UV.x * 1.1 + UV.y * 0.65 + tilt.x * 0.8 + tilt.y * 0.4 + TIME * 0.22;
		vec3 rainbow = hue_to_rgb(h_phase);
		float edge_x = min(UV.x, 1.0 - UV.x);
		float edge_y = min(UV.y, 1.0 - UV.y);
		float rim = 1.0 - smoothstep(0.02, 0.22, min(edge_x, edge_y));
		col += rainbow * rim * rarity_holo * tex.a * (0.20 + 0.25 * hover_amount);
	}

	// Overdrive blazing crimson-gold border heat on cards (-1 EP cost thrill!)
	if (overdrive_amount > 0.01) {
		float edge_x = min(UV.x, 1.0 - UV.x);
		float edge_y = min(UV.y, 1.0 - UV.y);
		float border = 1.0 - smoothstep(0.0, 0.14, min(edge_x, edge_y));
		float pulse = 0.55 + 0.45 * sin(TIME * 5.8);
		vec3 od_col = mix(vec3(1.55, 0.24, 0.12), vec3(1.75, 0.92, 0.22), 0.5 + 0.5 * sin(TIME * 4.2));
		col += od_col * border * overdrive_amount * tex.a * (0.26 + 0.20 * pulse);
	}

	COLOR = vec4(col, tex.a) * v_modulate;
}
