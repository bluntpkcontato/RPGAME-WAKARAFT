// Onde é o Brejo: 1 no miolo, 0 fora. Mesma conta de FarPlaces.swamp_at().
float swamp_zone(vec2 p) {
	vec2 rel = p - vec2(-113.0, 214.0);
	float d = length(rel);
	if (d > 33.0) { return 0.0; }
	return 1.0 - smoothstep(24.0, 33.0, d + 1.5 * (1.0 + sin(atan(rel.y, rel.x) * 3.0)));
}
