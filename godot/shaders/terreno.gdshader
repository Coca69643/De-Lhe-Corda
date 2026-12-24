// Chão PBR: cinco texturas CC0 misturadas pelos pesos na cor do vértice
// (R areia, G grama, B rocha, A lama; o que sobra é o chão da mata).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D sand_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_n : hint_normal, repeat_enable;
uniform sampler2D grass_n : hint_normal, repeat_enable;
uniform sampler2D forest_n : hint_normal, repeat_enable;
uniform sampler2D mud_n : hint_normal, repeat_enable;
uniform sampler2D rock_n : hint_normal, repeat_enable;

varying vec3 mundo;
varying vec3 normal_mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = NORMAL;
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec4 p = COLOR;
	float mata = clamp(1.0 - p.r - p.g - p.b - p.a, 0.0, 1.0);
	vec2 uv = mundo.xz * 0.28;
	// rocha em encosta: projeta de lado para não esticar
	vec3 lados = abs(normalize(normal_mundo));
	vec2 uv_rocha = lados.y > 0.75 ? uv * 0.6
			: (lados.x > lados.z ? mundo.zy : mundo.xy) * 0.18;
	vec3 cor = texture(sand_d, uv).rgb * p.r * 1.25
			+ texture(grass_d, uv * 1.3).rgb * p.g
			+ texture(forest_d, uv).rgb * mata
			+ texture(mud_d, uv).rgb * p.a
			+ texture(rock_d, uv_rocha).rgb * p.b;
	float soma = max(p.r + p.g + p.b + p.a + mata, 0.001);
	// variação larga para quebrar a repetição
	float mancha = 0.9 + 0.1 * sin(mundo.x * 0.07) * sin(mundo.z * 0.053 + mundo.x * 0.02);
	// areia e lama molhadas junto da água do mar
	float molhado = 1.0 - smoothstep(0.02, 0.35, mundo.y);
	ALBEDO = cor / soma * mancha * (1.0 - 0.35 * molhado);
	NORMAL_MAP = (texture(sand_n, uv).rgb * p.r
			+ texture(grass_n, uv * 1.3).rgb * p.g
			+ texture(forest_n, uv).rgb * mata
			+ texture(mud_n, uv).rgb * p.a
			+ texture(rock_n, uv_rocha).rgb * p.b) / soma;
	ROUGHNESS = mix(0.95, 0.35, molhado);
}
