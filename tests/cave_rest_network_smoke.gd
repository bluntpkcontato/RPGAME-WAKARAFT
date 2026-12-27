extends SceneTree
## Descanso das cavernas: quem faz espera 3 dias; outro personagem entra na hora.
##   ... --script res://tests/cave_rest_network_smoke.gd -- host 41655
##   ... --script res://tests/cave_rest_network_smoke.gd -- client 41655

const Maps = preload("res://scripts/world/cave_maps.gd")
var director: Node
var caves: Node3D
var _bad := 0


func _initialize() -> void:
	run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(test: Callable, seconds := 60.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	if not ok:
		_bad += 1
	print("PASS " if ok else "FAIL ", text)


func below(p: Node3D) -> bool:
	return Maps.cave_at(p.global_position) == "ferro"


## Afasta, volta à boca e espera a passagem agir.
func try_enter(me: Node3D) -> bool:
	caves.call("place", me, Maps.surface_exit("ferro") + Vector3(0, 0.3, 0))
	await until(func() -> bool: return bool(caves.get("_armed")) and not bool(caves.get("_travelling")), 5.0)
	caves.call("place", me, Maps.mouth_trigger("ferro"))
	return await until(func() -> bool: return below(me), 2.5)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	caves = director.get("caves")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = args[0]
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2):
		check(false, "os dois jogadores entram")
		quit(1)
		return
	await frames(60)
	var me: Node3D
	var other: Node3D
	for p: Node3D in players.get_children():
		if p.is_multiplayer_authority():
			me = p
		else:
			other = p
	if host:
		await as_host(me, other)
	else:
		await as_client(me)
	print("CAVE_REST ", args[0], " PASS" if _bad == 0 else " FAIL")
	quit(1 if _bad else 0)


func as_host(me: Node3D, other: Node3D) -> void:
	var day := int(director.get("day"))
	var trials: Node = caves.get("trials")
	check(await try_enter(me), "o anfitrião entra na caverna aberta")
	trials.call("open_seal", "ferro")
	caves.call("place", me, Maps.spot("ferro", "C") + Vector3(1.5, 0.1, 0))
	me.set("_invulnerable", 999.0)
	var boss_alive := func() -> bool: return get_nodes_in_group("enemies").any(func(e: Node) -> bool: return e.get("kind") == "cave_troll" and e.call("is_alive"))
	check(await until(boss_alive, 5.0), "o guardião desperta")
	for e: Node in get_nodes_in_group("enemies"):
		if e.get("kind") == "cave_troll":
			director.call("on_enemy_died", e) if director.has_method("on_enemy_died") else caves.call("guardian_fallen", "ferro")
			e.queue_free()
	await frames(5)
	check(caves.call("chest_state", "ferro") == "cleared", "guardião caído destranca o baú")
	caves.call("place", me, Maps.spot("ferro", "C") + Vector3(1.5, 0.1, 0))
	caves.call("open_chest", "ferro", 1)
	check(caves.call("days_left", "ferro") == 3, "quem fez espera 3 dias")
	caves.call("place", me, Maps.surface_exit("ferro"))
	await frames(60)
	check(caves.call("chest_state", "ferro") == "held" and not trials.call("is_solved", "ferro"), "a caverna se refaz quando todos saem")
	check(caves.call("status", "ferro") == "looted", "a missão continua cumprida")
	check(not await try_enter(me), "o mesmo personagem é barrado")
	check((caves.get("_signs")["ferro"] as Label3D).visible, "a boca mostra o aviso: " + (caves.get("_signs")["ferro"] as Label3D).text)
	var snap: Dictionary = bytes_to_var(var_to_bytes(caves.call("snapshot")))
	caves.call("reset_state")
	check(caves.call("days_left", "ferro") == 0, "mundo novo começa sem espera")
	caves.call("restore", snap)
	check(caves.call("days_left", "ferro") == 3, "a espera sobrevive ao salvar e carregar")
	director.set("day", day + 2)
	check(not await try_enter(me), "no 2º dia ainda fechada")
	check(await until(func() -> bool: return below(other), 40.0), "outro personagem entra enquanto o anfitrião espera")
	await until(func() -> bool: return not below(other), 40.0)
	director.set("day", day + 3)
	check(await try_enter(me), "no 3º dia abre de novo")
	check(caves.call("chest_state", "ferro") == "held", "com o baú trancado outra vez")
	caves.call("place", me, Maps.surface_exit("ferro"))
	# Mundo salvo antes desta regra.
	caves.call("restore", {"cleared": ["ferro"], "looted": ["ferro"], "solved": ["ferro"]})
	await frames(60)
	check(caves.call("chest_state", "ferro") == "held" and caves.call("status", "ferro") == "looted", "mundo antigo: caverna feita volta a ficar disponível")
	# Descanso do convidado chega até ele.
	caves.get("rest")["ferro"] = {caves.call("_hero", other.get_multiplayer_authority()): int(director.get("day")) + 3}
	director.call("_sync_clock", "day", 1.0, 600.0, int(director.get("day")))
	caves.call("_broadcast")
	await frames(240)


func as_client(me: Node3D) -> void:
	check(await until(func() -> bool: return caves.call("status", "ferro") == "looted" and caves.call("chest_state", "ferro") == "held", 60.0), "convidado vê a caverna refeita")
	await frames(600)
	check(caves.call("days_left", "ferro") == 0, "convidado não tem espera")
	check(await try_enter(me), "convidado entra")
	await frames(120)
	caves.call("place", me, Maps.surface_exit("ferro"))
	check(await until(func() -> bool: return int(caves.call("days_left", "ferro")) > 0, 60.0), "convidado recebe a própria espera")
	check(not await try_enter(me), "e também é barrado")
