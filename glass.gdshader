
shader_type spatial;

render_mode blend_mix, depth_prepass_alpha, cull_back;

uniform vec4 glass_color : source_color = vec4(0.32, 0.48, 0.58, 0.42);

uniform float roughness_value : hint_range(0.0, 1.0) = 0.16;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.35;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.8;
uniform float fresnel_strength : hint_range(0.0, 2.0) = 0.65;
uniform float fresnel_power : hint_range(0.1, 8.0) = 3.0;

void fragment() {
    float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
    float fresnel = pow(1.0 - facing, fresnel_power);

    ALBEDO = glass_color.rgb;
    ALPHA = glass_color.a;

    METALLIC = metallic_value;
    ROUGHNESS = roughness_value;
    SPECULAR = reflection_strength;

    EMISSION = vec3(0.12, 0.35, 0.48) * fresnel * fresnel_strength;
}