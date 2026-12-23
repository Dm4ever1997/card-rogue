shader_type canvas_item;

// Pressurized industrial boiler tube shader for Overload % (0..100%)
uniform float fill_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float overdrive : hint_range(0.0, 1.0) = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.3);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec3 bg = vec3(0.04, 0.05, 0.08);
	float filled = step(UV.x, fill_ratio);

	// Flowing pressure plasma color: cool cyan -> amber critical (0.60) -> blazing crimson overdrive
	vec3 col_low = vec3(0.28, 0.72, 1.05);
	vec3 col_mid = vec3(1.52, 0.86, 0.18);
	vec3 col_hi = vec3(1.72, 0.24, 0.14);
	vec3 liq = mix(col_low, col_mid, smoothstep(0.35, 0.62, fill_ratio));
	liq = mix(liq, col_hi, max(smoothstep(0.76, 1.0, fill_ratio), overdrive));

	float flow = noise2(vec2(UV.x * 16.0 - TIME * (2.5 + fill_ratio * 5.0), UV.y * 5.0));
	float bubbles = smoothstep(0.74, 0.92, noise2(vec2(UV.x * 28.0 - TIME * 4.5, UV.y * 9.0)));
	float pulse = overdrive > 0.5 ? (0.75 + 0.35 * sin(TIME * 8.0)) : 1.0;
	liq *= (0.72 + 0.45 * flow + 0.40 * bubbles) * pulse;

	// Meniscus spark right at fill edge
	float edge_tip = exp(-pow((UV.x - fill_ratio) * 32.0, 2.0)) * step(0.02, fill_ratio) * step(fill_ratio, 0.99);
	vec3 col = mix(bg, liq, filled) + vec3(1.3, 1.1, 0.85) * edge_tip * 0.6;

	// 60% critical brass hairline tick
	float tick = exp(-pow((UV.x - 0.60) * 140.0, 2.0));
	col = mix(col, vec3(0.95, 0.76, 0.32), tick * 0.85);

	// Glass tube horizontal specular shine
	float tube_shine = exp(-pow((UV.y - 0.26) * 8.0, 2.0));
	col += vec3(0.55, 0.62, 0.70) * tube_shine * 0.28;
	float tube_ao = smoothstep(0.60, 1.0, abs(UV.y - 0.5) * 2.0);
	col *= mix(1.0, 0.48, tube_ao);

	COLOR = vec4(col, 1.0) * v_modulate;
}
