extends RefCounted
## Efeitos dos poderes à escolha (dados em scripts/game/extra_powers.gd, regras em extra_rules.gd).
## Ouro no Guardião, o elemento em uso no Arcanista, aço e folha no Patrulheiro, espírito no
## Druida. O que dura e anda (runa, enxame, luar) fica em _kept pelo número que o servidor manda.
## Roda igual em todas as máquinas.

const PowerInk = preload("res://scripts/combat/power_ink.gd")
const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const P = preload("res://scripts/combat/power_fx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const SpiritFx = preload("res://scripts/combat/spirit_fx.gd")
const ThunderFx = preload("res://scripts/combat/thunder_fx.gd")
const BasicFx = preload("res://scripts/combat/basic_fx.gd")
const Beast = preload("res://scripts/player/druid_form_visual.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const ExtraPowers = preload("res://scripts/game/extra_powers.gd")
const CRYSTAL := preload("res://vfx/meshes/crystal.res")

const GOLD := Color(1.0, 0.76, 0.2)
const STEEL := Color("#c9d2dc")
const IRON := Color("#8f959c")
const ROPE := Color("#c9ab74")
const VENOM := Color(0.56, 0.86, 0.24)
const MOON := Color(0.66, 0.84, 1.0)
const LEAF := Color(0.52, 0.92, 0.32)
const JADE := Color(0.26, 0.95, 0.56)
const ORB_TRAIL := {"ice": "bolt", "fire": "fire_bolt", "thunder": "thunder_bolt"}
const HIT_POP := {"ice": "ice_hit", "fire": "fire_hit", "thunder": "volt_hit"}

static var _kept := {}      # número -> nó


static func handles(what: String) -> bool:
	return what.begins_with("x_") or what.begins_with("cast_") and ExtraPowers.has(what.trim_prefix("cast_"))


static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var at: Vector3 = data.get("at", Vector3.ZERO)
	var aim: Vector3 = data.get("aim", Vector3.FORWARD)
	var el := str(data.get("el", ""))
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null and what not in ["x_move", "x_gone"]:
		sm.call("power", what + "_" + el if what == "x_blast" and BasicFx.ELEMENT.has(el) else what, at)
	match what:
		"x_shockwave":
			_shockwave(host, at, aim, float(data["reach"]))
		"x_hook":
			_hook(host, _player(host, data), at, data["to"], float(data["time"]), bool(data["hit"]))
		"x_hammer":
			_hammer(host, at, data["to"], float(data["time"]), float(data["radius"]))
		"x_hallow":
			_hallow(host, at, float(data["radius"]), float(data["seconds"]))
		"x_swordfield":
			P._mark(host, at, float(data["radius"]), P.Mark.TARGET, GOLD, 0.25, float(data["seconds"]), 0.4, 0.8)
			_halo(host, at + Vector3(0, 5.2, 0), 1.7, float(data["seconds"]) + 0.2, GOLD)
		"x_sword":
			_falling_sword(host, at)
			P._after(host, 0.12, func() -> void:
				OrganicFx.shockwave(host, at, float(data["radius"]), Color("ffd97a"), {"time": 0.24, "scorch": 0.1, "thickness": 0.14})
				OrganicFx.sparks(host, at + Vector3(0, 0.3, 0), Vector3.UP, Color("ffe08a"), 7, 6.0, 0.8)
				P._shake(host, 0.12))
		"x_seekers":
			_seekers(host, at, data["ends"], data["prey"], float(data["beat"]), float(data["time"]), el)
		"x_vortex":
			_vortex(host, at, float(data["radius"]), float(data["seconds"]), el)
		"x_rune":
			_rune(host, int(data["id"]), at, float(data["radius"]), float(data["seconds"]), el)
		"x_blast":
			blast(host, at, float(data["radius"]), el)
		"x_disc":
			_disc(host, _player(host, data), at, data["to"], float(data["time"]), el)
		"x_knives":
			_knives(host, at, float(data["radius"]))
		"x_net":
			_net(host, at, data["to"], float(data["time"]), float(data["radius"]), float(data["seconds"]))
		"x_flask":
			_flask(host, at, data["to"], float(data["time"]))
		"x_cloud":
			_cloud(host, at, float(data["radius"]), float(data["seconds"]))
		"x_falcon":
			_falcon(host, at, data["stops"], data["prey"], float(data["lead"]), float(data["beat"]))
		"x_cluster":
			_cluster(host, at, data["spots"], float(data["time"]), float(data["beat"]), float(data["radius"]))
		"x_thorns":
			_thorns(host, at, float(data["radius"]))
		"x_swarm":
			_swarm(host, int(data["id"]), at, float(data["seconds"]))
		"x_strangle":
			_strangle(host, at, float(data["radius"]), float(data["seconds"]))
		"x_moon":
			_moon(host, int(data["id"]), at, float(data["radius"]), float(data["seconds"]))
		"x_stampede":
			_stampede(host, at, aim, float(data["reach"]), float(data["width"]), float(data["seconds"]))
		"x_crypt_hands":
			_crypt_hands(host, at, float(data["radius"]), float(data["seconds"]))
		"x_soul_spiral":
			_soul_spiral(host, at, data["ends"], data["prey"], float(data["beat"]), float(data["time"]))
		"x_bone_prison":
			_bone_prison(host, at, float(data["radius"]), float(data["seconds"]))
		"x_reaper_scythe":
			_reaper_scythe(host, _player(host, data), at, data["to"], float(data["time"]))
		"x_plague_nova":
			_plague_nova(host, at, float(data["radius"]), float(data["seconds"]))
		"x_plague_burst":
			_plague_burst(host, at, float(data["radius"]))
		"x_move":
			var node := _get_kept(int(data["id"]))
			if node != null:
				node.create_tween().tween_property(node, "global_position", data["to"], maxf(float(data["time"]), 0.02))
		"x_gone":
			_let_go(int(data["id"]))
		_:
			_cast(host, what.trim_prefix("cast_"), at, aim, data)


static func _sound(host: Node, key: String, at: Vector3) -> void:
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("power", key, at)


static func _player(host: Node, data: Dictionary) -> Node3D:
	return host.get_node_or_null(data["player"]) as Node3D if data.has("player") else null


# --- Preparação --------------------------------------------------------------------------

static func tone(el: String) -> Color:
	return {"ice": Color(0.32, 0.76, 1.0), "fire": Color(1.0, 0.5, 0.12), "thunder": Color(1.0, 0.84, 0.3),
			"shield": GOLD, "dual": Color(0.62, 0.82, 1.0), "bow": LEAF, "guns": Color(1.0, 0.74, 0.35),
			"shadow": Color(0.24, 0.92, 0.68)}.get(el, JADE)


static func _cast(host: Node, id: String, at: Vector3, aim: Vector3, data: Dictionary) -> void:
	var color := tone(str(data.get("el", "")))
	var wait := float(data.get("seconds", 0.2))
	match id:
		"hook", "knives", "net", "venom", "cluster":      # arremesso: só o braço e um pouco de pó
			OrganicFx.dust(host, at, 3, 0.4, Color("c8b494"), 1.2, 0.7)
		"falcon":
			OrganicFx.embers(host, at + Vector3(0, 1.8, 0), color, 6, 1.6, 0.3)
		_:
			P._mark(host, at, 1.2, P.Mark.RUNE, color, 0.12, wait, 0.25, 3.0)
			OrganicFx.converge(host, at + Vector3(0, 1.2, 0) + aim * 0.3, color, 12, 1.2, wait + 0.05)
	if data.has("radius") and id in ["hammer", "venom", "net", "cluster", "strangle", "vortex", "moonbeam", "crypt_hands", "bone_prison", "plague_nova"]:
		P._mark(host, data["spot"], float(data["radius"]), P.Mark.TARGET, color, 0.14, wait + float(data.get("flight", 0.0)), 0.2, 0.8)


# --- Peças comuns ------------------------------------------------------------------------

static func _piece(host: Node, at: Vector3) -> Node3D:
	var node := Node3D.new()
	host.add_child(node)
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.global_position = at
	return node


## Voo em arco de `a` até `b`; `done` roda na chegada.
static func _lob(node: Node3D, a: Vector3, b: Vector3, height: float, seconds: float, done: Callable) -> void:
	var tween := node.create_tween()
	tween.tween_method(func(t: float) -> void:
		node.global_position = a.lerp(b, t) + Vector3(0, sin(t * PI) * height, 0), 0.0, 1.0, maxf(seconds, 0.02))
	tween.tween_callback(done)
	tween.tween_callback(node.queue_free)


static func _keep(id: int, node: Node3D, longest: float) -> void:
	_let_go(id)
	_kept[id] = node
	P._later_on(node, longest, func() -> void: _let_go(id))      # se o aviso do fim se perder


static func _get_kept(id: int) -> Node3D:
	return _kept[id] if _kept.has(id) and is_instance_valid(_kept[id]) else null


static func _let_go(id: int) -> void:
	var node := _get_kept(id)
	_kept.erase(id)
	if node == null:
		return
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3(0.05, 0.05, 0.05), 0.22).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.queue_free)


