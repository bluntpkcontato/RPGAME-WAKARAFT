extends Node3D
## Desafios das cavernas: armadilhas telegrafadas (espinhos, jatos de veneno e
## lançadores de dardo, todos esquiváveis com rolamento/dash) e puzzles de
## sequência de passos (lajes rúnicas I -> II -> III [-> IV]) que destrancam o
## portão rúnico para a câmara do guardião.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const Maps = preload("res://scripts/world/cave_maps.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const TelegraphShader = preload("res://shaders/telegraph.gdshader")
const SealShader = preload("res://shaders/cave_seal.gdshader")

const ROMAN := ["I", "II", "III", "IV"]
const BLOCKING := "fgpab#"
const FROST := Color("#8fe9ff")

## Estado por caverna: id -> {traps, darts, plates, gate_nodes, gate_shapes, gate_label, progress, solved, total}
var _caves: Dictionary = {}
var _solved: Dictionary = {}   # id -> true
var _hit_cd: Dictionary = {}   # "cave:trap_idx:peer" -> float (tempo restante)
var _plate_hold: Dictionary = {}  # "cave:plate_idx:peer" -> bool (evita repetir enquanto parado em cima)
var _clock := 0.0


func build_for_cave(gallery: Node3D, id: String) -> void:
	var cave: Dictionary = Maps.CAVES[id]
	var container := Node3D.new()
	container.name = "Trials"
	gallery.add_child(container)

	var data := {
		"root": container,
		"level": int(cave["level"]),
		"traps": [],
		"darts": [],
		"plates": {}, # order_idx (0..3) -> Dictionary
		"gate_nodes": [],
		"gate_shapes": [],
		"gate_mats": [],
		"gate_label": null,
		"gate_veil": null,
		"gate_center": Vector3.ZERO,
		"progress": 0,
		"solved": _solved.has(id),
		"total": 0,
	}

	var gate_positions: Array[Vector3] = []
	var trap_index := 0

	for row in Maps.rows(id):
		for col in Maps.cols(id):
			var mark := Maps.tile(id, col, row)
			var at := Maps.to_world(id, col, row)
			match mark:
				"^":
					data["traps"].append(_build_spike_trap(container, at, trap_index, cave))
					trap_index += 1
				"v":
					data["traps"].append(_build_venom_vent(container, at, trap_index, cave))
					trap_index += 1
				">", "<":
					var dir_x := 1 if mark == ">" else -1
					var lane_len := _measure_lane(id, col, row, dir_x)
					if lane_len >= Maps.CELL:
						data["darts"].append(_build_dart_emitter(container, at, dir_x, lane_len, trap_index, cave))
						trap_index += 1
				"1", "2", "3", "4":
					var order_idx := int(mark) - 1
					data["plates"][order_idx] = _build_plate(container, at, order_idx, cave)
				"D":
					gate_positions.append(at)
					var built := _build_gate_cell(container, at, cave)
					data["gate_nodes"].append(built["visual"])
					data["gate_shapes"].append(built["shape"])
					data["gate_mats"].append(built["bar_mat"])

	data["total"] = (data["plates"] as Dictionary).size()
	if bool(data["solved"]):
		data["progress"] = int(data["total"])
	if not gate_positions.is_empty():
		var sum := Vector3.ZERO
		for p: Vector3 in gate_positions:
			sum += p
		var center := sum / float(gate_positions.size())
		data["gate_center"] = center
		data["gate_veil"] = _build_gate_frame(container, gate_positions, cave)
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.0055
		label.font_size = 42
		label.outline_size = 10
		label.modulate = Color("#ffd97d")
		label.no_depth_test = true
		label.position = center + Vector3(0, 3.35, 0)
		container.add_child(label)
		data["gate_label"] = label

	_caves[id] = data
	_apply_puzzle_visuals(id, true)


func open_seal(id: String) -> void:
	if not Maps.CAVES.has(id):
		return
	var already := _solved.has(id)
	_solved[id] = true
	if not _caves.has(id) or (already and bool(_caves[id]["solved"])):
		return
	_caves[id]["solved"] = true
	_caves[id]["progress"] = int(_caves[id]["total"])
	_apply_puzzle_visuals(id, true)


## Anfitrião: tranca o portão e apaga as lajes de uma caverna que se refaz.
func reset_cave(id: String) -> void:
	if not _caves.has(id):
		return
	_solved.erase(id)
	for key: String in _plate_hold.keys():
		if key.begins_with(id + ":"):
			_plate_hold.erase(key)
	_caves[id]["solved"] = false
	_caves[id]["progress"] = 0
	_apply_puzzle_visuals(id, true)
	_broadcast_state()


func is_solved(id: String) -> bool:
	return _solved.has(id)


func progress_of(id: String) -> int:
	if not _caves.has(id):
		return 0
	return int(_caves[id]["progress"])


func total_plates(id: String) -> int:
	if not _caves.has(id):
		return 0
	return int(_caves[id]["total"])


func snapshot() -> Array:
	return _solved.keys()


func restore(solved_ids: Variant) -> void:
	_solved = {}
	if solved_ids is Array:
		for key: Variant in solved_ids:
			var id := str(key)
			if Maps.CAVES.has(id):
				_solved[id] = true
	for id: String in _caves:
		var data: Dictionary = _caves[id]
		data["solved"] = _solved.has(id)
		data["progress"] = int(data["total"]) if data["solved"] else 0
		_apply_puzzle_visuals(id, true)


func reset_state() -> void:
	_hit_cd.clear()
	_plate_hold.clear()
	restore([])


func send_to(peer_id: int) -> void:
	var progress_map := {}
	for id: String in _caves:
		progress_map[id] = int(_caves[id]["progress"])
	_sync_trials.rpc_id(peer_id, _solved.keys(), progress_map)
	_sync_clock.rpc_id(peer_id, _clock)


@rpc("authority", "reliable")
func _sync_clock(host_clock: float) -> void:
	_clock = host_clock


@rpc("authority", "call_local", "reliable")
func _sync_trials(solved_ids: Array, progress_map: Dictionary) -> void:
	_solved = {}
	for key: Variant in solved_ids:
		var id := str(key)
		if Maps.CAVES.has(id):
			_solved[id] = true
	for id: String in _caves:
		var data: Dictionary = _caves[id]
		var was_solved := bool(data["solved"])
		data["solved"] = _solved.has(id)
		data["progress"] = int(data["total"]) if data["solved"] else int(progress_map.get(id, 0))
		_apply_puzzle_visuals(id, was_solved == data["solved"])


