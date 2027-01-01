shader_type canvas_item;
// Single-pass painted mantle shader (WebGL2 & Desktop safe): handles elastic hydrostatic breathing,
// anticipation shear, impact wobble, species-specific secondary accessory motion (headbands, flames,
// crests, dumbo ears), Neon HSV recoloring, Champion Gold ramp, and Armor/Rage/Hit Flash overlays.

uniform int palette_mode = 0; // 0 = original, 1 = alt HSV shift, 2 = champion gold
uniform float hue_shift = 0.0;
uniform float sat_mult = 1.0;
uniform float val_mult = 1.0;
uniform vec4 alt_tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alt_tint_mix = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_amount = 0.0;
uniform float armor_amount = 0.0;
uniform float rage_amount = 0.0;
uniform float body_alpha = 1.0;
uniform vec4 rim_color : source_color = vec4(0.75, 0.94, 1.0, 1.0);
uniform float rim_strength = 0.0;
uniform float outline_strength = 0.0;
uniform vec4 outline_color : source_color = vec4(0.08, 0.04, 0.14, 1.0);
uniform float caustic_strength = 0.0;
uniform vec4 stage_light_color : source_color = vec4(0.45, 0.92, 1.0, 1.0);

// Living tissue & secondary accessory animation uniforms (collar at UV.y >= 0.86 remains locked)
uniform float breath_phase = 0.0;
uniform float breath_amp = 0.014;
uniform float shear_x = 0.0;
uniform float wobble_amt = 0.0;
uniform float sway_time = 0.0;
uniform float sway_vel = 0.0;
uniform float crest_flare = 0.0;
uniform vec4 sway_zone = vec4(0.36, 0.42, 0.016, 0.0); // x=left cutoff, y=top cutoff, z=amp, w=mode

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec2 uv = UV;
	// Lock lower neck collar completely so arms and webbing never separate during breathing or impact,
	// and taper UV displacement smoothly near the sprite quad edges so tall wave crests, crowns, and ribbons never clip.
	float dome_w = smoothstep(0.86, 0.42, uv.y);
	float edge_guard = smoothstep(0.015, 0.16, uv.y) * smoothstep(0.015, 0.14, uv.x) * smoothstep(0.985, 0.86, uv.x);
	float flare = clamp(crest_flare, 0.0, 1.0);

	// Hydrostatic dome breathing pulse + Super/Rage crest puff + anticipation shear + impact jelly wobble.
	float b_wave = (sin(breath_phase) * breath_amp + flare * 0.014) * dome_w * edge_guard;
	uv -= (uv - vec2(0.52, 0.50)) * b_wave;
	uv.x -= shear_x * dome_w * edge_guard;
	uv.x += wobble_amt * 0.018 * sin(uv.y * 16.0 - sway_time * 34.0) * dome_w * edge_guard;

	// Species-specific secondary accessory motion (0=tails, 1=crest/flames, 2=ears, 3=electric, 4=rigid).
	int mode = int(sway_zone.w + 0.5);
	float amp = sway_zone.z * (1.0 + flare * 0.70);
	if (mode == 0) {
		float left_w = smoothstep(sway_zone.x, 0.10, uv.x) * smoothstep(0.92, 0.50, uv.y) * edge_guard;
		uv.y += left_w * (amp * sin(uv.x * 18.0 + sway_time * 7.5) - flare * 0.012);
		uv.x += left_w * (sway_vel * 0.014 + amp * 0.40 * cos(uv.y * 14.0 - sway_time * 6.0) + flare * 0.014);
	} else if (mode == 1) {
		float crest_w = max(smoothstep(sway_zone.y, 0.10, uv.y), smoothstep(sway_zone.x, 0.12, uv.x) * smoothstep(0.84, 0.40, uv.y)) * edge_guard;
		uv.x += crest_w * (amp * 0.85 * sin(uv.y * 16.0 + sway_time * 9.0) + sway_vel * 0.012);
		uv.y += crest_w * (amp * 0.60 * cos(uv.x * 15.0 - sway_time * 8.0) + flare * 0.016);
	} else if (mode == 2) {
		float ear_w = (smoothstep(0.34, 0.12, uv.x) + smoothstep(0.76, 0.92, uv.x)) * smoothstep(0.76, 0.30, uv.y) * edge_guard;
		uv.y += ear_w * (amp * sin(sway_time * 6.2 + uv.x * 8.0) + flare * 0.022);
		uv.x -= (uv.x - 0.50) * ear_w * flare * 0.036;
	} else if (mode == 3) {
		float spark_w = smoothstep(0.34, 0.12, uv.y) * edge_guard;
		uv.y += spark_w * (amp * sin(uv.x * 28.0 + sway_time * 28.0) + flare * 0.016);
	} else if (mode == 4 && flare > 0.02) {
		float crown_w = smoothstep(0.45, 0.12, uv.y) * edge_guard;
		uv.y += crown_w * flare * 0.014;
		uv.x += crown_w * flare * 0.008 * sin(sway_time * 26.0 + uv.y * 14.0);
	}

	if (uv.x < 0.004 || uv.x > 0.996 || uv.y < 0.004 || uv.y > 0.996) {
		discard;
	}

	vec4 tex = texture(TEXTURE, uv);
	if (tex.a <= 0.01) {
		discard;
	}

	vec3 rgb = tex.rgb * COLOR.rgb;
	float base_v = max(rgb.r, max(rgb.g, rgb.b));

	// Palette slot 1 (Neon HSV hue shift) vs slot 2-4 (Champion Gold / Abyss / Ghost ramps).
	// Skip rgb2hsv completely for default palette_mode == 0 to cut per-pixel mobile GPU ALU.
	if (palette_mode != 0) {
		vec3 hsv = rgb2hsv(rgb);
		// Preserve neutral dark ink outlines and pure sclera/specular highlights while recoloring pigments cleanly.
		float color_mask = smoothstep(0.14, 0.34, hsv.y) * smoothstep(0.16, 0.32, hsv.z);
		if (palette_mode == 1) {
			vec3 shifted_hsv = vec3(fract(hsv.x + hue_shift), clamp(hsv.y * sat_mult, 0.0, 1.0), clamp(hsv.z * val_mult, 0.0, 1.0));
			vec3 shifted_rgb = hsv2rgb(shifted_hsv);
			shifted_rgb = mix(shifted_rgb, shifted_rgb * alt_tint_color.rgb * 1.35, alt_tint_mix);
			rgb = mix(rgb, shifted_rgb, color_mask);
		} else if (palette_mode == 2) {
			float lum = clamp(dot(rgb, vec3(0.299, 0.587, 0.114)) * 1.18, 0.0, 1.0);
			vec3 gold_shadow = vec3(0.48, 0.26, 0.05);
			vec3 gold_bright = vec3(1.0, 0.88, 0.34);
			vec3 gold_tone = mix(gold_shadow, gold_bright, lum);
			float warm_mask = smoothstep(0.10, 0.26, hsv.z);
			rgb = mix(rgb, gold_tone, color_mask * warm_mask * 0.86);
		} else if (palette_mode == 3) {
			float lum3 = clamp(dot(rgb, vec3(0.299, 0.587, 0.114)) * 1.15, 0.0, 1.0);
			vec3 abyss_lo = vec3(0.08, 0.06, 0.24);
			vec3 abyss_mid = vec3(0.42, 0.16, 0.85);
			vec3 abyss_hi = vec3(0.16, 0.94, 1.0);
			vec3 abyss_col = mix(abyss_lo, abyss_mid, smoothstep(0.0, 0.55, lum3));
			abyss_col = mix(abyss_col, abyss_hi, smoothstep(0.55, 1.0, lum3));
			rgb = mix(rgb, abyss_col, color_mask * 0.88);
		} else if (palette_mode == 4) {
			float lum4 = clamp(dot(rgb, vec3(0.299, 0.587, 0.114)) * 1.18, 0.0, 1.0);
			vec3 ghost_lo = vec3(0.28, 0.36, 0.46);
			vec3 ghost_mid = vec3(0.68, 0.92, 0.90);
			vec3 ghost_hi = vec3(1.0, 0.86, 0.90);
			vec3 ghost_col = mix(ghost_lo, ghost_mid, smoothstep(0.0, 0.55, lum4));
			ghost_col = mix(ghost_col, ghost_hi, smoothstep(0.55, 1.0, lum4));
			rgb = mix(rgb, ghost_col, color_mask * 0.84);
		}
	}

	// Combat status overlays (pulsing Anchor/Armor sheen, Deep Rage glow, Hit Flash).
	if (armor_amount > 0.01) {
		vec3 gold_armor = vec3(1.0, 0.86, 0.30) * (0.72 + 0.28 * sin(TIME * 20.0));
		rgb = mix(rgb, gold_armor, clamp(armor_amount * 0.42, 0.0, 0.48));
	}
	if (rage_amount > 0.01) {
		rgb = mix(rgb, vec3(1.0, 0.28, 0.22), clamp(rage_amount * 0.24, 0.0, 0.32));
	}
	if (flash_amount > 0.01) {
		rgb = mix(rgb, flash_color.rgb, clamp(flash_amount, 0.0, 0.90));
	}

	// Subtle cohesive aquatic volume shading (upper dome specular lift + lower collar shadow depth).
	float dome_hi = smoothstep(0.56, 0.18, uv.y) * smoothstep(0.14, 0.36, base_v) * 0.055;
	float collar_sh = smoothstep(0.68, 0.94, uv.y) * 0.12;
	rgb = rgb * (1.0 - collar_sh) + vec3(dome_hi);

	// Directional underwater caustic shimmer across the upper mantle dome.
	if (caustic_strength > 0.001) {
		float c_mask = smoothstep(0.64, 0.08, uv.y) * smoothstep(0.10, 0.35, base_v);
		float w1 = sin(uv.x * 13.0 + uv.y * 7.0 + TIME * 2.2);
		float w2 = sin(uv.x * 9.0 - uv.y * 11.0 - TIME * 1.7 + 1.4);
		float caustic = pow(clamp((w1 * w2) * 0.5 + 0.5, 0.0, 1.0), 3.0);
		rgb += stage_light_color.rgb * caustic * c_mask * caustic_strength;
	}

	// Crisp unified comic contour outline + underwater rim-light figure-ground pop (Desktop & Web).
	float eff_rim_str = rim_strength + flare * 0.24;
	if (eff_rim_str > 0.01 || outline_strength > 0.01) {
		vec2 px = TEXTURE_PIXEL_SIZE * 2.5;
		float a_l = texture(TEXTURE, uv + vec2(-px.x, 0.0)).a;
		float a_r = texture(TEXTURE, uv + vec2(px.x, 0.0)).a;
		float a_u = texture(TEXTURE, uv + vec2(0.0, -px.y)).a;
		float a_d = texture(TEXTURE, uv + vec2(0.0, px.y)).a;
		float min_a = min(min(a_l, a_r), min(a_u, a_d));
		float outer_contour = smoothstep(0.62, 0.08, min_a) * smoothstep(0.95, 0.78, uv.y);
		if (outline_strength > 0.01) {
			rgb = mix(rgb, outline_color.rgb, outer_contour * outline_strength);
		}
		if (eff_rim_str > 0.01) {
			float upper_bias = smoothstep(0.88, 0.16, uv.y);
			float inner_rim = smoothstep(0.06, 0.82, clamp(1.0 - min_a, 0.0, 1.0)) * (0.45 + 0.55 * upper_bias);
			rgb += rim_color.rgb * inner_rim * eff_rim_str;
		}
	}

	COLOR = vec4(rgb, tex.a * COLOR.a * body_alpha);
}
