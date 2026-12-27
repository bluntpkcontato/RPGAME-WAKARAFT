extends RefCounted
## The visual voice of each creature's attacks, phase by phase:
##   windup   - anticipation that the body and the scene give away (dust kicked
##              by a crouch, energy gathering, a tail igniting, bubbling gel),
##   execute  - the arc, beam, bolt or lunge trail,
##   impact   - what the blow does to the ground and the air,
##   recovery - left to the body animation (enemy_motion.gd).
## Everything runs on every peer from the telegraph / strike RPCs and the
## replicated state: no extra network traffic, no gameplay change.

const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const O = preload("res://scripts/combat/organic_fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const GameVfx = preload("res://scripts/combat/game_vfx.gd")
const FlameBed = preload("res://scripts/combat/flame_bed.gd")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")
const PathCue = preload("res://scripts/combat/path_cue.gd")
const SlamCue = preload("res://scripts/combat/slam_cue.gd")
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")
const MobPowers = preload("res://scripts/combat/mob_powers_fx.gd")

## anatomy: picks the body animation profile (enemy_motion.gd).
## swing: arc style for cone attacks. trail: lunge ribbon. dust / rock: ground
## materials. charge: colour gathered during the windup. heavy: impact weight.
const PROFILES := {
	"wolf": {"swing": "claw", "trail": "lunge", "dust": "b8a07e", "rock": "8a7a66", "heavy": 0.4, "head": 0.95},
	"boar": {"swing": "claw", "trail": "lunge", "dust": "9a846a", "rock": "756653", "heavy": 0.65, "head": 1.05},
	"tiger": {"swing": "claw", "trail": "lunge", "dust": "c5a077", "rock": "9c795e", "heavy": 0.8, "head": 1.4},
	"goblin": {"swing": "club", "trail": "lunge", "dust": "b39a7a", "rock": "8a7a66", "heavy": 0.55, "head": 1.35},
	"spider": {"swing": "venom_claw", "trail": "lunge", "dust": "8a8070", "rock": "4a4038", "charge": "b8ec6a", "heavy": 0.5, "head": 0.7},
	"slime": {"swing": "venom_claw", "trail": "lunge", "dust": "9fd65a", "rock": "8fd45a", "charge": "c8f27a", "heavy": 0.3},
	"skeleton_mage": {"swing": "claw", "trail": "lunge", "dust": "8a8a7a", "rock": "e8e0c8", "charge": "7cf2c0", "charge_b": "8a5cc7", "heavy": 0.4},
	"mecawolf": {"swing": "arc", "trail": "spark_lunge", "dust": "9c8a72", "rock": "b8925a", "charge": "5cecff", "heavy": 0.75},
	"zoifly": {"swing": "claw", "trail": "swoop", "dust": "a89a88", "rock": "7c596e", "charge": "ff6a2b", "heavy": 0.3},
	"scorpion_fox": {"swing": "flame", "trail": "ember_lunge", "dust": "9c7a5a", "rock": "4a3a3a", "charge": "ff8a2c", "heavy": 0.6, "head": 0.95},
	"troll": {"swing": "troll", "trail": "lunge", "dust": "a89578", "rock": "a09482", "charge": "b678ff", "heavy": 1.0, "head": 3.1},
	"crystal_golem": {"swing": "troll", "trail": "lunge", "dust": "9c8f86", "rock": "7a6c62", "charge": "8fb4ff", "heavy": 1.0},
	"red_dragon": {"swing": "claw", "trail": "lunge", "dust": "a8876a", "rock": "7a5a48", "charge": "ff8a2c", "heavy": 1.0, "head": 2.9},
	# Mobs de gelo: mesma base, cores de neve. "ice" troca fogo e veneno por geada.
	"frost_slime": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "d8ecfa", "rock": "8fdcff", "charge": "a4e6ff", "heavy": 0.3, "ice": true},
	"frost_wolf": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "e4f0fa", "rock": "a8c4dc", "heavy": 0.4, "head": 0.95, "ice": true},
	"frost_sabertooth": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "e4f0fa", "rock": "a8c4dc", "heavy": 0.8, "head": 1.4, "ice": true},
	"frost_dragon": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "dcecf8", "rock": "7cc8f0", "charge": "7fdcff", "heavy": 1.0, "head": 2.9, "ice": true},
	"frost_yeti": {"swing": "ice_sweep", "trail": "ice_lunge", "dust": "eaf4fc", "rock": "b8dcf0", "charge": "a4e6ff", "heavy": 1.0, "head": 3.1, "ice": true},
	"frost_walrus": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "e4f0fa", "rock": "8fcdf0", "charge": "a4e6ff", "heavy": 0.85, "head": 1.6, "ice": true},
	"frost_bear": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "eaf4fc", "rock": "b4dcf4", "charge": "a4e6ff", "heavy": 0.9, "head": 1.65, "ice": true},
	"frost_owl": {"swing": "ice_claw", "trail": "ice_swoop", "dust": "eaf4fc", "rock": "b8dcf0", "charge": "a4e6ff", "heavy": 0.4, "ice": true},
	"frost_elemental": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "dcecf8", "rock": "4a9cf0", "charge": "5fe9ff", "heavy": 0.85, "ice": true},
	# Azhar: arenito e areia clara no lugar da pedra cinza, brilho de sol no aviso.
	"sun_scarab": {"swing": "claw", "trail": "lunge", "dust": "eec27e", "rock": "cf8f4e", "charge": "ffb63c", "heavy": 0.6, "head": 0.8},
	"dune_scorpion": {"swing": "venom_claw", "trail": "lunge", "dust": "eec27e", "rock": "c9824a", "charge": "b8ec6a", "heavy": 0.6, "head": 0.95},
	"azhar_warden": {"swing": "sentinel", "trail": "lunge", "dust": "eec27e", "rock": "d29a5c", "charge": "ffd45a", "heavy": 0.8, "head": 2.3},
	"sun_mummy": {"swing": "claw", "trail": "lunge", "dust": "eec27e", "rock": "dcb277", "charge": "ffc86a", "heavy": 0.5, "head": 1.8},
	"glass_basilisk": {"swing": "claw", "trail": "lunge", "dust": "eec27e", "rock": "58d6c4", "charge": "3cf2d2", "heavy": 0.65, "head": 1.15},
	"bone_vulture": {"swing": "claw", "trail": "lunge", "dust": "eec27e", "rock": "ecd6a4", "charge": "ff7a3c", "heavy": 0.4, "head": 2.4},
	"mirage_djinn": {"swing": "claw", "trail": "lunge", "dust": "f0c98a", "rock": "d9954e", "charge": "3ce8e0", "heavy": 0.6, "head": 2.6},
	"dune_devourer": {"swing": "claw", "trail": "lunge", "dust": "f0b970", "rock": "d58a48", "charge": "ff8a3c", "heavy": 1.0, "head": 4.6},
	"echo_guard": {"swing": "claw", "trail": "lunge", "dust": "cfc4ea", "rock": "8a6cd8", "charge": "a884ff", "heavy": 0.45},
	"frost_guard": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "dcecf8", "rock": "7cc8f0", "charge": "7fdcff", "heavy": 0.45, "ice": true},
	"frost_chaplain": {"swing": "ice_claw", "trail": "ice_lunge", "dust": "dcecf8", "rock": "7cc8f0", "charge": "7cd8ff", "charge_b": "4a7cf0", "heavy": 0.4, "ice": true},
	"frost_commander": {"swing": "ice_sweep", "trail": "ice_lunge", "dust": "dcecf8", "rock": "5cb0f0", "charge": "7ce8ff", "heavy": 1.0, "head": 2.6, "ice": true},
	"cave_warden": {"swing": "ice_sweep", "trail": "ice_lunge", "dust": "dcecf8", "rock": "4a9cf0", "charge": "5fe9ff", "heavy": 1.0, "head": 3.0, "ice": true},
	"waystone_sentinel": {"swing": "sentinel", "trail": "lunge", "dust": "9a9480", "rock": "5b6563", "charge": "ffb760", "heavy": 1.0},
}


static func profile(kind: String) -> Dictionary:
	return PROFILES.get(kind, PROFILES["wolf"])


## Perfil da espécie exata (gosma de gelo), se houver; senão, o da base.
static func look(enemy: Node, base: String) -> Dictionary:
	var kind := str(enemy.get("kind")) if is_instance_valid(enemy) else ""
	return PROFILES[kind] if PROFILES.has(kind) else profile(base)


