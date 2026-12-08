shader_type canvas_item;
// Animated underwater sunlight caustics and soft god-ray shimmer overlay.
// Compatible with Godot 4.2 - 4.7+ (GL Compatibility & Forward+).

uniform vec4 tint_color : source_color = vec4(0.45, 0.95, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.22;
uniform float ray_intensity : hint_range(0.0, 1.0) = 0.16;
uniform float speed : hint_range(0.1, 3.0) = 0.85;

float caustic_layer(vec2 uv, float t) {
	vec2 p = uv * 6.5;
	float w1 = sin(p.x * 1.4 + t * 1.3 + sin(p.y * 1.6 - t * 0.9));
	float w2 = cos(p.y * 1.8 - t * 1.1 + cos(p.x * 1.3 + t * 1.2));
	float w3 = sin((p.x + p.y) * 1.2 + t * 0.8);
	float v = abs(w1 + w2 + w3) * 0.333;
	return pow(clamp(1.0 - v, 0.0, 1.0), 4.0);
}

void fragment() {
	float t = TIME * speed;
	vec2 uv = UV;

	// Dual-layer animated underwater caustic web
	float c1 = caustic_layer(uv + vec2(t * 0.03, -t * 0.02), t);
	float c2 = caustic_layer(uv * 1.35 + vec2(-t * 0.025, t * 0.018), t * 1.2 + 2.1);
	float caustics = clamp((c1 + c2) * 0.65, 0.0, 1.0);

	// Diagonal shimmering god-rays strongest near the surface, softly fading downward
	float slant = uv.x * 9.0 - uv.y * 2.4;
	float rays = pow(0.5 + 0.5 * sin(slant + sin(t * 0.65 + uv.x * 2.0) * 0.8), 3.0);
	rays *= pow(0.5 + 0.5 * cos(slant * 0.55 - t * 0.4), 2.0);
	float depth_fade = smoothstep(0.95, 0.05, uv.y);

	// Extra sparkling caustic band along the sandy/stone arena floor (uv.y ~ 0.78..0.96)
	float floor_band = smoothstep(0.70, 0.84, uv.y) * smoothstep(1.02, 0.88, uv.y);
	float total_light = caustics * (0.45 * depth_fade + 0.95 * floor_band) * intensity + rays * depth_fade * ray_intensity;

	COLOR = vec4(tint_color.rgb, clamp(total_light, 0.0, 0.55));
}
