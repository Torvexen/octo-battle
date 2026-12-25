shader_type canvas_item;
// Lightweight GPU underwater current sway for painted kelp, sea fans, and foreground framing.
// Base (UV.y = 1.0) stays anchored while the tip (UV.y = 0.0) sways smoothly and bends on shockwaves.

uniform float sway_amp : hint_range(0.0, 32.0) = 12.0;
uniform float sway_speed : hint_range(0.2, 5.0) = 1.65;
uniform float phase = 0.0;
uniform float blast_push = 0.0;

void vertex() {
	float flex = clamp(1.0 - UV.y, 0.0, 1.0);
	float w = flex * flex;
	float wave = sin(TIME * sway_speed + phase + flex * 2.2) * sway_amp;
	VERTEX.x += (wave + blast_push * 26.0) * w;
	VERTEX.y += abs(blast_push) * 4.0 * w;
}
