shader_type canvas_item;

// Living anatomical shader for subdivided 24x32 unit mesh (feet planted at UV.y = 1.0!)
uniform vec2 sprite_size = vec2(180.0, 240.0);
uniform int anim_profile = 1; // 0=417, 1=humanoid, 2=heavy_mech, 3=hovering, 4=obstacle
uniform float anim_phase = 0.0;
uniform float wind_strength = 0.35;
uniform float breathe_amp = 1.0;

uniform float lunge_lean = 0.0;        // -1..1 horizontal upper-body shear anchored at feet
uniform vec2 squash_stretch = vec2(1.0, 1.0); // scale anchored at foot pivot (0.5, 1.0)
uniform float hit_recoil = 0.0;        // 0..1 whip-back + subtle RGB split

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.65, 1.52, 1.30, 1.0);
uniform float burn_amount : hint_range(0.0, 1.0) = 0.0;
uniform float overdrive_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shield_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shield_hit_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_amount : hint_range(0.0, 1.0) = 0.0;
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 element_color : source_color = vec4(0.41, 0.71, 0.91, 1.0);
uniform vec4 zone_rim_color : source_color = vec4(1.0, 0.72, 0.36, 1.0);
uniform float zone_rim_dir = 1.0; // -1 left, +1 right
uniform vec4 zone_bounce_color : source_color = vec4(0.95, 0.45, 0.16, 1.0);
uniform float emissive_boost = 0.55;

varying vec4 v_modulate;
varying vec2 v_orig_uv;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm_noise(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p = p * 2.07 + vec2(13.1, 7.7);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	v_modulate = COLOR;
	v_orig_uv = UV;

	float t = TIME + anim_phase;
	// Foot lock: boots at UV.y near 1.0 stay 100% glued to the deck contact shadow!
	float foot_lock = smoothstep(0.95, 0.68, UV.y);
	float upper_mask = smoothstep(0.82, 0.16, UV.y);
	float dx = 0.0;
	float dy = 0.0;

	if (anim_profile == 0) {
		// 417 protagonist: fighting-stance asymmetric breath + flowing red scarf physics
		float br = pow(0.5 + 0.5 * sin(t * 2.35), 1.5) * breathe_amp;
		float chest_m = smoothstep(0.86, 0.42, UV.y) * smoothstep(0.04, 0.34, UV.y);
		dy -= br * 0.015 * foot_lock + br * 0.010 * chest_m;
		dx += (UV.x - 0.52) * br * 0.022 * chest_m;
		// Subtle head lag & combat sway
		dx += sin(t * 1.18 - 0.5) * 0.008 * smoothstep(0.75, 0.10, UV.y);
		// Independent scarf flutter localized to upper-left cloth region!
		float scarf_mask = smoothstep(0.56, 0.24, UV.x) * smoothstep(0.46, 0.14, UV.y);
		float tip_dist = clamp((0.52 - UV.x) * 2.1, 0.0, 1.0);
		float wave_speed = 4.6 + wind_strength * 4.8;
		float w1 = sin(t * wave_speed - UV.x * 16.0);
		float w2 = sin(t * (wave_speed * 1.65) - UV.x * 26.0 + UV.y * 8.0) * 0.45;
		float gust = (w1 + w2) * (0.024 + 0.022 * wind_strength) * tip_dist * scarf_mask;
		dy += gust;
		dx -= (0.012 * wind_strength + 0.008 * abs(w1)) * tip_dist * scarf_mask;
	} else if (anim_profile == 1) {
		// Humanoid enemies (Riot, Raider, Rail Enforcer, Phase Hunter): menacing guard breath + cloak hem wind
		float br = pow(0.5 + 0.5 * sin(t * 2.05), 1.6) * breathe_amp;
		float torso = smoothstep(0.88, 0.35, UV.y);
		dy -= br * 0.018 * torso;
		dx += (UV.x - 0.50) * br * 0.020 * torso;
		dx += sin(t * 1.05) * 0.009 * upper_mask;
		// Lower cloak/coat hem wind flutter
		float hem = smoothstep(0.55, 0.78, UV.y) * smoothstep(0.96, 0.80, UV.y);
		dx += sin(t * (3.2 + wind_strength * 3.0) + UV.y * 12.0) * 0.008 * (0.5 + wind_strength) * hem;
	} else if (anim_profile == 2) {
		// Heavy machines (Boss Smelter, Sweeper, Steam Walker, Mortar, Hound): legs locked, pressurized piston heave!
		float heave = pow(0.5 + 0.5 * sin(t * 2.6), 2.2) * breathe_amp;
		float chug = sin(t * 22.0) * 0.0020 * smoothstep(0.75, 0.20, UV.y);
		float chassis = smoothstep(0.74, 0.40, UV.y);
		dy -= heave * 0.020 * chassis;
		dx += (UV.x - 0.50) * heave * 0.016 * chassis + chug;
	} else if (anim_profile == 3) {
		// Hovering (Arbiter): smooth figure-8 levitation + flowing lower robes
		float fy = sin(t * 1.9) * 0.024 + sin(t * 3.8) * 0.004;
		float fx = sin(t * 0.95) * 0.012;
		dy += fy;
		dx += fx;
		float robe = smoothstep(0.50, 0.96, UV.y);
		dx += sin(t * (3.4 + wind_strength * 2.2) - UV.y * 9.0) * 0.018 * (0.6 + 0.5 * wind_strength) * robe;
	} else {
		// Obstacles (Barrel / Force Wall): firmly anchored, subtle pressurized throb
		float throb = sin(t * 3.6) * 0.005 * smoothstep(0.85, 0.15, UV.y);
		dx += (UV.x - 0.5) * throb;
		dy -= throb * 0.6;
	}

	// Combat lunge / lean shear anchored at feet (0.0 at UV.y=1.0, full at UV.y=0.0)
	float lean = lunge_lean * 0.18 + hit_recoil * (-0.16);
	dx += lean * foot_lock;
	dy += abs(lean) * 0.04 * foot_lock;

	// Apply squash & stretch cleanly around foot pivot (0.5, 1.0)
	vec2 px_offset = vec2(dx * sprite_size.x, dy * sprite_size.y);
	vec2 base_px = VERTEX * sprite_size;
	vec2 pivot = vec2(0.5 * sprite_size.x, sprite_size.y);
	vec2 scaled = pivot + (base_px - pivot) * squash_stretch;
	VERTEX = scaled + px_offset;
}

