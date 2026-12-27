@tool
extends MeshInstance3D

const TrailMap = preload("res://scripts/world/trail_map.gd")

@export var centerline := PackedVector3Array():
	set(value):
		centerline = value
		if is_node_ready():
			_rebuild_mesh()
@export var half_widths := PackedFloat32Array():
	set(value):
		half_widths = value
		if is_node_ready():
			_rebuild_mesh()


func _ready() -> void:
	add_to_group("dirt_trail")
	_rebuild_mesh()


## O ponto (mundo) está na terra batida desta trilha?
func covers(at: Vector3) -> bool:
	return TrailMap.edge(at) < -0.12


## Rounds sharp interior corners with a bounded quadratic Bezier fillet so roads
## never kink like polygons while staying locked to endpoints and bridge approaches.
func _smooth_polyline(pts: PackedVector3Array, widths: PackedFloat32Array) -> Dictionary:
	if pts.size() < 3:
		return {"points": pts, "widths": widths}
	var out_pts := PackedVector3Array()
	var out_w := PackedFloat32Array()
	out_pts.append(pts[0])
	out_w.append(widths[0])
	for i in range(1, pts.size() - 1):
		var prev := pts[i - 1]
		var curr := pts[i]
		var next := pts[i + 1]
		var in_v := Vector3(curr.x - prev.x, 0.0, curr.z - prev.z)
		var out_v := Vector3(next.x - curr.x, 0.0, next.z - curr.z)
		var in_len := in_v.length()
		var out_len := out_v.length()
		if in_len < 0.05 or out_len < 0.05:
			continue
		var in_dir := in_v / in_len
		var out_dir := out_v / out_len
		var bend := clampf(in_dir.dot(out_dir), -1.0, 1.0)
		# Only fillet genuine corners (> ~10 deg turn); straight runs pass through unchanged.
		if bend > 0.985:
			out_pts.append(curr)
			out_w.append(widths[i])
			continue
		var radius := minf(2.6, minf(in_len, out_len) * 0.42)
		var p_in := curr - in_dir * radius
		var p_out := curr + out_dir * radius
		var w_in := lerpf(widths[i], widths[i - 1], clampf(radius / in_len, 0.0, 0.5))
		var w_out := lerpf(widths[i], widths[i + 1], clampf(radius / out_len, 0.0, 0.5))
		var steps := 5 if bend < 0.85 else 3
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var u := 1.0 - t
			var q := p_in * (u * u) + curr * (2.0 * u * t) + p_out * (t * t)
			var w := w_in * (u * u) + widths[i] * (2.0 * u * t) + w_out * (t * t)
			out_pts.append(q)
			out_w.append(w)
	out_pts.append(pts[pts.size() - 1])
	out_w.append(widths[widths.size() - 1])
	return {"points": out_pts, "widths": out_w}


## A terra é pintada no próprio relevo (trail_map.gd + ground.gdshader): nada por cima do
## chão, nada para brigar com a calçada, e os cruzamentos se fundem.
func _rebuild_mesh() -> void:
	if Engine.is_editor_hint() or centerline.size() < 2 or half_widths.size() != centerline.size():
		return
	var smoothed := _smooth_polyline(centerline, half_widths)
	TrailMap.stamp(smoothed["points"], smoothed["widths"])
