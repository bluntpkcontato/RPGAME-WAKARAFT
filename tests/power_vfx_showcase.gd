extends SceneTree
## Captura screenshots de todos os novos VFX modelados no Blender dentro do mundo real (main.tscn),
## sem precisar abrir servidor ENet.
##   godot --path . --script res://tests/power_vfx_showcase.gd -- <out_dir>

const PowerFx = preload("res://scripts/combat/power_fx.gd")
const FireFx = preload("res://scripts/combat/fire_fx.gd")
const ThunderFx = preload("res://scripts/combat/thunder_fx.gd")
const BladeFx = preload("res://scripts/combat/blade_fx.gd")
const GunFx = preload("res://scripts/combat/gun_fx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const GameData = preload("res://scripts/game/game_data.gd")

var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://docs/art/power_vfx")
	DirAccess.make_dir_recursive_absolute(_out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 5:
		await process_frame

	# Esconder HUDs para mostrar a cena limpa
	for hud_name: String in ["MultiplayerHud", "GameHud"]:
		var n := current_scene.find_child(hud_name, true, false)
		if n != null and n is CanvasLayer:
			(n as CanvasLayer).visible = false
		elif n != null and n is Control:
			(n as Control).visible = false

	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	if director.has_method("_enter_phase"):
		director.call("_enter_phase", "day")

	PowerModels.warmup()

	# Câmera isométrica estilizada focada na clareira
	var spot := WorldTerrain.snap(Vector3(0.0, 0.0, 8.0))
	var cam := Camera3D.new()
	cam.fov = 42.0
	current_scene.add_child(cam)
	cam.global_position = spot + Vector3(0.0, 10.5, 13.5)
	cam.look_at(spot + Vector3(0.0, 1.8, 0.0), Vector3.UP)
	cam.make_current()

	var stage := Node3D.new()
	stage.name = "VfxStage"
	current_scene.add_child(stage)

	# Avatar dummy (para efeitos presos ao herói)
	var hero := Node3D.new()
	hero.name = "DummyHero"
	stage.add_child(hero)
	hero.global_position = spot + Vector3(-2.8, 0.0, 0.0)
	var aim := Vector3(1.0, 0.0, -0.2).normalized()

	await create_timer(0.3).timeout

	# 1 & 2. GUARDIÃO ULT — JULGAMENTO (Espada Gigante Espiritual Amarela!)
	var judg_power: Dictionary = GameData.CLASS_POWERS["guardian"][4]
	PowerFx.play(stage, "cast_judgment", {"at": hero.global_position, "aim": aim, "spot": spot, "power": judg_power})
	await create_timer(0.45).timeout
	await _shot("01_guardian_judgment_sky")
	await create_timer(0.33).timeout
	PowerFx.play(stage, "pillar", {"at": spot + Vector3(2.2, 0.0, -0.8)})
	PowerFx.play(stage, "pillar", {"at": spot + Vector3(-1.8, 0.0, 1.4)})
	PowerFx.play(stage, "judgment", {"at": spot, "radius": 3.2})
	await create_timer(0.18).timeout
	await _shot("02_guardian_judgment_impact")
	await create_timer(1.8).timeout

	# 3. GUARDIÃO — ESCUDO AEGIS + GRITO DE GUERRA (COROA) + SALTO (CRATERA) + REDEMOINHO
	hero.global_position = spot + Vector3(-3.0, 0.0, 0.6)
	PowerFx.play(stage, "cast_charge", {"at": hero.global_position, "aim": aim, "player": stage.get_path_to(hero), "power": GameData.CLASS_POWERS["guardian"][2]})
	PowerFx.play(stage, "warcry", {"at": spot + Vector3(0.4, 0.0, -0.8), "radius": 6.0})
	PowerFx.play(stage, "leap", {"at": spot + Vector3(3.4, 0.0, 0.8), "radius": 2.8})
	await create_timer(0.22).timeout
	await _shot("03_guardian_aegis_warcry_leap")
	await create_timer(1.4).timeout

	# 4. GUARDIÃO DUAS ESPADAS — DANÇA DAS LÂMINAS + CORTE CRUZADO + CICLONE
	hero.global_position = spot + Vector3(-2.6, 0.0, 0.5)
	BladeFx.play(stage, "cast_bladedance", {"at": hero.global_position, "player": stage.get_path_to(hero)})
	BladeFx.play(stage, "crosscut", {"at": spot + Vector3(1.0, 0.0, -0.2), "aim": aim, "reach": 3.0})
	BladeFx.play(stage, "cyclone", {"at": spot + Vector3(3.4, 0.0, 1.0), "radius": 2.6, "index": 0})
	await create_timer(0.16).timeout
	await _shot("04_dual_blades_dance_cross")
	await create_timer(1.5).timeout

	# 5. ARCANISTA GELO — COMETA + ESPINHOS + BARREIRA + RAIO + ONDA
	hero.global_position = spot + Vector3(-3.2, 0.0, 0.4)
	PowerFx.play(stage, "barrier", {"player": stage.get_path_to(hero), "seconds": 2.0})
	PowerFx.play(stage, "cast_comet", {"at": hero.global_position, "spot": spot + Vector3(1.2, 0.0, -0.5), "power": GameData.CLASS_POWERS["arcanist"][0]})
	PowerFx.play(stage, "spike", {"at": spot + Vector3(3.5, 0.0, 0.9)})
	PowerFx.play(stage, "spike", {"at": spot + Vector3(4.5, 0.0, 0.2)})
	PowerFx.play(stage, "beam", {"peer": 1, "at": hero.global_position + Vector3(0.0, 1.1, 0.0), "aim": aim, "reach": 8.0, "seconds": 1.0})
	await create_timer(0.32).timeout
	await _shot("05_arcanist_ice_powers")
	await create_timer(1.6).timeout

	# 6. ARCANISTA FOGO — METEORO + PRESAS DE MAGMA (ANEL / MURALHA)
	FireFx.play(stage, "cast_meteor", {"at": hero.global_position, "spot": spot + Vector3(-0.6, 0.0, 0.0), "power": GameData.STYLE_POWERS["fire"][0]})
	FireFx.play(stage, "firewall", {"at": spot + Vector3(2.8, 0.0, 0.0), "a": spot + Vector3(2.8, 0.0, -3.2), "b": spot + Vector3(2.8, 0.0, 3.2), "seconds": 2.0})
	await create_timer(0.34).timeout
	await _shot("06_arcanist_fire_meteor_wall")
	await create_timer(1.6).timeout

	# 7. ARCANISTA RAIO — LANÇA DO RELÂMPAGO (TROVÃO + TEMPESTADE + CAMPO ESTÁTICO)
	hero.global_position = spot + Vector3(-3.2, 0.0, 0.6)
	ThunderFx.play(stage, "static", {"player": stage.get_path_to(hero), "radius": 3.4, "seconds": 2.0})
	ThunderFx.play(stage, "thunderclap", {"at": spot + Vector3(0.4, 0.0, -0.4), "radius": 2.6})
	ThunderFx.play(stage, "strike", {"at": spot + Vector3(3.0, 0.0, 0.8), "radius": 1.6})
	ThunderFx.play(stage, "discharge", {"at": spot + Vector3(-0.2, 0.0, 1.5), "radius": 3.4, "ends": PackedVector3Array()})
	await create_timer(0.16).timeout
	await _shot("07_arcanist_thunder_spears")
	await create_timer(1.4).timeout

	# 8. PATRULHEIRO (ARCO & ARMAS DUPLAS) — LANÇA PERFURANTE + EXPLOSIVA + GIRO DA MORTE + QUEBRA
	hero.global_position = spot + Vector3(-3.2, 0.0, 0.4)
	PowerFx.play(stage, "pierce", {"at": hero.global_position + Vector3(0.0, 1.15, 0.0), "aim": aim, "reach": 11.0})
	PowerFx.play(stage, "blast_fly", {"at": hero.global_position + Vector3(0.0, 1.3, 0.0), "spot": spot + Vector3(2.5, 0.0, 1.2), "flight": 0.4, "radius": 2.8})
	GunFx.play(stage, "cast_deathspin", {"at": spot + Vector3(-1.4, 0.0, -1.6), "player": stage.get_path_to(hero)})
	GunFx.play(stage, "breakshot", {"player": stage.get_path_to(hero), "at": spot + Vector3(0.6, 0.0, -1.4), "aim": aim, "reach": 4.5, "arc": 64.0})
	await create_timer(0.12).timeout
	await _shot("08_ranger_bow_guns")
	await create_timer(1.1).timeout

	# 9. ESFERA ESPIRITUAL HIRA (COMETA / NOVA GLACIAL / ORBES DE COMBO ELEMENTALISTA)
	PowerModels.frost_nova_sphere(stage, spot + Vector3(-2.4, 0.0, 0.2), 3.4)
	PowerFx.play(stage, "cast_comet", {"at": hero.global_position, "spot": spot + Vector3(1.8, 0.0, -0.4), "power": GameData.CLASS_POWERS["arcanist"][0]})
	await create_timer(0.24).timeout
	await _shot("09_hira_spirit_spheres_ice")
	await create_timer(1.5).timeout

	# 10. SUBCLASSES — DRUIDA (BOSQUE/RAÍZES/LÓTUS) + CAÇADOR (ARMADILHA) + ASSASSINO (VÓRTICE) + BASTIÃO
	PowerModels.druid_grove_fx(stage, spot + Vector3(-2.6, 0.0, 0.4), 2.8, 2.0)
	PowerModels.hunter_trap_snap(stage, spot + Vector3(0.9, 0.0, 1.1), 2.4)
	PowerModels.shadow_vortex_burst(stage, spot + Vector3(3.0, 0.0, -0.4))
	PowerModels.aegis_bastion(stage, spot + Vector3(0.4, 0.0, -1.8), aim, 3.6)
	await create_timer(0.22).timeout
	await _shot("10_subclasses_druid_hunter_assassin")
	await create_timer(0.5).timeout

	print("SHOWCASE OK -> ", _out)
	quit(0)


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))
	print("SHOT ", label)
