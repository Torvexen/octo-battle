shader_type canvas_item;
render_mode unshaded;
// Desktop CanvasGroup post-pass shader: applies a crisp 8-tap silhouette outline,
// top-left underwater rim highlight, lower-right shadow depth, and combat status overlays.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform vec4 outline_color : source_color = vec4(0.08, 0.06, 0.14, 1.0);
uniform float outline_px : hint_range(0.5, 6.0) = 2.7;
uniform vec4 rim_color : source_color = vec4(0.55, 0.96, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.42;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float rage_amount : hint_range(0.0, 1.0) = 0.0;
uniform float armor_amount : hint_range(0.0, 1.0) = 0.0;
uniform float body_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 c = textureLod(screen_texture, SCREEN_UV, 0.0);
	vec3 rgb = (c.a > 0.0001) ? (c.rgb / c.a) : vec3(0.0);

	float aspect = SCREEN_PIXEL_SIZE.x / max(SCREEN_PIXEL_SIZE.y, 0.00001);
	vec2 unit = vec2(aspect, 1.0) * (outline_px / 720.0);

	float a0 = textureLod(screen_texture, SCREEN_UV + vec2(1.0, 0.0) * unit, 0.0).a;
	float a1 = textureLod(screen_texture, SCREEN_UV + vec2(-1.0, 0.0) * unit, 0.0).a;
	float a2 = textureLod(screen_texture, SCREEN_UV + vec2(0.0, 1.0) * unit, 0.0).a;
	float a3 = textureLod(screen_texture, SCREEN_UV + vec2(0.0, -1.0) * unit, 0.0).a;
	float a4 = textureLod(screen_texture, SCREEN_UV + vec2(0.707, 0.707) * unit, 0.0).a;
	float a5 = textureLod(screen_texture, SCREEN_UV + vec2(-0.707, 0.707) * unit, 0.0).a;
	float a6 = textureLod(screen_texture, SCREEN_UV + vec2(0.707, -0.707) * unit, 0.0).a;
	float a7 = textureLod(screen_texture, SCREEN_UV + vec2(-0.707, -0.707) * unit, 0.0).a;

	// 8-neighbor silhouette alpha dilation for crisp cel-shaded outline on transparent fringes.
	float max_n_a = max(max(max(a0, a1), max(a2, a3)), max(max(a4, a5), max(a6, a7)));
	float solid_n = smoothstep(0.45, 0.78, max_n_a);
	float out_a = solid_n * (1.0 - smoothstep(0.35, 0.78, c.a)) * outline_color.a;

	// Directional upper-left rim light (tinted gold when Super Armor is active).
	float ul_a = textureLod(screen_texture, SCREEN_UV + vec2(-0.707, -0.707) * unit * 1.15, 0.0).a;
	float u_a = textureLod(screen_texture, SCREEN_UV + vec2(0.0, -1.0) * unit * 1.15, 0.0).a;
	float rim_mask = smoothstep(0.55, 0.85, c.a) * (1.0 - smoothstep(0.15, 0.55, min(ul_a, u_a)));
	float arm_k = clamp(armor_amount, 0.0, 1.0);
	vec3 eff_rim = mix(rim_color.rgb, vec3(1.0, 0.86, 0.28), arm_k);
	float eff_rim_str = mix(rim_strength, 0.85, arm_k);
	rgb = mix(rgb, eff_rim, rim_mask * eff_rim_str);

	// Lower-right shadow edge and combat status tints (Armor / Rage / Hit Flash).
	float dr_a = textureLod(screen_texture, SCREEN_UV + vec2(0.707, 0.707) * unit * 1.35, 0.0).a;
	float dr_mask = smoothstep(0.55, 0.85, c.a) * (1.0 - smoothstep(0.15, 0.55, dr_a));
	rgb *= (1.0 - dr_mask * 0.14);

	rgb = mix(rgb, vec3(1.0, 0.84, 0.30), arm_k * 0.20);
	rgb = mix(rgb, vec3(1.0, 0.36, 0.22), clamp(rage_amount, 0.0, 1.0) * 0.18);
	rgb = mix(rgb, flash_color.rgb, clamp(flash_amount, 0.0, 0.82));
	vec3 base_out = mix(outline_color.rgb, vec3(0.95, 0.72, 0.14), arm_k * 0.65);
	vec3 out_col = mix(base_out, flash_color.rgb, clamp(flash_amount * 0.72, 0.0, 0.72));

	// Composite silhouette over premultiplied outline and apply stealth/KO body alpha.
	float total_a = c.a + out_a * (1.0 - c.a);
	vec3 final_rgb = (total_a > 0.0001)
		? ((rgb * c.a + out_col * out_a * (1.0 - c.a)) / total_a)
		: vec3(0.0);

	COLOR = vec4(final_rgb, total_a * body_alpha);
}
