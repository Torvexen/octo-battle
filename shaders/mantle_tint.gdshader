shader_type canvas_item;
// Single-pass painted mantle shader (WebGL2 & Desktop safe): handles Neon HSV recoloring,
// Champion Gold luminance ramp, pulsing Super Armor glow, Rage tint, and Hit Flash.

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

	COLOR = vec4(rgb, tex.a * COLOR.a * body_alpha);
}
