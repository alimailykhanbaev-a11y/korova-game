shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Лёд озера: тёмный и гладкий, внутри белые трещины и пузырьки (привязаны к месту, не плывут),
// у берега светлее и занесён снегом. UV.x — метров до берега (< 0 — на озере). Проломы — по карте hole_tex.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crack_tex : repeat_enable, filter_linear_mipmap_anisotropic;   // расстояние до края ячейки
uniform sampler2D hole_tex : repeat_disable, filter_linear;
uniform bool has_holes = false;
uniform vec2 hole_min = vec2(0.0);
uniform float hole_size = 1.0;
uniform vec4 block_at = vec4(0.0, 0.0, 0.0, -1.0);      // глыба: вокруг лёд толстый, белый

varying vec3 wpos;

float hole(vec2 p) {
	vec2 uv = (p - hole_min) / hole_size;
	return texture(hole_tex, uv).r;
}

// линии трещин: ширина в метрах. w — ширина одного пикселя на льду, чтобы вдали не рябило
float lines(vec2 p, float tile, float width, float px, float lod) {
	float d = textureLod(crack_tex, p / tile, max(lod - log2(tile), 0.0)).r;
	float w = width + px;
	return smoothstep(w, 0.0, d * tile * 0.09) * width / w;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// пузырьки воздуха
float bubbles(vec2 p, float px) {
	vec2 c = floor(p);
	vec2 f = p - c - 0.5;
	float r = hash(c);
	vec2 o = (vec2(hash(c + 7.3), hash(c + 19.1)) - 0.5) * 0.55;
	float rad = mix(0.06, 0.22, hash(c + 3.7));
	float dd = length(f - o);
	return step(0.45, r) * (smoothstep(rad + px, rad - 0.03, dd) * 0.55 + smoothstep(0.04 + px, 0.0, abs(dd - rad)) * 0.45);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float e = UV.x;
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float dist = length(VERTEX);
	float px = dist * 0.0012 / max(vw.y, 0.12);      // размер пикселя на льду, м
	float lod = log2(max(px * 1024.0, 1.0));
	float n1 = texture(noise_tex, wpos.xz * 0.045).r;
	float n2 = texture(noise_tex, wpos.xz * 0.21 + 0.37).r;
	float n3 = texture(noise_tex, wpos.xz * 0.9 + 0.11).r;
	if (e > 1.1 + (n2 - 0.5) * 0.8) {
		discard;
	}
	bool wall = false;
	float wall_d = 0.0;
	float rim = 0.0;
	if (has_holes) {
		float h = hole(wpos.xz);
		rim = smoothstep(0.43, 0.5, h + (n3 - 0.5) * 0.05);
		if (h > 0.5) {
			// в проломе видна толща льда — край на 30 см вглубь
			if (vw.y < 0.02) {
				discard;
			}
			vec2 st = -vw.xz / vw.y;
			for (int i = 1; i <= 14; i++) {
				float d = float(i) / 14.0 * 0.32;
				if (hole(wpos.xz + st * d) < 0.5) {
					wall = true;
					wall_d = d / 0.32;
					break;
				}
			}
			if (!wall) {
				discard;
			}
		}
	}

	if (!FRONT_FACING) {
		ALBEDO = vec3(0.10, 0.34, 0.46);
		EMISSION = vec3(0.02, 0.10, 0.15);
		ROUGHNESS = 0.4;
	} else if (wall) {
		ALBEDO = mix(vec3(0.80, 0.93, 0.98), vec3(0.16, 0.50, 0.64), wall_d) * (0.85 + n3 * 0.3);
		ROUGHNESS = 0.25;
	} else {
		vec3 rd = refract(-vw, vec3(0.0, 1.0, 0.0), 0.76);
		vec2 slope = rd.xz / max(-rd.y, 0.3);
		// цвет толщи: у берега бирюзовый, в глубине почти чёрно-синий
		float depth = smoothstep(0.0, -11.0, e + (n1 - 0.5) * 5.0);
		vec3 col = mix(vec3(0.20, 0.52, 0.62), vec3(0.022, 0.105, 0.165), depth);
		col *= 0.80 + n1 * 0.45;
		// молочная муть пластами
		float milk = smoothstep(0.52, 0.80, texture(noise_tex, (wpos.xz + slope * 0.6) * 0.028 + 0.2).r * 0.75 + n2 * 0.25);
		col = mix(col, vec3(0.30, 0.58, 0.68), milk * 0.55);

		// большие трещины уходят стенками в глубину
		vec2 warp = (vec2(n1, texture(noise_tex, wpos.zx * 0.05 + 0.6).r) - 0.5) * 2.2;
		float keep = smoothstep(0.40, 0.56, texture(noise_tex, wpos.xz * 0.017 + 0.7).r);
		float big = 0.0;
		for (int i = 0; i < 14; i++) {
			float d = float(i) * 0.04;
			float k = exp(-d * 2.6);
			big = max(big, lines(wpos.xz + slope * d + warp, 46.0, 0.045 + 0.02 * n2, px, lod) * k);
		}
		float fine = 0.0;
		for (int i = 0; i < 3; i++) {
			float d = 0.02 + float(i) * 0.12;
			fine = max(fine, lines((wpos.zx + slope.yx * d) * mat2(vec2(0.83, 0.55), vec2(-0.55, 0.83)) + warp * 0.5, 15.0, 0.014, px, lod) * exp(-d * 4.0));
		}
		col = mix(col, vec3(0.74, 0.90, 0.95), big * (0.35 + 0.65 * keep) * 0.85);
		col = mix(col, vec3(0.66, 0.86, 0.93), fine * keep * 0.55);
		// пузырьки гроздьями
		float nest = smoothstep(0.60, 0.72, texture(noise_tex, wpos.xz * 0.033 + 0.45).r) * smoothstep(38.0, 14.0, dist);
		if (nest > 0.01) {
			float b = 0.0;
			for (int i = 0; i < 3; i++) {
				float d = 0.08 + float(i) * 0.16;
				b = max(b, bubbles((wpos.xz + slope * d) * 3.4 + float(i) * 5.3, px * 3.4) * exp(-d * 2.0));
			}
			col = mix(col, vec3(0.78, 0.92, 0.97), b * nest * 0.75);
		}

		// иней, снег и наледь
		float fr = pow(1.0 - clamp(vw.y, 0.0, 1.0), 4.0);
		float bd = block_at.w > 0.0 ? distance(wpos.xz, block_at.xz) : 1e3;
		float thick = smoothstep(block_at.w + 0.5, block_at.w - 0.9, bd + (n2 - 0.5) * 1.6);
		col = mix(col, vec3(0.50, 0.74, 0.82) * (0.8 + n3 * 0.4), thick * 0.75);
		float bank = smoothstep(-3.4, -0.1, e + (n1 - 0.5) * 3.0 + (n2 - 0.5) * 2.2);
		vec2 wind = mat2(vec2(0.9, 0.44), vec2(-0.44, 0.9)) * wpos.xz;
		float drift = texture(noise_tex, wind * vec2(0.009, 0.026) + 0.3).r * 0.7 + texture(noise_tex, wind * vec2(0.06, 0.22)).r * 0.3;
		float snow = smoothstep(0.605, 0.70, drift + (n3 - 0.5) * 0.10);
		snow = max(snow * 0.92, smoothstep(0.35, 0.75, bank + (n3 - 0.5) * 0.25));
		snow = max(snow, thick * smoothstep(0.52, 0.68, n2 + (1.0 - bd / max(block_at.w, 0.1)) * 0.3));
		float frost = smoothstep(0.42, 0.75, n2 * 0.5 + n3 * 0.5) * 0.10 + bank * 0.25;
		col = mix(col, vec3(0.62, 0.80, 0.88), clamp(frost, 0.0, 1.0));
		vec3 snow_c = vec3(0.78, 0.84, 0.93) * (0.93 + n3 * 0.14);
		col = mix(col, vec3(0.80, 0.93, 0.98), rim * 0.6);
		snow *= 1.0 - rim * 0.5;
		ALBEDO = mix(col, snow_c, snow);
		ROUGHNESS = mix(0.09 + n3 * 0.10 + milk * 0.06, 0.85, max(snow, rim * 0.5));
		SPECULAR = mix(0.55, 0.25, snow);
		vec3 nm = texture(noise_normal, wpos.xz * 0.10).xyz * 2.0 - 1.0;
		vec3 wn = normalize(vec3(nm.x * 0.035, 1.0, nm.y * 0.035));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
}
