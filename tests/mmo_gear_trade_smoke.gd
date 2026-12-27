extends SceneTree
## Vender, recomprar e proteger peça no mundo online, com o servidor mandando.
## Servidor com --gm=anateste (como em mmo_server_smoke.gd); depois:
##   ... --headless --script res://tests/mmo_gear_trade_smoke.gd -- --online a <porta>
var net: Node
var director: Node
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 8.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", text)


func gold() -> int:
	return int(director.get("stash").get("gold", 0))


func run() -> void:
	create_timer(85.0).timeout.connect(func() -> void: quit(9))
	var args := OS.get_cmdline_user_args()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	net = root.get_node("NetworkManager")
	net.set("server_port", int(args[2]))
	net.call("set_login", "anateste", "segredo123")
	for i in 20:
		if (await net.call("ask", "register")).get("ok", false):
			break
		await create_timer(0.5).timeout
	await net.call("ask", "create", {"class": "guardian", "name": "ANA", "appearance": {}})
	net.call("enter_world", "guardian")
	var id := func() -> int: return net.multiplayer.get_unique_id()
	check(await until(func() -> bool: return net.call("is_session_active") and director.call("player_for_peer", id.call()) != null and (director.get("progress") as Dictionary).has(id.call()), 25.0), "entrou no mundo")
	var me: Node3D = director.call("player_for_peer", id.call())
	var trade: Node = director.get("gear_trade")
	director.get("chat").call("send", "/item leather_armor 1")
	director.get("chat").call("send", "/item iron_armor 1")
	check(await until(func() -> bool: return director.call("has_gear", id.call(), "leather_armor") and director.call("has_gear", id.call(), "iron_armor")), "Ana tem as peças")
	director.rpc_id(1, "request_equip", "armor", "iron_armor")
	await create_timer(0.8).timeout
	var before := gold()
	trade.rpc_id(1, "request_sell", "leather_armor")
	await create_timer(1.0).timeout
	check(director.call("has_gear", id.call(), "leather_armor"), "longe do Elfo o servidor recusa")
	var elf: Node3D = get_first_node_in_group("traveling_elf")
	me.global_position = elf.global_position + Vector3(0, 0.3, 1.5)
	await create_timer(1.2).timeout
	trade.rpc_id(1, "request_lock", "leather_armor", true)
	check(await until(func() -> bool: return trade.call("locked", id.call(), "leather_armor")), "o cadeado chega do servidor")
	trade.rpc_id(1, "request_sell", "leather_armor")
	await create_timer(1.0).timeout
	check(director.call("has_gear", id.call(), "leather_armor") and gold() == before, "protegida não vende")
	trade.rpc_id(1, "request_lock", "leather_armor", false)
	var price: int = trade.call("value_of", id.call(), "leather_armor")
	trade.rpc_id(1, "request_sell", "leather_armor")
	trade.rpc_id(1, "request_sell", "leather_armor")
	check(await until(func() -> bool: return not director.call("has_gear", id.call(), "leather_armor") and gold() == before + price), "vendeu uma vez, +%d" % price)
	trade.rpc_id(1, "request_rebuy", "leather_armor")
	check(await until(func() -> bool: return director.call("has_gear", id.call(), "leather_armor") and gold() == before), "recomprou pelo mesmo preço")
	print("RESULT %d" % failed)
	net.call("leave_game", "")
	quit(failed)
