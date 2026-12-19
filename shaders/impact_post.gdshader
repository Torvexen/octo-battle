shader_type canvas_item;
render_mode unshaded;
// Conditional full-screen impact post-FX pass for GL Compatibility (Desktop + WebGL2 + Mobile).
// Supports up to 2 underwater shockwave refraction rings, radial chromatic aberration,
// stylized anime impact frames (B&W / inverted / tinted), and edge vignette.
// Kept hidden (visible = false) by BattleArena whenever all effect strengths are zero.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform vec2 shock1_center = vec2(0.5, 0.5);
uniform float shock1_radius = 0.0;
uniform float shock1_strength = 0.0;
uniform float shock1_width = 0.08;

uniform vec2 shock2_center = vec2(0.5, 0.5);
uniform float shock2_radius = 0.0;
uniform float shock2_strength = 0.0;
uniform float shock2_width = 0.08;

uniform float chroma_strength : hint_range(0.0, 0.025) = 0.0;
uniform float impact_amount : hint_range(0.0, 1.0) = 0.0;
uniform float impact_invert : hint_range(0.0, 1.0) = 0.0;
uniform vec4 impact_tint : source_color = vec4(1.0, 0.85, 0.35, 1.0);
uniform float vignette_strength : hint_range(0.0, 0.85) = 0.0;

vec2 compute_shock_offset(vec2 uv, vec2 center, float radius, float strength, float width, float aspect) {
	if (strength <= 0.0001 || width <= 0.0001) {
		return vec2(0.0);
	}
	vec2 delta = uv - center;
	vec2 scaled = vec2(delta.x * aspect, delta.y);
	float dist = length(scaled);
	float band = abs(dist - radius) / width;
	if (band >= 1.0) {
		return vec2(0.0);
	}
	float ring = cos(band * 1.5707963);
	ring *= ring;
	vec2 dir = (dist > 0.0001) ? (scaled / dist) : vec2(0.0);
	vec2 edge_fade = smoothstep(vec2(0.0), vec2(0.04), uv) * smoothstep(vec2(1.0), vec2(0.96), uv);
	float mask = ring * edge_fade.x * edge_fade.y;
	return vec2(dir.x / max(aspect, 0.1), dir.y) * (strength * mask);
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.00001);
	vec2 uv = SCREEN_UV;
	uv -= compute_shock_offset(uv, shock1_center, shock1_radius, shock1_strength, shock1_width, aspect);
	uv -= compute_shock_offset(uv, shock2_center, shock2_radius, shock2_strength, shock2_width, aspect);
	uv = clamp(uv, vec2(0.001), vec2(0.999));

	vec3 rgb;
	if (chroma_strength > 0.0002) {
		vec2 c_dir = normalize((SCREEN_UV - vec2(0.5)) + vec2(0.0001, 0.0));
		float r = textureLod(screen_texture, clamp(uv + c_dir * chroma_strength, vec2(0.001), vec2(0.999)), 0.0).r;
		float g = textureLod(screen_texture, uv, 0.0).g;
		float b = textureLod(screen_texture, clamp(uv - c_dir * chroma_strength, vec2(0.001), vec2(0.999)), 0.0).b;
		rgb = vec3(r, g, b);
	} else {
		rgb = textureLod(screen_texture, uv, 0.0).rgb;
	}

	if (impact_amount > 0.001) {
		float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
		float bw = smoothstep(0.32, 0.62, luma);
		bw = mix(bw, 1.0 - bw, impact_invert);
		vec3 dark_col = vec3(0.02, 0.03, 0.07);
		vec3 light_col = mix(vec3(0.98, 0.99, 1.0), impact_tint.rgb, 0.42);
		vec3 impact_rgb = mix(dark_col, light_col, bw);
		rgb = mix(rgb, impact_rgb, impact_amount);
	}

	if (vignette_strength > 0.001) {
		float v_dist = length((SCREEN_UV - vec2(0.5)) * vec2(1.15, 1.0));
		float vig = smoothstep(0.45, 0.95, v_dist);
		rgb *= (1.0 - vig * vignette_strength);
	}

	COLOR = vec4(rgb, 1.0);
}
