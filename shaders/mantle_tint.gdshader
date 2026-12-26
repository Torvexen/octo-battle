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

// Living tissue & secondary accessory animation uniforms (collar at UV.y >= 0.86 remains locked)
uniform float breath_phase = 0.0;
uniform float breath_amp = 0.014;
uniform float shear_x = 0.0;
uniform float wobble_amt = 0.0;
uniform float sway_time = 0.0;
uniform float sway_vel = 0.0;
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
	// Lock lower neck collar completely so arms and webbing never separate during breathing or impact.
	float dome_w = smoothstep(0.86, 0.42, uv.y);

	// Hydrostatic dome breathing pulse + anticipation shear + impact jelly wobble.
	float b_wave = sin(breath_phase) * breath_amp * dome_w;
	uv -= (uv - vec2(0.52, 0.50)) * b_wave;
	uv.x -= shear_x * dome_w;
	uv.x += wobble_amt * 0.016 * sin(uv.y * 16.0 - sway_time * 34.0) * dome_w;

	// Species-specific secondary accessory motion (0=tails, 1=crest/flames, 2=ears, 3=electric, 4=rigid).
	int mode = int(sway_zone.w + 0.5);
	float amp = sway_zone.z;
	if (mode == 0) {
		float left_w = smoothstep(sway_zone.x, 0.08, uv.x) * smoothstep(0.92, 0.50, uv.y);
		uv.y += left_w * amp * sin(uv.x * 18.0 + sway_time * 7.5);
		uv.x += left_w * (sway_vel * 0.014 + amp * 0.40 * cos(uv.y * 14.0 - sway_time * 6.0));
	} else if (mode == 1) {
		float crest_w = max(smoothstep(sway_zone.y, 0.08, uv.y), smoothstep(sway_zone.x, 0.10, uv.x) * smoothstep(0.84, 0.40, uv.y));
		uv.x += crest_w * (amp * 0.85 * sin(uv.y * 16.0 + sway_time * 9.0) + sway_vel * 0.012);
		uv.y += crest_w * amp * 0.65 * cos(uv.x * 15.0 - sway_time * 8.0);
	} else if (mode == 2) {
		float ear_w = (smoothstep(0.34, 0.10, uv.x) + smoothstep(0.76, 0.94, uv.x)) * smoothstep(0.76, 0.30, uv.y);
		uv.y += ear_w * amp * sin(sway_time * 6.2 + uv.x * 8.0);
	} else if (mode == 3) {
		float spark_w = smoothstep(0.34, 0.10, uv.y);
		uv.y += spark_w * amp * sin(uv.x * 28.0 + sway_time * 28.0);
	}

	if (uv.x < 0.004 || uv.x > 0.996 || uv.y < 0.004 || uv.y > 0.996) {
		discard;
	}

	vec4 tex = texture(TEXTURE, uv);
	if (tex.a <= 0.01) {
		discard;
	}

	vec3 rgb = tex.rgb * COLOR.rgb;
	vec3 hsv = rgb2hsv(rgb);
	// Preserve neutral dark ink outlines and pure sclera/specular highlights while recoloring pigments cleanly.
	float color_mask = smoothstep(0.14, 0.34, hsv.y) * smoothstep(0.16, 0.32, hsv.z);

	// Palette slot 1 (Neon HSV hue shift) vs slot 2 (Champion Gold luminance gradient).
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

	// Crisp silhouette contour (Web fast-render replacement for CanvasGroup) + rim-light figure-ground pop.
	if (rim_strength > 0.01 || outline_strength > 0.01) {
		vec2 px = TEXTURE_PIXEL_SIZE * 2.6;
		float a_l = texture(TEXTURE, uv + vec2(-px.x, 0.0)).a;
		float a_r = texture(TEXTURE, uv + vec2(px.x, 0.0)).a;
		float a_u = texture(TEXTURE, uv + vec2(0.0, -px.y)).a;
		float a_d = texture(TEXTURE, uv + vec2(0.0, px.y)).a;
		float min_a = min(min(a_l, a_r), min(a_u, a_d));
		float outer_contour = smoothstep(0.58, 0.08, min_a);
		if (outline_strength > 0.01) {
			rgb = mix(rgb, rgb * 0.24, outer_contour * outline_strength);
		}
		if (rim_strength > 0.01) {
			float upper_bias = smoothstep(0.88, 0.16, uv.y);
			float inner_rim = smoothstep(0.06, 0.82, clamp(1.0 - min_a, 0.0, 1.0)) * (0.45 + 0.55 * upper_bias);
			rgb += rim_color.rgb * inner_rim * rim_strength;
		}
	}

	COLOR = vec4(rgb, tex.a * COLOR.a * body_alpha);
}
