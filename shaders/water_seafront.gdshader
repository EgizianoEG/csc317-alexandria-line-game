shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Zero-copy opaque Mediterranean seafront shader for gl_compatibility (OpenGL 3.3).
// Shore distance is baked into vertex COLOR.r (0.0 at seawall -> 1.0 at 30 m offshore).

global uniform vec3 tod_sun_dir;
global uniform float tod_night_factor;

uniform vec4 shallow_color : source_color = vec4(0.4863, 0.6392, 0.6392, 1.0); // #7CA3A3
uniform vec4 deep_color : source_color = vec4(0.2824, 0.4784, 0.5098, 1.0);    // #487A82
uniform vec4 foam_color : source_color = vec4(0.92, 0.94, 0.95, 1.0);
uniform vec4 sky_reflect_day : source_color = vec4(0.54, 0.73, 0.87, 1.0);
uniform vec4 sky_reflect_night : source_color = vec4(0.03, 0.05, 0.11, 1.0);
uniform vec4 sun_glint_color : source_color = vec4(1.0, 0.85, 0.60, 1.0);
uniform vec4 moon_glint_color : source_color = vec4(0.55, 0.68, 0.88, 1.0);

uniform float wave_amplitude : hint_range(0.0, 0.5) = 0.11;
uniform float wave_speed : hint_range(0.1, 3.0) = 1.15;
uniform float ripple_scale : hint_range(0.05, 2.0) = 0.32;
uniform float foam_shore_width : hint_range(0.02, 0.6) = 0.24;
uniform float roughness_base : hint_range(0.02, 0.5) = 0.09;

varying float v_shore_depth;
varying float v_wave_crest;
varying vec3 v_world_pos;

// Derive a repeatable scalar from a grid point so adjacent noise cells share corner values.
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Interpolate the four surrounding grid samples to make a continuous noise field.
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Sum three travelling waves with different directions and speeds for the large-scale swell.
float wave_height(vec2 xz, float t) {
	float h = 0.0;
	h += sin(xz.x * 0.19 + xz.y * 0.34 + t * 1.35) * 0.50;
	h += sin(xz.x * -0.27 + xz.y * 0.21 + t * 1.05) * 0.32;
	h += sin(xz.x * 0.52 + xz.y * -0.44 + t * 1.85) * 0.18;
	return h;
}

// Estimate local slopes from neighbouring noise samples to perturb the reflected light.
vec3 ripple_normal(vec2 xz, float t) {
	// Dual scrolling procedural normal layers in world XZ
	vec2 p1 = xz * ripple_scale + vec2(t * 0.22, -t * 0.17);
	vec2 p2 = vec2(xz.x * 0.7 - xz.y * 0.7, xz.x * 0.7 + xz.y * 0.7) * (ripple_scale * 1.85) + vec2(-t * 0.29, t * 0.24);

	float e = 0.08;
	float n1_c = value_noise(p1);
	float n1_x = value_noise(p1 + vec2(e, 0.0));
	float n1_z = value_noise(p1 + vec2(0.0, e));

	float n2_c = value_noise(p2);
	float n2_x = value_noise(p2 + vec2(e, 0.0));
	float n2_z = value_noise(p2 + vec2(0.0, e));

	// Divide each height difference by the sample spacing to approximate the surface gradient.
	float dx = ((n1_x - n1_c) * 0.60 + (n2_x - n2_c) * 0.40) / e;
	float dz = ((n1_z - n1_c) * 0.60 + (n2_z - n2_c) * 0.40) / e;
	return normalize(vec3(-dx * 0.18, 1.0, -dz * 0.18));
}

