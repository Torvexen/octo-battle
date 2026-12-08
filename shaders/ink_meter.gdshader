shader_type canvas_item;
// Animated liquid-ink wave shader for the 8-Arm Super / Ink meter.

uniform vec4 color_a : source_color = vec4(0.0, 0.85, 1.0, 1.0);
uniform vec4 color_b : source_color = vec4(0.35, 0.25, 0.95, 1.0);
uniform vec4 full_color : source_color = vec4(1.0, 0.84, 0.25, 1.0);
uniform float fill_ratio : hint_range(0.0, 1.0) = 0.5;
uniform float align_right : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float x = mix(UV.x, 1.0 - UV.x, align_right);
	float wave = sin(UV.y * 12.0 + TIME * 6.5) * 0.012 + cos(UV.x * 16.0 - TIME * 4.5) * 0.008;
	float edge = fill_ratio + wave * step(0.01, fill_ratio) * step(fill_ratio, 0.99);

	if (x > edge) {
		COLOR = vec4(0.06, 0.10, 0.20, 0.92);
	} else {
		float swirl = 0.5 + 0.5 * sin(UV.x * 14.0 - TIME * 5.0 + sin(UV.y * 7.0 + TIME * 3.0));
		vec3 col = mix(color_b.rgb, color_a.rgb, swirl);
		if (fill_ratio >= 0.995) {
			float pulse = 0.5 + 0.5 * sin(TIME * 11.0 + UV.x * 8.0);
			col = mix(col, full_color.rgb, 0.45 + 0.45 * pulse);
		}
		// Glossy upper highlight bar + glowing front crest
		float top_shine = smoothstep(0.45, 0.0, UV.y) * 0.28;
		float crest = smoothstep(0.04, 0.0, abs(x - edge)) * 0.55;
		col += vec3(top_shine + crest);
		COLOR = vec4(col, 1.0);
	}
}
