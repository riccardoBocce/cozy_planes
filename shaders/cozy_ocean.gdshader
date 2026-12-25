shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, shadows_disabled, skip_vertex_transform;

// Shader oceano leggero stile "Cozy" compatibile con il clipmap di Terrain3D.
// Opaco (zero copie screen_texture/depth_texture) e normali analitiche (zero loop procedurali per pixel).

group_uniforms water;
uniform float sea_level : hint_range(-50.0, 50.0, 0.001) = 5.0;
uniform vec3 deep_color : source_color = vec3(0.08, 0.22, 0.36);
uniform vec3 fresnel_color : source_color = vec3(0.30, 0.58, 0.76);
uniform vec3 foam_color : source_color = vec3(0.88, 0.95, 1.0);
group_uniforms;

group_uniforms waves;
uniform float wave_speed : hint_range(0.0, 8.0) = 1.4;
uniform float wave_height : hint_range(0.0, 4.0) = 0.65;
uniform float wave_scale : hint_range(0.1, 4.0) = 1.0;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.45;
uniform float foam_threshold : hint_range(0.0, 1.0) = 0.78;
uniform float foam_intensity : hint_range(0.0, 1.0) = 0.55;
group_uniforms;

group_uniforms reflections;
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.0;
uniform float base_roughness : hint_range(0.02, 1.0) = 0.14;
uniform float specular_strength : hint_range(0.0, 2.0) = 0.85;
group_uniforms;

// Uniforms impostati automaticamente da Terrain3D (C++)
group_uniforms private_set_by_terrain;
uniform float _mesh_size = 32.0;
uniform float _subdiv = 1.0;
uniform float _vertex_spacing = 4.0;
uniform float _vertex_density = 0.25;
uniform vec3 _target_pos = vec3(0.0, 0.0, 0.0);
uniform vec3 _light_direction = vec3(0.0, 0.766, 0.642);
uniform vec3 _light_color : source_color = vec3(1.0, 1.0, 1.0);
group_uniforms;

varying vec2 v_world_xz;
varying float v_wave_norm;
varying float v_dist;

void vertex() {
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Geomorphing clipmap LOD di Terrain3D (evita cuciture tra LOD adiacenti)
	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(world_v.x - _target_pos.x), abs(world_v.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ?
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(world_v.z * inv_scale, 4.0)) *
			round(mod(world_v.x * inv_scale, 4.0)) * 0.25))) :
		vertex_fract * round((fract(world_v.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	world_v.xz -= shift * scale * vertex_lerp;

	v_world_xz = world_v.xz;
	UV = world_v.xz;

	// Onda leggera su 2 armoniche analitiche
	float t = TIME * wave_speed;
	vec2 p = world_v.xz * (0.04 * wave_scale);
	float w1 = sin(p.x * 1.15 + p.y * 0.45 + t);
	float w2 = sin(-p.x * 0.65 + p.y * 1.35 + t * 1.25);
	float wave_sum = 0.55 * w1 + 0.45 * w2;
	v_wave_norm = wave_sum * 0.5 + 0.5;

	world_v.y = sea_level + wave_sum * wave_height;
	VERTEX = (VIEW_MATRIX * vec4(world_v, 1.0)).xyz;
	v_dist = length(world_v - _target_pos);
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world_xz * wave_scale;

	// Normali analitiche da 3 onde incrociate (nessun campionamento multiplo né hash)
	float ph1 = p.x * 0.11 + p.y * 0.05 + t * 1.1;
	float ph2 = -p.x * 0.07 + p.y * 0.14 + t * 1.35;
	float ph3 = p.x * 0.23 - p.y * 0.19 - t * 1.7;

	float c1 = cos(ph1);
	float c2 = cos(ph2);
	float c3 = cos(ph3);

	// Attenuazione del dettaglio ad alta frequenza in lontananza (evita aliasing/shimmering)
	float detail_fade = 1.0 - smoothstep(180.0, 1200.0, v_dist);
	float ns = normal_strength * (0.25 + 0.75 * detail_fade);

	float dh_dx = (c1 * 0.11 - c2 * 0.07 + c3 * 0.12 * detail_fade) * ns;
	float dh_dz = (c1 * 0.05 + c2 * 0.14 - c3 * 0.10 * detail_fade) * ns;

	vec3 world_normal = normalize(vec3(-dh_dx, 1.0, -dh_dz));
	NORMAL = normalize(mat3(VIEW_MATRIX) * world_normal);

	// Fresnel e colore cozy
	float cos_theta = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - cos_theta, fresnel_power);
	float daytime_mask = smoothstep(0.0, 0.12, _light_direction.y);

	vec3 col = mix(deep_color, fresnel_color, fresnel * 0.85);

	// Leggera schiuma sulle creste d'onda vicine
	float crest = clamp(v_wave_norm + 0.18 * (sin(ph1) + sin(ph2)) * 0.5, 0.0, 1.0);
	float foam = smoothstep(foam_threshold, 1.0, crest) * foam_intensity * detail_fade;
	col = mix(col, foam_color, foam);

	ALBEDO = col;
	ROUGHNESS = mix(base_roughness, 0.55, foam);
	SPECULAR = specular_strength * (0.35 + 0.65 * fresnel) * daytime_mask;
}