static func _halo(host: Node, at: Vector3, size: float, seconds: float, color: Color) -> void:
	var mat := PowerModels.spiritual_material(Color(color, 0.8), Color(1.0, 0.98, 0.85), {"glow": 1.3, "flow_speed": 3.0, "rim_power": 1.5})
	var halo := PowerModels.spawn(host, "celestial_halo", mat, Color(color, 0.4), Vector3(1.05, 1.15, 1.05))
	if halo == null:
		return
	halo.global_position = at
	halo.scale = Vector3.ONE * 0.2
	var tween := halo.create_tween()
	tween.tween_property(halo, "scale", Vector3.ONE * size, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	halo.create_tween().tween_property(halo, "rotation:y", seconds * 1.4, seconds + 0.6)
	tween.tween_interval(maxf(seconds - 0.25, 0.01))
	tween.tween_method(func(v: float) -> void: PowerModels._set_dissolve(halo, v), 0.0, 1.0, 0.3)
	tween.tween_callback(halo.queue_free)


## Bicho do Druida em espírito, correndo ou voando sozinho (sem herói dentro).
static func _beast(host: Node, form: String, clip: String, size: float, at: Vector3, spirit := true) -> Node3D:
	var body := _piece(host, at)
	var model := (load("res://assets/druid/%s.glb" % form) as PackedScene).instantiate() as Node3D
	model.rotation.y = PI
	model.scale = Vector3.ONE * size
	body.add_child(model)
	var paint: Texture2D = load("res://assets/druid/%s_paint.png" % form)
	var mat: Material
	if spirit:
		var ghost := ShaderMaterial.new()
		ghost.shader = Beast.BODY
		ghost.set_shader_parameter("paint", paint)
		ghost.set_shader_parameter("spirit", Beast.TINT[form])
		var shell := ShaderMaterial.new()
		shell.shader = Beast.SHELL
		shell.set_shader_parameter("spirit", Beast.TINT[form])
		shell.render_priority = 2
		ghost.next_pass = shell
		mat = ghost
	else:
		var feathers := ShaderKeep.standard(&"extra_fx._beast")
		feathers.albedo_texture = load("res://assets/druid/falcon_paint.png")      # a águia do Druida em plumagem de falcão
		feathers.roughness = 0.9
		mat = AnimeInk.mark(feathers, AnimeInk.MOB)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not spirit:
			mesh.material_overlay = AnimeInk.line(AnimeInk.MOB, 2.6)
	var anims := model.find_children("*", "AnimationPlayer", true, false)
	if not anims.is_empty() and (anims[0] as AnimationPlayer).has_animation(clip):
		(anims[0] as AnimationPlayer).get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		(anims[0] as AnimationPlayer).play(clip)
		(anims[0] as AnimationPlayer).seek(randf() * 0.4, true)
	return body


static func _face(node: Node3D, way: Vector3) -> void:
	if way.length_squared() > 0.0004:
		node.look_at(node.global_position + way, Vector3.UP if absf(way.normalized().y) < 0.97 else Vector3.RIGHT)


# --- Guardião ----------------------------------------------------------------------------

static func _shockwave(host: Node, at: Vector3, aim: Vector3, reach: float) -> void:
	OrganicFx.slam(host, at + aim * 0.8, 1.3, Color("ffd79a"), Color("9a8f80"), Color("b39a7a"), 0.9)
	P._shake(host, 0.4)
	var side := aim.cross(Vector3.UP)
	var count := int(reach / 0.62)
	for i in count:
		var far := 0.9 + (reach - 0.9) * i / maxf(count - 1, 1)
		var grow := 0.75 + 0.35 * far / reach
		for turn: float in [-1.0, 1.0]:
			BasicFx._rock(host, at + aim * far + side * turn * (0.3 + randf() * 0.25), aim * 0.5 + side * turn, randf_range(0.7, 1.0) * grow, far * 0.045)
		if i % 2 == 0:
			var spot := WorldTerrain.snap(at + aim * far)
			P._after(host, maxf(far * 0.045, 0.01), func() -> void:
				P._mark(host, spot, 1.0, P.Mark.CRACK, Color(1.0, 0.62, 0.18), 0.06, 0.5, 0.5, 0.0)
				OrganicFx.dust(host, spot, 4, 0.8, Color("b39a7a"), 2.0, 1.0)
				OrganicFx.sparks(host, spot + Vector3(0, 0.2, 0), Vector3.UP, Color("ffc05a"), 5, 6.0, 0.7))


## Elos de ferro da mão até a ponta, refeitos a cada passo do voo.
static func _links(links: Array, a: Vector3, b: Vector3) -> void:
	var way := b - a
	var long := way.length()
	for i in links.size():
		var link: Node3D = links[i]
		var far := long - 0.24 * (i + 1)
		link.visible = far > 0.0
		if far > 0.0:
			var sag := sin(far / maxf(long, 0.1) * PI) * long * 0.03
			link.global_position = a + way.normalized() * far - Vector3(0, sag, 0)
			_face(link, way)
			link.rotate_object_local(Vector3.FORWARD, PI * 0.5 * (i % 2))


static func _hook(host: Node, player: Node3D, at: Vector3, to: Vector3, seconds: float, hit: bool) -> void:
	var from := at + Vector3(0, 1.15, 0)
	var iron := LowPoly.material(IRON, 0.6)
	var tip := _piece(host, from)
	for turn in 3:      # gancho de três garras viradas para trás
		var way := Vector3.UP.rotated(Vector3.FORWARD, TAU * turn / 3.0)
		LowPoly.limb(tip, iron, Vector3(0, 0, -0.1), way * 0.24 + Vector3(0, 0, -0.02), 0.05, 0.04, 5)
		LowPoly.limb(tip, LowPoly.material(GOLD, 0.0, 0.9), way * 0.24 + Vector3(0, 0, -0.02), way * 0.26 + Vector3(0, 0, 0.2), 0.04, 0.004, 5)
	PowerInk.outline(tip)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.045
	ring.outer_radius = 0.105
	ring.rings = 8
	ring.ring_segments = 5
	var links := []
	for i in mini(int(from.distance_to(to) / 0.24) + 1, 42):
		var link := _piece(host, from)
		P._mesh(link, ring, iron).scale = Vector3(0.8, 1.0, 1.35)
		links.append(link)
	var hand := func() -> Vector3:
		return player.global_position + Vector3(0, 1.15, 0) if is_instance_valid(player) else from
	var step := func(b: Vector3) -> void:
		var a: Vector3 = hand.call()
		tip.global_position = b
		_face(tip, b - a)
		_links(links, a, b)
	OrganicFx.trail(host, tip, "power_gold")
	var tween := tip.create_tween()
	tween.tween_method(func(t: float) -> void: step.call(from.lerp(to, t)), 0.0, 1.0, seconds)
	tween.tween_callback(func() -> void:
		if hit:
			OrganicFx.sparks(host, to, from - to, Color("ffe08a"), 14, 8.0, 0.7)
			P._light(host, to, GOLD, 2.4, 4.0, 0.2)
			P._shake(host, 0.25))
	tween.tween_method(func(t: float) -> void: step.call(to.lerp(hand.call(), t)), 0.0, 1.0, 0.34).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		for link: Node3D in links:
			link.queue_free()
		tip.queue_free())