static func _fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


## Posição real dentro da boca aberta (entre os ossos head e jaw) e direção da cabeça.
static func _dragon_mouth(enemy: Node3D, fallback_origin: Vector3, fallback_dir: Vector3, size := 1.2) -> Dictionary:
	if is_instance_valid(enemy):
		var visual: Variant = enemy.get("_sprite_visual")
		if visual is Node and is_instance_valid(visual) and (visual as Node).has_method("mouth_pose"):
			var mp: Dictionary = (visual as Node).call("mouth_pose")
			if not mp.is_empty():
				return mp
	return {
		"pos": fallback_origin + fallback_dir * (2.3 * size) + Vector3(0.0, 1.55 * size, 0.0),
		"dir": fallback_dir,
	}


## Anticipation, timed to the warning so it peaks when the blow lands.
static func windup(parent: Node, enemy: Node3D, kind: String, shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float) -> void:
	if not O.enabled or parent == null or enemy == null:
		return
	var p := look(enemy, kind)
	var forward := _fwd(yaw)
	var feet := origin
	match kind:
		"wolf", "scorpion_fox", "tiger", "boar":
			# Crouch: dust kicked back from the hind paws.
			O.dust(parent, feet - forward * 0.5, 5 if kind == "tiger" else 3, 0.9 if kind == "tiger" else 0.6, O._c(p["dust"]), 0.9, 0.7)
			if kind == "scorpion_fox":
				_delayed_windup(enemy, duration * 0.25, func() -> void:
					O.embers(parent, enemy.global_position + Vector3(0, 1.1, 0) - forward * 0.4, O._c(p["charge"]), 8, 1.2, 0.35))
		"mecawolf":
			O.dust(parent, feet - forward * 0.7, 4, 0.8, O._c(p["dust"]), 1.0, 0.8)
			# Arc-claws crackle while it gathers.
			for i in 3:
				_delayed_windup(enemy, duration * (0.2 + i * 0.25), func() -> void:
					var c := enemy.global_position + Vector3(0, 1.0, 0) + forward * 0.6
					var side := forward.cross(Vector3.UP)
					O.lightning(parent, c + side * 0.4, c - side * 0.4 + Vector3(0, randf_range(-0.2, 0.3), 0), O._c(p["charge"]))
					O.sparks(parent, c, Vector3.ZERO, O._c(p["charge"]), 3, 2.5))
		"goblin":
			# Club raised high: a puff as it plants its feet.
			O.dust(parent, feet, 3, 0.5, O._c(p["dust"]), 0.7, 0.6)
		"spider":
			O.dust(parent, feet, 4, 0.9, O._c(p["dust"]), 0.8, 0.7)
			O.embers(parent, feet + forward * 0.5 + Vector3(0, 0.5, 0), O._c(p["charge"]), 4, 0.4, 0.2, 0.8)
		"slime":
			# Bubbling gel rising out of the body.
			for i in 3:
				_delayed_windup(enemy, duration * i * 0.28, func() -> void:
					O.embers(parent, enemy.global_position + Vector3(0, 0.4, 0), O._c(p["charge"]), 4, 0.8, 0.3, 1.2))
		"skeleton_mage":
			var at := origin + forward * 0.6 + Vector3(0, 1.2, 0)
			O.converge(parent, at, O._c(p["charge"]), 14, 1.3, duration * 0.9)
			O.converge(parent, at, O._c(p["charge_b"]), 6, 1.6, duration * 0.9)
		"zoifly":
			O.converge(parent, enemy.global_position + Vector3(0, 1.3, 0) + forward * 0.35, O._c(p["charge"]), 12, 0.9, duration * 0.85)
		"troll":
			if str(params.get("cue", "")) == "aim":
				_hold_snowball(enemy, duration)
				return
			# The whole body heaves: pebbles shiver up, dust rolls off its feet.
			O.dust(parent, feet, 6, 1.6, O._c(p["dust"]), 0.8, 1.2)
			_delayed(enemy, duration * 0.45, func() -> void:
				O.shards(parent, enemy.global_position + Vector3(0, 0.1, 0), Vector3.UP, O._c(p["rock"]), 5, 1.6, 0.7))
			O.converge(parent, enemy.global_position + Vector3(0, 2.8, 0), O._c(p["charge"]), 8, 1.8, duration * 0.9)
		"frost_walrus":
			# Bate as nadadeiras antes de deslizar; ergue o peito antes de cravar as presas.
			for u: float in ([0.38, 0.66] if str(params.get("cue", "")) == "charge" else [0.1]):
				_delayed_windup(enemy, duration * u, func() -> void:
					O.dust(parent, enemy.global_position + forward * 0.6, 5, 1.1, O._c(p["dust"]), 1.1, 0.9))
		"frost_bear":
			# Agacha chutando neve nas traseiras ou ergue-se alto antes do esmagamento de gelo.
			O.dust(parent, feet - forward * 0.4, 6, 1.2, O._c(p["dust"]), 1.1, 0.9)
			if str(params.get("cue", "")) == "slam":
				_delayed_windup(enemy, duration * 0.55, func() -> void:
					O.shards(parent, enemy.global_position + Vector3(0, 0.15, 0), Vector3.UP, O._c(p["rock"]), 5, 1.4, 0.7))
		"frost_owl":
			if bool(params.get("dive", str(params.get("anim", "")) == "dive")):
				_delayed_windup(enemy, duration * 0.22, func() -> void:
					O.dust(parent, WorldTerrain.snap(enemy.global_position), 7, 1.5, O._c(p["dust"]), 1.8, 0.9))
		"frost_elemental":
			O.converge(parent, enemy.global_position + Vector3(0, 1.8, 0) + forward * 0.35, O._c(p["charge"]), 16, 1.7, duration * 0.9)
		"red_dragon":
			O.dust(parent, feet, 7, 2.2, O._c(p["dust"]), 0.9, 1.2)
			var anim_id := str(params.get("anim", ""))
			var ice := p.has("ice")
			if anim_id in ["breath", "roar", "rain"]:
				# O peito incha e o fogo junta dentro da boca real conforme o pescoço ergue.
				var size := float((enemy.get("data") as Dictionary).get("scale", 1.2))
				for step in 5:
					_delayed_windup(enemy, duration * (0.12 + step * 0.17), func() -> void:
						var mp := _dragon_mouth(enemy, enemy.global_position, forward, size)
						var mpos: Vector3 = mp["pos"]
						O.converge(parent, mpos, O._c(p["charge"]), 7, 1.35, 0.24)
						O.embers(parent, mpos, Color("dcf8ff") if ice else Color("ffd24a"), 5, 0.9, 0.32, 1.15)
						if step == 2:
							var glow := OmniLight3D.new()
							glow.light_color = Color("6fd0ff") if ice else Color("ff7a24")
							glow.light_energy = 3.2
							glow.omni_range = 4.5
							parent.add_child(glow)
							glow.global_position = mpos
							var tw := glow.create_tween()
							tw.tween_property(glow, "light_energy", 0.0, duration * 0.48)
							tw.tween_callback(glow.queue_free))
			elif anim_id == "dive":
				# Rajada pesada das asas ao decolar e brasas juntando lá no alto antes do mergulho.
				_delayed_windup(enemy, duration * 0.22, func() -> void:
					var ground := WorldTerrain.snap(enemy.global_position)
					O.dust(parent, ground, 14, 3.4, O._c(p["dust"]), 2.8, 1.45)
					O.shockwave(parent, ground, 3.6, Color(0.92, 0.82, 0.68, 0.65), {"time": 0.42, "scorch": 0.0, "thickness": 0.16}))
				_delayed_windup(enemy, duration * 0.56, func() -> void:
					var ground := WorldTerrain.snap(enemy.global_position)
					O.dust(parent, ground, 8, 2.8, O._c(p["dust"]), 2.0, 1.2))
				_delayed_windup(enemy, duration * 0.82, func() -> void:
					var size := float((enemy.get("data") as Dictionary).get("scale", 1.2))
					var mp := _dragon_mouth(enemy, enemy.global_position, forward, size)
					O.embers(parent, mp["pos"], Color("9fe4ff") if ice else Color("ff9a2c"), 14, 1.2, 0.6, 1.3))
		"crystal_golem":
			# Os cristais acendem e a pedra solta poeira enquanto o corpo se arma.
			O.dust(parent, feet, 5, 1.5, O._c(p["dust"]), 0.7, 1.1)
			for u: float in [0.3, 0.55, 0.8]:
				_delayed_windup(enemy, duration * u, func() -> void:
					O.embers(parent, enemy.global_position + Vector3(0, 2.4, 0), O._c(p["charge"]), 6, 0.8, 0.9, 1.1)
					O.shards(parent, enemy.global_position + Vector3(0, 0.1, 0), Vector3.UP, O._c(p["rock"]), 3, 1.5, 0.7))
		"waystone_sentinel":
			# Amber energy pulled into the heart, stones lifting off the ground.
			O.converge(parent, enemy.global_position + Vector3(0, 2.15, -0.55).rotated(Vector3.UP, yaw), O._c(p["charge"]), 18, 2.2, duration * 0.92)
			O.dust(parent, feet, 5, 1.8, O._c(p["dust"]), 0.6, 1.1)
			_delayed(enemy, duration * 0.5, func() -> void:
				O.shards(parent, enemy.global_position, Vector3.UP, O._c(p["rock"]), 6, 1.8, 0.8))


