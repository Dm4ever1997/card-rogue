shader_type canvas_item;

uniform vec4 weather_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float weather_mix : hint_range(0.0, 0.55) = 0.0;
uniform int weather_idx = 0; // 0=calm, 1=heatwave, 2=rich_oxygen, 3=gale, 4=heavy_gravity, 5=cold_snap, 6=aurora
uniform float weather_overclock : hint_range(0.0, 1.0) = 0.0;
uniform float overdrive_vig : hint_range(0.0, 1.0) = 0.0;
uniform int zone_idx = 1;
uniform vec2 camera_breath = vec2(0.0, 0.0);
uniform float light_ray_strength : hint_range(0.0, 1.0) = 0.35;
uniform vec4 ray_color : source_color = vec4(1.0, 0.78, 0.42, 1.0);

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	// Slight zoom so breathing pan & heat shimmer never reveal edge clamping
	vec2 uv = (UV - vec2(0.5)) * 0.965 + vec2(0.5) + camera_breath * 0.008;

	// Localized rising heat-shimmer distortion (Heatwave, Rich Oxygen, Overdrive, or Smelter zone)
	float heat_amt = 0.0;
	if (weather_idx == 1) {
		heat_amt = 0.0032 + 0.0020 * weather_overclock;
	} else if (overdrive_vig > 0.01) {
		heat_amt = 0.0028 * overdrive_vig;
	} else if (zone_idx == 2) {
		heat_amt = 0.0010;
	}
	if (heat_amt > 0.0001) {
		float heat_mask = smoothstep(0.18, 0.72, uv.y) * (1.0 - smoothstep(0.75, 0.96, uv.y));
		float n_h = sin(uv.y * 42.0 - TIME * 5.2 + noise2(uv * 8.0 + vec2(0.0, -TIME * 1.4)) * 4.0);
		uv.x += n_h * heat_amt * heat_mask;
	}

	// Subtle horizontal wind push distortion during Gale
	if (weather_idx == 3) {
		float g_band = noise2(vec2(uv.x * 3.0 - TIME * 2.8, uv.y * 12.0));
		uv.x += (g_band - 0.5) * (0.0022 + 0.0018 * weather_overclock);
	}

	// Subtle heavy gravity warp pulse near arena floor
	if (weather_idx == 4) {
		vec2 gd = uv - vec2(0.5, 0.58);
		float r = length(gd);
		uv += normalize(gd + vec2(0.0001)) * sin(r * 24.0 - TIME * 2.4) * 0.0012 * (1.0 - smoothstep(0.0, 0.65, r));
	}

	uv = clamp(uv, vec2(0.002), vec2(0.998));
	vec4 tex = texture(TEXTURE, uv);
	vec3 col = mix(tex.rgb, tex.rgb * weather_tint.rgb, weather_mix);

	// Sweeping volumetric overhead god-rays
	float ray_angle = (UV.x - 0.22) * 1.4 + UV.y * 0.62;
	float r1 = sin(ray_angle * 9.0 + TIME * 0.28) * 0.5 + 0.5;
	float r2 = sin(ray_angle * 16.0 - TIME * 0.19 + 1.4) * 0.5 + 0.5;
	float rays = pow(r1 * 0.6 + r2 * 0.4, 3.0) * smoothstep(0.92, 0.05, UV.y);
	float ray_boost = (weather_idx == 1 || weather_idx == 2) ? 1.35 : 1.0;
	col += ray_color.rgb * rays * light_ray_strength * ray_boost * (0.28 + 0.14 * weather_overclock);

	// Undulating Aurora Borealis curtains across upper sky in Aurora weather
	if (weather_idx == 6) {
		float sky_m = smoothstep(0.62, 0.04, UV.y);
		float wave_a = sin(UV.x * 7.5 + TIME * 0.85 + noise2(vec2(UV.x * 3.0, TIME * 0.25)) * 2.5);
		float ribbon_a = exp(-pow((UV.y - (0.20 + 0.07 * wave_a)) * 9.0, 2.0));
		float wave_b = sin(UV.x * 5.2 - TIME * 0.62 + 1.9);
		float ribbon_b = exp(-pow((UV.y - (0.28 + 0.08 * wave_b)) * 11.0, 2.0));
		vec3 c_em = vec3(0.24, 1.38, 1.02);
		vec3 c_mg = vec3(1.28, 0.42, 1.12);
		vec3 aurora_col = c_em * ribbon_a * 0.34 + c_mg * ribbon_b * 0.28;
		col += aurora_col * sky_m * (0.85 + 0.40 * weather_overclock);
	}

	// Frost rime creeping inward along viewport edges in Cold Snap
	vec2 d = UV - vec2(0.5, 0.43);
	float dist = length(d * vec2(1.04, 1.24));
	if (weather_idx == 5) {
		float frost_n = noise2(UV * 18.0 + vec2(0.0, 0.3));
		float rime = smoothstep(0.42, 0.94, dist + frost_n * 0.18);
		vec3 frost_col = vec3(0.62, 0.86, 1.18);
		col = mix(col, frost_col, rime * (0.34 + 0.16 * weather_overclock));
	}

	// Heavy Gravity violet zenith compression glow
	if (weather_idx == 4) {
		float gv = smoothstep(0.18, 0.88, dist);
		col = mix(col, col * vec3(0.76, 0.62, 1.08) + vec3(0.12, 0.05, 0.22), gv * 0.32);
	}

	// Soft atmospheric vignette & seamless bottom shadow gradient into forged dock
	float vig = smoothstep(0.36, 0.98, dist);
	col *= mix(1.0, 0.62, vig);

	// Smooth floor ambient darkening for hand legibility (replaces ugly solid black bar!)
	float dock_fade = smoothstep(0.56, 0.94, UV.y);
	col *= mix(1.0, 0.28, dock_fade);

	// Warm foundry bounce glow along walkway horizon during Heatwave
	if (weather_idx == 1) {
		float bounce = exp(-pow((UV.y - 0.60) * 7.0, 2.0));
		float pulse = 0.78 + 0.22 * sin(TIME * 3.1);
		col += vec3(1.18, 0.42, 0.12) * bounce * (0.14 + 0.10 * weather_overclock) * pulse;
	}

	// Overdrive pulsing crimson furnace vignette
	if (overdrive_vig > 0.001) {
		float od_pulse = 0.65 + 0.35 * sin(TIME * 4.8);
		float od_edge = smoothstep(0.28, 0.88, dist) * overdrive_vig * od_pulse;
		col = mix(col, vec3(1.22, 0.20, 0.12), od_edge * 0.36);
	}

	// Very subtle living furnace light breathing on the mid-ground
	float flicker = 1.0 + sin(TIME * 2.1 + noise2(vec2(TIME * 1.3, 2.0)) * 2.0) * 0.025;
	col *= flicker;

	COLOR = vec4(col, tex.a) * v_modulate;
}
