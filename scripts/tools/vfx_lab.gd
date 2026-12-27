extends Node3D
## VFX LAB — a stage to look at every creature and hero with the combat effects
## and the procedural animation, and to compare them with the old look.
## Open scenes/tools/vfx_lab.tscn and press F6.
##
##   T        old / new effects and animation (OrganicFx, EnemyMotion, SpriteMotion)
##   1        every creature attacks (its next attack in rotation)
##   2        heroes attack (three-step combo, finisher included)
##   3        heroes evade
##   4        impact gallery (hits, blocks, hurts, deaths)
##   5        ability gallery (war cry, frost nova, roots, bear, smoke...)
##   6        creatures walk / run / stop loop on and off
##   [ / ]    focus the previous / next subject      0  overview
##   A        automatic demo on / off
##
## Everything is driven through the same code the game runs on every peer:
## creatures through their own server attack (_begin_attack -> windup ->
## strike/lunge -> recover) and RPC visuals, heroes through their sprite visual
## and the Fx / PixelFx calls of the director.

const GameData = preload("res://scripts/game/game_data.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")
const Ribbon = preload("res://scripts/combat/vfx_ribbon.gd")
const EnemyMotion = preload("res://scripts/enemies/enemy_motion.gd")
const SpriteMotion = preload("res://scripts/player/sprite_motion.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
const HERO_VISUAL := preload("res://scripts/player/sprite_hero_visual.gd")

const CREATURES := ["wolf", "goblin", "spider", "slime", "skeleton_mage", "mecawolf", "zoifly", "scorpion_fox", "troll", "waystone_sentinel"]
const HEROES := {"haldor": "guardian", "runa": "arcanist", "sigrid": "ranger", "druid": "druid"}
const HERO_SHOT := {"arcanist": "bolt", "ranger": "arrow", "druid": "thorn"}
const IMPACTS := ["impact", "impact_big", "block", "hurt", "arrow_hit", "spell_hit", "thorn_hit", "enemy_death", "boss_death"]
const ABILITIES := ["brado", "frost_nova", "roots", "bear", "smoke", "grove", "trap_snap", "perfect_dodge", "rally"]

var center := Vector3.ZERO
var auto_demo := true
var walking := false
## Read by creatures through their director: no hearth to defend in the lab.
var expedition := true

var _enemies_root: Node3D
var _fx_root: Node3D
var _camera: Camera3D
var _label: Label
var _creatures: Array = []      # [enemy, home]
var _heroes: Array = []         # [visual, home, class]
var _subjects: Array = []       # Node3D focus targets
var _focus := -1
var _cam_focus := Vector3.ZERO
var _cam_dist := 34.0
var _shake := 0.0
var _attack_turn := 0
var _combo := 0
var _demo_clock := 0.0
var _demo_step := 0
var _walk_clock := 0.0


func _ready() -> void:
	add_to_group("director")  # creatures look the director up; the lab answers the few calls they make
	center = WorldTerrain.snap(GameData.HEARTH_POS + Vector3(6, 0, 6))
	_build_stage()
	_build_hud()
	_spawn_cast()
	_cam_focus = center
	_update_label()


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("2b3a2e")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.66, 0.6)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	# Flat clearing on the terrain height, with a collider for charges.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 90)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("4d6436")
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)
	ground.global_position = center
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(90, 1, 90)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = center - Vector3(0, 0.5, 0)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	add_to_group("game_camera")
	add_child(_camera)
	_camera.current = true
	_enemies_root = Node3D.new()
	_enemies_root.name = "Enemies"
	add_child(_enemies_root)
	_fx_root = Node3D.new()
	_fx_root.name = "Fx"
	add_child(_fx_root)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	layer.add_child(_label)