static func _hammer(host: Node, at: Vector3, to: Vector3, seconds: float, radius: float) -> void:
	var hammer := _piece(host, at)
	var spin := Node3D.new()
	hammer.add_child(spin)
	var light := LowPoly.material(Color("#ffd668"), 0.0, 0.45)
	var gold := LowPoly.material(Color("#b9701f"), 0.0, 0.12)
	var wood := LowPoly.material("#6e4226")
	LowPoly.limb(spin, wood, Vector3(0, -0.85, 0), Vector3(0, 0.3, 0), 0.055, 0.065, 6)
	LowPoly.box(spin, gold, Vector3(0.17, 0.1, 0.17), Vector3(0, -0.88, 0))
	LowPoly.box(spin, light, Vector3(0.9, 0.44, 0.44), Vector3(0, 0.5, 0))
	LowPoly.box(spin, gold, Vector3(0.2, 0.52, 0.52), Vector3(0, 0.5, 0))
	for side: float in [-1.0, 1.0]:
		LowPoly.box(spin, gold, Vector3(0.12, 0.6, 0.6), Vector3(side * 0.4, 0.5, 0))
		LowPoly.box(spin, light, Vector3(0.1, 0.46, 0.46), Vector3(side * 0.5, 0.5, 0))
	AnimeInk.ink(spin, AnimeInk.MOB, 2.6)
	hammer.rotation.y = atan2(-(to - at).x, -(to - at).z) + PI * 0.5
	hammer.scale = Vector3.ONE * 1.15
	OrganicFx.trail(host, hammer, "power_gold")
	spin.create_tween().tween_property(spin, "rotation:z", -TAU * 1.5, seconds)
	_lob(hammer, at, to + Vector3(0, 0.4, 0), 1.6, seconds, func() -> void:
		_sound(host, "x_hammer_land", to)
		OrganicFx.slam(host, to, radius, Color("ffe08a"), Color("9a8f80"), Color("c8b494"), 1.4)
		PowerModels.crater_burst(host, to, radius * 0.5, Color("#7e7362"), GOLD, 0.5)
		P._column(host, to, radius * 0.45, 4.5, 0.12, 0.35)
		_halo(host, to + Vector3(0, 0.25, 0), radius * 0.62, 0.3, GOLD)
		P.impact_frame(host, to, GOLD, 0.6)
		P._shake(host, 0.55))


