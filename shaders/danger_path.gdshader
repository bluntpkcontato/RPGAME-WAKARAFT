shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Diegetic warnings for swept and travelling attacks (no painted outline):
//   shape 0 = cone (sector at the attacker), 1 = line (from the attacker on).
//   style 0 sweep   - the shadow of the swinging limb fills the sector in the
//                     direction of the swing; wind streaks follow the arc.
//   style 1 charge  - claw furrows dug from the attacker to the end of the run.
//   style 2 swoop   - a flyer's soft shadow stretching along its dive.
//   style 3 aim     - motes flowing along the shot toward where it lands.
//   style 4 beam    - a flickering sighting line from a burning eye.
//   style 5 rupture - glowing cracks racing along the ground.
// Geometry matches enemy._in_shape exactly:
//   cone: q in units of `reach` around the attacker, |angle| <= half_angle.
//   line: along in [-0.5, length], |lateral| <= half_width (metres).

uniform int shape = 0;
uniform int style = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float after : hint_range(0.0, 1.0) = 0.0;   // 0 before the blow, 0..1 fading after
uniform float half_angle = 0.8;
uniform float reach = 3.0;          // cone radius (m)
uniform float line_length = 5.0;   // line length (m)
uniform float half_width = 0.6;    // line half width (m)
uniform vec2 plane_size = vec2(4.0);
uniform float center_along = 2.5;  // line: where the plane centre sits along the line
uniform float flip = 1.0;          // sweep direction (+1 right-to-left, -1 the other way)
uniform vec4 shadow_color : source_color = vec4(0.09, 0.05, 0.05, 0.62);
uniform vec4 glow_color : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform vec4 dust_color : source_color = vec4(0.78, 0.7, 0.58, 1.0);
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// Metres in the plane, x = right, y = forward (-Z).
	vec2 m = (UV - 0.5) * plane_size;
	vec2 q = vec2(m.x, -m.y);
	float t = progress;
	float fade_out = 1.0 - smoothstep(0.0, 1.0, after);
	vec3 col = shadow_color.rgb;
	float alpha = 0.0;

	if (shape == 0) {
		// ---- Cone: sector around the attacker.
		float d = length(q) / reach;
		float ang = atan(q.x, q.y);
		float n = fbm(q * 1.6 + seed);
		float n2 = vnoise(q * 6.0 + seed * 3.0);
		float edge_d = d + (n - 0.5) * 0.12;
		float edge_a = abs(ang) + (n - 0.5) * 0.1;
		float inside = (1.0 - smoothstep(0.92, 1.02, edge_d)) * (1.0 - smoothstep(half_angle - 0.05, half_angle + 0.04, edge_a));
		inside = max(inside, 1.0 - smoothstep(0.12, 0.2, d)); // right at the feet always counts
		// The limb's shadow is drawn across the sector in the swing direction.
		float side = clamp((ang * flip + half_angle) / max(2.0 * half_angle, 0.01), 0.0, 1.0);
		float front = smoothstep(0.02, 0.7, t) * 1.15;
		float filled = 1.0 - smoothstep(front - 0.12, front, side + (n2 - 0.5) * 0.08);
		float dark = shadow_color.a * (0.25 + 0.75 * smoothstep(0.1, 0.9, t));
		float core = mix(1.0, 0.65, d);
		alpha = inside * (0.18 * shadow_color.a + filled * dark * core);
		// Wind streaks along the arc, flowing in the swing direction.
		float arcs = abs(fract(d * 7.0 + n * 0.6) - 0.5);
		float flow = vnoise(vec2(ang * flip * 4.0 - TIME * 3.5, d * 7.0 + seed));
		float wind = (1.0 - smoothstep(0.03, 0.09, arcs)) * smoothstep(0.55, 0.8, flow) * smoothstep(0.3, 0.7, t) * inside;
		col = mix(col, dust_color.rgb, wind * 0.7);
		alpha = max(alpha, wind * 0.4);
		// Grit at the reach: the limit of the blow catches the light.
		float rim = smoothstep(0.82, 0.97, edge_d) * (1.0 - smoothstep(0.97, 1.03, edge_d)) * inside;
		float grit = rim * smoothstep(0.45, 0.75, n2) * smoothstep(0.2, 0.6, t);
		col = mix(col, mix(dust_color.rgb, glow_color.rgb, smoothstep(0.75, 1.0, t)), grit);
		alpha = max(alpha, grit * 0.55);
	} else {
		// ---- Line: from the attacker along its facing.
		float along = center_along + q.y;
		float lat = q.x;
		float u = along / max(line_length, 0.01);
		float n = fbm(vec2(lat * 2.0, along * 0.9) + seed);
		float n2 = vnoise(vec2(lat * 7.0, along * 3.0) + seed * 2.0);
		float side_edge = abs(lat) + (n - 0.5) * 0.14 * half_width;
		float inside = (1.0 - smoothstep(half_width - 0.08, half_width + 0.04, side_edge))
			* smoothstep(-0.5, -0.2, along) * (1.0 - smoothstep(line_length - 0.15, line_length + 0.1, along + (n - 0.5) * 0.25));
		float reveal = smoothstep(0.0, 0.8, t) * 1.08;      // grows from the attacker outward
		float shown = 1.0 - smoothstep(reveal - 0.1, reveal, u);
		float lw = clamp(abs(lat) / max(half_width, 0.01), 0.0, 1.0);
		if (style == 1 || style == 5) {
			// Furrows (claws) or cracks (rupture), dug from the attacker outward:
			// each one meanders, thins and breaks; the ground between is trodden.
			float lanes = style == 1 ? 3.0 : 2.0;
			float pos = (lat / max(half_width, 0.01)) * 0.5 + 0.5;
			float jag = style == 5 ? 3.1 : 0.9;
			float wob = (vnoise(vec2(along * jag, seed)) - 0.5) * 0.55 + (vnoise(vec2(along * jag * 3.3, seed + 7.0)) - 0.5) * 0.25;
			float lane_id = floor(pos * lanes + wob * 0.5);
			float k = abs(fract(pos * lanes + wob * 0.5) - 0.5);
			float thick = mix(0.05, 0.13, vnoise(vec2(along * 1.3, lane_id * 5.1 + seed)));
			float broken = smoothstep(0.22, 0.4, vnoise(vec2(along * 1.9, lane_id * 3.7 + seed * 1.3)));
			float furrow = (1.0 - smoothstep(thick * 0.6, thick, k)) * shown * broken;
			float trodden = shadow_color.a * 0.5 * (0.35 + 0.65 * t) * (0.7 + 0.3 * n);
			alpha = inside * max(trodden * shown + 0.1 * shadow_color.a, furrow * shadow_color.a * 1.3);
			// Earth thrown up beside each furrow.
			float lip = (1.0 - smoothstep(thick, thick + 0.07, k)) * (1.0 - furrow) * shown * broken;
			col = mix(col, dust_color.rgb, lip * 0.8);
			alpha = max(alpha, lip * 0.45 * inside);
			if (style == 5) {
				float hot = furrow * smoothstep(0.45, 0.95, t);
				col = mix(col, glow_color.rgb, hot);
				alpha = max(alpha, hot * inside);
			}
			// Where the run ends: a scuffed patch.
			float end_d = length(vec2(lat / max(half_width, 0.01), (along - line_length) * 1.5));
			float scuff = (1.0 - smoothstep(0.5, 1.0, end_d + (n - 0.5) * 0.4)) * smoothstep(0.5, 0.9, t);
			alpha = max(alpha, scuff * shadow_color.a * 0.7 * inside);
		} else if (style == 2) {
			// A flyer's shadow: it slides out along the dive and swells as the
			// creature drops, leaving the path it will take faintly darkened.
			float blob_at = mix(0.6, line_length * 0.85, smoothstep(0.05, 0.9, t));
			float blob = 1.0 - smoothstep(0.35, 1.0, length(vec2(lat / max(half_width, 0.01), (along - blob_at) / max(half_width * 1.6, 0.5))) + (n - 0.5) * 0.25);
			float trail = (1.0 - lw * lw) * (0.6 + 0.4 * n) * (1.0 - smoothstep(blob_at, blob_at + 0.4, along));
			alpha = inside * max(blob * shadow_color.a * (0.55 + 0.45 * t), trail * shadow_color.a * 0.35 * t);
		} else if (style == 3) {
			// Motes flowing toward where the shot lands; faint haze shows the width.
			float haze = inside * shadow_color.a * 0.36 * (0.3 + 0.7 * t) * (0.75 + 0.25 * n);
			float dash = smoothstep(0.55, 0.9, vnoise(vec2(lat * 5.0, along * 2.2 - TIME * 9.0) + seed));
			float lane = 1.0 - smoothstep(0.15, 0.6, lw);
			float motes = dash * lane * inside * smoothstep(0.1, 0.5, t);
			col = mix(col, glow_color.rgb, motes);
			alpha = max(haze, motes * (0.55 + 0.4 * t));
			float end_glow = (1.0 - smoothstep(0.2, 0.9, length(vec2(lat, along - line_length)) / max(half_width, 0.3))) * smoothstep(0.4, 1.0, t);
			col = mix(col, glow_color.rgb, end_glow);
			alpha = max(alpha, end_glow * 0.6 * inside);
		} else {
			// Beam: a thin flickering sighting line, then a scorch where it ends.
			float flick = 0.75 + 0.25 * sin(TIME * 47.0 + along * 3.0);
			float core = (1.0 - smoothstep(0.02, 0.06, abs(lat))) * flick * smoothstep(0.05, 0.4, t);
			float haze = (1.0 - smoothstep(0.0, 1.0, lw)) * inside * shadow_color.a * 0.18 * t;
			col = mix(col, glow_color.rgb, core);
			alpha = max(haze, core * inside * (0.6 + 0.4 * t));
			float scorch = (1.0 - smoothstep(0.1, 0.5, length(vec2(lat, along - line_length)))) * smoothstep(0.5, 1.0, t);
			col = mix(col, glow_color.rgb * 0.6, scorch);
			alpha = max(alpha, scorch * 0.7 * inside);
		}
	}
	alpha *= fade_out;
	if (alpha < 0.004) {
		discard;
	}
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.9);
}
