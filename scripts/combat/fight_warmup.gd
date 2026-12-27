extends RefCounted
## Ensaio da luta: com o mundo ainda carregando, cada poder toca uma vez longe de todos. Assim os
## shaders, malhas e materiais já estão prontos no primeiro golpe de verdade, em vez de travar a
## tela no meio do combate. Uma câmera escondida filma o ensaio: sem ninguém olhando, a placa de
## vídeo não prepara tudo. O visual não muda: são os mesmos efeitos.
## Também guarda um material de cada tipo usado: quando o último some, o Godot joga o shader fora
## e o golpe seguinte paga a conta de novo.

const GameData = preload("res://scripts/game/game_data.gd")
const PowerFx = preload("res://scripts/combat/power_fx.gd")
const FireFx = preload("res://scripts/combat/fire_fx.gd")
const ThunderFx = preload("res://scripts/combat/thunder_fx.gd")
const BladeFx = preload("res://scripts/combat/blade_fx.gd")
const BasicFx = preload("res://scripts/combat/basic_fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const MobVisual = preload("res://scripts/enemies/mob_model_visual.gd")
const Corpse = preload("res://scripts/combat/enemy_corpse.gd")
const HeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const HeroGhost = preload("res://scripts/player/hero_ghost.gd")
const PathCue = preload("res://scripts/combat/path_cue.gd")
const MobPowers := preload("res://scripts/combat/mob_powers_fx.gd")
const SlamCue = preload("res://scripts/combat/slam_cue.gd")
const PIPS := preload("res://shaders/mark_pips.gdshader")
const SpiritFx = preload("res://scripts/combat/spirit_fx.gd")
const ExtraFx = preload("res://scripts/combat/extra_fx.gd")
const Beast = preload("res://scripts/player/druid_form_visual.gd")
const LootBag = preload("res://scripts/world/loot_bag.gd")
const FAR := Vector3(4000.0, 0.0, 4000.0)      # fora do mapa: ninguém vê nem ouve
const NecroFx = preload("res://scripts/combat/necro_fx.gd")
const MinionRig = preload("res://scripts/game/minion_rig.gd")
const STYLES := {"arcanist": ["ice", "fire", "thunder"], "guardian": ["shield", "dual"], "ranger": ["bow"], "necromancer": ["shadow"]}
const POWERS := ["beam", "beam_end", "wave", "spike", "frozen", "leap", "bash", "warcry", "pillar", "judgment", "blessed", "pierce", "kick"]
const FIRE := ["meteor", "flamering", "firewall", "combustion", "ember_blast", "burning_ground"]
const THUNDER := ["thunderclap", "chain", "storm", "strike", "arc", "discharge", "static_shock"]
const BLADE := ["crosscut", "dance_cut"]
const BASICS := ["bash", "crack", "quake", "thrust", "vine", "vine_spin", "rake", "mend", "pierce", "dervish", "blast_ice", "blast_fire", "blast_thunder", "reap", "reap_spin"]
const HITS := ["impact", "impact_big", "ice_hit", "fire_hit", "thunder_hit", "arrow_hit", "crit", "enemy_death", "frost", "poof"]
const SHOTS := ["arrow", "bolt", "orb", "fire_bolt", "fire_orb", "thunder_bolt", "thunder_orb", "necro_bolt", "necro_plague", "feather", "rune_feather", "sonar"]
const PARTICLES_HELD := 48

const FORMS := ["tiger", "bear", "eagle", "dolphin", "gorilla", "elephant", "griffin", "shark"]
const DRUID := ["druid_gather", "druid_shift", "druid_mend", "druid_breath", "druid_pulse", "druid_rend", "druid_rush", "druid_frenzy", "druid_quake",
	"druid_roots", "druid_roar", "druid_hunt", "druid_bark", "druid_storm", "druid_gale", "druid_talons", "druid_spring", "druid_land",
	"druid_wind", "druid_jet", "druid_tide", "druid_whirl", "druid_song",
	"x_thorns", "x_swarm", "x_strangle", "x_moon", "x_stampede",
	"x_crypt_hands", "x_soul_spiral", "x_bone_prison", "x_reaper_scythe", "x_plague_nova", "x_plague_burst"]
## Golpes que só as Feras Primais têm, ou que mudam de peça nelas.
const PRIMAL := [["druid_rend", "gorilla"], ["druid_frenzy", "gorilla"], ["druid_boulder", "gorilla"], ["druid_quake", "elephant"],
	["druid_storm", "griffin"], ["druid_rend", "shark"]]
const NECRO := ["necro_plague", "necro_epidemic", "necro_pact", "necro_drain", "necro_drain_tick", "necro_drain_end", "necro_detonate",
	"necro_army", "necro_dot_burst"]

const BODIES := ["wolf", "troll", "goblin", "spider", "slime"]


## Um corpo de monstro sem regra nenhuma: só o que o clarão, o vulto e a queda precisam.
class Puppet extends Node3D:
	var kind := ""
	var _model_root: Node3D
	var _sprite_visual: Node3D


static var _dead: Array = []                   # pintura dos corpos caídos, pelo mesmo motivo de _kept
static var _kept := {}                         # tipo de material -> um exemplar
static var _forms: Array[Resource] = []        # bichos do Druida: eram lidos do disco na hora de virar
static var _dust: Array[Material] = []
static var _next := 0
static var _done := false


static func run(director: Node) -> void:
	if _done or director == null or not director.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_done = true
	var tree := director.get_tree()
	tree.node_added.connect(_keep)
	var base := {"at": FAR, "aim": Vector3.FORWARD, "spot": FAR + Vector3(3, 0, 0), "to": FAR + Vector3(4, 1, 0), "travel": Vector3(3, 0, 0),
		"a": FAR - Vector3(2, 0, 0), "b": FAR + Vector3(2, 0, 0), "path": [FAR, FAR + Vector3(3, 1, 0)], "ends": [FAR + Vector3(3, 1, 0)],
		"radius": 3.0, "reach": 5.0, "arc": 60.0, "seconds": 0.3, "step": 0.07, "peer": -77, "index": 0, "player": NodePath("nenhum")}
	PowerFx.rehearsing = true
	var ground := WorldTerrain.height_at(FAR.x, FAR.z)
	var film := _film(director, Vector3(FAR.x, ground, FAR.z))
	# Aquecer o recurso sozinho não deixa uma instância pronta para o primeiro golpe.
	for kind: String in ["thunder_hit", "spell_hit", "fire_hit", "impact", "impact_big", "arrow_hit", "thorn_hit"]:
		for i in 3:
			if not is_instance_valid(director) or not director.is_inside_tree():
				return
			PixelFx.emit(director, FAR + Vector3.UP, kind, Vector3.FORWARD)
			await tree.process_frame
	await _bodies(director, Vector3(FAR.x, ground, FAR.z))
	await _druid(director, Vector3(FAR.x, ground, FAR.z))
	for class_id: String in STYLES:
		for style: String in STYLES[class_id]:
			for power: Dictionary in GameData.classic_powers(class_id, style):
				var data := base.duplicate()
				data["power"] = power
				await _try(director, "cast_" + str(power["id"]), data)
	for what: String in POWERS + FIRE + THUNDER + BLADE + NECRO:
		await _try(director, what, base.duplicate())
	for what: String in BASICS:
		if not is_instance_valid(director):
			break
		BasicFx.play(director, what, FAR, 0.0, 3.0, FAR + Vector3(2, 0, 0))
		await tree.process_frame
	for what: String in HITS:
		if not is_instance_valid(director):
			break
		PixelFx.emit(director, FAR + Vector3.UP, what, Vector3.FORWARD)
		await tree.process_frame
	for what: String in SHOTS + BasicFx.SHOTS:
		if not is_instance_valid(director):
			break
		Fx.projectile(director, what, FAR + Vector3.UP, Vector3.RIGHT, 12.0, 5.0)
		await tree.process_frame
	for rare: bool in [false, true]:
		if not is_instance_valid(director) or not director.is_inside_tree():
			break
		var bag: Node3D = LootBag.new()
		bag.set("rare", rare)
		bag.position = FAR
		director.add_child(bag)
		bag.remove_from_group("interactable")
		tree.create_timer(0.6).timeout.connect(bag.queue_free)
		await tree.process_frame
	await tree.create_timer(1.0).timeout      # os que ainda têm uma segunda parte por tocar
	PowerFx.rehearsing = false
	if is_instance_valid(film):
		film.queue_free()


## Mesmo mundo, mesma luz e mesma suavização da tela de verdade, senão o preparo não serve.
static func _film(director: Node, at: Vector3) -> SubViewport:
	var screen := director.get_viewport()
	var film := SubViewport.new()
	film.name = "EnsaioDaLuta"
	film.size = Vector2i(320, 180)
	film.msaa_3d = screen.msaa_3d
	film.screen_space_aa = screen.screen_space_aa
	film.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	director.add_child(film)
	var camera := Camera3D.new()
	film.add_child(camera)
	camera.fov = 70.0
	camera.look_at_from_position(at + Vector3(0, 7, 11), at + Vector3(0, 1.5, 0))
	camera.current = true
	return film


## Clarão do acerto, vulto do herói, avisos no chão, marcas e corpo caindo.
static func _bodies(director: Node, at: Vector3) -> void:
	var tree := director.get_tree()
	# O material e o anel são compartilhados pelas três formas.
	var minion := MinionRig.new()
	minion.setup("warrior", 0)
	minion.advance(0.4, 0.0, false)
	director.add_child(minion)
	minion.global_position = at
	NecroFx.summon(director, at, "warrior")
	tree.create_timer(0.6).timeout.connect(minion.queue_free)
	var hero := HeroVisual.new()
	director.add_child(hero)
	hero.global_position = at + Vector3(-3, 0, 2)
	var side := 0.0
	var fallen: Array[Node3D] = []
	for kind: String in BODIES:
		if not MobVisual.has_model(kind):
			continue
		var mob := Puppet.new()
		mob.kind = kind
		mob._model_root = Node3D.new()
		mob.add_child(mob._model_root)
		var body := MobVisual.new()
		body.enemy_kind = kind
		mob._sprite_visual = body
		mob._model_root.add_child(body)
		director.add_child(mob)
		mob.global_position = at + Vector3(side, 0, 0)
		side += 2.0
		await tree.process_frame
		body.feel_hit(Vector3.FORWARD, 0.05)
		await tree.process_frame
		await tree.process_frame
		if not is_instance_valid(director) or not director.is_inside_tree():
			return
		HeroGhost.leave(body, Color.WHITE, 0.2)
		var corpse := Corpse.spawn(director, mob, kind, Vector3.FORWARD, false)
		if corpse != null:
			fallen.append(corpse)
			_dead.append_array(corpse.get("_mats"))
		mob.queue_free()
	PathCue.spawn(director, "sweep", "cone", at, 0.0, {}, 0.2)
	PathCue.spawn(director, "charge", "line", at, 0.0, {}, 0.2)
	SlamCue.spawn(director, at, 2.0, 0.2)
	MobPowers.pool(director, hero, "gel", PackedVector3Array([at]), 2.0, 0.4)
	for power: String in ["sunball", "sunspear", "wraps", "geyser", "glass", "plumes", "dustdevil"]:      # bichos de Azhar
		load("res://scripts/combat/creature_fx.gd").echo(director, hero, "wolf", power, at, PackedVector3Array([at]), PackedFloat32Array([0.06]), 1.0)
	var pips := MeshInstance3D.new()
	pips.mesh = QuadMesh.new()
	var ink := ShaderMaterial.new()
	ink.shader = PIPS
	pips.material_override = ink
	director.add_child(pips)
	pips.global_position = at + Vector3(0, 2, 0)
	HeroGhost.leave(hero, Color.WHITE, 0.2)
	await tree.create_timer(0.3).timeout
	if is_instance_valid(pips):
		pips.queue_free()
	if is_instance_valid(hero):
		hero.queue_free()


## O Druida: os quatro bichos na memória e na placa, e os efeitos dele.
static func _druid(director: Node, at: Vector3) -> void:
	if not is_instance_valid(director) or not director.is_inside_tree():
		return
	var tree := director.get_tree()
	var hero := CharacterBody3D.new()      # só um lugar no mundo: sem colisão nem regra
	director.add_child(hero)
	hero.global_position = at
	for form: String in FORMS:
		for path: String in ["res://assets/druid/%s.glb" % form, "res://assets/druid/%s_paint.png" % form]:
			_forms.append(load(path))
		var beast := Beast.new()
		director.add_child(beast)
		beast.global_position = at
		beast.setup(form, hero)
		beast.set_process(false)      # pose parada: o passo dele pergunta coisas que só o jogador de verdade sabe
		for i in 3:
			await tree.process_frame
		if is_instance_valid(beast):
			beast.queue_free()
		if not is_instance_valid(director) or not director.is_inside_tree():
			return
	var data := {"player": hero.get_path(), "at": at, "from": at, "to": at + Vector3(0, 0, -4), "aim": Vector3.FORWARD, "seconds": 0.4,
		"radius": 3.0, "reach": 5.0, "arc": 80.0, "width": 1.2, "flip": false, "bear": false, "index": 0, "last": true, "form": "tiger",
		"id": -77, "el": "", "marks": PackedVector3Array([at]), "ends": [at + Vector3(2, 1, 0)], "prey": [], "beat": 0.1, "time": 0.3}
	for what: String in DRUID:
		if not is_instance_valid(director) or not director.is_inside_tree():
			return
		if ExtraFx.handles(what):
			ExtraFx.play(director, what, data)
		else:
			SpiritFx.play(director, what, data)
		await tree.process_frame
	for pair: Array in PRIMAL:
		if not is_instance_valid(director) or not director.is_inside_tree():
			return
		SpiritFx.play(director, pair[0], data.merged({"form": pair[1]}, true))
		await tree.process_frame
	await tree.create_timer(0.6).timeout
	if is_instance_valid(director) and director.is_inside_tree():
		ExtraFx.play(director, "x_gone", data)
	# os efeitos presos nele ainda duram um pouco: some só depois do último
	tree.create_timer(4.0).timeout.connect(hero.queue_free)


static func _try(director: Node, what: String, data: Dictionary) -> void:
	if not is_instance_valid(director) or not director.is_inside_tree():
		return
	if FireFx.handles(what):
		FireFx.play(director, what, data)
	elif ThunderFx.handles(what):
		ThunderFx.play(director, what, data)
	elif NecroFx.handles(what):
		NecroFx.play(director, what, data)
	elif BladeFx.handles(what):
		BladeFx.play(director, what, data)
	else:
		PowerFx.play(director, what, data)
	await director.get_tree().process_frame


static func _keep(node: Node) -> void:
	if not node is GeometryInstance3D:
		return
	var skin := (node as GeometryInstance3D).material_override as BaseMaterial3D
	if skin != null:
		var kind := _kind(skin)
		if not _kept.has(kind):
			_kept[kind] = skin
	if node is GPUParticles3D and (node as GPUParticles3D).process_material != null:
		var motion := (node as GPUParticles3D).process_material
		if _dust.has(motion):
			return
		if _dust.size() < PARTICLES_HELD:
			_dust.append(motion)
		else:
			_dust[_next] = motion
			_next = (_next + 1) % PARTICLES_HELD


## O que muda o shader de um StandardMaterial3D; cor e números não mudam.
static func _kind(m: BaseMaterial3D) -> int:
	return hash([m.transparency, m.shading_mode, m.blend_mode, m.cull_mode, m.depth_draw_mode, m.no_depth_test, m.diffuse_mode,
		m.specular_mode, m.billboard_mode, m.emission_enabled, m.emission_operator, m.vertex_color_use_as_albedo, m.vertex_color_is_srgb,
		m.rim_enabled, m.normal_enabled, m.proximity_fade_enabled, m.distance_fade_mode, m.grow, m.billboard_keep_scale,
		m.albedo_texture != null, m.emission_texture != null, m.texture_filter, m.texture_repeat, m.disable_receive_shadows,
		m.uv1_triplanar, m.disable_fog, m.refraction_enabled, m.clearcoat_enabled, m.heightmap_enabled])
