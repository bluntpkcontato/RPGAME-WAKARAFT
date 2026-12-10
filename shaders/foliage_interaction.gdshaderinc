// Short-lived footprints: xyz = feet in world space; w = remaining pressure.
global uniform vec4 foliage_track_0;
global uniform vec4 foliage_track_1;
global uniform vec4 foliage_track_2;
global uniform vec4 foliage_track_3;

vec3 track_push(vec3 point, vec4 track) {
	vec2 delta = point.xz - track.xz;
	float distance_to_step = length(delta);
	float mask = (1.0 - smoothstep(0.12, 0.95, distance_to_step)) * track.w;
	mask *= 1.0 - smoothstep(0.6, 1.7, abs(point.y - track.y));
	return vec3(delta.x / max(distance_to_step, 0.08), -0.6, delta.y / max(distance_to_step, 0.08)) * mask;
}

vec3 foliage_tracks(vec3 point) {
	vec3 push = track_push(point, foliage_track_0) + track_push(point, foliage_track_1);
	push += track_push(point, foliage_track_2) + track_push(point, foliage_track_3);
	return push / max(1.0, length(push));
}
