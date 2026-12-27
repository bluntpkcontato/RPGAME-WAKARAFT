extends RefCounted
## Natação: fôlego e nível. Nadar com o próprio corpo gasta fôlego e dá experiência (metros
## nadados); cada nível dá mais fôlego e um pouco mais de velocidade. Montaria que nada, voo e
## a forma de golfinho não gastam fôlego e não treinam.
## Os metros ficam em progress[peer]["swim"], somados pelo servidor (GameDirector._tick_swim).
##
## Para pôr uma ilha longe: reach(nível) diz quantos metros o herói cruza com o fôlego cheio.

const MAX_LEVEL := 20
const BASE_BREATH := 30.0        # segundos nadando no nível 1
const BREATH_PER_LEVEL := 5.0
const PACE_PER_LEVEL := 0.01     # +1% de velocidade por nível
const FIRST_LEVEL := 150         # metros do nível 1 para o 2
const LEVEL_GROWTH := 90         # cada nível seguinte pede mais isto
const IDLE_DRAIN := 0.35         # boiando parado gasta bem menos
const DASH_COST := 3.0           # segundos de fôlego por arrancada
const REST_TIME := 6.0           # do zero ao cheio em terra firme
const TIRED_PACE := 0.45         # sem fôlego, mal sai do lugar
const DROWN_PCT := 0.04          # vida máxima perdida por segundo sem fôlego
const LOW := 0.25                # abaixo disto a barra avisa


static func to_next(level: int) -> int:
	return FIRST_LEVEL + LEVEL_GROWTH * (level - 1)


static func level_for(meters: float) -> int:
	var level := 1
	while level < MAX_LEVEL and meters >= to_next(level):
		meters -= to_next(level)
		level += 1
	return level


## [metros feitos dentro do nível, metros que o nível pede]; [0, 0] no máximo.
static func level_progress(meters: float) -> Array:
	var level := 1
	while level < MAX_LEVEL and meters >= to_next(level):
		meters -= to_next(level)
		level += 1
	return [0, 0] if level >= MAX_LEVEL else [floori(meters), to_next(level)]


static func breath_for(level: int) -> float:
	return BASE_BREATH + BREATH_PER_LEVEL * (level - 1)


static func pace_for(level: int) -> float:
	return 1.0 + PACE_PER_LEVEL * (level - 1)


## Metros que dá para cruzar com o fôlego cheio, sem arrancada (velocidade base do herói).
static func reach(level: int, swim_speed := 4.5) -> float:
	return breath_for(level) * swim_speed * pace_for(level)


## Metros vindos de um save: número finito e nunca negativo.
static func clean(raw: Variant) -> float:
	if not (raw is int or raw is float) or not is_finite(float(raw)):
		return 0.0
	return maxf(float(raw), 0.0)
