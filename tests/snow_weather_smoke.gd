extends SceneTree
## Neva só em alguns lugares: liga chegando, some ao sair, e não gasta nada fora deles.
##   godot --headless --path . --script res://tests/snow_weather_smoke.gd

const Snow = preload("res://scripts/world/snow_map.gd")
const Weather = preload("res://scripts/world/snow_weather.gd")
var failures := 0


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func _initialize() -> void:
	run.call_deferred()


func look_at_spot(camera: Camera3D, at: Vector3, seconds: float) -> void:
	camera.position = at + Vector3(0, 20, 14)
	camera.look_at(at)
	await create_timer(seconds).timeout


func run() -> void:
	for spot: Array in [["Picos", Snow.CRYSTALS], ["Forte", Snow.CASTLE], ["Cabana", Snow.CABIN], ["Paredão", Snow.MURAL]]:
		check(Weather.at((spot[1] as Vector2) + Snow.CENTER).x > 0.3, "%s: neva" % spot[0])
	for spot: Array in [["Vila", Snow.VILLAGE], ["Lago", Snow.LAKE], ["Enseada", Snow.BAY], ["Portão", Snow.GATE], ["Acampamento", Snow.CAMP], ["Santuário", Snow.SANCTUARY]]:
		check(Weather.at((spot[1] as Vector2) + Snow.CENTER).x < 0.01, "%s: tempo limpo" % spot[0])
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var fall := Weather.new()
	root.add_child(fall)
	await look_at_spot(camera, Snow.world(Snow.VILLAGE), 0.3)
	check(not fall.visible and not fall.emitting, "na vila o emissor fica desligado")
	await look_at_spot(camera, Snow.world(Snow.CRYSTALS), 4.0)
	check(fall.visible and fall.emitting and fall.force > 0.95 and Weather.gloom > 0.95, "nos picos chega à força cheia (%.2f)" % fall.force)
	await look_at_spot(camera, Snow.world(Snow.LAKE), 1.0)
	check(fall.visible and fall.force < 0.9, "saindo, vai parando aos poucos (%.2f)" % fall.force)
	await create_timer(7.0).timeout
	check(not fall.visible and Weather.gloom == 0.0, "e depois desliga de vez")
	await look_at_spot(camera, Snow.world(Snow.CRYSTALS), 2.0)
	await look_at_spot(camera, Vector3(0, 0, 20), 0.3)
	check(not fall.visible and Weather.gloom == 0.0, "de volta ao Ermo some na hora")
	print("SNOW WEATHER ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(0 if failures == 0 else 1)