void fragment() {
	vec2 uv = v_orig_uv;
	vec4 tex;

	// Subtle impact chromatic aberration split during heavy hit recoil!
	if (hit_recoil > 0.05) {
		float shift = hit_recoil * 0.012;
		float r = texture(TEXTURE, clamp(uv + vec2(shift, 0.0), vec2(0.0), vec2(1.0))).r;
		vec4 mg = texture(TEXTURE, uv);
		float b = texture(TEXTURE, clamp(uv - vec2(shift, 0.0), vec2(0.0), vec2(1.0))).b;
		tex = vec4(r, mg.g, b, mg.a);
	} else {
		tex = texture(TEXTURE, uv);
	}

	if (tex.a <= 0.02) {
		COLOR = vec4(0.0);
	} else {
		// Edge thickness detection for scene-matched directional rim lighting
		vec2 px = TEXTURE_PIXEL_SIZE * 3.2;
		float a_lit = texture(TEXTURE, uv + vec2(px.x * zone_rim_dir, -px.y * 0.5)).a;
		float a_bot = texture(TEXTURE, uv + vec2(0.0, px.y * 1.4)).a;
		float a_l = texture(TEXTURE, uv + vec2(-px.x, 0.0)).a;
		float a_r = texture(TEXTURE, uv + vec2(px.x, 0.0)).a;
		float a_u = texture(TEXTURE, uv + vec2(0.0, -px.y)).a;
		float a_d = texture(TEXTURE, uv + vec2(0.0, px.y)).a;
		float min_nb = min(min(a_l, a_r), min(a_u, a_d));
		float rim_mask = clamp(1.0 - a_lit, 0.0, 1.0);
		float full_edge = clamp(1.0 - min_nb, 0.0, 1.0);

		vec3 col = tex.rgb;

		// Subtle warm/cool ambient integration from the stage floor bounce light (lower 34%)
		float bounce_mask = smoothstep(0.60, 0.98, uv.y) * (1.0 - smoothstep(0.95, 1.0, uv.y));
		col += zone_bounce_color.rgb * bounce_mask * 0.14 * (0.5 + 0.5 * (1.0 - a_bot));

		// Soft foot contact ambient occlusion on very bottom 4%
		float foot_ao = smoothstep(0.93, 1.0, uv.y);
		col *= mix(1.0, 0.72, foot_ao);

		// Directional painterly rim light matching foundry light source (no cheap full neon outline!)
		col += zone_rim_color.rgb * rim_mask * 0.42;

		// Selective HDR emissive glow on already-painted hot orange/amber/gold vents, fires & visors!
		float is_hot = smoothstep(0.68, 0.92, tex.r) * smoothstep(0.26, 0.62, tex.g) * smoothstep(0.25, 0.55, tex.r - tex.b);
		if (is_hot > 0.01 && anim_profile != 1) {
			float em_pulse = 0.78 + 0.36 * sin(TIME * 4.8 + anim_phase * 2.0);
			col += tex.rgb * is_hot * emissive_boost * em_pulse * 1.15;
		} else if (is_hot > 0.01) {
			// Gentle visor glint for humanoids
			float v_pulse = 0.70 + 0.30 * sin(TIME * 3.4 + anim_phase);
			col += tex.rgb * is_hot * emissive_boost * v_pulse * 0.55;
		}

		// Active Overdrive fiery crimson-gold edge heat (pushes HDR > 1.2 for bloom!)
		if (overdrive_amount > 0.01) {
			float od_f = 0.65 + 0.35 * sin(TIME * 9.0 + uv.y * 14.0);
			vec3 od_col = mix(vec3(1.55, 0.25, 0.12), vec3(1.75, 0.92, 0.24), od_f);
			col += od_col * full_edge * overdrive_amount * 0.72;
			col += element_color.rgb * rim_mask * overdrive_amount * 0.28;
		}

		// Subtle elemental sheen on player silhouette edges when energized
		if (anim_profile == 0 && overdrive_amount < 0.01) {
			col += element_color.rgb * full_edge * 0.24;
		}

		// Burning organic flicker along silhouette & lower core
		if (burn_amount > 0.01) {
			float fl = 0.55 + 0.45 * sin(TIME * 12.0 + uv.y * 22.0 + uv.x * 9.0);
			col += vec3(1.85, 0.56, 0.14) * (full_edge * 0.75 + smoothstep(0.55, 0.95, uv.y) * 0.25) * burn_amount * fl;
		}

		// Translucent cyan metallic sheen on shielded units + shield block ripple!
		if (shield_amount > 0.01 || shield_hit_pulse > 0.01) {
			float hex_wave = 0.6 + 0.4 * sin(uv.y * 32.0 - TIME * 4.0);
			col += vec3(0.45, 0.95, 1.55) * full_edge * shield_amount * 0.42 * hex_wave;
			if (shield_hit_pulse > 0.01) {
				float band = 0.5 + 0.5 * sin(uv.y * 44.0 - TIME * 16.0);
				col += vec3(0.55, 1.38, 1.95) * shield_hit_pulse * (0.35 + 0.45 * band + 0.35 * full_edge);
			}
		}

		// Crisp golden hover outline & soft luminous contour (keeps strict z_index = 5 + row!)
		if (hover_amount > 0.01) {
			float hv_pulse = 0.80 + 0.20 * sin(TIME * 5.2 + anim_phase);
			vec3 hv_gold = vec3(1.68, 1.32, 0.52);
			col += hv_gold * full_edge * hover_amount * 0.88 * hv_pulse;
			col += vec3(0.16, 0.12, 0.05) * hover_amount * hv_pulse;
		}

		// Luminance-preserving commercial impact hit flash (keeps linework & armor shading readable!)
		if (flash_amount > 0.005) {
			float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
			vec3 shaded_flash = flash_color.rgb * mix(0.50, 1.15, luma);
			col = mix(col, shaded_flash, flash_amount * 0.72);
			col += flash_color.rgb * full_edge * flash_amount * 0.44;
		}

		// Smooth organic FBM molten-ember death erosion dissolve (zero impact when dissolve_amount <= 0.001)
		float out_alpha = tex.a;
		if (dissolve_amount > 0.001) {
			float n_fbm = fbm_noise(uv * vec2(7.5, 9.5) + vec2(anim_phase * 1.7, 0.0));
			float noise_v = n_fbm * 0.74 + (1.0 - uv.y) * 0.26;
			float burn_band = 0.11;
			float char_band = 0.16;
			if (noise_v < dissolve_amount) {
				out_alpha = 0.0;
			} else if (noise_v < dissolve_amount + burn_band) {
				float edge_t = 1.0 - (noise_v - dissolve_amount) / burn_band;
				vec3 ember_c = mix(vec3(1.85, 0.36, 0.08), vec3(2.35, 1.68, 0.56), edge_t * edge_t);
				col = mix(col, ember_c, 0.90 * edge_t + 0.10);
			} else if (noise_v < dissolve_amount + char_band) {
				float char_t = 1.0 - (noise_v - dissolve_amount - burn_band) / (char_band - burn_band);
				col = mix(col, col * 0.28 + vec3(0.22, 0.06, 0.02), char_t * 0.72);
			}
		}

		COLOR = vec4(col, out_alpha) * v_modulate;
	}
}
