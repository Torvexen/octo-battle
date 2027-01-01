shader_type canvas_item;
render_mode unshaded;
// Soft volumetric underwater sunbeams descending from the water surface.
// Replaces hard trapezoid polygons with multi-frequency feathered light shafts.

uniform float cam_x = 640.0;
uniform float time = 0.0;
uniform vec4 ray_color : source_color = vec4(0.64, 0.99, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.24;
uniform float climax_heat : hint_range(0.0, 1.0) = 0.0;
uniform float low_gpu = 0.0;

void fragment() {
	vec2 uv = UV;
	// Horizontal parallax is applied directly via the node position in StageDiorama.gd (locked to sky 0.12x).
	float x = uv.x;

	// Skewed diagonal sun-shaft coordinates radiating slightly outward from top center
	float fan = (x - 0.5) / (0.68 + uv.y * 0.55);
	float sway1 = sin(time * 0.36 + fan * 3.2) * 0.03;
	float r1 = pow(max(0.0, sin((fan + sway1) * 14.0)), 3.2);
	float vert_fade = smoothstep(0.0, 0.06, uv.y) * smoothstep(0.96, 0.14, uv.y);

	if (low_gpu > 0.5) {
		float fast_a = r1 * vert_fade * intensity * (1.0 + climax_heat * 0.18);
		COLOR = vec4(ray_color.rgb, clamp(fast_a, 0.0, 0.38));
	} else {
		float sway2 = cos(time * 0.24 - fan * 2.1) * 0.02;
		float r2 = pow(max(0.0, sin((fan * 1.45 - sway2) * 19.0 + 1.4)), 4.0);
		float r3 = pow(max(0.0, cos((fan * 0.75 + sway1 * 0.6) * 10.0 + 0.6)), 2.6);

		float rays = clamp(r1 * 0.55 + r2 * 0.40 + r3 * 0.35, 0.0, 1.0);
		float center_boost = exp(-pow((x - 0.5) * 1.85, 2.0)) * 0.65 + 0.35;

		// Gentle shimmering surface highlight ribbon along very top edge
		float surf = exp(-uv.y * 12.0) * (0.45 + 0.55 * sin(x * 24.0 + time * 1.8)) * 0.32;

		float alpha = (rays * vert_fade * center_boost * intensity + surf * intensity) * (1.0 + climax_heat * 0.20);
		COLOR = vec4(ray_color.rgb, clamp(alpha, 0.0, 0.42));
	}
}
