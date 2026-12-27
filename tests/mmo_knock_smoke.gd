extends SceneTree
## O primeiro aperto de mãos se perde e o jogo entra sozinho na tentativa seguinte. Um intermediário
## (UDP) engole tudo que passa nos primeiros segundos de cada conexão nova. Servidor na porta dada:
##   ... --headless --script res://tests/mmo_knock_smoke.gd -- --online 41700
var front := PacketPeerUDP.new()
var back: PacketPeerUDP
var from_port := 0
var swallowed := 0
var swallow_doors := 0      # quantas conexões novas ainda serão engolidas
var target := 0


func _process(_delta: float) -> bool:
	while front.is_bound() and front.get_available_packet_count() > 0:
		var data := front.get_packet()
		if front.get_packet_port() != from_port:
			from_port = front.get_packet_port()
			swallow_doors -= 1
			back = PacketPeerUDP.new()
			back.connect_to_host("127.0.0.1", target)
		if swallow_doors >= 0:
			swallowed += 1
		else:
			back.put_packet(data)
	while back != null and back.get_available_packet_count() > 0:
		front.set_dest_address("127.0.0.1", from_port)
		front.put_packet(back.get_packet())
	return false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	target = int(OS.get_cmdline_user_args()[1])
	var failed := 0
	front.bind(target + 5, "127.0.0.1")
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var net := root.get_node("NetworkManager")
	net.set("server_port", target + 5)
	net.call("set_login", "teimosa", "senha de teste")
	swallow_doors = 1
	var res: Dictionary = await net.call("ask", "register")
	failed += int(not res.get("ok", false) or swallowed == 0)
	print("PASS " if res.get("ok", false) and swallowed > 0 else "FAIL ", "a conta é criada na segunda tentativa (%d pacotes perdidos) %s" % [swallowed, res.get("error", "")])
	await net.call("ask", "create", {"class": "guardian", "name": "TEIMOSA", "appearance": {}})
	swallowed = 0
	swallow_doors = 2
	net.call("enter_world", "guardian")
	var limit := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < limit and not net.call("is_session_active"):
		await process_frame
	var ok: bool = net.call("is_session_active") and swallowed > 0
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", "entra no mundo na terceira tentativa (%d pacotes perdidos)" % swallowed)
	net.call("leave_game", "")
	print("RESULT ", failed)
	quit(failed)
