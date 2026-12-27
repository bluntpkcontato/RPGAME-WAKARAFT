extends SceneTree
## Depois de mmo_server_smoke, com o servidor desligado e ligado de novo na mesma pasta de dados:
##   ... --headless --script res://tests/mmo_restart_smoke.gd -- --online 41700
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, text: String) -> void:
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", text)

func run() -> void:
	var net := root.get_node("NetworkManager")
	net.set("server_port", int(OS.get_cmdline_user_args()[1]))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	net.call("set_login", "anateste", "segredo123")
	var res: Dictionary = {}
	for i in 6:      # o servidor pode ainda estar abrindo
		res = await net.call("ask", "login")
		if res.get("ok", false):
			break
	check(res.get("ok", false) and int(res["characters"]["guardian"]["progress"]["xp"]) > 0, "conta e XP resistem a reiniciar o servidor")
	res = await net.call("ask", "login", {"v": 999})
	check(not res.get("ok", true) and str(res["error"]).contains("versão"), "versão diferente é recusada")
	net.call("enter_world", "guardian")
	var limit := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < limit and int(director.get("stash").get("gold", 0)) == 0:
		await process_frame
	check(int(director.get("stash").get("gold", 0)) > 500, "o ouro também (%d)" % int(director.get("stash").get("gold", 0)))
	await create_timer(3.0).timeout
	check(int(director.get("quests").get("captain")) == 2, "e as missões (%s)" % director.get("quests").get("captain"))
	res = await net.call("ask", "enter", {"class": "guardian"})
	check(not res.get("ok", true) and str(res["error"]).contains("já está no mundo"), "a mesma conta não entra duas vezes")
	res = await net.call("ask", "register")
	check(res.get("ok", false), "repetir \"Criar conta\" com a mesma senha só entra")
	net.call("set_login", "anateste", "outra senha")
	res = await net.call("ask", "register")
	check(not res.get("ok", true), "com outra senha, não toma a conta")
	print("RESULT ", failed)
	quit(failed)
