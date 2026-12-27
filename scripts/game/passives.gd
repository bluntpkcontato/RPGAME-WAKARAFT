extends Node
## Passiva de combate de cada classe, igual em todos os estilos e sem gastar ponto.
## Filho do GameDirector com o nome "Passives": só o servidor acende e gasta os pontos, que
## moram no herói (player_controller.passive_points) e todos veem. Símbolo na tela:
## scripts/ui/passive_badge.gd. Conta de equilíbrio: tests/passives_balance_smoke.gd.
## Números em rascunho, para ajustar jogando.

const INFO := {
	"guardian": {"name": "Troco / Payback", "points": 5,
		"info": "Cada golpe que você leva ou defende acende um ponto. Com 5, o golpe final do combo bate bem mais forte e cura 6% da sua vida. / Each blow you take or block lights a point. At 5, your combo finisher hits much harder and heals 6% of your health."},
	"arcanist": {"name": "Eco Arcano / Arcane Echo", "points": 3,
		"info": "Depois de 3 poderes, o próximo não gasta mana e causa 20% mais dano. / After 3 powers, the next one costs no mana and deals 20% more damage."},
	"ranger": {"name": "Passo do Caçador / Hunter's Step", "points": 1,
		"info": "Matar ou estourar marcas devolve uma esquiva e faz você correr 15% mais por 3 s. Uma vez a cada 4 s. / Killing or bursting marks returns a dodge and makes you run 15% faster for 3s. Once every 4s."},
	"druid": {"name": "Seiva Guardada / Stored Sap", "points": 10,
		"info": "Acertar golpes em forma de bicho guarda seiva. Ao voltar a humano, ela cura você e aliados a 6 m em até 30. / Landing blows in beast form stores sap. Returning to human, it heals you and allies within 6 m for up to 30."},
	"necromancer": {"name": "Essência Sombria / Shadow Essence", "points": 5,
		"info": "Maldições e golpes dos lacaios juntam Essência Sombria. Com 5 pontos, o próximo poder que não invoca lacaios é grátis e causa 25% mais dano. / Curses and minion hits gather Shadow Essence. At 5 points, your next non-summoning power is free and deals 25% more damage."},
}
const PAYBACK_DAMAGE := 16.0      # fixo, para valer o mesmo em golpe rápido ou lento
const PAYBACK_HEAL := 0.06
const PAYBACK_GAP := 0.4          # vários acertos no mesmo instante contam um só
const ECHO_DAMAGE := 1.2
const ESSENCE_DAMAGE := 1.25
const ESSENCE_GAP := 0.55
const STEP_REST := 4.0
const STEP_SECONDS := 3.0
const STEP_BUFF := "haste15"
const SAP_GAP := 0.4
const SAP_HEAL := 3.0             # por ponto
const SAP_RADIUS := 6.0
const FADE := 20.0                # sem acender nada por este tempo, os pontos se apagam

var director: Node
var _time := 0.0
var _last := {}      # id do herói -> hora do último ponto (ou do último Passo)


static func most(class_id: String) -> int:
	return int((INFO.get(class_id, {}) as Dictionary).get("points", 0))


## O próximo poder do Arcanista ou Necromante sai de graça? Vale em qualquer máquina (a tela também pergunta).
static func echoes(player: Node, power := {}) -> bool:
	if player == null:
		return false
	var cid := str(player.get("class_id"))
	if cid == "necromancer" and (power.has("minion") or power.get("id") == "forgotten_army"):
		return false
	return (cid == "arcanist" or cid == "necromancer") and int(player.get("passive_points")) >= most(cid)


func _physics_process(delta: float) -> void:
	_time += delta
	if director == null or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for player: Node in get_tree().get_nodes_in_group("players"):
		if int(player.get("passive_points")) > 0 and str(player.get("form")).is_empty() and _since(player) >= FADE:
			_put(player, 0)


func _since(player: Node) -> float:
	return _time - float(_last.get(player.get_instance_id(), -100.0))


func _put(player: Node, points: int, used := false) -> void:
	player.rpc("_rpc_passive", clampi(points, 0, most(str(player.get("class_id")))), used)


func _light(player: Node, gap := 0.0) -> void:
	if _since(player) < gap:
		return
	_last[player.get_instance_id()] = _time
	var had := int(player.get("passive_points"))
	if had < most(str(player.get("class_id"))):
		_put(player, had + 1)


