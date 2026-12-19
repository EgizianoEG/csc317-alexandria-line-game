shader_type spatial;
render_mode cull_disabled, shadows_disabled;

// Matte charcoal overhead catenary contact, messenger, and dropper wire ribbon.

uniform vec4 wire_color : source_color = vec4(0.1137, 0.1255, 0.1412, 1.0); // #1D2024
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.42;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.64;

// Set the wire's dark base colour and reflectance so both sides of the ribbon shade alike.
void fragment() {
	ALBEDO = wire_color.rgb;
	METALLIC = metallic_amount;
	ROUGHNESS = roughness_amount;
	SPECULAR = 0.35;
}
