extends RefCounted
## Atributos distribuídos pelo jogador: 2 pontos por nível. Subir custa mais quanto
## maior o atributo (STEP_COSTS), para nenhum fechar cedo.
## Todo atributo vale para qualquer classe; o principal da classe também dá dano.
## As mesmas regras rodam no host (para validar) e nos clientes (para desenhar).

const POINTS_PER_LEVEL := 2
const MAX_RANK := 15
## Custo de cada ponto: 1 até o 5, 2 até o 10, 3 até o 15 (fechar um custa 30).
const STEP := 5
const STEP_COSTS := [1, 2, 3]
const PRIMARY_DAMAGE := 0.03
## Força crescida por nível, além dos pontos (aprovado no plano da campanha).
const LEVEL_HEALTH_PCT := 0.03
const LEVEL_MANA_PCT := 0.04
const LEVEL_MANA_REGEN_PCT := 0.025
const LEVEL_DAMAGE_PCT := 0.02
const PRIMARY := {"guardian": "str", "ranger": "dex", "arcanist": "int", "druid": "wis", "necromancer": "int"}
const ORDER := ["str", "dex", "con", "int", "wis"]
## Valores por ponto; os "*_pct" somam como fração (0.04 = +4%).
const INFO := {
	"str": {"name": "Força", "info": "+1% de bloqueio com escudo e inimigos comuns desequilibrados 6% mais tempo", "stats": {"block_pct": 0.01, "stagger_pct": 0.06}},
	"dex": {"name": "Destreza", "info": "+2% de velocidade e +4% de recarga da esquiva", "stats": {"speed_pct": 0.02, "dodge_cd_pct": 0.04}},
	"con": {"name": "Constituição", "info": "+7 de vida máxima", "stats": {"health_bonus": 7.0}},
	"int": {"name": "Inteligência", "info": "+10 de mana máxima e recarga 2% mais rápida", "stats": {"mana_bonus": 10.0, "special_cd_pct": 0.02, "technique_cd_pct": 0.02, "power_cd_pct": 0.02}},
	"wis": {"name": "Sabedoria", "info": "+0,3/s de regeneração de mana e +1% de crítico", "stats": {"mana_regen": 0.3, "crit_chance": 0.01}},
}


## Preço do próximo ponto de um atributo que está em `rank`.
static func next_cost(rank: int) -> int:
	return int(STEP_COSTS[clampi(rank / STEP, 0, STEP_COSTS.size() - 1)])


static func spent(attrs: Dictionary) -> int:
	var total := 0
	for id: String in attrs:
		for rank in int(attrs[id]):
			total += next_cost(rank)
	return total


## Personagem salvo com o custo antigo pode ter gasto mais do que o nível paga:
## nesse caso recebe todos os pontos de volta para distribuir de novo.
static func fit(level: int, attrs: Dictionary) -> Dictionary:
	return attrs if spent(attrs) <= level * POINTS_PER_LEVEL else {}


static func points_left(level: int, attrs: Dictionary) -> int:
	return maxi(0, level * POINTS_PER_LEVEL - spent(attrs))


static func problem(level: int, attrs: Dictionary, id: String) -> String:
	if not INFO.has(id):
		return "?"
	if int(attrs.get(id, 0)) >= MAX_RANK:
		return "Máximo"
	var cost := next_cost(int(attrs.get(id, 0)))
	var left := points_left(level, attrs)
	if left < cost:
		return "Sem pontos livres" if left <= 0 else "Custa %d pontos" % cost
	return ""


static func stat(class_id: String, attrs: Dictionary, name: String) -> float:
	var total := 0.0
	for id: String in attrs:
		total += float(INFO[id]["stats"].get(name, 0.0)) * int(attrs[id])
	if name == "damage_pct":
		total += PRIMARY_DAMAGE * int(attrs.get(PRIMARY.get(class_id, "str"), 0))
	return total


## Só atributos conhecidos, dentro dos limites (para saves e RPCs).
static func clean(raw: Variant) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	for id: String in ORDER:
		var value: Variant = raw.get(id, 0)
		var rank := clampi(int(value) if (value is int or value is float) else 0, 0, MAX_RANK)
		if rank > 0:
			out[id] = rank
	return out