func _spawn_cast() -> void:
	# Creatures in two rows facing the camera side, heavies at the back.
	for i in CREATURES.size():
		var kind: String = CREATURES[i]
		var heavy: bool = kind in ["troll", "waystone_sentinel"]
		var col := i % 4 if not heavy else (0 if kind == "troll" else 2)
		var row := i / 4 if not heavy else 2
		var home := center + Vector3(-9.0 + col * 6.0 + (1.5 if heavy else 0.0), 0, -4.0 - row * 7.0)
		home = WorldTerrain.snap(home)
		var enemy: CharacterBody3D = ENEMY_SCENE.instantiate()
		enemy.kind = kind
		enemy.name = "Lab_" + kind
		_enemies_root.add_child(enemy)
		enemy.global_position = home
		enemy.rotation.y = 0.0  # facing -Z... turn toward the heroes below
		enemy.rotation.y = PI
		enemy.set_physics_process(false)
		_creatures.append([enemy, home])
		_subjects.append(enemy)
	# Heroes in front, facing the creatures.
	var k := 0
	for hero: String in HEROES:
		var visual: Node3D = HERO_VISUAL.new()
		visual.set("hero", hero)
		visual.name = "Hero_" + hero
		add_child(visual)
		var home := WorldTerrain.snap(center + Vector3(-6.0 + k * 4.0, 0, 6.0))
		visual.global_position = home
		visual.rotation.y = 0.0
		_heroes.append([visual, home, HEROES[hero]])
		_subjects.append(visual)
		k += 1


# --- Lab hooks the creatures call on their "director" ---------------------------

func player_for_peer(_peer: int) -> Node3D:
	return null


func structure_targets() -> Array:
	return []


# --- Input ----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_T:
			set_new_look(not OrganicFx.enabled)
		KEY_1:
			creatures_attack()
		KEY_2:
			heroes_attack()
		KEY_3:
			heroes_dodge()
		KEY_4:
			impact_gallery()
		KEY_5:
			ability_gallery()
		KEY_6:
			walking = not walking
		KEY_A:
			auto_demo = not auto_demo
		KEY_BRACKETRIGHT:
			focus((_focus + 1) % _subjects.size())
		KEY_BRACKETLEFT:
			focus((_focus - 1 + _subjects.size()) % _subjects.size())
		KEY_0:
			focus(-1)
	_update_label()


func set_new_look(on: bool) -> void:
	OrganicFx.enabled = on
	EnemyMotion.enabled = on
	SpriteMotion.enabled = on
	_update_label()


func focus(index: int) -> void:
	_focus = index
	_update_label()


# --- Showcases ------------------------------------------------------------------

## Every creature (or only the focused one) starts its next attack for real.
func creatures_attack() -> void:
	for entry: Array in _creatures:
		var enemy: CharacterBody3D = entry[0]
		if _focus >= 0 and _subjects[_focus] != enemy:
			continue
		if not is_instance_valid(enemy) or str(enemy.get("state")) != "chase":
			continue
		_attack(enemy, entry[1])
	_attack_turn += 1


func _attack(enemy: CharacterBody3D, home: Vector3) -> void:
	enemy.global_position = home
	enemy.rotation.y = PI
	var data: Dictionary = enemy.get("data")
	var attacks: Array = data["attacks"]
	var attack: Dictionary = attacks[_attack_turn % attacks.size()]
	enemy.set("_attack_cd", 0.0)
	enemy.call("_begin_attack", attack, Vector3(0, 0, 1))
	enemy.set_physics_process(true)


func heroes_attack() -> void:
	var step := _combo % 3
	_combo += 1
	for entry: Array in _heroes:
		var visual: Node3D = entry[0]
		if _focus >= 0 and _subjects[_focus] != visual:
			continue
		var cls: String = entry[2]
		var at: Vector3 = visual.global_position
		var aim := Vector3(0, 0, -1)
		visual.call("action", "attack", step, 0.42 if step < 2 else 0.6)
		if cls == "guardian":
			Fx.slash(_fx_root, at, atan2(-aim.x, -aim.z), 2.0, Color(1, 0.95, 0.8, 0.75), step % 2 == 1, "guardian", step == 2)
			# The swing connects with an imaginary target in front.
			_later(0.06, func() -> void: PixelFx.emit(_fx_root, at + aim * 1.4 + Vector3(0, 0.65, 0), "impact_big" if step == 2 else "impact", aim))
		else:
			var kind: String = HERO_SHOT[cls]
			var count := 3 if (cls == "ranger" and step == 2) else (2 if cls == "druid" and step == 2 else 1)
			for i in count:
				var dir := aim.rotated(Vector3.UP, deg_to_rad(18.0) * (float(i) / maxf(count - 1, 1) - 0.5) if count > 1 else 0.0)
				Fx.projectile(_fx_root, "orb" if (cls == "arcanist" and step == 2) else kind, at + Vector3(0, 1.1, 0), dir, 16.0, 7.0)
			var hit := "spell_hit" if cls == "arcanist" else ("arrow_hit" if cls == "ranger" else "thorn_hit")
			_later(7.0 / 16.0, func() -> void: PixelFx.emit(_fx_root, at + aim * 7.0 + Vector3(0, 0.7, 0), hit, aim))