# --- Simulação (processa apenas cavernas com jogadores dentro) -------------------

func _physics_process(delta: float) -> void:
	_clock += delta
	for k: String in _hit_cd.keys():
		var left := float(_hit_cd[k]) - delta
		if left <= 0.0:
			_hit_cd.erase(k)
		else:
			_hit_cd[k] = left

	var players := get_tree().get_nodes_in_group("players")
	if players.is_empty():
		return

	var is_server := multiplayer.is_server()
	for id: String in _caves:
		var below: Array = players.filter(func(p: Node) -> bool:
			return p is Node3D and p.call("is_alive") and Maps.cave_at((p as Node3D).global_position) == id)
		if below.is_empty():
			continue
		var data: Dictionary = _caves[id]
		_step_traps(id, data, below, delta, is_server)
		_step_darts(id, data, below, delta, is_server)
		_pulse_plates(data, delta)
		if is_server and not bool(data["solved"]) and int(data["total"]) > 0:
			_step_plates_server(id, data, below)


func _step_traps(id: String, data: Dictionary, players: Array, delta: float, is_server: bool) -> void:
	var level := int(data["level"])
	for trap: Dictionary in data["traps"]:
		var is_venom := str(trap["kind"]) == "venom"
		var frost := bool(trap.get("frost", false))
		var idle_t := 2.1 if is_venom else 1.75
		var warn_t := 0.95 if is_venom else 0.85
		var active_t := 0.55 if is_venom else 0.65
		var cycle := idle_t + warn_t + active_t
		var phase := fmod(_clock + float(trap["offset"]), cycle)
		var state := "idle"
		var progress := 0.0
		if phase >= idle_t and phase < idle_t + warn_t:
			state = "warn"
			progress = (phase - idle_t) / warn_t
		elif phase >= idle_t + warn_t:
			state = "active"
			progress = 1.0

		var prev_state := str(trap["state"])
		trap["state"] = state

		var tele: MeshInstance3D = trap["telegraph"]
		var mat: ShaderMaterial = trap["tele_mat"]
		if state == "warn":
			tele.visible = true
			mat.set_shader_parameter("progress", progress)
			mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_clock * 18.0))
			mat.set_shader_parameter("fade", 1.0)
		elif state == "active":
			tele.visible = true
			mat.set_shader_parameter("progress", 1.0)
			mat.set_shader_parameter("pulse", 1.0)
			mat.set_shader_parameter("fade", 0.45)
		else:
			tele.visible = false

		if not is_venom:
			var spikes: Node3D = trap["spikes"]
			var target_y := -0.36
			var speed := 8.5
			if state == "warn":
				target_y = lerpf(-0.32, -0.11, progress)
				speed = 16.0
				if progress > 0.65:
					var jitter := sin(_clock * 68.0 + float(trap["idx"])) * 0.022
					spikes.position.x = jitter
					spikes.position.z = -jitter * 0.7
				else:
					spikes.position.x = 0.0
					spikes.position.z = 0.0
			elif state == "active":
				target_y = 0.09
				speed = 38.0
				spikes.position.x = 0.0
				spikes.position.z = 0.0
				if prev_state != "active":
					var spos: Vector3 = trap["pos"]
					Fx.burst(data["root"], spos + Vector3(0, 0.22, 0), Color("#ffb088"), 8, 2.6, 0.07)
			else:
				spikes.position.x = 0.0
				spikes.position.z = 0.0
			spikes.position.y = lerpf(spikes.position.y, target_y, minf(1.0, delta * speed))
		else:
			var core: Node3D = trap["core"]
			var core_scale := 1.0
			var core_y := 0.0
			if state == "warn":
				var swell := progress * progress
				core_scale = 1.0 + swell * 0.34 + sin(_clock * 22.0) * 0.05 * progress
				core_y = swell * 0.09
			elif state == "active":
				core_scale = 1.4
				core_y = 0.11
			if frost:
				# Quase escondidas, tremem no aviso e saltam de uma vez.
				core_scale = 1.25 if state == "active" else (0.12 + 0.16 * progress + sin(_clock * 40.0) * 0.02 * progress)
				core_y = 0.0
			core.scale = core.scale.lerp(Vector3(core_scale, core_scale if frost else 1.0 + core_y * 2.0, core_scale), minf(1.0, delta * (34.0 if state == "active" else 18.0)))
			core.position.y = lerpf(core.position.y, core_y, minf(1.0, delta * 18.0))
			if state == "active" and prev_state != "active":
				var pos: Vector3 = trap["pos"]
				Fx.burst(data["root"], pos + Vector3(0, 0.28, 0), FROST if frost else Color("#7aff6b"), 16, 3.6, 0.11)
				Fx.ring(data["root"], pos + Vector3(0, 0.08, 0), 1.68, FROST if frost else Color("#7aff6b"), 0.48)

		if is_server and state == "active":
			var pos: Vector3 = trap["pos"]
			var radius := 1.6 if is_venom else 1.02
			var dmg := (8.0 + float(level) * 1.4) if is_venom else (10.0 + float(level) * 1.6)
			var poison := 12.0 if is_venom and not frost else 0.0
			if frost:
				dmg *= 1.35   # sem veneno, o golpe é mais seco
			for p: Node3D in players:
				var gap := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
				if gap <= radius:
					_damage_player(id, int(trap["idx"]), p, dmg, pos, poison)


