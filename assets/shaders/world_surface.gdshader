// Powierzchnie miasta bez UV (scalone siatki CityMeshBuilder): tekstura rzutowana w świecie na płaszczyznę
// ściany, wybierana wg normalnej — ściany boczne („side”, np. fasada), góra („top”, dach albo podłoga)
// i spód („bottom”, strop). Ściany: u wzdłuż ściany, v w dół (rzędy okien równo z wysokością świata).
// Okna fasad świecą losowo: maska emisji × skrót komórki okna. Szum „macro” łamie powtarzalność kafli,
// „grime” przyciemnia ściany przy ziemi, „streaks” dodaje pionowe zacieki na ścianach rzutowanych w świecie,
// „ambient_occlusion” przyciemnia światło otoczenia (wnętrza).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

group_uniforms side;
uniform sampler2D side_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_emission : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec4 side_tint : source_color = vec4(1.0);
// Metry na kafel (szerokość, wysokość) i przesunięcie pionowe kafla (m).
uniform vec2 side_tile = vec2(4.0, 4.0);
uniform float side_offset = 0.0;
uniform float side_roughness : hint_range(0.0, 1.0) = 0.9;
uniform float side_metallic : hint_range(0.0, 1.0) = 0.0;

group_uniforms top;
uniform sampler2D top_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 top_tint : source_color = vec4(1.0);
uniform float top_tile = 4.0;
uniform float top_roughness : hint_range(0.0, 1.0) = 0.9;
uniform float top_metallic : hint_range(0.0, 1.0) = 0.0;

group_uniforms bottom;
uniform sampler2D bottom_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bottom_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 bottom_tint : source_color = vec4(1.0);
uniform float bottom_tile = 4.0;
uniform float bottom_roughness : hint_range(0.0, 1.0) = 0.9;

// Ściany z UV siatki (w metrach, np. okładziny wnętrz z cokołem równo z podłogą) zamiast rzutu w świecie.
uniform bool side_mesh_uv = false;

group_uniforms windows;
// Liczba kolumn okien na kafel (każda kolumna zapala się osobno), szansa na zapalone okno i jasność.
uniform float window_columns = 2.0;
uniform float lit_chance : hint_range(0.0, 1.0) = 0.0;
uniform float emission_energy = 0.0;

group_uniforms detail;
uniform float normal_depth = 1.0;
// Duży szum (tekstura szumu bez szwów) mnoży albedo o ±`macro_strength`.
uniform sampler2D macro_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float macro_strength : hint_range(0.0, 1.0) = 0.0;
uniform float macro_scale = 23.0;
// Ściany ciemnieją ku ziemi: albedo × `grime_min` przy y = 0, pełne od `grime_height`.
uniform float grime_min : hint_range(0.0, 1.0) = 1.0;
uniform float grime_height = 12.0;
// Pionowe zacieki: ten sam szum rozciągnięty w pionie (wąskie pasy, kilkanaście metrów w dół).
uniform float streaks : hint_range(0.0, 1.0) = 0.0;
uniform float ambient_occlusion : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 tangent;
	vec3 binormal;
	vec3 albedo;
	vec3 normal_tex;
	float roughness;
	float metallic = 0.0;
	vec3 emission = vec3(0.0);
	vec2 macro_uv;
	bool own_tbn = true;
	if (n.y > 0.6) {
		vec2 uv = world_pos.xz / top_tile;
		tangent = vec3(1.0, 0.0, 0.0);
		binormal = vec3(0.0, 0.0, -1.0);
		albedo = texture(top_albedo, uv).rgb * top_tint.rgb;
		normal_tex = texture(top_normal, uv).rgb;
		roughness = top_roughness;
		metallic = top_metallic;
		macro_uv = world_pos.xz;
	} else if (n.y < -0.6) {
		vec2 uv = vec2(world_pos.x, -world_pos.z) / bottom_tile;
		tangent = vec3(1.0, 0.0, 0.0);
		binormal = vec3(0.0, 0.0, 1.0);
		albedo = texture(bottom_albedo, uv).rgb * bottom_tint.rgb;
		normal_tex = texture(bottom_normal, uv).rgb;
		roughness = bottom_roughness;
		macro_uv = world_pos.xz;
	} else {
		// „W prawo” patrząc na ścianę z zewnątrz = UP × n.
		vec2 h = normalize(n.xz);
		tangent = vec3(h.y, 0.0, -h.x);
		binormal = vec3(0.0, 1.0, 0.0);
		vec2 uv;
		if (side_mesh_uv) {
			uv = UV / side_tile;
			macro_uv = UV;
			own_tbn = false;
		} else {
			float along = dot(world_pos.xz, tangent.xz);
			uv = vec2(along, side_offset - world_pos.y) / side_tile;
			macro_uv = vec2(along, world_pos.y);
		}
		albedo = texture(side_albedo, uv).rgb * side_tint.rgb;
		if (streaks > 0.0 && !side_mesh_uv) {
			float streak = texture(macro_noise, vec2(macro_uv.x / 2.7, macro_uv.y / 45.0)).r;
			albedo *= 1.0 - streaks * smoothstep(0.5, 0.78, streak);
		}
		normal_tex = texture(side_normal, uv).rgb;
		roughness = side_roughness;
		metallic = side_metallic;
		albedo *= mix(grime_min, 1.0, smoothstep(0.0, grime_height, world_pos.y));
		if (emission_energy > 0.0) {
			vec2 cell = floor(vec2(uv.x * window_columns, uv.y));
			float lit = step(1.0 - lit_chance, hash12(cell + vec2(17.0, 3.0)));
			float warm = hash12(cell + vec2(5.0, 41.0));
			vec3 shade = mix(vec3(1.0), vec3(1.0, 0.78, 0.55), warm * 0.6);
			emission = texture(side_emission, uv).rgb * shade * lit * emission_energy;
		}
	}
	if (macro_strength > 0.0) {
		float macro = texture(macro_noise, macro_uv / macro_scale).r;
		albedo *= 1.0 + (macro - 0.5) * 2.0 * macro_strength;
	}
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	NORMAL_MAP = normal_tex;
	NORMAL_MAP_DEPTH = normal_depth;
	if (own_tbn) {
		TANGENT = normalize(mat3(VIEW_MATRIX) * tangent);
		BINORMAL = normalize(mat3(VIEW_MATRIX) * binormal);
	}
	EMISSION = emission;
	AO = ambient_occlusion;
	AO_LIGHT_AFFECT = 0.0;
}