## Espada da chuva: lâmina clara com guarda dourada, para ler de longe caindo e fincada.
static func _falling_sword(host: Node, at: Vector3) -> void:
	var ground := WorldTerrain.snap(at)
	var sword := _piece(host, ground + Vector3(0, 5.2, 0))
	var blade := LowPoly.material(Color("#fff0bd"), 0.0, 0.55)
	var gold := LowPoly.material(Color("#d9912b"), 0.0, 0.25)
	var tip := LowPoly.limb(sword, blade, Vector3(0, 0.32, 0), Vector3(0, -0.12, 0), 0.15, 0.004, 4)
	var body := LowPoly.limb(sword, blade, Vector3(0, 1.45, 0), Vector3(0, 0.32, 0), 0.125, 0.15, 4)
	for part: Node3D in [tip, body]:
		part.scale.z *= 0.4
	LowPoly.box(sword, gold, Vector3(0.62, 0.11, 0.16), Vector3(0, 1.5, 0))
	LowPoly.limb(sword, LowPoly.material("#8c2f26"), Vector3(0, 1.55, 0), Vector3(0, 1.9, 0), 0.05, 0.05, 6)
	LowPoly.box(sword, gold, Vector3.ONE * 0.14, Vector3(0, 1.96, 0), Vector3(0, 45, 0))
	AnimeInk.ink(sword, AnimeInk.MOB, 2.4)
	sword.rotation = Vector3(randf_range(-0.12, 0.12), randf_range(-0.6, 0.6), randf_range(-0.16, 0.16))
	var tween := sword.create_tween()
	tween.tween_property(sword, "global_position", ground + Vector3(0, -0.12, 0), 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
	tween.tween_interval(0.6)
	tween.tween_property(sword, "scale", Vector3(0.04, 1.25, 0.04), 0.22).set_ease(Tween.EASE_IN)
	tween.tween_callback(sword.queue_free)


static func _hallow(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	P._mark(host, at, radius, P.Mark.RUNE, GOLD, 0.35, seconds, 0.6, 0.35)
	_halo(host, at + Vector3(0, 0.2, 0), radius * 0.5, seconds, GOLD)
	P._column(host, at, radius * 0.5, 4.0, 0.1, 0.5)
	P._light(host, at + Vector3(0, 1.4, 0), GOLD, 3.0, radius * 2.0, seconds)
	for i in int(seconds / 0.35):
		P._after(host, 0.1 + 0.35 * i, func() -> void:
			for k in 3:
				var spot := at + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * radius * 0.95
				OrganicFx.embers(host, WorldTerrain.snap(spot) + Vector3(0, 0.15, 0), Color("ffd97a"), 3, 1.6, 0.4))


# --- Arcanista ---------------------------------------------------------------------------

## Explosão com a matéria do elemento. Também serve ao golpe básico de perto (basic_fx.gd).
static func blast(host: Node, at: Vector3, radius: float, el: String) -> void:
	var color := tone(el)
	match el:
		"ice":
			P._crystals(host, at, radius * 0.62, 0.3, 6)
			OrganicFx.shards(host, at + Vector3(0, 0.4, 0), Vector3.UP, Color("a8dcff"), 9, 5.0, 1.1)
			OrganicFx.dust(host, at, 5, radius * 0.7, Color("d8ecfa"), 2.0, 1.0)
		"fire":
			P._burst(host, at, "fire_burst", radius * 0.42)
			OrganicFx.fire(host, at + Vector3(0, 0.5, 0), Vector3.UP, 16, 5.0, 0.24 * radius, 0.9, 2.4)
			OrganicFx.embers(host, at + Vector3(0, 0.5, 0), Color("ffb450"), 10, 2.4, radius * 0.6)
		"thunder":
			ThunderFx._sky(host, at, 0.2, 0.32)
			ThunderFx._ground_arcs(host, at, radius, 5, 0.3)
			OrganicFx.sparks(host, at + Vector3(0, 0.4, 0), Vector3.UP, Color("fff2a8"), 14, 8.0, 0.9)
	OrganicFx.shockwave(host, at, radius, color, {"time": 0.32, "thickness": 0.15, "scorch": 0.35, "cracks": 0.4})
	P._light(host, at + Vector3(0, 0.9, 0), color, 3.2, radius * 2.4, 0.3)
	P._shake(host, 0.14 * radius)


static func _seekers(host: Node, at: Vector3, ends: PackedVector3Array, prey: Array, beat: float, seconds: float, el: String) -> void:
	for i in ends.size():
		var to := ends[i]
		var path: NodePath = prey[i] if i < prey.size() else NodePath()
		var side := (to - at).cross(Vector3.UP).normalized() * (1.0 if i % 2 == 0 else -1.0) * (1.1 + 0.5 * i)
		var mid := at.lerp(to, 0.35) + side + Vector3(0, 1.3 - 0.25 * i, 0)
		P._after(host, maxf(beat * i, 0.01), func() -> void:
			var orb := _piece(host, at)
			PowerModels.attach_spirit_sphere(orb, el, 0.24, 5.0)
			OrganicFx.trail(host, orb, ORB_TRAIL.get(el, "bolt"))
			var tween := orb.create_tween()
			tween.tween_method(func(t: float) -> void:
				var foe := host.get_node_or_null(path) as Node3D if not path.is_empty() else null
				var goal := foe.global_position + Vector3(0, 0.9, 0) if foe != null else to
				orb.global_position = at.lerp(mid, t).lerp(mid.lerp(goal, t), t), 0.0, 1.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
			tween.tween_callback(func() -> void:
				P._pop(host, orb.global_position, HIT_POP.get(el, "ice_hit"), 0.8, to - at)
				OrganicFx.sparks(host, orb.global_position, Vector3.ZERO, tone(el).lerp(Color.WHITE, 0.4), 6, 4.5)
				orb.queue_free()))


static func _vortex(host: Node, at: Vector3, radius: float, seconds: float, el: String) -> void:
	var color := tone(el)
	P._mark(host, at, radius, P.Mark.RUNE, color, 0.3, seconds, 0.2, 5.0)
	var mat := PowerModels.spiritual_material(Color(color, 0.5), color.lerp(Color.WHITE, 0.6), {"glow": 1.35, "flow_speed": 6.0, "rim_power": 1.3})
	var eye := PowerModels.spawn(host, "shadow_vortex", mat, Color(color, 0.4), Vector3(1.1, 1.04, 1.1))
	if eye != null:
		eye.global_position = at
		eye.scale = Vector3.ONE * 0.2
		eye.create_tween().tween_property(eye, "rotation:y", -TAU * seconds * 1.1, seconds)
		var tween := eye.create_tween()
		tween.tween_property(eye, "scale", Vector3.ONE * radius * 0.42, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(maxf(seconds - 0.62, 0.05))
		tween.tween_property(eye, "scale", Vector3.ONE * 0.12, 0.2).set_ease(Tween.EASE_IN)
		tween.tween_callback(eye.queue_free)
	var core := _piece(host, at + Vector3(0, 1.1, 0))
	PowerModels.attach_spirit_sphere(core, el, 0.5, 6.0)
	core.create_tween().tween_property(core, "scale", Vector3.ONE * 1.5, seconds)
	P._later_on(core, seconds, core.queue_free)
	for arm in 3:      # braços de luz que espiralam para dentro
		var mote := _piece(host, at)
		OrganicFx.trail(host, mote, ORB_TRAIL.get(el, "bolt"))
		mote.create_tween().tween_method(func(t: float) -> void:
			var loop := fposmod(t * 2.5, 1.0)
			var a := TAU * arm / 3.0 - t * TAU * 3.4
			mote.global_position = at + Vector3(cos(a), 0, sin(a)) * radius * lerpf(0.95, 0.15, loop) + Vector3(0, 0.3 + loop * 0.8, 0), 0.0, 1.0, seconds)
		P._later_on(mote, seconds, mote.queue_free)
	for i in int(seconds / 0.22):
		P._after(host, 0.05 + 0.22 * i, func() -> void:
			OrganicFx.converge(host, at + Vector3(0, 0.8, 0), color, 7, radius * 0.95, 0.4))


static func _rune(host: Node, id: int, at: Vector3, radius: float, seconds: float, el: String) -> void:
	var color := tone(el)
	var hub := _piece(host, at)
	P._mark(hub, at, radius * 1.15, P.Mark.RUNE, color, 0.3, seconds, 0.3, 1.2)
	var stone := P._mesh(hub, CRYSTAL, PowerModels.solid_material(color.lerp(Color.WHITE, 0.35), color, {"emission": 0.7, "rim": 1.2, "roughness": 0.2}), Vector3(0, 0.35, 0))
	stone.scale = Vector3(0.24, 0.5, 0.24)
	var bob := stone.create_tween().set_loops()
	bob.tween_property(stone, "position:y", 0.5, 0.8).set_trans(Tween.TRANS_SINE)
	bob.tween_property(stone, "position:y", 0.35, 0.8).set_trans(Tween.TRANS_SINE)
	stone.create_tween().set_loops().tween_property(stone, "rotation:y", TAU, 2.4).as_relative()
	OrganicFx.sparks(host, at + Vector3(0, 0.3, 0), Vector3.UP, color.lerp(Color.WHITE, 0.4), 8, 4.0, 0.8)
	_keep(id, hub, seconds + 1.0)


static func _disc(host: Node, player: Node3D, at: Vector3, to: Vector3, seconds: float, el: String) -> void:
	var color := tone(el)
	var lift := Vector3(0, 0.95, 0)
	var disc := _piece(host, at + lift)
	var wheel := Node3D.new()
	disc.add_child(wheel)
	var glass := PowerModels.solid_material(color.lerp(Color.WHITE, 0.3), color, {"emission": 0.75, "rim": 1.2, "roughness": 0.18, "vein": 0.5})
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.6
	ring.rings = 16
	ring.ring_segments = 4
	P._mesh(wheel, ring, glass).scale.y = 0.45
	for i in 6:      # dentes de serra
		var tooth := Node3D.new()
		wheel.add_child(tooth)
		tooth.rotation.y = TAU * i / 6.0
		var blade := P._mesh(tooth, CRYSTAL, glass, Vector3(0.12, 0, -0.5))
		blade.rotation = Vector3(-PI * 0.5, 0, 0)
		blade.rotation_degrees.y = -38.0
		blade.scale = Vector3(0.2, 0.42, 0.08)
	P._mesh(wheel, ring, LowPoly.unshaded(color.lerp(Color.WHITE, 0.75))).scale = Vector3(0.72, 0.3, 0.72)
	PowerInk.outline(wheel)
	wheel.create_tween().set_loops().tween_property(wheel, "rotation:y", -TAU, 0.24).as_relative()
	OrganicFx.trail(host, disc, {"ice": "ice_lance", "fire": "fire_lance", "thunder": "thunder_lance"}.get(el, "ice_lance"))
	var tween := disc.create_tween()
	tween.tween_property(disc, "global_position", to + lift, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: OrganicFx.sparks(host, to + lift, at - to, color.lerp(Color.WHITE, 0.4), 12, 7.0, 0.7))
	tween.tween_interval(0.08)
	tween.tween_method(func(t: float) -> void:
		var home := player.global_position if is_instance_valid(player) else at
		disc.global_position = (to + lift).lerp(home + lift, t), 0.0, 1.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(disc.queue_free)


# --- Patrulheiro -------------------------------------------------------------------------

static func _knives(host: Node, at: Vector3, radius: float) -> void:
	var steel := LowPoly.material(STEEL, 0.5)
	var grip := LowPoly.material("#5a3a26")
	const COUNT := 14
	for i in COUNT:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / COUNT + randf_range(-0.08, 0.08))
		var knife := _piece(host, at + way * 0.5 + Vector3(0, 1.05, 0))
		LowPoly.limb(knife, steel, Vector3(0, 0, 0.0), Vector3(0, 0, -0.42), 0.07, 0.004, 4)
		LowPoly.limb(knife, grip, Vector3(0, 0, 0.18), Vector3(0, 0, 0.0), 0.035, 0.035, 5)
		_face(knife, way)
		PowerInk.outline(knife)
		OrganicFx.trail(host, knife, "swift_arrow")
		var end := WorldTerrain.snap(at + way * radius * randf_range(0.9, 1.02)) + Vector3(0, 0.12, 0)
		var tween := knife.create_tween()
		tween.tween_property(knife, "global_position", end, radius / 27.0)
		tween.tween_callback(func() -> void:
			_face(knife, (way - Vector3.UP * 0.9).normalized())      # crava inclinada
			OrganicFx.dust(host, end, 1, 0.2, Color("c8b494"), 0.8, 0.6))
		tween.tween_interval(0.45)
		tween.tween_property(knife, "scale", Vector3.ONE * 0.05, 0.18)
		tween.tween_callback(knife.queue_free)
	OrganicFx.shockwave(host, at, radius, Color("e8f2d0"), {"time": 0.24, "thickness": 0.07, "scorch": 0.0})
	P._shake(host, 0.16)


## Rede de corda: raios e voltas em tiras, mais alta no meio, com pesos na borda.
static func _net_mesh(radius: float) -> ArrayMesh:
	const SPOKES := 12
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var knot := func(spoke: int, ring: int) -> Vector3:
		var u := float(ring) / 5.0
		var a := TAU * spoke / SPOKES
		var dip := 0.0 if spoke % 2 == 0 else 0.06 * u
		return Vector3(cos(a) * u * radius, 0.75 * pow(1.0 - u * u, 0.8) + 0.05 - dip, sin(a) * u * radius)
	var strip := func(a: Vector3, b: Vector3) -> void:
		var side := (b - a).cross(Vector3.UP).normalized() * 0.055
		for corner: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(corner)
	for s in SPOKES:
		for r in range(1, 6):
			strip.call(knot.call(s, r - 1), knot.call(s, r))
			strip.call(knot.call(s, r), knot.call((s + 1) % SPOKES, r))
	return surface.commit()


static func _net(host: Node, at: Vector3, to: Vector3, seconds: float, radius: float, hold: float) -> void:
	var rope := LowPoly.material(Color("#ead09a"), 0.0, 0.35)
	rope.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ball := _piece(host, at)
	var mesh := P._mesh(ball, _net_mesh(radius), rope)
	mesh.scale = Vector3(0.12, 0.5, 0.12)
	mesh.create_tween().tween_property(mesh, "scale", Vector3(0.8, 0.8, 0.8), seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	mesh.create_tween().tween_property(mesh, "rotation:y", 2.4, seconds)
	_lob(ball, at, to + Vector3(0, 0.4, 0), 1.9, seconds, func() -> void:
		_sound(host, "x_net_land", to)
		var net := _piece(host, to)
		var cloth := P._mesh(net, _net_mesh(radius), rope)
		cloth.scale = Vector3(0.8, 1.5, 0.8)
		var lead := LowPoly.material("#aab2bb", 0.0, 0.1)
		for i in 12:
			var a := TAU * i / 12.0
			var spot := WorldTerrain.snap(to + Vector3(cos(a), 0, sin(a)) * radius)
			var weight := SphereMesh.new()
			weight.radius = 0.13
			weight.height = 0.26
			weight.radial_segments = 6
			weight.rings = 3
			P._mesh(net, weight, lead, spot - to + Vector3(0, 0.08, 0))
		var tween := net.create_tween()
		tween.tween_property(cloth, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(hold)
		tween.tween_property(net, "scale", Vector3(1.0, 0.03, 1.0), 0.25)
		tween.tween_callback(net.queue_free)
		OrganicFx.dust(host, to, 8, radius, Color("c8b494"), 2.2, 1.0)
		OrganicFx.shockwave(host, to, radius, Color("e8d6a8"), {"time": 0.26, "thickness": 0.1, "scorch": 0.0})
		P._shake(host, 0.2))


static func _flask(host: Node, at: Vector3, to: Vector3, seconds: float) -> void:
	var flask := _piece(host, at)
	var spin := Node3D.new()
	flask.add_child(spin)
	var body := SphereMesh.new()
	body.radius = 0.17
	body.height = 0.34
	body.radial_segments = 8
	body.rings = 4
	P._mesh(spin, body, LowPoly.material(VENOM, 0.0, 0.5))
	LowPoly.limb(spin, LowPoly.material("#cfe0d8"), Vector3(0, 0.14, 0), Vector3(0, 0.3, 0), 0.06, 0.05, 6)
	LowPoly.limb(spin, LowPoly.material("#7a5a3c"), Vector3(0, 0.3, 0), Vector3(0, 0.37, 0), 0.05, 0.055, 6)
	spin.create_tween().tween_property(spin, "rotation:x", -TAU * 1.6, seconds)
	PowerInk.outline(flask)
	OrganicFx.trail(host, flask, "acid")
	_lob(flask, at, to + Vector3(0, 0.15, 0), 1.7, seconds, func() -> void:
		OrganicFx.shards(host, to + Vector3(0, 0.2, 0), Vector3.UP, Color("cfe0d8"), 8, 4.0, 0.7)
		OrganicFx.shards(host, to + Vector3(0, 0.2, 0), Vector3.UP, VENOM, 12, 5.0, 0.9)
		P._light(host, to + Vector3(0, 0.6, 0), VENOM, 2.6, 5.0, 0.35))


static func _cloud(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	P._mark(host, at, radius, P.Mark.PATCH, VENOM, 0.35, seconds, 0.6, 0.2)
	P._mark(host, at, radius, P.Mark.TARGET, VENOM, 0.3, seconds, 0.4, 0.4)
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 8
	puff.rings = 4
	var smoke := CPUParticles3D.new()
	smoke.mesh = puff
	var mat := ShaderKeep.standard(&"extra_fx._cloud")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.5, 0.74, 0.26, 0.34)
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.36, 0.06)
	smoke.material_override = mat
	smoke.amount = 26
	smoke.lifetime = 1.9
	smoke.preprocess = 0.5
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = radius * 0.72
	smoke.direction = Vector3.UP
	smoke.spread = 60.0
	smoke.gravity = Vector3(0, 0.12, 0)
	smoke.initial_velocity_min = 0.1
	smoke.initial_velocity_max = 0.45
	smoke.scale_amount_min = 0.7
	smoke.scale_amount_max = 1.6
	var size := Curve.new()
	size.add_point(Vector2(0, 0.15))
	size.add_point(Vector2(0.35, 1.0))
	size.add_point(Vector2(1, 0.0))
	smoke.scale_amount_curve = size
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(smoke)
	smoke.global_position = at + Vector3(0, 0.45, 0)
	smoke.scale.y = 0.45
	P._later_on(smoke, maxf(seconds - 0.8, 0.1), func() -> void: smoke.emitting = false)
	P._later_on(smoke, seconds + 1.6, smoke.queue_free)
	for i in int(seconds / 0.3):
		P._after(host, 0.1 + 0.3 * i, func() -> void:
			var spot := at + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * radius * 0.9
			OrganicFx.embers(host, WorldTerrain.snap(spot) + Vector3(0, 0.2, 0), Color("c8f06a"), 3, 1.1, 0.4, 1.2))


static func _falcon(host: Node, at: Vector3, stops: PackedVector3Array, prey: Array, lead: float, beat: float) -> void:
	var first := (stops[0] - at)
	first.y = 0.0
	var sky := at - first.normalized() * 5.0 + Vector3(0, 3.5, 0)
	var bird := _beast(host, "eagle", "talon", 0.85, sky, false)
	OrganicFx.trail(host, bird, "gale")
	var glide := func(a: Vector3, goal: Callable, dip: float, seconds: float, tween: Tween) -> void:
		tween.tween_method(func(t: float) -> void:
			var spot: Vector3 = a.lerp(goal.call(), t) + Vector3(0, sin(t * PI) * dip, 0)
			_face(bird, spot - bird.global_position)
			bird.global_position = spot, 0.0, 1.0, maxf(seconds, 0.03))
	var path := bird.create_tween()
	var from := sky
	for i in stops.size():
		var stop := stops[i]
		var who: NodePath = prey[i] if i < prey.size() else NodePath()
		var goal := func() -> Vector3:
			var foe := host.get_node_or_null(who) as Node3D if not who.is_empty() else null
			return foe.global_position + Vector3(0, 1.0, 0) if foe != null else stop
		glide.call(from, goal, -0.6 if i == 0 else 1.5, lead if i == 0 else beat, path)
		path.tween_callback(func() -> void:
			var way := bird.global_transform.basis.z * -1.0
			way.y = 0.0
			SpiritFx._claws(host, bird.global_position, way.normalized() if way.length_squared() > 0.01 else Vector3.FORWARD, 1.0, i % 2 == 1, 0.13, Color("ffe9b0"))
			SpiritFx._leaves(host, bird.global_position, 4, 3.0, 0.2, Color("c49a6a"))
			P._shake(host, 0.12))
		from = stop
	var away := from + (from - at).normalized() * 6.0 + Vector3(0, 6.5, 0)
	glide.call(from, func() -> Vector3: return away, 0.0, 0.75, path)
	path.parallel().tween_property(bird, "scale", Vector3.ONE * 0.05, 0.25).set_delay(0.5)
	path.tween_callback(bird.queue_free)


static func _cluster(host: Node, at: Vector3, spots: PackedVector3Array, seconds: float, beat: float, radius: float) -> void:
	var shell := SphereMesh.new()
	shell.radius = 0.16
	shell.height = 0.32
	shell.radial_segments = 8
	shell.rings = 4
	var iron := LowPoly.material("#3c4048", 0.4)
	var fuse := LowPoly.unshaded(Color(1.0, 0.8, 0.3))
	for i in spots.size():
		var to := spots[i]
		var bomb := _piece(host, at)
		P._mesh(bomb, shell, iron)
		LowPoly.limb(bomb, LowPoly.material(ROPE), Vector3(0, 0.14, 0), Vector3(0.05, 0.27, 0), 0.02, 0.015, 4)
		LowPoly.box(bomb, fuse, Vector3.ONE * 0.07, Vector3(0.05, 0.29, 0))
		PowerInk.outline(bomb)
		OrganicFx.trail(host, bomb, "quarrel_hot")
		_lob(bomb, at, to + Vector3(0, 0.16, 0), 1.8 + 0.2 * (i % 3), seconds + beat * i, func() -> void:
			_sound(host, "x_bomb", to)
			P._burst(host, to, "fire_burst", radius * 0.34)
			OrganicFx.fire(host, to + Vector3(0, 0.4, 0), Vector3.UP, 9, 4.2, 0.3, 0.9, 2.0)
			OrganicFx.shards(host, to + Vector3(0, 0.3, 0), Vector3.UP, Color("#4a4e56"), 7, 6.5, 0.8)
			OrganicFx.dust(host, to, 4, radius * 0.6, Color("8a7f71"), 2.0, 1.1)
			OrganicFx.shockwave(host, to, radius, Color("ffb45a"), {"time": 0.26, "thickness": 0.14, "scorch": 0.5})
			P._light(host, to + Vector3(0, 0.7, 0), Color(1.0, 0.6, 0.2), 3.0, 4.5, 0.22)
			P._shake(host, 0.2))


# --- Druida ------------------------------------------------------------------------------

static func _thorns(host: Node, at: Vector3, radius: float) -> void:
	OrganicFx.shockwave(host, at, radius, Color("a9d66b"), {"time": 0.36, "thickness": 0.13, "cracks": 0.7, "scorch": 0.2})
	OrganicFx.dust(host, at, 10, radius * 0.8, Color("8f7758"), 2.8, 1.2)
	for ring: Array in [[0.42, 6, 0.8, 0.01], [0.68, 9, 1.1, 0.05], [0.92, 13, 1.35, 0.1]]:
		for i in int(ring[1]):
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 0.5 * float(ring[0])) / float(ring[1]))
			var spot := WorldTerrain.snap(at + way * radius * float(ring[0]))
			P._after(host, float(ring[3]), func() -> void: SpiritFx._root(host, spot, float(ring[2]) * randf_range(0.85, 1.15), way * 1.1, 0.35))
	SpiritFx._leaves(host, at + Vector3(0, 0.5, 0), 20, 6.0, 0.26, LEAF)
	P._light(host, at + Vector3(0, 0.9, 0), JADE, 3.0, radius * 2.0, 0.35)
	P._shake(host, 0.4)


static func _swarm(host: Node, id: int, at: Vector3, seconds: float) -> void:
	var hive := _piece(host, at)
	var body := SphereMesh.new()
	body.radius = 0.05
	body.height = 0.17
	body.radial_segments = 6
	body.rings = 3
	var amber := LowPoly.material(Color("#f2b32a"), 0.0, 0.35)
	var dark := LowPoly.material("#33241a")
	var glass := LowPoly.unshaded(Color(0.92, 1.0, 0.95, 0.6))
	for k in 4:      # quatro nuvenzinhas girando em planos diferentes
		var tilt := Node3D.new()
		hive.add_child(tilt)
		tilt.rotation = Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
		var hub := Node3D.new()
		tilt.add_child(hub)
		for i in 7:
			var wasp := Node3D.new()
			hub.add_child(wasp)
			var a := TAU * i / 7.0 + randf_range(-0.3, 0.3)
			wasp.position = Vector3(cos(a), 0, sin(a)) * randf_range(0.35, 0.95) + Vector3(0, randf_range(-0.35, 0.35), 0)
			wasp.rotation.y = -a + (0.0 if k % 2 == 0 else PI)
			wasp.scale = Vector3.ONE * randf_range(0.9, 1.35)
			P._mesh(wasp, body, amber).rotation.x = PI * 0.5
			var head := P._mesh(wasp, body, dark, Vector3(0, 0, -0.08))
			head.scale = Vector3(0.75, 0.4, 0.75)
			for side: float in [-1.0, 1.0]:
				LowPoly.box(wasp, glass, Vector3(0.12, 0.008, 0.06), Vector3(side * 0.08, 0.05, 0.0), Vector3(0, side * 20.0, side * 25.0))
		hub.create_tween().set_loops().tween_property(hub, "rotation:y", TAU * (1.0 if k % 2 == 0 else -1.0), 0.55 + 0.13 * k).as_relative()
	hive.scale = Vector3.ONE * 0.2
	hive.create_tween().tween_property(hive, "scale", Vector3.ONE, 0.25)
	OrganicFx.trail(host, hive, "life_seed")
	_keep(id, hive, seconds + 1.0)


static func _strangle(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	P._mark(host, at, radius, P.Mark.CRACK, JADE, 0.12, seconds, 0.4, 0.0)
	OrganicFx.dust(host, at, 8, radius, Color("8f7758"), 1.8, 1.0)
	for i in 14:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 14.0 + randf_range(-0.1, 0.1))
		var out := radius * (0.92 if i % 2 == 0 else 0.55)
		var spot := WorldTerrain.snap(at + way * out)
		var tall := randf_range(1.3, 1.7) if i % 2 == 0 else randf_range(0.9, 1.2)
		P._after(host, 0.01 + 0.012 * i, func() -> void:
			SpiritFx._root(host, spot, tall, (-way * 1.3 + way.cross(Vector3.UP) * 0.7), maxf(seconds - 0.3, 0.1)))
	for i in 4:      # cada aperto: folhas arrancadas e um tranco
		P._after(host, 0.12 + 0.5 * i, func() -> void:
			SpiritFx._leaves(host, at + Vector3(0, 0.8, 0), 6, 3.0, 0.2, LEAF)
			OrganicFx.shockwave(host, at, radius, Color("6cc44c"), {"time": 0.22, "thickness": 0.09, "scorch": 0.0})
			P._shake(host, 0.12))


static func _moon(host: Node, id: int, at: Vector3, radius: float, seconds: float) -> void:
	var beam := _piece(host, at)
	for layer: Array in [[0.35, Color(0.95, 1.0, 1.25, 0.4), -7.0, 0.1], [0.75, Color(MOON, 0.24), -4.0, 0.2], [1.0, Color(MOON, 0.16), -2.5, 0.3]]:
		var tube := P._tube(beam, at, at + Vector3(0, 9.0, 0), radius * float(layer[0]), layer[1], layer[2], layer[3])
		(tube.material_override as ShaderMaterial).set_shader_parameter("tip_fade", 0.75)
	var mat := PowerModels.spiritual_material(Color(MOON, 0.7), Color(0.95, 1.0, 1.0), {"glow": 1.25, "flow_speed": 2.4, "rim_power": 1.5})
	var halo := PowerModels.spawn(beam, "celestial_halo", mat, Color(MOON, 0.35), Vector3(1.05, 1.15, 1.05))
	if halo != null:
		halo.position = Vector3(0, 0.16, 0)
		halo.scale = Vector3.ONE * radius * 0.52
		halo.create_tween().set_loops().tween_property(halo, "rotation:y", TAU, 3.0).as_relative()
	var light := OmniLight3D.new()
	light.light_color = MOON
	light.light_energy = 2.4
	light.omni_range = radius * 3.0
	light.position = Vector3(0, 1.6, 0)
	beam.add_child(light)
	beam.scale = Vector3(0.1, 1.0, 0.1)
	beam.create_tween().tween_property(beam, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var glitter := beam.create_tween().set_loops()
	glitter.tween_interval(0.16)
	glitter.tween_callback(func() -> void:
		var spot := beam.global_position + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * radius
		OrganicFx.embers(host, spot + Vector3(0, 0.3, 0), Color("dff0ff"), 4, 2.4, 0.3))
	OrganicFx.shockwave(host, at, radius, MOON, {"time": 0.3, "thickness": 0.12, "scorch": 0.0})
	_keep(id, beam, seconds + 1.0)


static func _stampede(host: Node, at: Vector3, aim: Vector3, reach: float, width: float, seconds: float) -> void:
	var side := aim.cross(Vector3.UP).normalized()
	P._mark(host, at + aim * 0.8, 1.6, P.Mark.RUNE, JADE, 0.12, 0.3, 0.3, 3.0)
	SpiritFx._leaves(host, at + aim + Vector3(0, 0.6, 0), 14, 5.0, 0.26, LEAF)
	P._shake(host, 0.45)
	# [bicho, lado, atraso, tamanho]: o urso vem no meio, um pouco atrás
	for run: Array in [["tiger", -0.85, 0.0, 0.95], ["tiger", 0.85, 0.07, 0.95], ["bear", 0.0, 0.16, 0.95]]:
		var from := at - aim * 0.6 + side * float(run[1]) * width * 0.62
		var body := _beast(host, str(run[0]), "run", float(run[3]) * float(Beast.DruidData.FORM[run[0]]["scale"]), WorldTerrain.snap(from))
		_face(body, aim)
		body.scale = Vector3.ONE * 0.3
		OrganicFx.trail(host, body, "spirit", Vector3(0, 0.8, 0))
		var tween := body.create_tween()
		tween.tween_interval(maxf(float(run[2]), 0.001))
		tween.tween_method(func(t: float) -> void:
			body.global_position = WorldTerrain.snap(from + aim * (reach + 0.8) * t)
			body.scale = Vector3.ONE * minf(0.3 + t * 6.0, 1.0)
			if randf() < 0.35:
				OrganicFx.dust(host, body.global_position, 1, 0.5, Color("b39a7a"), 1.6, 1.0), 0.0, 1.0, seconds)
		tween.tween_callback(func() -> void:
			OrganicFx.embers(host, body.global_position + Vector3(0, 0.7, 0), Beast.TINT[run[0]], 14, 2.4, 1.2, 1.5)
			SpiritFx._leaves(host, body.global_position + Vector3(0, 0.6, 0), 6, 3.5, 0.24, LEAF))
		tween.tween_property(body, "scale", Vector3.ONE * 0.05, 0.14).set_ease(Tween.EASE_IN)
		tween.tween_callback(body.queue_free)


# --- Necromante (poderes à escolha) -----------------------------------------------------

static var _necro_bone_mat: StandardMaterial3D
static var _necro_soul_mat: StandardMaterial3D
static var _necro_orb_mesh: SphereMesh
static var _necro_rib_mesh: CylinderMesh


static func _ensure_necro_shared() -> void:
	if _necro_bone_mat != null:
		return
	_necro_bone_mat = LowPoly.material("#e6dec8", 0.25)
	_necro_soul_mat = LowPoly.unshaded(Color(0.38, 1.0, 0.78), false)
	_necro_orb_mesh = SphereMesh.new()
	_necro_orb_mesh.radius = 0.16
	_necro_orb_mesh.height = 0.32
	_necro_orb_mesh.radial_segments = 6
	_necro_orb_mesh.rings = 3
	_necro_rib_mesh = CylinderMesh.new()
	_necro_rib_mesh.top_radius = 0.03
	_necro_rib_mesh.bottom_radius = 0.14
	_necro_rib_mesh.height = 1.8
	_necro_rib_mesh.radial_segments = 5


static func _crypt_hands(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	_ensure_necro_shared()
	var soul := Color(0.24, 0.92, 0.68)
	P._mark(host, at, radius, P.Mark.CRACK, soul, 0.12, seconds, 0.4, 0.0)
	OrganicFx.shockwave(host, at, radius, soul, {"time": 0.32, "thickness": 0.14, "scorch": 0.15})
	OrganicFx.dust(host, at, 10, radius * 0.6, Color("#243832"), 2.0, 1.0)
	for i in 10:
		var ang := TAU * float(i) / 10.0 + randf_range(-0.12, 0.12)
		var spot := WorldTerrain.snap(at + Vector3(cos(ang), 0.0, sin(ang)) * radius * randf_range(0.35, 0.88))
		var hand := _piece(host, spot + Vector3(0, -0.5, 0))
		LowPoly.limb(hand, _necro_bone_mat, Vector3.ZERO, Vector3(0, 0.85, 0), 0.08, 0.05, 5)
		for f in 3:
			var fang := (f - 1) * 0.4
			LowPoly.limb(hand, _necro_bone_mat, Vector3(0, 0.8, 0), Vector3(sin(fang) * 0.18, 1.15, cos(fang) * 0.12), 0.03, 0.015, 4)
		PowerInk.outline(hand)
		var tw := hand.create_tween()
		tw.tween_property(hand, "global_position:y", spot.y + 0.05, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(maxf(seconds - 0.3, 0.2))
		tw.tween_property(hand, "global_position:y", spot.y - 0.6, 0.22)
		tw.tween_callback(hand.queue_free)
	P._shake(host, 0.2)


static func _soul_spiral(host: Node, at: Vector3, ends: Array, prey: Array, beat: float, time: float) -> void:
	_ensure_necro_shared()
	var soul := Color(0.38, 1.0, 0.78)
	for i in ends.size():
		P._after(host, beat * i, func() -> void:
			if not is_instance_valid(host) or not host.is_inside_tree():
				return
			var orb := _piece(host, at)
			var mi := MeshInstance3D.new()
			mi.mesh = _necro_orb_mesh
			mi.material_override = _necro_soul_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.add_child(mi)
			PowerInk.outline(orb)
			OrganicFx.trail(host, orb, "necro_bolt")
			var goal: Vector3 = ends[i]
			var target_node: Node3D = host.get_node_or_null(prey[i]) as Node3D if i < prey.size() and not str(prey[i]).is_empty() else null
			var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * float(i) / maxf(float(ends.size()), 1.0)) * 1.4
			var tw := orb.create_tween()
			tw.tween_method(func(t: float) -> void:
				var end := target_node.global_position + Vector3(0, 0.9, 0) if is_instance_valid(target_node) else goal
				var mid := at.lerp(end, 0.5) + side + Vector3(0, 1.1, 0)
				orb.global_position = at.lerp(mid, t).lerp(mid.lerp(end, t), t), 0.0, 1.0, time)
			tw.tween_callback(func() -> void:
				if is_instance_valid(host) and host.is_inside_tree():
					OrganicFx.embers(host, orb.global_position, soul, 6, 2.2, 0.4)
				orb.queue_free()))


static func _bone_prison(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	_ensure_necro_shared()
	var soul := Color(0.24, 0.92, 0.68)
	P._mark(host, at, radius, P.Mark.RUNE, soul, 0.14, seconds, 0.4, 0.6)
	OrganicFx.shockwave(host, at, radius, Color(0.92, 0.89, 0.80), {"time": 0.3, "thickness": 0.12, "scorch": 0.1})
	for i in 12:
		var ang := TAU * float(i) / 12.0
		var spot := WorldTerrain.snap(at + Vector3(cos(ang), 0.0, sin(ang)) * radius)
		var rib := _piece(host, spot + Vector3(0, -0.7, 0))
		var mi := MeshInstance3D.new()
		mi.mesh = _necro_rib_mesh
		mi.material_override = _necro_bone_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position.y = 0.9
		rib.add_child(mi)
		PowerInk.outline(rib)
		rib.rotation = Vector3(-sin(ang) * 0.22, 0.0, cos(ang) * 0.22)
		var tw := rib.create_tween()
		tw.tween_property(rib, "global_position:y", spot.y, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(maxf(seconds - 0.25, 0.2))
		tw.tween_property(rib, "scale", Vector3.ZERO, 0.24)
		tw.tween_callback(rib.queue_free)
	P._shake(host, 0.25)


static func _reaper_scythe(host: Node, player: Node3D, at: Vector3, to: Vector3, half: float) -> void:
	var soul := Color(0.24, 0.92, 0.68)
	var scythe := _piece(host, at + Vector3(0, 1.05, 0))
	var mat := PowerModels.spiritual_material(Color(soul, 0.9), Color(0.75, 1.0, 0.9), {"glow": 1.6, "flow_speed": 6.0, "rim_power": 1.2})
	var arc := PowerModels.spawn(scythe, "slash_crescent", mat, Color(soul, 0.4), Vector3(1.15, 1.2, 1.15))
	if arc == null:
		LowPoly.box(scythe, LowPoly.unshaded(soul), Vector3(1.5, 0.08, 0.35), Vector3.ZERO)
	else:
		arc.scale = Vector3.ONE * 0.95
	OrganicFx.trail(host, scythe, "necro_plague")
	scythe.create_tween().set_loops().tween_property(scythe, "rotation:y", TAU, 0.22).as_relative()
	var tw := scythe.create_tween()
	tw.tween_property(scythe, "global_position", to + Vector3(0, 1.05, 0), half).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(t: float) -> void:
		var back := player.global_position + Vector3(0, 1.05, 0) if is_instance_valid(player) else at + Vector3(0, 1.05, 0)
		scythe.global_position = (to + Vector3(0, 1.05, 0)).lerp(back, t), 0.0, 1.0, half)
	tw.tween_callback(scythe.queue_free)


static func _plague_nova(host: Node, at: Vector3, radius: float, seconds: float) -> void:
	var bile := Color(0.36, 0.92, 0.54)
	P._mark(host, at, radius, P.Mark.PATCH, bile, 0.2, seconds, 0.35, 0.9)
	for i in int(seconds * 2.0):
		P._after(host, 0.5 * i, func() -> void:
			if is_instance_valid(host) and host.is_inside_tree():
				OrganicFx.embers(host, at + Vector3(randf_range(-radius * 0.6, radius * 0.6), 0.3, randf_range(-radius * 0.6, radius * 0.6)), bile, 5, 2.0, 0.6))


static func _plague_burst(host: Node, at: Vector3, radius: float) -> void:
	var soul := Color(0.32, 0.96, 0.66)
	OrganicFx.shockwave(host, at, radius, soul, {"time": 0.38, "thickness": 0.18, "scorch": 0.2})
	OrganicFx.sparks(host, at + Vector3(0, 0.7, 0), Vector3.UP, Color(0.75, 1.0, 0.88), 16, 7.5, 0.9)
	OrganicFx.shards(host, at + Vector3(0, 0.5, 0), Vector3.UP, Color("#e6dec8"), 10, 5.5, 0.9)
	P._light(host, at + Vector3(0, 1.0, 0), soul, 3.4, radius * 1.8, 0.45)
	P._shake(host, 0.34)