func _step_darts(id: String, data: Dictionary, players: Array, delta: float, is_server: bool) -> void:
	var level := int(data["level"])
	for dart: Dictionary in data["darts"]:
		var idle_t := 1.85
		var warn_t := 0.85
		var length: float = float(dart["length"])
		var speed := 13.5
		var flight_t := length / speed
		var cycle := idle_t + warn_t + flight_t + 0.35
		var phase := fmod(_clock + float(dart["offset"]), cycle)

		var tele: MeshInstance3D = dart["telegraph"]
		var mat: ShaderMaterial = dart["tele_mat"]
		var bolt: Node3D = dart["bolt"]
		var nozzle: Node3D = dart["nozzle"]
		var slit_mat: StandardMaterial3D = dart["slit_mat"]
		var start: Vector3 = dart["start"]
		var dir: Vector3 = dart["dir"]
		var prev_state := str(dart["state"])
		var state := "idle"

		if phase >= idle_t and phase < idle_t + warn_t:
			state = "warn"
			var progress := (phase - idle_t) / warn_t
			tele.visible = true
			mat.set_shader_parameter("progress", progress)
			mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_clock * 20.0))
			mat.set_shader_parameter("fade", 0.6)
			slit_mat.emission_energy_multiplier = lerpf(0.9, 4.2, progress)
			bolt.visible = false
		elif phase >= idle_t + warn_t and phase < idle_t + warn_t + flight_t:
			state = "flight"
			var t := (phase - idle_t - warn_t) / flight_t
			tele.visible = false
			bolt.visible = true
			slit_mat.emission_energy_multiplier = 3.2
			if prev_state != "flight":
				nozzle.position = (dart["nozzle_home"] as Vector3) - dir * 0.12
				Fx.burst(data["root"], start + Vector3(0, 0.72, 0), Color(dart["color"]), 7, 2.2, 0.06)
			var bolt_pos := start + dir * (length * t) + Vector3(0, 0.72, 0)
			bolt.position = bolt_pos
			bolt.rotation.x += delta * 14.0
			if is_server:
				var dmg := 12.0 + float(level) * 1.8
				for p: Node3D in players:
					var gap := Vector2(p.global_position.x - bolt_pos.x, p.global_position.z - bolt_pos.z).length()
					if gap <= 0.88:
						_damage_player(id, int(dart["idx"]), p, dmg, bolt_pos, 0.0)
		else:
			if prev_state == "flight":
				var impact := start + dir * length + Vector3(0, 0.72, 0)
				Fx.burst(data["root"], impact, Color(dart["color"]), 9, 2.8, 0.07)
			tele.visible = false
			bolt.visible = false
			slit_mat.emission_energy_multiplier = 0.85

		nozzle.position = nozzle.position.lerp(dart["nozzle_home"], minf(1.0, delta * 10.0))
		dart["state"] = state


func _damage_player(cave_id: String, trap_idx: int, player: Node3D, amount: float, from: Vector3, poison: float) -> void:
	var peer := player.get_multiplayer_authority()
	var key := "%s:%d:%d" % [cave_id, trap_idx, peer]
	if _hit_cd.has(key):
		return
	_hit_cd[key] = 0.75
	player.call("deal_damage_from_server", amount, from, poison)


func _pulse_plates(data: Dictionary, delta: float) -> void:
	var solved := bool(data["solved"])
	var progress := int(data["progress"])
	var plates: Dictionary = data["plates"]
	var pulse := 0.5 + 0.5 * sin(_clock * 4.5)
	for idx: int in plates:
		var plate: Dictionary = plates[idx]
		var slab: Node3D = plate["slab"]
		var beacon: Node3D = plate["beacon"]
		var mat: StandardMaterial3D = plate["rune_mat"]
		var light: OmniLight3D = plate["light"]
		var target_y := -0.042 if (solved or idx < progress) else 0.0
		slab.position.y = lerpf(slab.position.y, target_y, minf(1.0, delta * 14.0))
		if solved or idx < progress:
			mat.emission_energy_multiplier = 2.4
			light.light_energy = 1.4
			beacon.visible = false
		elif idx == progress:
			mat.emission_energy_multiplier = 1.2 + pulse * 1.5
			light.light_energy = 0.8 + pulse * 0.9
			beacon.visible = true
			beacon.position.y = 0.52 + sin(_clock * 3.6) * 0.10
			beacon.rotation.y += delta * 2.1
		else:
			mat.emission_energy_multiplier = 0.35
			light.light_energy = 0.25
			beacon.visible = false

	# Barra luminosa do portão pulsa mais forte conforme os passos são ativados.
	var gate_energy := 1.25 + float(progress) * 0.75 + pulse * 0.35
	for gm: StandardMaterial3D in data["gate_mats"]:
		gm.emission_energy_multiplier = gate_energy


func _step_plates_server(id: String, data: Dictionary, players: Array) -> void:
	var plates: Dictionary = data["plates"]
	var progress := int(data["progress"])
	var total := int(data["total"])

	for idx: int in plates:
		var plate: Dictionary = plates[idx]
		var pos: Vector3 = plate["pos"]
		for p: Node3D in players:
			var peer := p.get_multiplayer_authority()
			var hold_key := "%s:%d:%d" % [id, idx, peer]
			var gap := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
			if gap > 1.25:
				_plate_hold.erase(hold_key)
				continue
			if gap > 0.98 or _plate_hold.has(hold_key):
				continue
			_plate_hold[hold_key] = true

			if idx < progress:
				# Já ativada: nada a fazer.
				continue
			elif idx == progress:
				# Passo certo na sequência!
				progress += 1
				data["progress"] = progress
				if progress >= total:
					data["solved"] = true
					_solved[id] = true
					_on_puzzle_solved_server(id, data, pos)
				else:
					_fx_plate.rpc(id, idx, true)
					_broadcast_state()
				return
			else:
				# Passo fora de ordem: reinicia a sequência com feedback tátil.
				data["progress"] = 0
				_fx_plate.rpc(id, idx, false)
				_damage_player(id, 900 + idx, p, 6.0, pos, 0.0)
				_broadcast_state()
				return


func _on_puzzle_solved_server(id: String, data: Dictionary, last_pos: Vector3) -> void:
	var director := get_parent().get_parent()
	var cave: Dictionary = Maps.CAVES[id]
	var bonus_xp := 40 + int(data["level"]) * 8
	if director != null:
		for peer: int in (director.get("caves").call("_peers_below", id) if Online.serving else [0]):
			director.set("_actor", peer)
			director.call("grant_xp", bonus_xp)
			director.call("tell", "victory", "Selo de %s rompido! A passagem se abriu." % cave["name"])
		director.set("_actor", 0)
		director.set("_dirty", true)
	_fx_puzzle_solved.rpc(id, last_pos, data["gate_center"])
	_broadcast_state()


func _broadcast_state() -> void:
	var progress_map := {}
	for id: String in _caves:
		progress_map[id] = int(_caves[id]["progress"])
	_sync_trials.rpc(_solved.keys(), progress_map)


