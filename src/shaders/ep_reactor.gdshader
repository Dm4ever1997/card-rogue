shader_type canvas_item;

// Swirling HDR plasma liquid inside the forged-brass EP Reactor bezel
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
uniform vec4 core_color : source_color = vec4(0.38, 0.78, 1.0, 1.0);
uniform float overdrive : hint_range(0.0, 1.0) = 0.0;
uniform float capacitor : hint_range(0.0, 1.0) = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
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
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	if (r > 1.0) {
		COLOR = vec4(0.0);
	} else {
		float ang = atan(c.y, c.x);
		// Deep dark recessed reactor glass base
		vec3 bg = vec3(0.04, 0.05, 0.08);

		// Animated liquid meniscus surface level (y=1.0 is bottom, y=0.0 is top)
		float wave = sin(UV.x * 14.0 + TIME * 4.2) * 0.025 + sin(UV.x * 26.0 - TIME * 3.1) * 0.012;
		float level_y = 1.0 - fill_ratio;
		float liquid = smoothstep(level_y - 0.03, level_y + 0.03, UV.y + wave);

		// Swirling vortex plasma inside liquid
		vec2 sw = vec2(cos(ang + r * 3.2 - TIME * 1.9), sin(ang + r * 3.2 - TIME * 1.9)) * r;
		float n1 = noise2(sw * 4.0 + vec2(TIME * 0.4, -TIME * 0.9));
		float n2 = noise2(UV * 8.0 + vec2(0.0, TIME * 1.6));
		float plasma = n1 * 0.65 + n2 * 0.35;

		vec3 base_c = overdrive > 0.5 ? vec3(1.55, 0.24, 0.14) : core_color.rgb;
		vec3 hot_c = overdrive > 0.5 ? vec3(1.85, 1.05, 0.26) : (core_color.rgb * 1.45 + vec3(0.32, 0.30, 0.28));
		vec3 liq_col = mix(base_c * 0.45, hot_c, smoothstep(0.25, 0.85, plasma));

		// Bright glowing top meniscus line
		float meniscus = exp(-pow((UV.y + wave - level_y) * 28.0, 2.0)) * step(0.04, fill_ratio) * step(fill_ratio, 0.98);
		liq_col += hot_c * meniscus * 1.25;

		// Subtle rising bubbles
		float bubble = smoothstep(0.84, 0.96, noise2(vec2(UV.x * 12.0, UV.y * 10.0 + TIME * 2.2)));
		liq_col += vec3(1.2, 1.2, 1.2) * bubble * liquid * 0.28;

		vec3 col = mix(bg, liq_col, liquid);

		// Capacitor golden electric arc ring
		if (capacitor > 0.01) {
			float arc = smoothstep(0.62, 0.78, r) * (1.0 - smoothstep(0.80, 0.94, r));
			float spark = pow(abs(sin(ang * 5.0 + TIME * 8.0)), 6.0);
			col += vec3(1.8, 1.35, 0.35) * arc * (0.35 + spark * 0.9) * capacitor;
		}

		// Curved glass specular highlight & inner rim vignette
		float inner_ao = smoothstep(0.55, 1.0, r);
		col *= mix(1.0, 0.38, inner_ao);
		vec2 spec_d = UV - vec2(0.36, 0.28);
		float spec = exp(-dot(spec_d, spec_d) * 26.0);
		col += vec3(0.65, 0.72, 0.80) * spec * 0.26;

		float alpha = smoothstep(1.0, 0.92, r);
		COLOR = vec4(col, alpha) * v_modulate;
	}
}