func heroes_dodge() -> void:
	for entry: Array in _heroes:
		var visual: Node3D = entry[0]
		if _focus >= 0 and _subjects[_focus] != visual:
			continue
		var home: Vector3 = entry[1]
		var cls: String = entry[2]
		var dir := Vector3(1, 0, 0) if (_combo % 2 == 0) else Vector3(-1, 0, 0)
		visual.global_position = home - dir * 2.0
		visual.look_at(visual.global_position + dir, Vector3.UP)
		var style := "dodge_blink" if cls == "arcanist" else "dodge_roll"
		visual.call("action", style, 0, 0.42)
		var trail := {"guardian": "shield_dash", "ranger": "ranger_roll", "druid": "leaf_roll"}.get(cls, "blink") as String
		PixelFx.emit(_fx_root, visual.global_position + Vector3(0, 0.25, 0), "dodge" if style == "dodge_roll" else "blink")
		PixelFx.emit(_fx_root, visual.global_position + Vector3(0, 0.25, 0), trail, -dir)
		if OrganicFx.enabled and style == "dodge_roll":
			var ribbon: Node = OrganicFx.trail(_fx_root, visual, "dash", Vector3(0, 0.06, 0))
			if ribbon != null:
				ribbon.set("max_time", 0.42)
		var tween := visual.create_tween()
		tween.tween_property(visual, "global_position", home + dir * 2.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_interval(0.3)
		tween.tween_callback(func() -> void: visual.look_at(visual.global_position + Vector3(0, 0, -1), Vector3.UP))
	_combo += 1


func impact_gallery() -> void:
	var origin := (_subjects[_focus] as Node3D).global_position if _focus >= 0 else center + Vector3(-8, 0, 1)
	for i in IMPACTS.size():
		var kind: String = IMPACTS[i]
		var at := origin + Vector3((i - IMPACTS.size() * 0.5) * 1.8 if _focus < 0 else 0.0, 0.8, 0)
		_later(i * (0.12 if _focus < 0 else 0.5), func() -> void: PixelFx.emit(_fx_root, at, kind, Vector3(1, 0, 0)))


func ability_gallery() -> void:
	var origin := (_subjects[_focus] as Node3D).global_position if _focus >= 0 else center + Vector3(-8, 0, 1)
	for i in ABILITIES.size():
		var kind: String = ABILITIES[i]
		var at := origin + Vector3((i - ABILITIES.size() * 0.5) * 2.2 if _focus < 0 else 0.0, 0.25, 0)
		_later(i * (0.18 if _focus < 0 else 0.7), func() -> void:
			PixelFx.emit(_fx_root, at, kind, Vector3(1, 0, 0))
			if kind == "brado":
				Fx.ring(_fx_root, at, 4.4, Color("#e7b65a"))
			elif kind == "frost_nova":
				Fx.ring(_fx_root, at, 3.0, Color(0.55, 0.9, 1.0, 0.95)))


func _later(seconds: float, fn: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(fn)


# --- Frame ----------------------------------------------------------------------

func _process(delta: float) -> void:
	# Creatures that finished their attack go home and rest.
	for entry: Array in _creatures:
		var enemy: CharacterBody3D = entry[0]
		if is_instance_valid(enemy) and enemy.is_physics_processing() and str(enemy.get("state")) == "chase":
			enemy.set_physics_process(false)
			var tween := enemy.create_tween()
			tween.tween_property(enemy, "global_position", entry[1], 0.6).set_trans(Tween.TRANS_SINE)
			tween.tween_callback(func() -> void: enemy.rotation.y = PI)
	if walking:
		_walk_clock += delta
		_walk_loop()
	if auto_demo:
		_demo_clock -= delta
		if _demo_clock <= 0.0:
			_demo_clock = 2.2
			match _demo_step % 5:
				0:
					creatures_attack()
				1:
					heroes_attack()
				2:
					heroes_attack()
				3:
					heroes_dodge()
				4:
					creatures_attack()
			_demo_step += 1
	_update_camera(delta)
	if Engine.get_process_frames() % 15 == 0:
		_update_label()


## Creatures pace forward and back: slow walk, sprint, stop (turns included).
func _walk_loop() -> void:
	for i in _creatures.size():
		var entry: Array = _creatures[i]
		var enemy: CharacterBody3D = entry[0]
		if not is_instance_valid(enemy) or enemy.is_physics_processing() or str(enemy.get("state")) != "chase":
			continue
		var home: Vector3 = entry[1]
		var t := fmod(_walk_clock + i * 0.37, 8.0)
		var speed := float((enemy.get("data") as Dictionary)["speed"])
		var x := 0.0
		if t < 3.0:
			x = sin(t / 3.0 * PI) * 1.4          # walk
		elif t < 5.0:
			x = sin((t - 3.0) / 2.0 * TAU) * speed * 0.32  # run
		var prev := enemy.global_position
		enemy.global_position = home + Vector3(x, 0, 0)
		var moved := enemy.global_position - prev
		if moved.length() > 0.001:
			enemy.rotation.y = lerp_angle(enemy.rotation.y, atan2(-moved.x, -moved.z), 0.25)
	for entry: Array in _heroes:
		var visual: Node3D = entry[0]
		var home: Vector3 = entry[1]
		var t := fmod(_walk_clock, 8.0)
		var x := sin(t / 8.0 * TAU) * 2.5
		var prev := visual.global_position
		visual.global_position = home + Vector3(x, 0, 0)
		var moved := visual.global_position - prev
		var speed := moved.length() / maxf(get_process_delta_time(), 0.001)
		visual.set("ratio", clampf(speed / 6.0, 0.0, 1.0))
		if moved.length() > 0.001:
			visual.look_at(visual.global_position + moved.normalized(), Vector3.UP)


func _update_camera(delta: float) -> void:
	var target := center + Vector3(0, 0, -3)
	var dist := 38.0
	if _focus >= 0 and is_instance_valid(_subjects[_focus]):
		var subject := _subjects[_focus] as Node3D
		# Frame the whole body and the reach of its attacks.
		var tall := 1.8
		if subject.is_in_group("enemies"):
			tall = {"troll": 4.2, "waystone_sentinel": 3.6, "mecawolf": 2.6}.get(str(subject.get("kind")), 1.6)
		target = subject.global_position + Vector3(0, tall * 0.25, 1.2)
		dist = 9.0 + tall * 2.2
	_cam_focus = _cam_focus.lerp(target, 1.0 - exp(-delta * 5.0))
	_cam_dist = lerpf(_cam_dist, dist, 1.0 - exp(-delta * 5.0))
	var pitch := deg_to_rad(48.0)
	var offset := Vector3(0, sin(pitch), cos(pitch)) * _cam_dist
	_shake = maxf(0.0, _shake - delta * 1.8)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake * 0.4
	_camera.global_position = _cam_focus + offset + jitter
	_camera.look_at(_cam_focus + Vector3(0, 0.8, 0), Vector3.UP)


## Creatures and abilities shake "the game camera".
func shake(amount: float) -> void:
	_shake = minf(1.0, _shake + amount)


func _update_label() -> void:
	if _label == null:
		return
	var subject := "visão geral" if _focus < 0 else str((_subjects[_focus] as Node).name).replace("Lab_", "").replace("Hero_", "herói ")
	_label.text = "VFX LAB — %s   [T] %s   [A] demo %s   [6] caminhada %s\n[1] criaturas atacam  [2] heróis atacam  [3] esquivas  [4] impactos  [5] habilidades  [ / ] foco  [0] geral\nFoco: %s   partículas %d   ribbons %d   FPS %d" % [
		"NOVO" if OrganicFx.enabled else "ANTIGO", "novo/antigo", "ligada" if auto_demo else "desligada", "ligada" if walking else "desligada",
		subject, VfxPool.live_count(), Ribbon.alive, Engine.get_frames_per_second()]