@rpc("authority", "call_local", "reliable")
func _fx_plate(id: String, idx: int, ok: bool) -> void:
	if not _caves.has(id):
		return
	var data: Dictionary = _caves[id]
	var plates: Dictionary = data["plates"]
	if not plates.has(idx):
		return
	var pos: Vector3 = plates[idx]["pos"]
	var root: Node3D = data["root"]
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", "plate_ok" if ok else "plate_bad", pos, 26.0)
	if ok:
		Fx.ring(root, pos + Vector3(0, 0.1, 0), 1.45, Color("#6bffa8"), 0.5)
		Fx.burst(root, pos + Vector3(0, 0.25, 0), Color("#ffe27a"), 12, 3.0, 0.08)
		Fx.floating_text(root, pos + Vector3(0, 1.35, 0), "%s ✓" % ROMAN[clampi(idx, 0, ROMAN.size() - 1)], Color("#7dffb3"), 48)
	else:
		Fx.ring(root, pos + Vector3(0, 0.1, 0), 1.6, Color("#ff5a52"), 0.55)
		Fx.burst(root, pos + Vector3(0, 0.25, 0), Color("#ff6b52"), 12, 3.2, 0.08)
		Fx.floating_text(root, pos + Vector3(0, 1.4, 0), "Ordem errada!", Color("#ff7b73"), 44)


@rpc("authority", "call_local", "reliable")
func _fx_puzzle_solved(id: String, last_pos: Vector3, gate_pos: Vector3) -> void:
	if not _caves.has(id):
		return
	var root: Node3D = _caves[id]["root"]
	Fx.ring(root, last_pos + Vector3(0, 0.12, 0), 2.1, Color("#ffe27a"), 0.65)
	Fx.burst(root, last_pos + Vector3(0, 0.3, 0), Color("#6bffa8"), 18, 3.8, 0.1)
	if gate_pos != Vector3.ZERO:
		var sm := get_node_or_null("/root/SoundManager")
		if sm != null:
			sm.call("play_3d", "stone_gate", gate_pos, 60.0, 4.0)
		Fx.ring(root, gate_pos + Vector3(0, 0.15, 0), 2.8, Color("#ffd97d"), 0.8)
		Fx.burst(root, gate_pos + Vector3(0, 1.0, 0), Color("#ffd97d"), 24, 4.2, 0.11)
		Fx.floating_text(root, gate_pos + Vector3(0, 2.2, 0), "Selo Rompido!", Color("#ffe88a"), 54)


