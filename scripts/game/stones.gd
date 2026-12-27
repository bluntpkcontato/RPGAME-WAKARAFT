extends RefCounted
## Pedras de poder: cada personagem usa uma por vez, e ela muda o jeito de lutar (ganha uma
## coisa, paga outra). Ficam em GameDirector.progress[peer]["stones"] = {"owned": [...], "worn": ""}.
## Não ocupam a mochila, não se vendem nem se passam; a troca é grátis em qualquer fogueira.
##
## "cooldown", "mana" e "damage" multiplicam o Q e os poderes 1 a 5 (não o ataque básico nem a
## técnica). Os números deixam as duas com dano parecido numa luta de um minuto contra um alvo.

const STONES := {
	"tormenta": {"name": "Pedra da Tormenta / Storm Stone", "short": "Tormenta / Storm", "color": Color("#6fd8e8"),
		"style": "Para quem gosta de soltar poder toda hora. / For those who never stop casting.",
		"gain": "Poderes voltam 35% mais rápido e custam 35% menos mana / Powers recharge 35% faster and cost 35% less mana",
		"cost": "Poderes causam 10% menos dano / Powers deal 10% less damage",
		"cooldown": 0.65, "mana": 0.65, "damage": 0.9},
	"colosso": {"name": "Pedra do Colosso / Colossus Stone", "short": "Colosso / Colossus", "color": Color("#f0b04a"),
		"style": "Para quem gosta de poucos golpes, bem fortes. / For those who strike rarely and hard.",
		"gain": "Poderes causam 50% mais dano / Powers deal 50% more damage",
		"cost": "Poderes demoram 60% mais para voltar e custam 50% mais mana / Powers take 60% longer to recharge and cost 50% more mana",
		"cooldown": 1.6, "mana": 1.5, "damage": 1.5},
}
const ORDER := ["tormenta", "colosso"]
const HINT := "Seu mestre na vila sabe onde ela dorme. / Your master in the village knows where it sleeps."


## Só pedras conhecidas, sem repetir; a usada precisa ser uma das guardadas.
static func clean(raw: Variant) -> Dictionary:
	var out := {"owned": [], "worn": ""}
	if not raw is Dictionary:
		return out
	if raw.get("owned") is Array:
		for id: Variant in raw["owned"]:
			if id is String and STONES.has(id) and not out["owned"].has(id):
				out["owned"].append(id)
	if raw.get("worn") is String and out["owned"].has(raw["worn"]):
		out["worn"] = raw["worn"]
	return out


## Primeira pedra que falta ("" = tem todas).
static func missing(owned: Array) -> String:
	for id: String in ORDER:
		if not owned.has(id):
			return id
	return ""