## The blow lands. `shape` is the attack shape; `center` where the hit is
## centred (the slam point, or the lunge end); `reach`/`angle` for arcs.
static func strike(parent: Node, enemy: Node3D, kind: String, shape: String, center: Vector3, forward: Vector3, reach: float, angle: float, radius: float, lunge: bool) -> void:
	if not O.enabled or parent == null:
		return
	var p := look(enemy, kind)
	var heavy := float(p["heavy"])
	var yaw := atan2(-forward.x, -forward.z)
	var origin := enemy.global_position if enemy != null else center
	if lunge:
		# End of the charge: skid dust and a closing bite or claw.
		O.dust(parent, center, 8 if kind == "red_dragon" else 4, 1.8 if kind == "red_dragon" else 0.9, O._c(p["dust"]), 2.2 if kind == "red_dragon" else 1.6, 1.15 if kind == "red_dragon" else 0.8)
		O.swing(parent, center - forward * 0.4, yaw, 2.2 if kind == "red_dragon" else 1.3, str(p["swing"]), randf() < 0.5)
		if kind == "red_dragon":
			O.slam(parent, center, 2.4, Color("bfeaff") if p.has("ice") else Color("ffb066"), O._c(p["rock"]), O._c(p["dust"]), 0.95)
		elif kind == "slime":
			O.shards(parent, center + Vector3(0, 0.2, 0), Vector3.UP, O._c(p["rock"]), 8, 2.4, 0.8)
		return
	match shape:
		"cone":
			O.swing(parent, origin, yaw, reach * 0.95, str(p["swing"]), randf() < 0.5)
			if heavy >= 0.7:
				# Heavy sweeps drag the ground along the arc.
				for i in 3:
					var a := deg_to_rad(angle) * (float(i) / 2.0 - 0.5)
					O.dust(parent, origin + forward.rotated(Vector3.UP, a) * reach * 0.8, 2, 0.5, O._c(p["dust"]), 1.2, 0.9)
		"circle":
			var visual_node: Variant = enemy.get("_sprite_visual") if is_instance_valid(enemy) else null
			var roaring := visual_node is Node and is_instance_valid(visual_node) and str((visual_node as Node).get("attack_anim")) == "roar"
			if kind in ["goblin", "troll", "waystone_sentinel"] and not roaring:
				# The club / fist comes down before the ground answers.
				O.swing(parent, origin, yaw, maxf(1.4, center.distance_to(origin) + 0.4), str(p["swing"]), false)
			var ring := O._c(p.get("charge", "e8d8b8")).lerp(Color(1, 0.95, 0.85), 0.4)
			O.slam(parent, center, maxf(radius, 1.2), ring, O._c(p["rock"]), O._c(p["dust"]), heavy)
			if kind == "red_dragon":
				var visual: Variant = enemy.get("_sprite_visual") if is_instance_valid(enemy) else null
				var anim_name := str((visual as Node).get("attack_anim")) if visual is Node and is_instance_valid(visual) else ""
				if anim_name == "dive":
					if p.has("ice"):
						_ice_dive_impact(parent, center, maxf(radius, 2.5))
					else:
						_dragon_dive_impact(parent, center, maxf(radius, 2.5))
				elif anim_name == "roar":
					_dragon_roar(parent, enemy, center, radius, p.has("ice"))
		"line":
			# Ground rupture travelling along the line (the sentinel's charge).
			var steps := maxi(2, int(reach / 1.6))
			for i in steps:
				var at := origin + forward * (0.8 + reach * float(i) / steps)
				_delayed(enemy if enemy != null else parent, i * 0.045, func() -> void:
					O.shockwave(parent, at, 1.3 + heavy * 0.6, O._c(p.get("charge", "e8d8b8")), {"time": 0.32, "cracks": 0.6, "scorch": 0.35})
					O.shards(parent, at + Vector3(0, 0.1, 0), Vector3.UP, O._c(p["rock"]), 3, 2.6, 0.8)
					O.dust(parent, at, 2, 0.6, O._c(p["dust"]), 1.0, 0.8))