func _apply_puzzle_visuals(id: String, instant: bool) -> void:
	if not _caves.has(id):
		return
	var data: Dictionary = _caves[id]
	var solved := bool(data["solved"])
	var progress := int(data["progress"])
	var total := int(data["total"])
	var plates: Dictionary = data["plates"]

	for idx: int in plates:
		var plate: Dictionary = plates[idx]
		var slab: Node3D = plate["slab"]
		var beacon: Node3D = plate["beacon"]
		var mat: StandardMaterial3D = plate["rune_mat"]
		var light: OmniLight3D = plate["light"]
		var label: Label3D = plate["label"]
		beacon.visible = not solved and idx == progress
		if solved or idx < progress:
			if instant:
				slab.position.y = -0.042
			mat.albedo_color = Color("#7dffb3")
			mat.emission = Color("#52f09a")
			light.light_color = Color("#52f09a")
			label.modulate = Color("#8bffbd")
		elif idx == progress:
			if instant:
				slab.position.y = 0.0
			mat.albedo_color = Color("#ffe27a")
			mat.emission = Color("#ffcf52")
			light.light_color = Color("#ffcf52")
			label.modulate = Color("#fff0a8")
		else:
			if instant:
				slab.position.y = 0.0
			mat.albedo_color = Color("#7c8799")
			mat.emission = Color("#5a6c8c")
			light.light_color = Color("#6a7fa3")
			label.modulate = Color("#c8d2e6")

	var gate_shapes: Array = data["gate_shapes"]
	for shape: CollisionShape3D in gate_shapes:
		shape.set_deferred("disabled", solved)

	var gate_nodes: Array = data["gate_nodes"]
	for node: Node3D in gate_nodes:
		var target_y := -2.85 if solved else 0.0
		if instant:
			node.position.y = target_y
			node.visible = not solved
		elif solved:
			var base_x := node.position.x
			var tw := create_tween()
			# Tremor curto antes de afundar na pedra.
			tw.tween_property(node, "position:x", base_x + 0.06, 0.04)
			tw.tween_property(node, "position:x", base_x - 0.06, 0.04)
			tw.tween_property(node, "position:x", base_x + 0.04, 0.04)
			tw.tween_property(node, "position:x", base_x, 0.04)
			tw.tween_property(node, "position:y", target_y, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(func() -> void:
				if is_instance_valid(node):
					node.visible = false)
		else:
			node.visible = true
			node.position.y = 0.0

	var gate_label: Label3D = data["gate_label"]
	if gate_label != null:
		gate_label.visible = not solved and total > 0
		var order := " → ".join(ROMAN.slice(0, total))
		gate_label.text = "Selo Rúnico · %d/%d\nPise nas lajes %s" % [progress, total, order]
	var veil: MeshInstance3D = data["gate_veil"]
	if veil != null:
		veil.visible = not solved


# --- Construtores 3D procedurais ------------------------------------------------

## Batentes de pedra nas duas pontas do portão (ficam depois de aberto) e o véu de
## luz entre eles, que é o que faz a passagem parecer selada de longe.
func _build_gate_frame(parent: Node3D, cells: Array[Vector3], cave: Dictionary) -> MeshInstance3D:
	var left := cells[0]
	var right := cells[0]
	for p: Vector3 in cells:
		left = p if p.x < left.x else left
		right = p if p.x > right.x else right
	var stone := Craft.mat("stone", cave["rock"])
	var dark := Craft.mat("stone", cave["rock_dark"])
	var glow := Craft.mat("glow", cave["glow"], 2.2)
	var frame := Node3D.new()
	parent.add_child(frame)
	for post: Vector3 in [left + Vector3(-Maps.CELL * 0.62, 0, 0), right + Vector3(Maps.CELL * 0.62, 0, 0)]:
		Craft.block(frame, dark, Vector3(0.95, 0.3, 0.95), post + Vector3(0, 0.15, 0), Vector3.ZERO, 0.07)
		Craft.block(frame, stone, Vector3(0.68, 2.6, 0.68), post + Vector3(0, 1.6, 0), Vector3.ZERO, 0.1)
		Craft.block(frame, dark, Vector3(0.92, 0.3, 0.92), post + Vector3(0, 3.0, 0), Vector3.ZERO, 0.07)
		Craft.ball(frame, glow, post + Vector3(0, 3.33, 0), 0.19)
		for i in 3:
			Craft.block(frame, glow, Vector3(0.2, 0.08, 0.04), post + Vector3(0, 0.95 + i * 0.55, 0.35), Vector3(0, 0, 45.0 * (i - 1)), 0.005)
		var light := OmniLight3D.new()
		light.light_color = Color(cave["glow"])
		light.light_energy = 1.1
		light.omni_range = 5.0
		light.shadow_enabled = false
		light.position = post + Vector3(0, 2.6, 0.8)
		parent.add_child(light)
	Craft.bake(frame)
	var quad := QuadMesh.new()
	quad.size = Vector2(right.x - left.x + Maps.CELL, 2.9)
	var mat := ShaderMaterial.new()
	mat.shader = SealShader
	mat.set_shader_parameter("tint", Color(cave["glow"]))
	var veil := MeshInstance3D.new()
	veil.name = "SealVeil"
	veil.mesh = quad
	veil.material_override = mat
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.position = (left + right) * 0.5 + Vector3(0, 1.45, 0.16)
	parent.add_child(veil)
	return veil

func _make_telegraph(parent: Node3D, at: Vector3, size: Vector2, shape: int, color: Color, yaw := 0.0) -> Dictionary:
	var plane := PlaneMesh.new()
	plane.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	mesh.position = at + Vector3(0, 0.035, 0)
	mesh.rotation.y = yaw
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = TelegraphShader
	mat.set_shader_parameter("shape", shape)
	mat.set_shader_parameter("organic", 0)
	mat.set_shader_parameter("edge_color", Color(color.r, color.g, color.b, 0.82))
	mat.set_shader_parameter("fill_color", Color(color.r, color.g, color.b, 0.22))
	mat.set_shader_parameter("crest_color", Color(minf(1.0, color.r + 0.25), minf(1.0, color.g + 0.25), minf(1.0, color.b + 0.25), 0.9))
	mat.set_shader_parameter("line_ratio", 0.22)
	mesh.material_override = mat
	mesh.visible = false
	parent.add_child(mesh)
	return {"mesh": mesh, "mat": mat}


func _bone(parent: Node3D, at: Vector3, yaw: float, length: float) -> void:
	var ivory := Craft.mat("stone", "#cfc5ad")
	Craft.block(parent, ivory, Vector3(length, 0.05, 0.05), at + Vector3(0, 0.03, 0), Vector3(0, yaw, 0), 0.015)
	for end: float in [-0.5, 0.5]:
		var offset := Vector3(cos(deg_to_rad(-yaw)) * length * end, 0.03, sin(deg_to_rad(-yaw)) * length * end)
		Craft.ball(parent, ivory, at + offset + Vector3(0, 0.0, 0.025), 0.045, Vector3(1, 0.8, 1))
		Craft.ball(parent, ivory, at + offset + Vector3(0, 0.0, -0.025), 0.045, Vector3(1, 0.8, 1))


func _skull(parent: Node3D, at: Vector3, yaw: float) -> void:
	var ivory := Craft.mat("stone", "#d6ccb4")
	var hollow := Craft.mat("stone", "#1b1714")
	var holder := Node3D.new()
	holder.position = at
	holder.rotation_degrees.y = yaw
	parent.add_child(holder)
	Craft.ball(holder, ivory, Vector3(0, 0.12, 0), 0.13, Vector3(1.0, 0.92, 1.1))
	Craft.block(holder, ivory, Vector3(0.12, 0.07, 0.14), Vector3(0.1, 0.06, 0), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		Craft.ball(holder, hollow, Vector3(0.09, 0.15, side * 0.055), 0.033)
	Craft.block(holder, hollow, Vector3(0.03, 0.03, 0.04), Vector3(0.16, 0.08, 0), Vector3.ZERO, 0.005)


func _build_spike_trap(parent: Node3D, at: Vector3, idx: int, cave: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "SpikeTrap_%d" % idx
	root.position = at
	parent.add_child(root)

	var rng := RandomNumberGenerator.new()
	rng.seed = idx * 7919 + int(at.x * 10.0)
	var rust := Craft.mat("iron", "#4a3a33")
	var plate_mat := Craft.mat("iron", "#3b3a40")
	var steel := Craft.mat("solid_iron", "#c3c9d3")
	var blood := Craft.mat("solid_iron", "#6e2a23")
	var dark := Craft.mat("stone", cave["rock_dark"])
	var light := Craft.mat("stone", cave["rock"])
	var pit := Craft.mat("stone", "#15110f")

	# Boca do fosso: quatro lajes lascadas ao redor, com um rebaixo escuro dentro.
	var frame := Node3D.new()
	root.add_child(frame)
	Craft.block(frame, pit, Vector3(1.5, 0.02, 1.5), Vector3(0, 0.012, 0), Vector3.ZERO, 0.005)
	for side in 4:
		var turn := side * 90.0
		var along := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(turn))
		var mate := dark if side % 2 == 0 else light
		Craft.block(frame, mate, Vector3(1.9, 0.14, 0.3), along * 0.86 + Vector3(0, 0.05, 0), Vector3(0, turn + rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0)), 0.05)
		# Lascas soltas no canto de cada laje.
		Craft.block(frame, dark, Vector3(0.2, 0.08, 0.16), along * 1.03 + Vector3(0.1, 0.03, 0) .rotated(Vector3.UP, deg_to_rad(turn)), Vector3(0, rng.randf_range(0, 90), 0), 0.03)
	# Placa de ferro enferrujada com os furos dos espinhos e rebites nos cantos.
	Craft.block(frame, plate_mat, Vector3(1.28, 0.05, 1.28), Vector3(0, 0.05, 0), Vector3.ZERO, 0.015)
	Craft.block(frame, rust, Vector3(1.28, 0.012, 0.1), Vector3(0, 0.08, 0.6), Vector3.ZERO, 0.004)
	Craft.block(frame, rust, Vector3(1.28, 0.012, 0.1), Vector3(0, 0.08, -0.6), Vector3.ZERO, 0.004)
	for cx: float in [-0.56, 0.56]:
		for cz: float in [-0.56, 0.56]:
			Craft.ball(frame, steel, Vector3(cx, 0.085, cz), 0.04, Vector3(1, 0.6, 1))
	for gx: float in [-0.4, 0.0, 0.4]:
		for gz: float in [-0.4, 0.0, 0.4]:
			Craft.lathe(frame, pit, PackedVector2Array([Vector2(0.11, 0.078), Vector2(0.09, 0.09), Vector2(0.0, 0.09)]), Vector3(gx, 0, gz), 8)
	# Ossos e um crânio de quem não desviou.
	_skull(frame, Vector3(1.22, 0.0, 0.55), rng.randf_range(0, 360))
	_bone(frame, Vector3(1.08, 0.0, -0.4), 24.0, 0.46)
	_bone(frame, Vector3(-1.2, 0.0, 0.7), -61.0, 0.4)
	Craft.bake(frame)

	# Nove espinhos, de alturas diferentes, com colar de ferro e ponta suja de sangue.
	var spikes := Node3D.new()
	spikes.name = "Spikes"
	spikes.position.y = -0.36
	root.add_child(spikes)
	for gx: float in [-0.4, 0.0, 0.4]:
		for gz: float in [-0.4, 0.0, 0.4]:
			var tall := 1.0 + (0.22 if gx == 0.0 and gz == 0.0 else rng.randf_range(-0.12, 0.1))
			var p := Vector3(gx, 0, gz)
			Craft.lathe(spikes, plate_mat, PackedVector2Array([Vector2(0.1, 0.0), Vector2(0.1, 0.05), Vector2(0.07, 0.07)]), p, 8)
			Craft.lathe(spikes, steel, PackedVector2Array([Vector2(0.065, 0.06), Vector2(0.05, 0.3 * tall), Vector2(0.03, 0.46 * tall)]), p, 8)
			Craft.lathe(spikes, blood, PackedVector2Array([Vector2(0.03, 0.46 * tall), Vector2(0.016, 0.58 * tall), Vector2(0.002, 0.68 * tall)]), p, 8)
	Craft.bake(spikes)

	var tele := _make_telegraph(parent, at, Vector2(2.15, 2.15), 0, Color("#ff6b4a"))
	return {
		"idx": idx,
		"kind": "spike",
		"pos": at,
		"spikes": spikes,
		"telegraph": tele["mesh"],
		"tele_mat": tele["mat"],
		"offset": float(idx) * 0.72,
		"state": "idle",
	}


func _build_venom_vent(parent: Node3D, at: Vector3, idx: int, cave: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "VenomVent_%d" % idx
	root.position = at
	parent.add_child(root)
	if cave.get("ice", false) or cave.get("cold", false):
		# Masmorra de gelo: a mesma armadilha, com lanças de gelo no lugar do veneno.
		var spears: Node3D = load("res://scripts/world/cave_ice.gd").build_vent(root, idx)
		spears.scale = Vector3.ONE * 0.12
		var cold := _make_telegraph(parent, at, Vector2(3.3, 3.3), 0, FROST)
		return {"idx": idx, "kind": "venom", "frost": true, "pos": at, "core": spears, "telegraph": cold["mesh"],
			"tele_mat": cold["mat"], "offset": float(idx) * 0.95, "state": "idle"}

	var rng := RandomNumberGenerator.new()
	rng.seed = idx * 6151 + int(at.z * 10.0)
	var rock := Craft.mat("stone", cave["rock_dark"])
	var rock_light := Craft.mat("stone", cave["rock"])
	var crust := Craft.mat("stone", "#43571f")
	var drip := Craft.mat("glass", "#6dff7a")
	var hole := Craft.mat("stone", "#0b120a")
	var glow := Craft.mat("glow", "#35d655", 1.05)
	var cap_glow := Craft.mat("glow", "#7ee84d", 1.1)
	var stem := Craft.mat("stone", "#c9d8a0")

	var shell := Node3D.new()
	root.add_child(shell)
	# Boca irregular: nove pedras tortas formam a borda, com crosta verde por cima.
	var count := 9
	for i in count:
		var a := TAU * float(i) / float(count) + rng.randf_range(-0.12, 0.12)
		var r := 0.56 + rng.randf_range(-0.05, 0.06)
		var size := Vector3(rng.randf_range(0.3, 0.42), rng.randf_range(0.18, 0.3), rng.randf_range(0.26, 0.36))
		var pos := Vector3(cos(a) * r, size.y * 0.42, sin(a) * r)
		Craft.block(shell, rock if i % 2 == 0 else rock_light, size, pos, Vector3(rng.randf_range(-12, 12), -rad_to_deg(a) + rng.randf_range(-14, 14), rng.randf_range(-12, 12)), 0.06)
		Craft.block(shell, crust, Vector3(size.x * 0.82, 0.05, size.z * 0.7), pos + Vector3(0, size.y * 0.5, 0), Vector3(0, -rad_to_deg(a), 0), 0.02)
		if i % 3 == 0:
			# Pinga de veneno escorrendo pela pedra.
			Craft.ball(shell, drip, Vector3(cos(a) * (r + 0.17), 0.1, sin(a) * (r + 0.17)), 0.045, Vector3(1, 2.4, 1))
	# Funil escuro por dentro e poça grossa em volta.
	Craft.lathe(shell, hole, PackedVector2Array([Vector2(0.5, 0.2), Vector2(0.42, 0.08), Vector2(0.28, -0.05), Vector2(0.0, -0.05)]), Vector3.ZERO, 10)
	Craft.lathe(shell, crust, PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.92, 0.018), Vector2(0.62, 0.025)]), Vector3.ZERO, 12)
	# Cogumelos tóxicos que crescem em volta.
	for k in 3:
		var a2 := rng.randf_range(0.0, TAU)
		var spot := Vector3(cos(a2) * 0.98, 0.0, sin(a2) * 0.98)
		var tall := rng.randf_range(0.14, 0.24)
		Craft.lathe(shell, stem, PackedVector2Array([Vector2(0.03, 0.0), Vector2(0.022, tall)]), spot, 6)
		Craft.ball(shell, cap_glow, spot + Vector3(0, tall, 0), 0.07, Vector3(1.0, 0.55, 1.0))
	Craft.bake(shell)

	# Miolo que borbulha: a bola grande e três menores, todos presos ao "core".
	var core := Node3D.new()
	core.name = "Core"
	root.add_child(core)
	Craft.lathe(core, glow, PackedVector2Array([Vector2(0.01, 0.04), Vector2(0.36, 0.05), Vector2(0.3, 0.09), Vector2(0.01, 0.11)]), Vector3.ZERO, 10)
	Craft.ball(core, glow, Vector3(0.0, 0.14, 0.0), 0.13, Vector3(1, 0.7, 1))
	Craft.ball(core, glow, Vector3(0.17, 0.12, 0.08), 0.07, Vector3(1, 0.7, 1))
	Craft.ball(core, glow, Vector3(-0.15, 0.11, -0.1), 0.06, Vector3(1, 0.7, 1))
	Craft.ball(core, glow, Vector3(0.02, 0.1, -0.2), 0.05, Vector3(1, 0.7, 1))

	var tele := _make_telegraph(parent, at, Vector2(3.3, 3.3), 0, Color("#6dff7a"))
	return {
		"idx": idx,
		"kind": "venom",
		"pos": at,
		"core": core,
		"telegraph": tele["mesh"],
		"tele_mat": tele["mat"],
		"offset": float(idx) * 0.95,
		"state": "idle",
	}


