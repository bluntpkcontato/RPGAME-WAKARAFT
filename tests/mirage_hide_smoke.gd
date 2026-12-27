extends "res://tests/mirage_smoke.gd"
## Zahra volta a se esconder: desmancha à vista de quem sai e não reaparece no mesmo passo.

func run() -> void:
	args = PackedStringArray([".","solo","57971"])
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave",false)
	director.set("character_save_enabled",false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Some"
	hud.port_input.text = args[2]
	hud.start_host()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count()==1,60):
		print("FAIL entrada")
		quit(1)
		return
	hero = players.get_child(0)
	hero.immortal = true
	preload("res://scripts/world/desert_storm.gd").forced = 0.
	preload("res://scripts/world/desert_mirage.gd").hidden_for = 3.
	city = get_first_node_in_group("mirage_city")
	var walls: StaticBody3D = city.get_node("Walls")
	await go(Map.ZAHRA+Vector2(-30,1))
	check(await until(func() -> bool: return city.form==1.),"revela-se de perto")
	await go(Map.ZAHRA+Vector2(-35,1))
	check(city._want,"passar perto sem entrar não a desfaz")
	await go(Map.ZAHRA+Vector2(-15,1))
	await go(Map.ZAHRA+Vector2(-26,1))
	check(await until(func() -> bool: return city.form==0. and not city.get_node("Town").visible,4),"some à vista de quem sai")
	check(walls.collision_layer==0,"parede some junto")
	await go(Map.ZAHRA+Vector2(-15,1))
	await create_timer(3.5).timeout
	check(city.form==0. and walls.collision_layer==0,"quem volta na hora só acha areia")
	await go(Map.ZAHRA+Vector2(-50,1))
	await go(Map.ZAHRA+Vector2(-30,1))
	check(await until(func() -> bool: return city.form==1.,6),"quem procura de novo acha")
	quit(int(failed))