## Caster attacks ("fx" in the attack data), replacing the old row of pixel
## bursts with a real projectile, beam or eruption.
static func spell(parent: Node, enemy: Node3D, fx: String, origin: Vector3, forward: Vector3, length: float, offset: float, radius: float) -> bool:
	if not O.enabled or parent == null:
		return false
	var yaw := atan2(-forward.x, -forward.z)
	match fx:
		"fire_breath":
			_fire_breath(parent, enemy, origin, yaw, length)
		"soul_bolt":
			var start := origin + forward * 0.7 + Vector3(0, 1.1, 0)
			O.bolt(parent, start, forward, maxf(length - 0.7, 0.4), "soul", 24.0, 0.0, func(end: Vector3) -> void:
				PixelFx.emit(parent, end + Vector3(0, -0.4, 0), "spell_hit")
				O.embers(parent, end, Color("7cf2c0"), 12, 1.6, 0.8)
				O.shards(parent, end, -forward, Color("8a5cc7"), 4, 2.2, 0.8)
				O.shockwave(parent, end, 1.2, Color("7cf2c0"), {"time": 0.3, "scorch": 0.25}))
		"acid_spit":
			var start := origin + forward * 0.5 + Vector3(0, 0.45, 0)
			O.bolt(parent, start, forward, maxf(length - 0.5, 0.4), "acid", 16.0, 0.9, func(end: Vector3) -> void:
				O.shards(parent, end + Vector3(0, 0.1, 0), Vector3.UP, Color("8fd45a"), 9, 2.2, 0.8)
				O.dust(parent, end, 3, 0.7, Color("6fae36"), 0.7, 0.7)
				O.shockwave(parent, end, 1.0, Color("b8ec6a"), {"time": 0.28, "scorch": 0.5, "dark": Color(0.2, 0.32, 0.1, 0.5)}))
		"frost_spit":
			var start := origin + forward * 0.5 + Vector3(0, 0.45, 0)
			O.bolt(parent, start, forward, maxf(length - 0.5, 0.4), "bolt", 16.0, 0.9, func(end: Vector3) -> void:
				O.shards(parent, end + Vector3(0, 0.1, 0), Vector3.UP, Color("a4e6ff"), 9, 2.6, 0.8)
				O.dust(parent, end, 3, 0.7, Color("e4f4ff"), 0.7, 0.7)
				O.shockwave(parent, end, 1.0, Color("bfeaff"), {"time": 0.28, "scorch": 0.4, "dark": ICE_SCAR}))
		"snowball":
			var side := forward.cross(Vector3.UP)
			var end := WorldTerrain.snap(origin + forward * length) + Vector3.UP * 0.35
			_throw(parent, _snowball_mesh(0.52), origin + forward * 1.6 + side * 0.5 + Vector3.UP * 2.9, end, 30.0, 0.06, func() -> void:
				O.dust(parent, end, 14, 1.3, Color("f4faff"), 2.4, 1.3)
				O.shards(parent, end, Vector3.UP, Color("eaf6ff"), 14, 4.4, 1.2)
				O.shockwave(parent, end - Vector3.UP * 0.3, 1.8, Color("d8f0ff"), {"time": 0.32, "scorch": 0.4, "dark": ICE_SCAR}))
		"feathers":
			for i in 9:
				var way := forward.rotated(Vector3.UP, deg_to_rad(-24.0 + 6.0 * i))
				var end := origin + way * (length - 0.4 * (i % 2)) + Vector3.UP * 0.35
				_throw(parent, _shard_mesh("feather"), origin + way * 0.8 + Vector3.UP * 1.5, end, 24.0, 0.0, func() -> void:
					O.shards(parent, end, Vector3.UP, Color("eaf6ff"), 3, 2.0, 0.7)
					if i % 3 == 1:
						O.dust(parent, end, 2, 0.5, Color("f0f8ff"), 0.8, 0.7))
			O.dust(parent, origin + forward * 1.2, 6, 1.2, Color("f0f8ff"), 2.6, 0.9)
		"ice_shards":
			var side := forward.cross(Vector3.UP)
			for i in 5:
				var lane := (i - 2) * 0.24
				var end := origin + forward * (length - absf(lane) * 1.4) + side * lane + Vector3.UP * 0.4
				var start := origin + forward * 0.9 + side * lane * 2.6 + Vector3.UP * (1.9 + 0.35 * (i % 2))
				_delayed(parent, absf(lane) * 0.12, func() -> void:
					_throw(parent, _shard_mesh(), start, end, 30.0, 0.0, func() -> void:
						O.shards(parent, end, Vector3.UP, Color("7cc8ff"), 5, 3.0, 0.9)
						if i == 2:
							O.dust(parent, end, 4, 0.8, Color("e4f4ff"), 1.0, 0.8)
							O.shockwave(parent, end - Vector3.UP * 0.3, 1.2, Color("9fe4ff"), {"time": 0.28, "scorch": 0.4, "dark": ICE_SCAR})))
		"eye_beam":
			var start := origin + forward * 0.4 + Vector3(0, 1.3, 0)
			var end := origin + forward * length + Vector3(0, 0.25, 0)
			O.beam(parent, start, end - start, start.distance_to(end), Color("fff2cc"), Color("ff3a1c"), 0.32)
			O.sparks(parent, end, -forward, Color("ff8a3c"), 8, 3.5)
			O.shockwave(parent, end, 0.9, Color("ff7a3c"), {"time": 0.25, "scorch": 0.55, "dark": Color(0.25, 0.08, 0.04, 0.6)})
		"arc_slash":
			O.swing(parent, origin, yaw, 2.9, "arc", randf() < 0.5)
			var c := origin + forward * 1.4 + Vector3(0, 0.9, 0)
			for i in 2:
				O.lightning(parent, c, c + forward.rotated(Vector3.UP, randf_range(-0.9, 0.9)) * 1.6 + Vector3(0, -0.6, 0), Color("5cecff"))
			O.sparks(parent, c, forward, Color("8ff4ff"), 10, 4.5)
		"flame_sting":
			O.swing(parent, origin, yaw, 2.7, "flame", randf() < 0.5)
			O.embers(parent, origin + forward * 1.3 + Vector3(0, 0.6, 0), Color("ff9a3c"), 14, 1.8, 0.9)
			O.shockwave(parent, origin + forward * 1.2, 1.6, Color("ff7a2c"), {"time": 0.3, "scorch": 0.5, "dark": Color(0.22, 0.08, 0.03, 0.55)})
		"grave_burst":
			var at := origin + forward * offset
			O.shockwave(parent, at, radius, Color("7cf2c0"), {"time": 0.45, "cracks": 0.9, "scorch": 0.55, "dark": Color(0.12, 0.08, 0.16, 0.6)})
			O.shards(parent, at + Vector3(0, 0.1, 0), Vector3.UP, Color("e8e0c8"), 8, 3.4, 0.9)
			O.embers(parent, at, Color("7cf2c0"), 16, 2.4, 1.2)
			O.embers(parent, at, Color("8a5cc7"), 8, 1.6, 1.0)
		_:
			return MobPowers.spell(parent, enemy, fx, origin, forward, length)
	return true


## Sopro do dragão: jato denso e contínuo que sai de dentro da boca (acompanhando os ossos
## head/jaw), em bolas de fogo low poly (flame_bed.gd e vfx_pool.gd), que
## espalham chamas vivas no chão e brasas pela varredura (sincronizado com attack_breath = 1.6 s).
const BREATH_SWEEP := [[0.0, -0.30], [0.096, -0.34], [0.224, -0.58], [0.72, 0.58], [1.152, -0.15]]


static func _sweep_angle_at(t: float) -> float:
	if t <= float(BREATH_SWEEP[0][0]):
		return float(BREATH_SWEEP[0][1])
	for k in BREATH_SWEEP.size() - 1:
		var a: Array = BREATH_SWEEP[k]
		var b: Array = BREATH_SWEEP[k + 1]
		if t >= float(a[0]) and t <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001))
	return float(BREATH_SWEEP[-1][1])


static func _fire_breath(parent: Node, enemy: Node3D, origin: Vector3, yaw: float, length: float) -> void:
	if parent == null or not parent.is_inside_tree() or enemy == null:
		return
	var stream := DragonBreathFx.new()
	parent.add_child(stream)
	stream.setup(parent, enemy, origin, yaw, length)


static var _props := {}


static func _snow_mat(color: Color) -> StandardMaterial3D:
	var mat := ShaderKeep.standard(&"creature_fx._snow_mat")
	mat.albedo_color = color
	mat.roughness = 0.9
	mat.emission_enabled = true
	mat.emission = color.darkened(0.45)
	mat.emission_energy_multiplier = 0.35
	return AnimeInk.mark(mat, AnimeInk.MOB)


## Contorno grosso, o mesmo dos monstros.
static func _ink(prop: MeshInstance3D) -> void:
	prop.material_overlay = AnimeInk.line(AnimeInk.MOB, 4.0)


## Raiz, meio, ponta e brilho das estacas; a quinta cor é a dos cacos e a sexta, a da poeira.
const SPIKE_TONES := {
	"ice": ["1f5fc4", "7fd4ff", "f2fcff", "2a78d0", "9fdcff", "eaf5ff"],
	"rock": ["54443a", "8f7c68", "c9b79c", "000000", "a08a72", "b8a07e"],
	"crystal": ["4a2f9c", "a884f2", "f4ecff", "7a4ad8", "c9b0ff", "cdbfe8"],
	"bone": ["3f4a3c", "bfc4a2", "f2eed8", "2f9c74", "e8e0c8", "8ab8a0"],
}
## Tufo de estacas de gelo: cristais facetados, fundos na raiz e brancos na ponta (raio 1 m).
static func _spike_mesh(stuff := "ice") -> Mesh:
	var key := "spikes_" + stuff
	if _props.has(key):
		return _props[key]
	var tone: Array = SPIKE_TONES[stuff]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var a := TAU * k / 7.0
		var out := Vector3(cos(a), 0.0, sin(a)) if k < 7 else Vector3.ZERO
		var root := out * 0.52 + Vector3.DOWN * 0.15
		var tip := out * (1.02 if k % 2 == 0 else 0.86) + Vector3.UP * (1.9 if k == 7 else (1.15 if k % 2 == 0 else 0.8))
		var axis := (tip - root).normalized()
		var u := axis.cross(Vector3(0.3, 0.1, 1.0)).normalized()
		var v := axis.cross(u)
		var wide := 0.30 if k == 7 else 0.21
		for s in 5:
			var p := (u * cos(TAU * s / 5.0) + v * sin(TAU * s / 5.0)) * wide
			var q := (u * cos(TAU * (s + 1) / 5.0) + v * sin(TAU * (s + 1) / 5.0)) * wide
			var mid := root.lerp(tip, 0.62)
			for tri: Array in [[root + p * 0.8, mid + p, root + q * 0.8], [root + q * 0.8, mid + p, mid + q], [mid + p, tip, mid + q]]:
				var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				if n.dot(p + q) < 0.0:
					n = -n
					var swap: Vector3 = tri[1]
					tri[1] = tri[2]
					tri[2] = swap
				for at: Vector3 in tri:
					st.set_normal(n)
					st.set_color(Color(tone[0]).lerp(Color(tone[1]), clampf(at.y * 0.9, 0.0, 1.0)).lerp(Color(tone[2]), clampf(at.y - 0.75, 0.0, 1.0)))
					st.add_vertex(at)
	var mat := ShaderKeep.standard(&"creature_fx._spike_mesh")
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.35
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if stuff != "rock":
		mat.emission_enabled = true
		mat.emission = Color(tone[3])
		mat.emission_energy_multiplier = 0.3
	st.set_material(AnimeInk.mark(mat, AnimeInk.MOB))
	_props[key] = st.commit()
	return _props[key]


