shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

// Additive volumetric streetlamp light cone (gl_compatibility, zero dynamic PointLights).
// Inactive in daytime; emits warm 2200K sodium-amber glow (#F2A83B) at dusk & night.

global uniform float tod_night_factor;

uniform vec4 cone_color : source_color = vec4(0.9490, 0.6588, 0.2314, 1.0); // #F2A83B
uniform float intensity : hint_range(0.0, 4.0) = 0.75;
uniform float vertical_fade_power : hint_range(0.5, 4.0) = 1.65;
uniform float edge_fade_power : hint_range(0.5, 5.0) = 2.2;

// Fade the additive cone with night level, height and view angle to suggest a pool of light.
void fragment() {
	float night_gain = smoothstep(0.15, 0.75, clamp(tod_night_factor, 0.0, 1.0));

	// Soft top-cap entry (UV.y near 0) and smooth ground dissipation (UV.y -> 1)
	float top_soften = smoothstep(0.0, 0.08, UV.y);
	float v_falloff = pow(clamp(1.0 - UV.y, 0.0, 1.0), vertical_fade_power) * top_soften;

	// Grazing-angle radial fade so cone silhouette edges never appear sharp
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_fade = pow(clamp(ndotv, 0.0, 1.0), edge_fade_power);

	float alpha = clamp(night_gain * v_falloff * edge_fade, 0.0, 1.0) * 0.30;
	ALBEDO = cone_color.rgb * intensity * night_gain * 0.30;
	ALPHA = alpha;
}