func _measure_lane(id: String, col: int, row: int, dir_x: int) -> float:
	var steps := 0
	var c := col + dir_x
	while c >= 0 and c < Maps.cols(id):
		var mark := Maps.tile(id, c, row)
		if BLOCKING.contains(mark):
			break
		steps += 1
		c += dir_x
	return float(steps) * Maps.CELL


func _build_dart_emitter(parent: Node3D, at: Vector3, dir_x: int, lane_len: float, idx: int, cave: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "DartEmitter_%d" % idx
	var wall_shift := Vector3(-float(dir_x) * 0.65, 0, 0)
	var home := at + wall_shift
	root.position = home
	parent.add_child(root)

	var f := float(dir_x)
	var stone := Craft.mat("stone", cave["rock_dark"])
	var stone_light := Craft.mat("stone", cave["rock"])
	var ivory := Craft.mat("stone", "#d6ccb4")
	var slit_mat := StandardMaterial3D.new()
	slit_mat.albedo_color = Color(cave["flame"])
	slit_mat.emission_enabled = true
	slit_mat.emission = Color(cave["flame"])
	slit_mat.emission_energy_multiplier = 0.85
	var dark := Craft.mat("stone", "#120e0c")
	var body := Node3D.new()
	root.add_child(body)
	# Pilar na parede e a cabeça de pedra de uma serpente com a boca aberta.
	Craft.block(body, stone, Vector3(0.62, 1.35, 0.95), Vector3(-0.02 * f, 0.68, 0), Vector3.ZERO, 0.07)
	Craft.block(body, stone_light, Vector3(0.7, 0.16, 1.02), Vector3(-0.02 * f, 1.36, 0), Vector3.ZERO, 0.05)
	Craft.block(body, stone_light, Vector3(0.7, 0.14, 1.02), Vector3(-0.02 * f, 0.07, 0), Vector3.ZERO, 0.05)
	# Crânio redondo, focinho que afina e mandíbula caída: lathes deitados no eixo do olhar.
	Craft.ball(body, stone_light, Vector3(f * 0.08, 0.86, 0), 0.31, Vector3(1.0, 0.85, 0.95))
	var snout := Craft.lathe(body, stone_light, PackedVector2Array([Vector2(0.0, -0.05), Vector2(0.21, 0.0), Vector2(0.19, 0.16), Vector2(0.14, 0.34), Vector2(0.1, 0.5), Vector2(0.0, 0.52)]), Vector3(f * 0.12, 0.9, 0), 9)
	snout.rotation_degrees = Vector3(0, 0, -90.0 * f)
	snout.scale = Vector3(0.72, 1.0, 1.05)
	var jaw := Craft.lathe(body, stone, PackedVector2Array([Vector2(0.0, -0.04), Vector2(0.16, 0.0), Vector2(0.14, 0.18), Vector2(0.1, 0.34), Vector2(0.0, 0.4)]), Vector3(f * 0.12, 0.6, 0), 9)
	jaw.rotation_degrees = Vector3(0, 0, -(90.0 + 13.0) * f)
	jaw.scale = Vector3(0.5, 1.0, 1.0)
	Craft.block(body, dark, Vector3(0.4, 0.06, 0.24), Vector3(f * 0.36, 0.7, 0), Vector3.ZERO, 0.02)
	Craft.block(body, slit_mat, Vector3(0.2, 0.05, 0.16), Vector3(f * 0.32, 0.68, 0), Vector3.ZERO, 0.015)
	for side: float in [-1.0, 1.0]:
		Craft.lathe(body, ivory, PackedVector2Array([Vector2(0.012, 0.0), Vector2(0.034, 0.08), Vector2(0.04, 0.13)]), Vector3(f * 0.54, 0.76, side * 0.1), 6)
		Craft.lathe(body, ivory, PackedVector2Array([Vector2(0.04, 0.0), Vector2(0.03, 0.06), Vector2(0.008, 0.11)]), Vector3(f * 0.48, 0.58, side * 0.09), 6)
		Craft.ball(body, slit_mat, Vector3(f * 0.3, 0.96, side * 0.2), 0.05, Vector3(1.1, 0.7, 0.8))
		Craft.block(body, stone, Vector3(0.22, 0.06, 0.1), Vector3(f * 0.3, 1.02, side * 0.2), Vector3(0, side * 14.0 * f, 0), 0.02)
		Craft.block(body, stone, Vector3(0.36, 0.08, 0.1), Vector3(-f * 0.02, 1.2, side * 0.3), Vector3(0, side * -22.0 * f, side * 10.0), 0.03)
		Craft.ball(body, dark, Vector3(f * 0.6, 0.97, side * 0.06), 0.022)
	Craft.bake(body)

	var start := home + Vector3(float(dir_x) * 0.72, 0, 0)
	var dir := Vector3(float(dir_x), 0, 0)
	# Telegraph shape=2 aponta em -Z no espaço local; rotacionamos para +X (-PI/2) ou -X (+PI/2).
	var yaw := -PI * 0.5 if dir_x > 0 else PI * 0.5
	lane_len = maxf(lane_len - 0.4, Maps.CELL)
	var tele := _make_telegraph(parent, start, Vector2(lane_len * 2.0, lane_len * 2.0), 2, Color(cave["flame"]), yaw)
	var warn := tele["mat"] as ShaderMaterial
	var hue := Color(cave["flame"])
	warn.set_shader_parameter("line_ratio", clampf(0.34 / maxf(lane_len, 1.0), 0.03, 0.2))
	warn.set_shader_parameter("edge_color", Color(hue, 0.4))
	warn.set_shader_parameter("fill_color", Color(hue, 0.07))
	warn.set_shader_parameter("crest_color", Color(hue, 0.55))

	var bolt := Node3D.new()
	bolt.name = "DartBolt_%d" % idx
	bolt.visible = false
	parent.add_child(bolt)
	var bolt_mat := Craft.mat("glow", cave["flame"], 3.4)
	Craft.block(bolt, bolt_mat, Vector3(0.86, 0.13, 0.13), Vector3.ZERO, Vector3.ZERO, 0.03)
	Craft.block(bolt, bolt_mat, Vector3(0.24, 0.24, 0.06), Vector3(-float(dir_x) * 0.28, 0, 0), Vector3(45.0, 0, 0), 0.01)
	var bolt_light := OmniLight3D.new()
	bolt_light.light_color = Color(cave["flame"])
	bolt_light.light_energy = 1.6
	bolt_light.omni_range = 4.2
	bolt_light.shadow_enabled = false
	bolt.add_child(bolt_light)

	return {
		"idx": idx,
		"start": start,
		"dir": dir,
		"length": lane_len,
		"telegraph": tele["mesh"],
		"tele_mat": tele["mat"],
		"bolt": bolt,
		"nozzle": root,
		"nozzle_home": home,
		"slit_mat": slit_mat,
		"color": cave["flame"],
		"state": "idle",
		"offset": float(idx) * 0.85,
	}


func _build_plate(parent: Node3D, at: Vector3, order_idx: int, cave: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "RunePlate_%d" % (order_idx + 1)
	root.position = at
	parent.add_child(root)

	var slab := Node3D.new()
	slab.name = "Slab"
	root.add_child(slab)

	var stone := Craft.mat("stone", cave["rock"])
	var dark := Craft.mat("stone", cave["rock_dark"])
	Craft.block(slab, dark, Vector3(1.58, 0.08, 1.58), Vector3(0, 0.04, 0), Vector3.ZERO, 0.03)
	Craft.block(slab, stone, Vector3(1.36, 0.07, 1.36), Vector3(0, 0.085, 0), Vector3.ZERO, 0.03)

	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = Color("#ffe27a")
	rune_mat.emission_enabled = true
	rune_mat.emission = Color("#ffcf52")
	rune_mat.emission_energy_multiplier = 1.4
	rune_mat.roughness = 0.35

	# Moldura rúnica brilhante na laje.
	for side: float in [-0.46, 0.46]:
		Craft.block(slab, rune_mat, Vector3(1.0, 0.03, 0.08), Vector3(0, 0.125, side), Vector3.ZERO, 0.01)
		Craft.block(slab, rune_mat, Vector3(0.08, 0.03, 1.0), Vector3(side, 0.125, 0), Vector3.ZERO, 0.01)
	Craft.block(slab, rune_mat, Vector3(0.36, 0.035, 0.36), Vector3(0, 0.125, 0), Vector3(0, 45.0, 0), 0.01)
	Craft.bake(slab)

	var beacon := Node3D.new()
	beacon.name = "Beacon"
	beacon.position = Vector3(0, 0.52, 0)
	beacon.visible = false
	root.add_child(beacon)
	Craft.block(beacon, rune_mat, Vector3(0.22, 0.22, 0.22), Vector3.ZERO, Vector3(45.0, 0, 45.0), 0.02)

	var light := OmniLight3D.new()
	light.light_color = Color("#ffcf52")
	light.light_energy = 0.9
	light.omni_range = 4.2
	light.shadow_enabled = false
	light.position = Vector3(0, 0.7, 0)
	root.add_child(light)

	var label := Label3D.new()
	label.text = ROMAN[clampi(order_idx, 0, ROMAN.size() - 1)]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.font_size = 54
	label.outline_size = 12
	label.modulate = Color("#fff0a8")
	label.no_depth_test = true
	label.position = Vector3(0, 1.15, 0)
	root.add_child(label)

	return {
		"order": order_idx,
		"pos": at,
		"slab": slab,
		"beacon": beacon,
		"rune_mat": rune_mat,
		"light": light,
		"label": label,
	}


func _build_gate_cell(parent: Node3D, at: Vector3, cave: Dictionary) -> Dictionary:
	var visual := Node3D.new()
	visual.name = "RuneGate"
	visual.position = at
	parent.add_child(visual)

	var iron := Craft.mat("iron", "#343642")
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(cave["glow"])
	bar_mat.emission_enabled = true
	bar_mat.emission = Color(cave["glow"])
	bar_mat.emission_energy_multiplier = 1.6
	for offset: float in [-0.66, -0.22, 0.22, 0.66]:
		Craft.block(visual, iron, Vector3(0.14, 2.55, 0.14), Vector3(offset, 1.28, 0), Vector3.ZERO, 0.02)
	Craft.block(visual, iron, Vector3(Maps.CELL, 0.22, 0.24), Vector3(0, 2.25, 0), Vector3.ZERO, 0.03)
	Craft.block(visual, bar_mat, Vector3(Maps.CELL * 0.96, 0.12, 0.28), Vector3(0, 1.25, 0), Vector3.ZERO, 0.02)
	Craft.bake(visual)

	var body := StaticBody3D.new()
	body.name = "GateCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Maps.CELL, 3.0, Maps.CELL * 0.7)
	shape.shape = box
	shape.position = Vector3(0, 1.5, 0)
	body.add_child(shape)

	return {"visual": visual, "shape": shape, "bar_mat": bar_mat}
