// Água com ondas: deslocamento no vértice e normal calculada por pixel.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 cor_funda : source_color = vec3(0.02, 0.17, 0.23);
uniform vec3 cor_ceu : source_color = vec3(0.55, 0.72, 0.85);
uniform float altura_onda = 0.11;
uniform float correnteza = 0.0;

varying vec3 mundo;

// soma de três ondas: x = altura, yz = inclinação
vec3 ondas(vec2 p, float t) {
	vec3 r = vec3(0.0);
	vec2 d[3] = vec2[](vec2(0.8, 0.6), vec2(-0.4, 0.92), vec2(0.99, -0.14));
	float f[3] = float[](0.42, 0.77, 1.9);
	float a[3] = float[](1.0, 0.5, 0.18);
	for (int i = 0; i < 3; i++) {
		float fase = dot(d[i], p) * f[i] + t * sqrt(9.8 * f[i]) * 0.55;
		r.x += sin(fase) * a[i];
		r.yz += d[i] * cos(fase) * a[i] * f[i];
	}
	return r * altura_onda;
}

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += ondas(mundo.xz, TIME).x;
}

void fragment() {
	vec2 p = mundo.xz - UV * TIME * correnteza;
	vec3 o = ondas(p, TIME);
	vec3 fina = ondas(p * 3.7 + vec2(11.0), TIME * 1.6);
	vec3 n = normalize(vec3(-o.y - fina.y * 0.6, 1.0, -o.z - fina.z * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(cor_funda, cor_ceu * 0.8, fresnel);
	ROUGHNESS = 0.07;
	SPECULAR = 0.6;
	ALPHA = mix(0.72, 0.97, fresnel);
}