## Estacas rompem o chão, seguram um instante e racham.
static func _ice_spikes(parent: Node, at: Vector3, zone: float, stuff := "ice") -> void:
	var tone: Array = SPIKE_TONES[stuff]
	var prop := MeshInstance3D.new()
	prop.mesh = _spike_mesh(stuff)
	_ink(prop)
	parent.add_child(prop)
	prop.global_position = at
	prop.rotation.y = randf() * TAU
	var full := Vector3(zone, zone * randf_range(0.9, 1.15), zone) * 0.92
	prop.scale = Vector3(full.x * 0.6, 0.05, full.z * 0.6)
	O.dust(parent, at, 5, zone * 0.8, Color(tone[5]), 1.8, 0.9)
	O.shards(parent, at + Vector3.UP * 0.3, Vector3.UP, Color(tone[4]), 6, 4.0, 0.9)
	var tween := prop.create_tween()
	tween.tween_property(prop, "scale", full, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(randf_range(0.55, 0.75))
	tween.tween_callback(func() -> void: O.shards(parent, at + Vector3.UP * 0.6, Vector3.UP, Color(tone[4]).lightened(0.3), 7, 2.6, 0.9))
	tween.tween_property(prop, "scale", Vector3(full.x * 0.8, 0.03, full.z * 0.8), 0.16).set_ease(Tween.EASE_IN)
	tween.tween_callback(prop.queue_free)


## Cor do brilho e jeito do aviso no chão de cada efeito (sem entrada: gelo).
const ECHO_GLOW := {"rock": "ffb760", "crystal": "b48cff", "bone": "7cf2c0", "venom": "b8ec6a", "flame": "ff8a2c", "meteor": "ff6a1c", "arc": "5cecff",
	"bomb": "ffa040", "egg": "b8ec6a", "stone": "e0cda8", "rift": "8a5cff", "eye_sweep": "ff5a2c",
	"sunball": "ffb63c", "sunspear": "ffd45a", "wraps": "ffc86a", "geyser": "f2b468",
	"glass": "58f0d8", "plumes": "ecd6a4", "dustdevil": "ffcf8a"}
const ECHO_CUE := {"venom": "venom", "bone": "grave", "egg": "venom", "rift": "grave", "wraps": "grave", "glass": "grave"}


## Segunda etapa dos golpes: cada zona avisa no chão e estoura na sua hora.
static func echo(parent: Node, enemy: Node3D, kind: String, fx: String, heart: Vector3, points: PackedVector3Array, delays: PackedFloat32Array, zone: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := look(enemy, kind)
	if fx == "sunball" and O.enabled:
		MobPowers.roll_sun(parent, enemy, points, delays, zone)
	for i in points.size():
		var at := points[i]
		var wait := delays[i]
		if not O.enabled:
			Telegraph.spawn(parent, "circle", at, 0.0, {"radius": zone, "offset": 0.0}, wait)
			continue
		SlamCue.spawn(parent, at, zone, wait, {"rock": O._c(p["rock"]), "dust": O._c(p["dust"]), "glow": Color(ECHO_GLOW.get(fx, "6fd8ff")), "style": ECHO_CUE.get(fx, "quake")})
		match fx:
			"rock", "crystal", "bone":
				_delayed(parent, wait, func() -> void: _ice_spikes(parent, at, zone, fx))
			"venom":
				_delayed(parent, wait, func() -> void:
					O.shards(parent, at + Vector3.UP * 0.1, Vector3.UP, Color("8fd45a"), 9, 3.2, 0.9)
					O.dust(parent, at, 4, zone * 0.7, Color("6fae36"), 1.2, 0.9)
					O.shockwave(parent, at, zone, Color("b8ec6a"), {"time": 0.32, "scorch": 0.5, "dark": Color(0.2, 0.32, 0.1, 0.5)}))
			"flame":
				_delayed(parent, wait, func() -> void:
					O.fire(parent, at + Vector3.UP * 0.15, Vector3.UP, 7, 3.2, 0.45)
					O.embers(parent, at, Color("ff9a3c"), 8, 2.0, 0.7)
					O.shockwave(parent, at, zone, Color("ff7a2c"), {"time": 0.3, "scorch": 0.5, "dark": Color(0.22, 0.08, 0.03, 0.55)}))
			"arc":
				_delayed(parent, wait, func() -> void:
					O.lightning(parent, at + Vector3(0.4, 3.0, 0.2), at, Color("5cecff"))
					O.sparks(parent, at + Vector3.UP * 0.2, Vector3.UP, Color("8ff4ff"), 9, 4.5)
					O.shockwave(parent, at, zone, Color("5cecff"), {"time": 0.26, "scorch": 0.4}))
			"spikes":
				_delayed(parent, wait, func() -> void: _ice_spikes(parent, at, zone))
			"snow":   # a bola se parte e os pedaços saltam em volta
				_delayed(parent, maxf(wait - 0.34, 0.0), func() -> void:
					_throw(parent, _snowball_mesh(0.52), heart + Vector3.UP * 0.5, at + Vector3.UP * 0.2, heart.distance_to(at) / 0.34, 0.45, func() -> void: _snow_burst(parent, at, zone)))
			"boulder":
				_delayed(parent, maxf(wait - 0.42, 0.0), func() -> void:
					_throw(parent, _boulder_mesh(), at + Vector3(2.0, 12.0, -1.2), at + Vector3.UP * 0.4, 29.0, 0.0, func() -> void:
						_snow_burst(parent, at, zone)
						O.shards(parent, at, Vector3.UP, Color("7cc8ff"), 8, 5.0, 1.3)
						parent.get_tree().call_group("game_camera", "shake", 0.12)))
			"meteor":
				_delayed(parent, maxf(wait - 0.45, 0.0), func() -> void:
					_throw(parent, _fireball_mesh(), at + Vector3(2.4, 13.0, -1.4), at + Vector3.UP * 0.3, 29.0, 0.0, func() -> void:
						O.fire(parent, at + Vector3.UP * 0.15, Vector3.UP, 7, 3.4, 0.5)
						FlameBed.area(parent, at, zone * 0.8, 0.9, 1.0)
						O.embers(parent, at, Color("ff9a3c"), 9, 2.2, 0.8)
						O.shockwave(parent, at, zone, Color("ff7a2c"), {"time": 0.3, "scorch": 0.6, "dark": Color(0.22, 0.08, 0.03, 0.6)})
						parent.get_tree().call_group("game_camera", "shake", 0.1), "fire_orb"))
			"icicle":
				_delayed(parent, maxf(wait - 0.26, 0.0), func() -> void:
					_throw(parent, _shard_mesh(), at + Vector3(0.6, 7.0, 0.3), at + Vector3.UP * 0.2, 27.0, 0.0, func() -> void:
						O.shards(parent, at, Vector3.UP, Color("8fd0ff"), 9, 3.6, 1.0)
						O.shockwave(parent, at, zone, Color("bfeaff"), {"time": 0.26, "scorch": 0.4, "dark": ICE_SCAR})))
			_:
				MobPowers.echo(parent, enemy, fx, at, wait, zone)


## Poças de fogo que o sopro deixa: a labareda cobre a zona que queima, sem sobrar nem faltar.
static func burning_ground(parent: Node, points: PackedVector3Array, zone: float, seconds: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	for at in points:
		FlameBed.area(parent, at, zone, seconds, 0.85)
		if O.enabled:
			O.shockwave(parent, at, zone, Color("ff7a2c"), {"time": 0.35, "scorch": 0.8, "dark": Color(0.2, 0.07, 0.02, 0.65)})


## O rugido da fúria: onda que sai do peito, poeira em volta e brasas (ou neve) subindo.
static func _dragon_roar(parent: Node, enemy: Node3D, center: Vector3, radius: float, ice: bool) -> void:
	var ground := WorldTerrain.snap(center)
	var hot := Color("9fe4ff") if ice else Color("ff7a22")
	for i in 3:
		_delayed(parent, 0.16 * i, func() -> void:
			O.shockwave(parent, ground, radius * (1.0 + 0.35 * i), hot, {"time": 0.5, "scorch": 0.0, "thickness": 0.18}))
	O.dust(parent, ground, 18, radius * 0.7, Color("eaf5ff") if ice else Color("a8876a"), 3.2, 1.5)
	O.embers(parent, ground + Vector3(0, 0.6, 0), Color("c8f2ff") if ice else Color("ff8a24"), 26, 3.0, radius * 0.6, 1.4)
	if not ice:
		FlameBed.ring(parent, ground, radius, 0.8, 1.3, 1.0)
	parent.get_tree().call_group("game_camera", "shake", 0.4)
	var sm := parent.get_node_or_null("/root/SoundManager")
	if sm != null and is_instance_valid(enemy):
		sm.call("creature", enemy.get("kind"), "idle", center, 6.0)


static func _fireball_mesh() -> Mesh:
	if not _props.has("fireball"):
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 0.95
		ball.radial_segments = 7
		ball.rings = 4
		var hot := StandardMaterial3D.new()
		hot.albedo_color = Color("ff8a2c")
		hot.emission_enabled = true
		hot.emission = Color("ff5a14")
		hot.emission_energy_multiplier = 1.6
		ball.material = hot
		_props["fireball"] = ball
	return _props["fireball"]


static func _snow_burst(parent: Node, at: Vector3, zone: float) -> void:
	O.dust(parent, at, 9, zone * 0.8, Color("f4faff"), 2.4, 1.2)
	O.shards(parent, at + Vector3.UP * 0.2, Vector3.UP, Color("eaf6ff"), 8, 3.6, 1.1)
	O.shockwave(parent, at, zone, Color("d8f0ff"), {"time": 0.3, "scorch": 0.4, "dark": ICE_SCAR})


## Bloco da avalanche: gelo facetado, maior que a bola de neve.
static func _boulder_mesh() -> Mesh:
	if not _props.has("boulder"):
		var rock := SphereMesh.new()
		rock.radius = 0.85
		rock.height = 1.5
		rock.radial_segments = 7
		rock.rings = 3
		rock.material = _snow_mat(Color("a9d6f6"))
		_props["boulder"] = rock
	return _props["boulder"]


static func _snowball_mesh(radius: float) -> Mesh:
	if not _props.has("ball"):
		var ball := SphereMesh.new()
		ball.radius = radius
		ball.height = radius * 1.9
		ball.radial_segments = 11
		ball.rings = 6
		ball.material = _snow_mat(Color("e6f1fb"))
		_props["ball"] = ball
	return _props["ball"]


static func _shard_mesh(kind := "shard") -> Mesh:
	if not _props.has(kind):
		var shard := SphereMesh.new()   # dois anéis: cristal de quatro lados, comprido em Z
		shard.radius = 0.13
		shard.height = 0.26
		shard.radial_segments = 5
		shard.rings = 1
		shard.material = _snow_mat(Color("3f9cf4") if kind == "shard" else Color("eef6ff"))
		_props[kind] = shard
	return _props[kind]


## Bola de neve na mão do Yeti, desde que ele a pega no chão até o arremesso.
static func _hold_snowball(enemy: Node3D, duration: float) -> void:
	var visual: Variant = enemy.get("_sprite_visual")
	if not (visual is Node and is_instance_valid(visual)):
		return
	var skeleton := (visual as Node).get("_skeleton") as Skeleton3D
	if skeleton == null or skeleton.find_bone("foreR") < 0:
		return
	_delayed_windup(enemy, duration * 0.34, func() -> void:
		if not is_instance_valid(skeleton):
			return
		O.dust(enemy.get_parent().get_parent(), enemy.global_position - enemy.global_basis.z * 1.2, 6, 0.8, Color("f4faff"), 1.4, 0.9)
		var grip := BoneAttachment3D.new()
		grip.bone_name = "foreR"
		skeleton.add_child(grip)
		var ball := MeshInstance3D.new()
		ball.mesh = _snowball_mesh(0.52)
		_ink(ball)
		ball.position = Vector3(0.0, 1.72, 0.0)
		grip.add_child(ball)
		ball.scale = Vector3.ONE * 0.2
		ball.create_tween().tween_property(ball, "scale", Vector3.ONE, duration * 0.2)
		var watch := grip.create_tween().set_loops()   # some na hora de soltar ou se o golpe for interrompido
		watch.tween_interval(0.03)
		watch.tween_callback(func() -> void:
			if not is_instance_valid(enemy) or str(enemy.get("state")) != "windup":
				grip.queue_free()))


## Objeto arremessado: voa em arco, girando, e chama `arrive` ao cair.
static func _throw(parent: Node, mesh: Mesh, start: Vector3, end: Vector3, speed: float, arc: float, arrive: Callable, tail := "ice_swoop") -> void:
	var prop := MeshInstance3D.new()
	prop.mesh = mesh
	_ink(prop)
	parent.add_child(prop)
	prop.global_position = start
	var way := end - start
	if way.length_squared() > 0.01:
		prop.look_at(end, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.FORWARD)
	if mesh == _props.get("shard"):
		prop.scale = Vector3(1.0, 1.0, 3.6)
	elif mesh == _props.get("feather"):
		prop.scale = Vector3(1.0, 0.25, 3.2)
	O.trail(parent, prop, tail)
	var gap := way.length()
	var turn := prop.basis
	var fly := func(t: float) -> void:
		prop.global_position = start.lerp(end, t) + Vector3.UP * gap * arc * 4.0 * t * (1.0 - t)
		if arc > 0.0:
			prop.basis = turn * Basis(Vector3.RIGHT, -t * 9.0)
	var tween := prop.create_tween()
	tween.tween_method(fly, 0.0, 1.0, maxf(gap / speed, 0.06))
	tween.tween_callback(func() -> void:
		arrive.call()
		prop.queue_free())


## Marca de geada que fica no chão onde o gelo bate.
const ICE_SCAR := Color(0.42, 0.68, 0.86, 0.5)


## Mergulho do dragão de gelo: coroa de lascas e nuvem de neve, sem fogo.
static func _ice_dive_impact(parent: Node, center: Vector3, radius: float) -> void:
	var ground := WorldTerrain.snap(center)
	O.shockwave(parent, ground, radius * 0.95, Color("9fe4ff"), {"time": 0.48, "cracks": 0.95, "scorch": 0.6, "dark": ICE_SCAR})
	O.shards(parent, ground + Vector3(0, 0.2, 0), Vector3.UP, Color("bfeaff"), 26, 7.0, 1.5)
	O.dust(parent, ground, 22, radius * 0.8, Color("eaf5ff"), 3.0, 1.5)
	O.embers(parent, ground + Vector3(0, 0.2, 0), Color("c8f2ff"), 24, 2.6, radius * 0.65, 1.3)


static func _dragon_dive_impact(parent: Node, center: Vector3, radius: float) -> void:
	var ground := WorldTerrain.snap(center)
	GameVfx.play(parent, "fire_burst", ground, clampf(radius / 3.2, 1.0, 1.4), {"ground": true})
	FlameBed.ring(parent, ground, radius * 0.95, 0.6, 1.5, 0.6)
	FlameBed.area(parent, ground, radius * 0.75, 1.3, 0.8)
	O.shockwave(parent, ground, radius * 0.95, Color("ff7a22"), {"time": 0.48, "cracks": 0.95, "scorch": 0.75, "dark": Color(0.18, 0.06, 0.02, 0.7)})
	O.sparks(parent, ground + Vector3(0, 0.35, 0), Vector3.UP, Color("ffb84a"), 26, 8.2, 0.42)
	O.embers(parent, ground + Vector3(0, 0.2, 0), Color("ff8a24"), 24, 2.6, radius * 0.65, 1.3)
	var light := OmniLight3D.new()
	light.light_color = Color("ff7a24")
	light.light_energy = 5.5
	light.omni_range = radius + 5.0
	parent.add_child(light)
	light.global_position = ground + Vector3(0, 1.3, 0)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.55)
	tw.tween_callback(light.queue_free)


class DragonBreathFx:
	extends Node3D

	var _host: Node
	var _enemy_ref: WeakRef
	var _origin := Vector3.ZERO
	var _yaw := 0.0
	var _length := 8.5
	var _size := 1.2
	var _age := 0.0
	var _emit_acc := 0.0
	var _ground_clock := 0.03
	var _scorch_clock := 0.06
	var _light: OmniLight3D
	var _jets: Array[MultiMeshInstance3D] = []
	var _ice := false

	func setup(host: Node, enemy: Node3D, origin: Vector3, yaw: float, length: float) -> void:
		_host = host
		_enemy_ref = weakref(enemy)
		_ice = load("res://scripts/combat/creature_fx.gd").look(enemy, "red_dragon").has("ice")
		_origin = origin
		_yaw = yaw
		_length = maxf(length, 3.5)
		_size = float((enemy.get("data") as Dictionary).get("scale", 1.2))
		_light = OmniLight3D.new()
		_light.light_color = Color("6fd0ff") if _ice else Color("ff7e24")
		_light.light_energy = 5.8
		_light.omni_range = 13.0
		_host.add_child(_light)
		_light.global_position = origin + Vector3(-sin(yaw), 0, -cos(yaw)) * 3.8 + Vector3(0, 1.8, 0)

	func _exit_tree() -> void:
		if is_instance_valid(_light):
			var l := _light
			_light = null
			if l.is_inside_tree():
				var tw := l.create_tween()
				tw.tween_property(l, "light_energy", 0.0, 0.25)
				tw.tween_callback(l.queue_free)
			else:
				l.queue_free()

	func _sweep_at(t: float) -> float:
		if t <= float(BREATH_SWEEP[0][0]):
			return float(BREATH_SWEEP[0][1])
		for k in BREATH_SWEEP.size() - 1:
			var a: Array = BREATH_SWEEP[k]
			var b: Array = BREATH_SWEEP[k + 1]
			if t >= float(a[0]) and t <= float(b[0]):
				return lerpf(float(a[1]), float(b[1]), (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001))
		return float(BREATH_SWEEP[-1][1])

	func _mouth_of(enemy: Node3D, fallback_dir: Vector3) -> Dictionary:
		if is_instance_valid(enemy):
			var visual: Variant = enemy.get("_sprite_visual")
			if visual is Node and is_instance_valid(visual) and (visual as Node).has_method("mouth_pose"):
				var mp: Dictionary = (visual as Node).call("mouth_pose")
				if not mp.is_empty():
					return mp
		return {
			"pos": _origin + fallback_dir * (2.3 * _size) + Vector3(0.0, 1.55 * _size, 0.0),
			"dir": fallback_dir,
		}

	func _process(delta: float) -> void:
		_age += delta
		if _host == null or not _host.is_inside_tree() or _age >= 1.24:
			queue_free()
			return
		var enemy := _enemy_ref.get_ref() as Node3D
		var sweep: float = _sweep_at(_age)
		var base_fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var sweep_fwd := Vector3(-sin(_yaw + sweep), 0.0, -cos(_yaw + sweep))
		var mp: Dictionary = _mouth_of(enemy, sweep_fwd)
		var mouth: Vector3 = mp["pos"]
		var bone_dir: Vector3 = mp["dir"]
		# Combina a direção real do osso da cabeça com BREATH_SWEEP, limitada ao cone real de dano.
		var flat_dir := Vector3(bone_dir.x, 0.0, bone_dir.z)
		if flat_dir.length_squared() > 0.01:
			flat_dir = flat_dir.normalized().slerp(sweep_fwd, 0.35).normalized()
			var rel_ang := base_fwd.signed_angle_to(flat_dir, Vector3.UP)
			if absf(rel_ang) > 0.65:
				flat_dir = base_fwd.rotated(Vector3.UP, clampf(rel_ang, -0.65, 0.65))
		else:
			flat_dir = sweep_fwd

		var hit_dist := clampf(_length - 0.55, 3.2, _length)
		var target_xz := _origin + flat_dir * hit_dist
		var ground_hit := Vector3(target_xz.x, WorldTerrain.height_at(target_xz.x, target_xz.z) + 0.16, target_xz.z)
		var to_ground := ground_hit - mouth
		var jet_len := maxf(to_ground.length(), 1.0)
		var jet_dir := to_ground / jet_len

		var active := _age >= 0.03 and _age <= 1.18
		var env := smoothstep(0.0, 0.09, _age) * (1.0 - smoothstep(1.04, 1.22, _age))
		if is_instance_valid(_light):
			_light.global_position = mouth.lerp(ground_hit, 0.45) + Vector3(0, 0.6, 0)
			_light.light_energy = (5.4 + 0.8 * sin(_age * 38.0)) * env

		# 1. Jato de bolas de fogo que sai de dentro da boca e varre junto com a cabeça.
		if _jets.is_empty() and active:
			_jets.append(FlameBed.jet(_host, mouth, jet_dir, jet_len * 1.02, 0.30, 1.1, 90, 1.15 * _size))
			_jets.append(FlameBed.jet(_host, mouth, jet_dir, jet_len * 0.8, 0.14, 1.1, 50, 0.8 * _size))
			if _ice:
				for jet in _jets:
					(jet.material_override as ShaderMaterial).set_shader_parameter("frost", true)
		for jet in _jets:
			if is_instance_valid(jet):
				jet.call("aim", mouth, jet_dir)

		if not active:
			return

		# 2. Fluxo volumétrico contínuo 3D saindo de dentro da boca até varrer o chão + brasas quicando.
		var pool := O._pool(_host)
		if pool != null:
			_emit_acc += delta * 150.0 * env
			while _emit_acc >= 1.0:
				_emit_acc -= 1.0
				var spread_dir := (jet_dir + Vector3(
					randf_range(-0.10, 0.10),
					randf_range(-0.06, 0.05),
					randf_range(-0.10, 0.10)
				)).normalized()
				var roll_kind := randf()
				if _ice:
					# Neve soprada, cristais acesos e lascas que quicam.
					if roll_kind < 0.4:
						pool.emit(VfxPool.DUST, mouth + spread_dir * randf_range(0.0, 0.35), spread_dir * jet_len * randf_range(2.3, 3.3),
								randf_range(0.34, 0.6), randf_range(0.3, 0.6) * _size, Color(0.55, 0.84, 1.0, 0.7), 0.5, 1.85, 1.8)
					elif roll_kind < 0.75:
						pool.emit(VfxPool.EMBER, mouth, spread_dir * jet_len * randf_range(2.6, 3.9), randf_range(0.26, 0.46),
								randf_range(0.14, 0.28) * _size, Color("eafcff").lerp(Color("4ab8f0"), randf()).srgb_to_linear(), 0.0, 1.5, 1.4)
					else:
						pool.emit(VfxPool.SHARD, mouth, spread_dir * jet_len * randf_range(2.6, 3.8), randf_range(0.3, 0.5),
								randf_range(0.07, 0.16), Color("bfeaff"), -8.0, 1.2, 1.0, 0.35)
				elif roll_kind < 0.3:
					# Bolas de fogo soltas, que ficam para trás quando a cabeça vira.
					pool.emit(VfxPool.FIRE, mouth + spread_dir * randf_range(0.0, 0.35),
							spread_dir * jet_len * randf_range(2.3, 3.3), randf_range(0.34, 0.6), randf_range(0.4, 0.75) * _size,
							Color.WHITE, 0.9, 1.85, 1.8)
				elif roll_kind < 0.78:
					# Miolo incandescente contínuo e brasas vivas.
					var speed_e := jet_len * randf_range(2.6, 3.9)
					var core := Color("fff6b0").lerp(Color("ff4e08"), randf()).srgb_to_linear()
					pool.emit(VfxPool.EMBER, mouth + spread_dir * randf_range(0.0, 0.3),
							spread_dir * speed_e, randf_range(0.26, 0.46), randf_range(0.22, 0.42) * _size,
							core, 0.6, 1.5, 1.4)
				else:
					# Fagulhas rápidas que batem e quicam no chão queimado.
					var speed_s := jet_len * randf_range(3.0, 4.5)
					var spk := Color("fff6c4").lerp(Color("ff7a1c"), randf()).srgb_to_linear()
					pool.emit(VfxPool.SPARK, mouth, spread_dir * speed_s,
							randf_range(0.24, 0.42), randf_range(0.07, 0.13), spk, -8.0, 1.4, 1.0, 0.34, 0.06)

		# 3. Chamas vivas no chão, terra queimada e brasas subindo.
		_ground_clock -= delta
		if _ground_clock <= 0.0:
			_ground_clock = 0.11
			var d_along := randf_range(2.4, hit_dist)
			var spot_xz := _origin + flat_dir.rotated(Vector3.UP, randf_range(-0.11, 0.11)) * d_along
			var spot := Vector3(spot_xz.x, WorldTerrain.height_at(spot_xz.x, spot_xz.z), spot_xz.z)
			if _ice:
				O.shards(_host, spot + Vector3(0, 0.1, 0), Vector3.UP, Color("bfeaff"), 5, 3.0, 1.1)
				O.dust(_host, spot, 3, 0.9, Color("eaf5ff"), 1.0, 1.1)
			else:
				FlameBed.area(_host, spot, randf_range(0.7, 1.1), randf_range(1.35, 2.2), randf_range(0.9, 1.4))
			O.embers(_host, spot + Vector3(0, 0.12, 0), Color("c8f2ff") if _ice else Color("ff9428"), 8, 2.2, 0.85, 1.25)

		_scorch_clock -= delta
		if _scorch_clock <= 0.0:
			_scorch_clock = 0.15
			var d_scorch := randf_range(3.0, hit_dist)
			var at_xz := _origin + flat_dir * d_scorch
			var at := Vector3(at_xz.x, WorldTerrain.height_at(at_xz.x, at_xz.z), at_xz.z)
			O.shockwave(_host, at, 1.75, Color("8fd8f8") if _ice else Color("a8320a"),
					{"time": 0.60, "scorch": 0.80, "dark": ICE_SCAR if _ice else Color(0.18, 0.06, 0.02, 0.70)})


## Diegetic warning in place of the painted marker (attack data "cue").
## Returns the spawned cue node so callers can cancel it on interrupt, or null.
static func spawn_cue(parent: Node, enemy: Node3D, kind: String, style: String, shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float) -> Node3D:
	if not O.enabled or parent == null:
		return null
	var p := look(enemy, kind)
	var colors := {"rock": O._c(p["rock"]), "dust": O._c(p["dust"]), "glow": O._c(p.get("charge", "b678ff"))}
	match style:
		"slam", "quake", "venom", "grave":
			# Circles: the shadow closing in, the ground answering (stones,
			# poison bubbling, souls seeping), then a scar.
			if shape != "circle":
				return null
			var center := origin + _fwd(yaw) * float(params.get("offset", 0.0))
			colors["style"] = style
			return SlamCue.spawn(parent, center, float(params.get("radius", 2.0)), duration, colors)
		"sweep", "charge", "swoop", "aim", "beam", "rupture":
			# Cones and lines: the limb's shadow, furrows, a dive's shadow,
			# the line of fire, a burning sight line, cracks racing ahead.
			if (style == "sweep") != (shape == "cone"):
				return null
			match str(p.get("swing", "")):
				"arc":
					colors["spark"] = "spark"
				"flame":
					colors["spark"] = "ember"
			return PathCue.spawn(parent, style, shape, origin, yaw, params, duration, colors)
	return null


static func cue(parent: Node, enemy: Node3D, kind: String, style: String, shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float) -> bool:
	return spawn_cue(parent, enemy, kind, style, shape, origin, yaw, params, duration) != null


## What follows a cued blow: earth pushed out along the edge of the area
## (exactly where the hit stopped) and, for the whole opening, the creature
## visibly spent: breath puffs while it is stuck low.
static func cue_impact(parent: Node, enemy: Node3D, kind: String, style: String, center: Vector3, radius: float, recover: float) -> void:
	if not O.enabled or parent == null:
		return
	var p := look(enemy, kind)
	var pool := O._pool(parent)
	if pool != null and style in ["slam", "quake"]:
		var count := int(clampf(radius * 5.0, 10.0, 26.0))
		for i in count:
			var ang := TAU * (float(i) + randf() * 0.6) / count
			var out := Vector3(cos(ang), 0, sin(ang))
			var at := center + out * radius * randf_range(0.9, 1.02)
			at.y = WorldTerrain.height_at(at.x, at.z) + 0.15
			pool.emit(VfxPool.DUST, at, out * randf_range(1.2, 2.2) + Vector3(0, randf_range(0.3, 0.8), 0),
					randf_range(0.7, 1.1), randf_range(0.35, 0.55), Color(O._c(p["dust"]), 0.7), 0.0, 2.4, 1.8)
			if i % 2 == 0:
				pool.emit(VfxPool.SHARD, at, out * randf_range(1.0, 2.6) + Vector3(0, randf_range(2.0, 3.6), 0),
						randf_range(0.5, 0.8), randf_range(0.06, 0.12), O._c(p["rock"]), -16.0, 0.3, 1.0, 0.35)
	# Creatures that breathe show the opening as panting; stone, bone, slime
	# and machines show it through the pose alone.
	if enemy == null or not p.has("head"):
		return
	var head := float(p.get("head", 2.6))
	var puffs := int(recover * 0.6 / 0.22)
	for i in puffs:
		_delayed(enemy, 0.15 + i * 0.22, func() -> void:
			var pl := O._pool(enemy)
			if pl == null:
				return
			var fwd := -enemy.global_basis.z
			var at := enemy.global_position + Vector3(0, head, 0) + fwd * 0.35
			for k in 2:
				pl.emit(VfxPool.DUST, at, fwd * randf_range(0.4, 0.8) + Vector3(randf_range(-0.2, 0.2), randf_range(0.4, 0.7), 0),
						randf_range(0.45, 0.7), randf_range(0.16, 0.26), Color(0.92, 0.92, 0.9, 0.55), 0.0, 1.6, 1.8))


## The lunge itself: a ribbon low at the feet that follows the body.
static func lunge_start(parent: Node, enemy: Node3D, kind: String) -> void:
	if not O.enabled or parent == null or enemy == null:
		return
	var p := look(enemy, kind)
	var height := 1.2 if kind in ["zoifly", "frost_owl"] else 0.06
	O.trail(parent, enemy, str(p["trail"]), Vector3(0, height, 0))
	O.dust(parent, enemy.global_position, 3, 0.6, O._c(p["dust"]), 1.4, 0.7)
	if kind == "frost_walrus":   # desliza de barriga: abre a neve dos lados e deixa a pista gelada
		for i in 9:
			_delayed(enemy, i * 0.07, func() -> void:
				if str(enemy.get("state")) != "lunge":
					return
				var at := WorldTerrain.snap(enemy.global_position)
				var side := enemy.global_basis.x
				O.shockwave(parent, at, 1.25, Color("cfeeff"), {"time": 0.4, "scorch": 0.6, "dark": ICE_SCAR})
				for s: float in [-1.0, 1.0]:
					O.dust(parent, at + side * s * 0.9, 3, 0.4, Color("f4faff"), 2.6, 1.1)
					O.shards(parent, at + side * s * 0.8, side * s + Vector3.UP, Color("bfe8ff"), 2, 3.4, 0.8))


## Mergulho aéreo (voo do dragão): rastro ígneo e aerodinâmico que acompanha a descida.
static func dive_start(parent: Node, enemy: Node3D, kind: String) -> void:
	if not O.enabled or parent == null or enemy == null:
		return
	var ice := look(enemy, kind).has("ice")
	O.trail(parent, enemy, "spark_lunge" if ice else "ember_lunge", Vector3(0, 1.1, 0))
	O.trail(parent, enemy, "ice_swoop" if ice else "swoop", Vector3(0, 1.8, 0))
	O.embers(parent, enemy.global_position + Vector3(0, 1.2, 0), Color("9fe4ff") if ice else Color("ff9428"), 14, 1.5, 1.1, 1.25)


static func _delayed(owner: Node, seconds: float, fn: Callable) -> void:
	if owner == null or not owner.is_inside_tree():
		return
	if seconds <= 0.0:
		fn.call()
		return
	var ref: WeakRef = weakref(owner)
	owner.get_tree().create_timer(seconds).timeout.connect(func() -> void:
		var alive: Variant = ref.get_ref()
		if alive is Node and (alive as Node).is_inside_tree():
			fn.call())


static func _delayed_windup(enemy: Node, seconds: float, fn: Callable) -> void:
	var ref: WeakRef = weakref(enemy)
	_delayed(enemy, seconds, func() -> void:
		var alive: Variant = ref.get_ref()
		if alive is Node and str((alive as Node).get("state")) == "windup":
			fn.call())
