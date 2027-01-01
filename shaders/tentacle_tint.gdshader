shader_type canvas_item;
// Single-pass shader for UV-skinned hand-painted tentacle ribbons (WebGL2 & Desktop safe):
// applies root seam alpha feathering, torso ambient occlusion, Neon HSV recoloring,
// Champion Gold ramp, and Armor/Rage/Hit Flash overlays while passing untextured draws cleanly.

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
uniform float root_fade = 0.0; // UV.x fade width at torso joint (keep 0 inside CanvasGroup to avoid grey fringe)
uniform float ao_min = 0.64;    // Minimum brightness multiplier at torso joint (u = 0)
uniform vec4 rim_color : source_color = vec4(0.75, 0.94, 1.0, 1.0);
uniform float rim_strength = 0.0;
uniform float outline_strength = 0.0;
uniform vec4 outline_color : source_color = vec4(0.08, 0.04, 0.14, 1.0);
uniform float caustic_strength = 0.0;
uniform vec4 stage_light_color : source_color = vec4(0.45, 0.92, 1.0, 1.0);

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
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.01) {
		discard;
	}

	// Only apply palette remap, root fade, and AO to real tentacle sprites (> 8px wide),
	// leaving untextured vector draws (like body core pouch or fallback overlays) un-shifted.
	vec2 tsz = vec2(textureSize(TEXTURE, 0));
	float is_tent = step(8.0, tsz.x);

	vec3 rgb = tex.rgb * COLOR.rgb;
	float out_alpha = tex.a * COLOR.a * body_alpha;

	if (is_tent > 0.5) {
		// Skip rgb2hsv completely for default palette_mode == 0 to cut per-pixel mobile GPU ALU.
		if (palette_mode != 0) {
			vec3 hsv = rgb2hsv(rgb);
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

		// Smoothly feather the root edge, darken the torso joint, and add 3D cylindrical volume shading.
		float root_a = smoothstep(0.0, max(root_fade, 0.001), UV.x);
		float ao = mix(ao_min, 1.0, smoothstep(0.0, 0.24, UV.x));
		rgb *= ao;
		float dorsal_hi = exp(-pow((UV.y - 0.30) / 0.16, 2.0)) * 0.09;
		float ventral_sh = smoothstep(0.56, 0.92, UV.y) * 0.14;
		rgb = rgb * (1.0 - ventral_sh) + vec3(dorsal_hi);
		if (caustic_strength > 0.001) {
			float t_cmask = smoothstep(0.56, 0.08, UV.y) * smoothstep(0.08, 0.28, UV.x);
			float tw1 = sin(UV.x * 14.0 + UV.y * 8.0 + TIME * 2.1);
			float tw2 = sin(UV.x * 10.0 - UV.y * 10.0 - TIME * 1.6 + 1.1);
			float t_caustic = pow(clamp((tw1 * tw2) * 0.5 + 0.5, 0.0, 1.0), 3.0);
			rgb += stage_light_color.rgb * t_caustic * t_cmask * caustic_strength * 0.85;
		}
		if (outline_strength > 0.01) {
			float edge_dark = smoothstep(0.41, 0.50, abs(UV.y - 0.5));
			rgb = mix(rgb, outline_color.rgb, edge_dark * outline_strength);
		}
		if (rim_strength > 0.01) {
			float dorsal_rim = smoothstep(0.24, 0.06, UV.y);
			float tent_edge = smoothstep(0.32, 0.50, abs(UV.y - 0.5));
			rgb += rim_color.rgb * max(tent_edge * 0.65, dorsal_rim) * rim_strength * 0.85;
		}
		out_alpha *= root_a;
	}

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

	COLOR = vec4(rgb, out_alpha);
}