// Displace the surface and pass shore depth, crest height and world position to the fragment
// stage.
void vertex() {
	v_shore_depth = clamp(COLOR.r, 0.0, 1.0);
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;

	// Dampen displacement slightly right against the seawall so waves lap without severe clipping
	float amp = wave_amplitude * mix(0.28, 1.0, smoothstep(0.0, 0.25, v_shore_depth));
	float h0 = wave_height(world_p.xz, t);
	float hx = wave_height(world_p.xz + vec2(0.35, 0.0), t);
	float hz = wave_height(world_p.xz + vec2(0.0, 0.35), t);

	VERTEX.y += h0 * amp;
	v_wave_crest = clamp(h0 * 0.5 + 0.5, 0.0, 1.0);

	// The negative slopes and an upward component form a normal to the displaced surface.
	vec3 disp_normal = normalize(vec3(-(hx - h0) * amp / 0.35, 1.0, -(hz - h0) * amp / 0.35));
	NORMAL = normalize(mix(NORMAL, disp_normal, 0.85));
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Combine fine ripples, shoreline foam, grazing reflections and directional highlights.
void fragment() {
	float t = TIME * wave_speed;
	float night = clamp(tod_night_factor, 0.0, 1.0);

	// Dual scrolling ripple normal in world space, converted to view space for Godot spatial lighting
	vec3 world_ripple = ripple_normal(v_world_pos.xz, t);
	vec3 world_base_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world_n = normalize(vec3(
		world_base_n.x + world_ripple.x * 0.65,
		max(world_base_n.y, 0.25),
		world_base_n.z + world_ripple.z * 0.65
	));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Coastal turquoise to deeper Mediterranean teal gradient
	float depth_t = smoothstep(0.0, 1.0, v_shore_depth);
	vec3 water_col = mix(shallow_color.rgb, deep_color.rgb, depth_t);
	water_col *= mix(1.0, 0.18, night);

	// Animated surf foam near seawall + subtle offshore crest breakup
	float foam_noise = value_noise(v_world_pos.xz * 0.45 + vec2(t * 0.18, -t * 0.14)) * 0.65
					 + value_noise(v_world_pos.xz * 1.25 - vec2(t * 0.28, t * 0.21)) * 0.35;
	float surf_wave = sin(v_shore_depth * 26.0 - t * 2.1 + foam_noise * 2.4) * 0.5 + 0.5;
	float near_shore = 1.0 - smoothstep(0.0, foam_shore_width, v_shore_depth);
	float shore_foam = near_shore * smoothstep(0.42, 0.82, surf_wave * 0.55 + foam_noise * 0.65);
	float seawall_edge = (1.0 - smoothstep(0.0, 0.045, v_shore_depth)) * smoothstep(0.25, 0.70, foam_noise);
	float whitecap = smoothstep(0.76, 0.96, v_wave_crest) * smoothstep(0.58, 0.86, foam_noise) * 0.45;
	float foam_mask = clamp(max(shore_foam, seawall_edge) + whitecap, 0.0, 1.0);

	vec3 foam_lit = foam_color.rgb * mix(1.0, 0.24, night);
	water_col = mix(water_col, foam_lit, foam_mask);

	// Fresnel sky reflection
	vec3 world_v = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	// As the view approaches a grazing angle, the dot product falls and the sky becomes
	// stronger.
	float fresnel = pow(1.0 - clamp(dot(world_n, world_v), 0.0, 1.0), 4.5);
	vec3 sky_col = mix(sky_reflect_day.rgb, sky_reflect_night.rgb, night);
	water_col = mix(water_col, sky_col, fresnel * (1.0 - foam_mask * 0.75) * 0.68);

	// Sun / Moon glint driven by tod_sun_dir and tod_night_factor
	vec3 safe_sun = (length(tod_sun_dir) > 0.001) ? normalize(tod_sun_dir) : vec3(0.4, 0.6, 0.5);
	vec3 to_sun = (safe_sun.y >= 0.0) ? safe_sun : -safe_sun;
	to_sun = normalize(vec3(to_sun.x, max(to_sun.y, 0.14), to_sun.z));
	vec3 half_vec = normalize(to_sun + world_v);
	float ndoth = max(dot(world_n, half_vec), 0.0);
	float glint_day = pow(ndoth, 180.0) * 1.45 + pow(ndoth, 36.0) * 0.18;
	float glint_night = pow(ndoth, 110.0) * 0.35;
	vec3 glint = mix(sun_glint_color.rgb * glint_day, moon_glint_color.rgb * glint_night, smoothstep(0.35, 0.85, night));
	glint *= (1.0 - foam_mask * 0.85);

	ALBEDO = water_col;
	EMISSION = glint;
	METALLIC = 0.0;
	ROUGHNESS = mix(roughness_base, 0.58, foam_mask);
	SPECULAR = 0.65;
}