# --- Guardião: Troco --------------------------------------------------------------------

## O herói levou, bloqueou ou aparou um golpe (vem de player_controller._rpc_feedback).
func felt(player: Node3D, kind: String) -> void:
	if str(player.get("class_id")) == "guardian" and kind in ["hurt", "shielded", "auto_blocked", "parried"] and player.call("is_alive"):
		_light(player, PAYBACK_GAP)


func _pays(player: Node3D, step: int, steps: int) -> bool:
	return str(player.get("class_id")) == "guardian" and int(player.get("passive_points")) >= most("guardian") and step >= steps - 1


## Dano a mais deste golpe (0 = não é a hora do Troco).
func payback(player: Node3D, step: int, steps: int) -> float:
	return PAYBACK_DAMAGE if _pays(player, step, steps) else 0.0


## O golpe acertou alguém: só aí os pontos se gastam.
func landed(player: Node3D, step: int, steps: int) -> void:
	if not _pays(player, step, steps):
		return
	_put(player, 0, true)
	player.call("heal_from_server", float(player.get("max_health")) * PAYBACK_HEAL)
	director.float_text(player.global_position + Vector3(0, 2.4, 0), "TROCO!", "mark_burst")
	director._fx_ring.rpc(player.global_position, 2.0, Color(1.0, 0.8, 0.35, 0.95))


# --- Arcanista: Eco Arcano --------------------------------------------------------------

## Um poder (ou o Q) acabou de ser pago. Devolve quanto multiplica o dano dele.
func cast(player: Node3D, power := {}) -> float:
	var cid := str(player.get("class_id"))
	if cid == "necromancer":
		if not echoes(player, power):
			return 1.0
		_put(player, 0, true)
		director.float_text(player.global_position + Vector3(0, 2.4, 0), "ESSÊNCIA!", "mark_burst")
		director._fx_ring.rpc(player.global_position, 1.8, Color(0.24, 0.9, 0.66, 0.95))
		return ESSENCE_DAMAGE
	if cid != "arcanist":
		return 1.0
	if not echoes(player):
		_light(player)
		return 1.0
	_put(player, 0, true)
	director.float_text(player.global_position + Vector3(0, 2.4, 0), "ECO ARCANO!", "mark_burst")
	director._fx_ring.rpc(player.global_position, 1.6, Color(0.6, 0.9, 1.0, 0.95))
	return ECHO_DAMAGE


# --- Necromante: Essência Sombria -------------------------------------------------------

func shadow_essence(player: Node3D, instant := false) -> void:
	if is_instance_valid(player) and str(player.get("class_id")) == "necromancer" and player.call("is_alive"):
		_light(player, 0.0 if instant else ESSENCE_GAP)


# --- Patrulheiro: Passo do Caçador ------------------------------------------------------

func enemy_fell(enemy: Node) -> void:
	var killer: Variant = enemy.get_meta("last_hitter", null) if enemy.has_meta("last_hitter") else null
	if is_instance_valid(killer):
		step(killer)


func step(player: Node3D) -> void:
	if not player.is_in_group("players") or str(player.get("class_id")) != "ranger" or not player.call("is_alive") or _since(player) < STEP_REST:
		return
	_last[player.get_instance_id()] = _time
	player.call("buff_from_server", "evade", 0.0)
	player.call("buff_from_server", STEP_BUFF, STEP_SECONDS)
	_put(player, 0, true)
	director._fx_ring.rpc(player.global_position, 1.2, Color(0.7, 0.95, 0.5, 0.9))


# --- Druida: Seiva Guardada -------------------------------------------------------------

func struck(player: Node3D) -> void:
	if str(player.get("class_id")) == "druid" and not str(player.get("form")).is_empty():
		_light(player, SAP_GAP)


## Voltou a humano: a seiva vira cura. Caído, ela se perde.
func harvest(player: Node3D) -> void:
	var sap := int(player.get("passive_points"))
	if sap <= 0:
		return
	_put(player, 0, true)
	if not player.call("is_alive"):
		return
	for ally: Node3D in director.get_node("Powers").call("_allies", player.global_position, SAP_RADIUS):
		ally.call("heal_from_server", SAP_HEAL * sap)
	director._fx_ring.rpc(player.global_position, SAP_RADIUS, Color(0.55, 0.9, 0.4, 0.85))
