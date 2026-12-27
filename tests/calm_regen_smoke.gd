extends SceneTree
## Vida que volta sozinha fora de combate, para o anfitrião e para o cliente.
##   ... --headless --script res://tests/calm_regen_smoke.gd -- host 41961
##   ... --headless --script res://tests/calm_regen_smoke.gd -- client 41961

const Data = preload("res://scripts/game/game_data.gd")
var _failures := 0


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 40.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	if not ok:
		_failures += 1
	print("PASS " if ok else "FAIL ", text)


func ticks(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = args[0]
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		await create_timer(3.0).timeout
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2):
		check(false, "os dois jogadores entram")
		quit(1)
		return
	await ticks(1.0)
	var me: Variant
	var other: Variant
	for p: Node3D in players.get_children():
		if p.is_multiplayer_authority():
			me = p
		else:
			other = p
	var x := 84.0 if host else 92.0
	me.global_position = Vector3(x, WorldTerrain.height_at(x, -8) + 0.1, -8)
	me.reset_physics_interpolation()
	if host:
		# bate no cliente uma vez, como um inimigo faria
		await ticks(12.0)
		other.deal_damage_from_server(10.0, other.global_position + Vector3.RIGHT)
		me.health = 40.0
		me._calm_time = 100.0
		await ticks(4.0)
		var want: float = me.max_health * Data.CALM_REST_PCT * 4.0
		check(absf(me.health - 40.0 - want) <= want * 0.3, "4 s de calma devolvem perto de %.1f (%.1f)" % [want, me.health - 40.0])
		director.call("note_fight", 1)
		var hp: float = me.health
		await ticks(4.0)
		check(is_equal_approx(me.health, hp), "golpe dado para a recuperação")
		await ticks(4.0)
		check(me.health > hp, "e ela recomeça depois de %d s" % int(Data.CALM_REST_DELAY))
		director.call("_queue_spawn", "wolf", 0.0, 0)
		check(await until(func() -> bool: return not director.call("get_enemies").is_empty(), 5.0), "lobo aparece")
		for e: Node3D in director.call("get_enemies"):
			e.set_physics_process(false)
			e.global_position = me.global_position + Vector3(-7, 0, 0)
		await ticks(0.6)
		hp = me.health
		await ticks(2.0)
		check(is_equal_approx(me.health, hp), "com inimigo a 7 m não recupera")
		me.health = me.max_health - 0.1
		for e: Node3D in director.call("get_enemies"):
			e.free()
		await ticks(1.2)
		check(is_equal_approx(me.health, me.max_health), "para no máximo")
		me.health = 0.0
		me.down_timer = 5.0
		me.downed = true
		await ticks(1.2)
		check(me.health == 0.0, "caído não recupera")
		await create_timer(2.0).timeout
	else:
		me.health = 50.0
		me._calm_time = 0.0
		check(await until(func() -> bool: return me.health > 50.0, 9.0), "o cliente recupera sozinho")
		var top: Array = [me.health]
		check(await until(func() -> bool:
			var hurt: bool = me.health < float(top[0]) - 3.0
			top[0] = me.health
			return hurt, 20.0), "o cliente leva o golpe")
		check(me._calm_time < 0.5, "o golpe avisa o cliente")
		var low: float = me.health
		await ticks(4.0)
		check(is_equal_approx(me.health, low), "não recupera logo depois do golpe")
		check(await until(func() -> bool: return me.health > low, 5.0), "depois volta a recuperar")
	print("CALM ", args[0], " PASS" if _failures == 0 else " FAIL")
	quit(0 if _failures == 0 else 1)
