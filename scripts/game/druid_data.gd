extends RefCounted
## Dados do Druida: ele vira bicho. Cada forma é um "estilo" (como o elemento do mago): troca
## ataque básico, especial (Q), técnica (T) e a barra 1 a 5. Regras em druid_forms.gd, corpo em
## scripts/player/druid_form_visual.gd e efeitos em scripts/combat/spirit_fx.gd.
## Caminhos humanos: "grove" (Tigre, Urso, Águia, Golfinho) e "primal" (Gorila, Elefante, Grifo, Tubarão-Martelo).
## Números em rascunho, para ajustar jogando.

const FORMS: Array[String] = ["tiger", "bear", "eagle", "dolphin", "gorilla", "elephant", "griffin", "shark"]
const GROVE_FORMS: Array[String] = ["tiger", "bear", "eagle", "dolphin"]
const PRIMAL_FORMS: Array[String] = ["gorilla", "elephant", "griffin", "shark"]
## A fera do outro caminho que ocupa o mesmo papel (tecla H).
static func twin_of(form: String) -> String:
	if PRIMAL_FORMS.has(form):
		return GROVE_FORMS[PRIMAL_FORMS.find(form)]
	return PRIMAL_FORMS[GROVE_FORMS.find(form)] if GROVE_FORMS.has(form) else ""


const FLYERS: Array[String] = ["eagle", "griffin"]
const SWIMMERS: Array[String] = ["dolphin", "shark"]

## speed = velocidade em relação ao herói; taken = dano recebido; drain = mana por segundo;
## seconds = tempo máximo transformado; rest = recarga para virar de novo, contada da volta.
const FORM := {
	"tiger": {"name": "Tigre / Tiger", "speed": 1.30, "taken": 1.0, "drain": 2.5, "seconds": 22.0, "rest": 16.0,
		"scale": 0.8, "label": 2.1, "radius": 0.5},
	"bear": {"name": "Urso / Bear", "speed": 0.96, "taken": 0.6, "drain": 2.2, "seconds": 25.0, "rest": 18.0,
		"scale": 1.0, "label": 2.75, "radius": 0.6},
	"eagle": {"name": "Águia / Eagle", "speed": 1.28, "taken": 1.1, "drain": 3.4, "seconds": 18.0, "rest": 20.0,
		"scale": 0.75, "label": 2.1, "radius": 0.45},
	"dolphin": {"name": "Golfinho / Dolphin", "speed": 0.9, "taken": 0.9, "drain": 1.5, "seconds": 40.0, "rest": 12.0,
		"scale": 0.9, "label": 1.9, "radius": 0.45, "swim": 1.75},
	# --- Subclasse Feras Primais ("primal") ---
	"gorilla": {"name": "Gorila / Gorilla", "speed": 1.18, "taken": 0.78, "drain": 2.5, "seconds": 24.0, "rest": 16.0,
		"scale": 1.0, "label": 2.35, "radius": 0.58},
	"elephant": {"name": "Elefante / Elephant", "speed": 0.92, "taken": 0.55, "drain": 2.3, "seconds": 26.0, "rest": 18.0,
		"scale": 1.0, "label": 2.95, "radius": 0.72},
	"griffin": {"name": "Grifo / Griffin", "speed": 1.32, "taken": 1.05, "drain": 3.4, "seconds": 20.0, "rest": 20.0,
		"scale": 0.9, "label": 2.85, "radius": 0.52},
	"shark": {"name": "Tubarão-Martelo / Hammerhead", "speed": 0.96, "taken": 0.85, "drain": 1.6, "seconds": 40.0, "rest": 12.0,
		"scale": 0.95, "label": 1.95, "radius": 0.48, "swim": 1.90},
}
const BASIC_MANA := 0.5          # quanto da mana do golpe básico volta em forma de bicho
## Águia/Grifo: altura de voo, em metros sobre o chão. Acima de EAGLE_SAFE os bichos do chão não
## alcançam, então custa mais mana e o golpe básico não devolve nada.
const EAGLE_START := 1.6
const EAGLE_LOW := 1.2
const EAGLE_TOP := 6.0
const EAGLE_SAFE := 2.2
const EAGLE_HIGH_DRAIN := 6.0

const KITS := {
	"tiger": {
		"basic": {"type": "melee", "range": 2.3, "arc": 110.0, "combo_window": 0.6, "steps": [
			{"damage": 12.0, "time": 0.30, "contact": 0.12, "clip": "claw_r"},
			{"damage": 12.0, "time": 0.30, "contact": 0.12, "clip": "claw_l"},
			{"damage": 23.0, "time": 0.46, "contact": 0.21, "clip": "slam", "arc": 140.0, "knockback": 2.2}]},
		"special": {"id": "tiger_pounce", "name": "Bote / Pounce", "label": "Bote", "cooldown": 8.0, "mana": 14.0,
			"range": 6.5, "radius": 2.0, "damage": 32.0, "root": 1.0, "clip": "pounce", "time": 0.62, "at": 0.10, "fly": 0.30},
		"technique": {"name": "Rugido do Caçador / Hunter's Roar", "label": "Rugido", "cooldown": 16.0, "clip": "roar", "time": 0.9,
			"info": "Por 6 s você causa 25% mais dano e corre 20% mais. / For 6s you deal 25% more damage and run 20% faster."},
	},
	"bear": {
		"basic": {"type": "melee", "range": 2.6, "arc": 130.0, "combo_window": 0.8, "steps": [
			{"damage": 17.0, "time": 0.50, "contact": 0.22, "clip": "claw_r", "knockback": 2.0},
			{"damage": 17.0, "time": 0.50, "contact": 0.22, "clip": "claw_l", "knockback": 2.0},
			{"damage": 30.0, "time": 0.76, "contact": 0.38, "clip": "slam", "arc": 180.0, "knockback": 3.4}]},
		"special": {"id": "bear_roar", "name": "Rugido do Guardião / Guardian's Roar", "label": "Rugido", "cooldown": 11.0, "mana": 18.0,
			"radius": 5.5, "damage": 14.0, "taunt": 4.0, "guard": 2.5, "clip": "roar", "time": 1.0, "delay": 0.35},
		"technique": {"name": "Pele de Casca / Barkskin", "label": "Casca", "cooldown": 18.0, "clip": "roar", "time": 0.7,
			"info": "Metade do dano sofrido por 4 s e cura 32 aos poucos. / Half damage taken for 4s and heals 32 over time."},
	},
	"eagle": {
		"basic": {"type": "projectile", "range": 12.0, "combo_window": 0.7, "steps": [
			{"damage": 9.0, "time": 0.32, "contact": 0.13, "clip": "gust", "projectile": "feather", "speed": 24.0},
			{"damage": 9.0, "time": 0.32, "contact": 0.13, "clip": "gust", "projectile": "feather", "speed": 24.0},
			{"damage": 6.5, "time": 0.50, "contact": 0.21, "clip": "gust", "projectile": "feather", "speed": 24.0, "count": 3, "spread": 24.0}]},
		"special": {"id": "eagle_dive", "name": "Mergulho / Dive", "label": "Mergulho", "cooldown": 8.0, "mana": 16.0,
			"range": 7.5, "radius": 2.4, "damage": 32.0, "clip": "dive", "time": 0.6, "at": 0.08, "fly": 0.34},
		"technique": {"name": "Vento de Cauda / Tailwind", "label": "Vento", "cooldown": 16.0, "clip": "gust", "time": 0.5,
			"info": "Você e aliados a 7 m correm 25% mais por 5 s. / You and allies within 7 m move 25% faster for 5s."},
	},
	"dolphin": {
		"basic": {"type": "projectile", "range": 8.5, "combo_window": 0.75, "steps": [
			{"damage": 9.5, "time": 0.36, "contact": 0.16, "clip": "sonar", "projectile": "sonar", "speed": 15.0},
			{"damage": 9.5, "time": 0.36, "contact": 0.16, "clip": "sonar", "projectile": "sonar", "speed": 15.0},
			{"damage": 16.0, "time": 0.52, "contact": 0.24, "clip": "slap", "projectile": "sonar", "speed": 13.0, "splash": 1.8}]},
		"special": {"id": "dolphin_leap", "name": "Salto da Maré / Tide Leap", "label": "Salto", "cooldown": 7.0, "mana": 14.0,
			"range": 6.0, "radius": 2.6, "damage": 26.0, "clip": "leap", "time": 0.8, "at": 0.12, "fly": 0.48},
		"technique": {"name": "Canto das Marés / Tidesong", "label": "Canto", "cooldown": 16.0, "clip": "sonar", "time": 0.6,
			"info": "Cura você e aliados a 6 m: 12 na hora e 24 em 4 s. / Heals you and allies within 6 m: 12 now and 24 over 4s."},
	},
	# --- Kits das Feras Primais ---
	"gorilla": {
		"basic": {"type": "melee", "range": 2.5, "arc": 125.0, "combo_window": 0.72, "steps": [
			{"damage": 16.0, "time": 0.40, "contact": 0.17, "clip": "claw_r", "knockback": 1.8},
			{"damage": 16.0, "time": 0.40, "contact": 0.17, "clip": "claw_l", "knockback": 1.8},
			{"damage": 29.0, "time": 0.62, "contact": 0.30, "clip": "slam", "arc": 160.0, "knockback": 3.4}]},
		"special": {"id": "gorilla_slam", "name": "Salto Esmagador / Crushing Leap", "label": "Salto", "cooldown": 8.5, "mana": 16.0,
			"range": 6.5, "radius": 2.5, "damage": 35.0, "root": 1.1, "clip": "pounce", "time": 0.70, "at": 0.12, "fly": 0.34},
		"technique": {"name": "Fúria da Pedra / Stone Fury", "label": "Fúria", "cooldown": 16.0, "clip": "roar", "time": 0.95,
			"info": "Por 6 s você causa 25% mais dano e recebe metade do dano por 3 s. / For 6s you deal 25% more damage and take half damage for 3s."},
	},
	"elephant": {
		"basic": {"type": "melee", "range": 2.8, "arc": 140.0, "combo_window": 0.85, "steps": [
			{"damage": 19.0, "time": 0.54, "contact": 0.24, "clip": "claw_r", "knockback": 2.4},
			{"damage": 19.0, "time": 0.54, "contact": 0.24, "clip": "claw_l", "knockback": 2.4},
			{"damage": 34.0, "time": 0.80, "contact": 0.40, "clip": "slam", "arc": 180.0, "knockback": 4.2}]},
		"special": {"id": "elephant_roar", "name": "Trombeta Primal / Primal Trumpet", "label": "Trombeta", "cooldown": 11.0, "mana": 18.0,
			"radius": 6.0, "damage": 16.0, "taunt": 4.5, "guard": 3.0, "clip": "roar", "time": 1.05, "delay": 0.35},
		"technique": {"name": "Couraça de Musgo / Moss Aegis", "label": "Couraça", "cooldown": 18.0, "clip": "roar", "time": 0.75,
			"info": "Metade do dano sofrido por 4 s e cura 36 aos poucos. / Half damage taken for 4s and heals 36 over time."},
	},
	"griffin": {
		"basic": {"type": "projectile", "range": 12.5, "combo_window": 0.7, "steps": [
			{"damage": 10.0, "time": 0.32, "contact": 0.13, "clip": "gust", "projectile": "rune_feather", "speed": 25.0},
			{"damage": 10.0, "time": 0.32, "contact": 0.13, "clip": "gust", "projectile": "rune_feather", "speed": 25.0},
			{"damage": 7.5, "time": 0.50, "contact": 0.21, "clip": "gust", "projectile": "rune_feather", "speed": 25.0, "count": 3, "spread": 24.0}]},
		"special": {"id": "griffin_dive", "name": "Rasante Rúnico / Runic Dive", "label": "Rasante", "cooldown": 8.0, "mana": 16.0,
			"range": 8.0, "radius": 2.7, "damage": 35.0, "clip": "dive", "time": 0.62, "at": 0.08, "fly": 0.34},
		"technique": {"name": "Asas da Tempestade / Storm Wings", "label": "Asas", "cooldown": 16.0, "clip": "gust", "time": 0.55,
			"info": "Você e aliados a 8 m correm 25% mais por 5 s. / You and allies within 8 m move 25% faster for 5s."},
	},
	"shark": {
		"basic": {"type": "projectile", "range": 9.0, "combo_window": 0.75, "steps": [
			{"damage": 11.0, "time": 0.34, "contact": 0.15, "clip": "sonar", "projectile": "sonar", "speed": 17.0},
			{"damage": 11.0, "time": 0.34, "contact": 0.15, "clip": "sonar", "projectile": "sonar", "speed": 17.0},
			{"damage": 18.0, "time": 0.50, "contact": 0.23, "clip": "slap", "projectile": "sonar", "speed": 14.0, "splash": 2.0}]},
		"special": {"id": "shark_lunge", "name": "Bote das Profundezas / Abyssal Lunge", "label": "Bote", "cooldown": 7.0, "mana": 14.0,
			"range": 6.5, "radius": 2.6, "damage": 30.0, "root": 1.0, "clip": "leap", "time": 0.76, "at": 0.12, "fly": 0.42},
		"technique": {"name": "Frenesi do Oceano / Ocean Frenzy", "label": "Frenesi", "cooldown": 16.0, "clip": "sonar", "time": 0.6,
			"info": "Cura você e aliados a 6 m (12 agora + 24 em 4 s) e aumenta sua velocidade. / Heals you and allies within 6 m (12 now + 24 over 4s) and boosts speed."},
	},
}

const HUMAN := {"id": "form_human", "clip": "", "name": "Voltar a Humano / Human Form", "label": "Humano", "unlock_level": 1, "mana": 0.0,
	"info": "Volta ao seu corpo e começa a recarga desta forma. / Return to your body; this form starts recharging.",
	"cooldown": 1.0, "cast": 0.3, "delay": 0.05, "lock": 0.0, "slot": 4}

## "grove" e "primal" = o Druida de pé. "slot" fixa a tecla em forma de bicho.
const POWERS := {
	"grove": [
		{"id": "form_tiger", "form": "tiger", "clip": "Barrier", "name": "Forma de Tigre / Tiger Form", "label": "Tigre", "unlock_level": 1, "mana": 14.0,
			"info": "Vire um tigre espiritual por até 22 s: veloz, garras e botes. Gasta mana enquanto durar. / Become a spirit tiger for up to 22s: fast claws and pounces. Drains mana.",
			"cooldown": 16.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
		{"id": "form_bear", "form": "bear", "clip": "Barrier", "name": "Forma de Urso / Bear Form", "label": "Urso", "unlock_level": 1, "mana": 14.0,
			"info": "Vire um urso espiritual por até 25 s: recebe 40% menos dano e provoca inimigos. Gasta mana enquanto durar. / Become a spirit bear for up to 25s: 40% less damage taken, taunts enemies. Drains mana.",
			"cooldown": 18.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
		{"id": "lifebreath", "clip": "Wave", "name": "Sopro da Mata / Forest Breath", "label": "Sopro", "unlock_level": 1, "mana": 32.0,
			"info": "Cura 30 em você e nos aliados a 6 m, e mais 20 em 4 s. / Heals you and allies within 6 m for 30, plus 20 over 4s.",
			"cooldown": 13.0, "cast": 0.6, "delay": 0.32, "radius": 6.0, "heal": 30.0, "over": 20.0, "seconds": 4.0},
		{"id": "form_dolphin", "form": "dolphin", "clip": "Barrier", "name": "Forma de Golfinho / Dolphin Form", "label": "Golfinho", "unlock_level": 6, "mana": 12.0,
			"info": "Vire um golfinho espiritual por até 40 s: nada muito rápido, luta na água e cura. Gasta mana enquanto durar. / Become a spirit dolphin for up to 40s: swims fast, fights in water and heals. Drains mana.",
			"cooldown": 12.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
		{"id": "form_eagle", "form": "eagle", "clip": "Barrier", "name": "Forma de Águia / Eagle Form", "label": "Águia", "unlock_level": 10, "mana": 16.0,
			"info": "Vire uma águia espiritual por até 18 s: voa e ataca do ar. Espaço sobe, Ctrl desce; no alto gasta mais mana. / Become a spirit eagle for up to 18s: fly and strike from the air. Space climbs, Ctrl descends; flying high drains more mana.",
			"cooldown": 20.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
	],
	"primal": [
		{"id": "form_gorilla", "form": "gorilla", "clip": "Barrier", "name": "Forma de Gorila / Gorilla Form", "label": "Gorila", "unlock_level": 1, "mana": 15.0,
			"info": "Vire um gorila rúnico por até 24 s: punhos sísmicos, saltos e fúria da pedra. Gasta mana enquanto durar. / Become a runic gorilla for up to 24s: seismic fists, leaps and stone fury. Drains mana.",
			"cooldown": 16.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
		{"id": "form_elephant", "form": "elephant", "clip": "Barrier", "name": "Forma de Elefante / Elephant Form", "label": "Elefante", "unlock_level": 1, "mana": 15.0,
			"info": "Vire um behemoth primal por até 26 s: recebe 45% menos dano, provoca e esmaga em área. Gasta mana enquanto durar. / Become a primal behemoth for up to 26s: 45% less damage taken, taunts and crushes in area. Drains mana.",
			"cooldown": 18.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
		{"id": "runic_pulse", "clip": "Wave", "name": "Pulso Rúnico / Runic Pulse", "label": "Pulso", "unlock_level": 1, "mana": 30.0,
			"info": "Onda de runas em 5,5 m: cura aliados (24 + 16 em 4 s) e fere e atrasa inimigos. / Runic wave in 5.5 m: heals allies (24 + 16 over 4s) while damaging and slowing foes.",
			"cooldown": 13.0, "cast": 0.6, "delay": 0.32, "radius": 5.5, "heal": 24.0, "over": 16.0, "seconds": 4.0, "damage": 22.0, "slow": 2.0},
		{"id": "form_shark", "form": "shark", "clip": "Barrier", "name": "Forma de Tubarão / Shark Form", "label": "Tubarão", "unlock_level": 6, "mana": 13.0,
			"info": "Vire um tubarão-martelo rúnico por até 40 s: predador veloz na água com mordidas e turbilhões. Gasta mana enquanto durar. / Become a runic hammerhead for up to 40s: fast aquatic predator with bites and maelstroms. Drains mana.",
			"cooldown": 12.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
		{"id": "form_griffin", "form": "griffin", "clip": "Barrier", "name": "Forma de Grifo / Griffin Form", "label": "Grifo", "unlock_level": 10, "mana": 16.0,
			"info": "Vire um grifo rúnico por até 20 s: voa e golpeia do céu com tempestades rúnicas. Espaço sobe, Ctrl desce. / Become a runic griffin for up to 20s: fly and strike from above with runic storms. Space climbs, Ctrl descends.",
			"cooldown": 20.0, "cast": 0.45, "delay": 0.26, "lock": 0.2},
	],
	"tiger": [
		{"id": "rend", "clip": "frenzy", "name": "Garras Dilacerantes / Rending Claws", "label": "Garras", "unlock_level": 1, "mana": 16.0,
			"info": "Dois cortes cruzados que deixam sangrando por 4 s. / Two crossed slashes that leave a 4s wound.",
			"cooldown": 6.0, "cast": 0.55, "delay": 0.16, "beat": 0.18, "lock": 0.35, "range": 2.7, "arc": 140.0, "damage": 17.0, "bleed": 5.0},
		{"id": "ghostrush", "clip": "pounce", "name": "Investida Fantasma / Phantom Rush", "label": "Investida", "unlock_level": 3, "mana": 18.0,
			"info": "Atravessa os inimigos em linha reta, cortando todos. / Dash straight through enemies, slashing them all.",
			"cooldown": 9.0, "cast": 0.45, "delay": 0.06, "range": 7.0, "width": 0.9, "damage": 26.0, "move": {"distance": 7.0, "time": 0.26, "at": 0.06}},
		{"id": "frenzy", "clip": "frenzy", "name": "Frenesi / Frenzy", "label": "Frenesi", "unlock_level": 7, "mana": 26.0,
			"info": "Cinco golpes selvagens em volta; o último empurra. / Five wild strikes around you; the last one knocks back.",
			"cooldown": 12.0, "cast": 1.0, "delay": 0.14, "beat": 0.17, "ticks": 5, "lock": 0.2, "radius": 2.8, "damage": 13.0},
		HUMAN,
	],
	"bear": [
		{"id": "quake", "clip": "slam", "name": "Pisão da Terra / Earth Stomp", "label": "Pisão", "unlock_level": 1, "mana": 20.0,
			"info": "Racha o chão em volta: prende e atrasa. / Cracks the ground around you: roots and slows.",
			"cooldown": 8.0, "cast": 0.85, "delay": 0.42, "radius": 3.8, "damage": 28.0, "root": 1.2, "slow": 2.5},
		{"id": "bullrush", "clip": "run", "name": "Investida do Urso / Bear Charge", "label": "Investida", "unlock_level": 3, "mana": 16.0,
			"info": "Corre em linha reta empurrando quem estiver na frente. / Charge straight ahead, shoving everyone aside.",
			"cooldown": 10.0, "cast": 0.62, "delay": 0.05, "range": 7.0, "width": 1.2, "damage": 24.0, "move": {"distance": 7.0, "time": 0.5, "at": 0.05}},
		{"id": "rootline", "clip": "slam", "name": "Raízes Sísmicas / Seismic Roots", "label": "Raízes", "unlock_level": 7, "mana": 26.0,
			"info": "Raízes rasgam o chão até 9 m à frente e prendem. / Roots tear the ground up to 9 m ahead and hold enemies.",
			"cooldown": 13.0, "cast": 0.85, "delay": 0.42, "range": 9.0, "width": 1.1, "damage": 32.0, "root": 1.8},
		HUMAN,
	],
	"eagle": [
		{"id": "featherstorm", "clip": "gust", "name": "Chuva de Penas / Feather Storm", "label": "Penas", "unlock_level": 1, "mana": 24.0,
			"info": "Penas de luz caem onde você mira. / Feathers of light rain where you aim.",
			"cooldown": 10.0, "cast": 0.6, "delay": 0.32, "lock": 0.2, "range": 11.0, "radius": 2.8, "ticks": 6, "duration": 1.5, "damage": 8.0},
		{"id": "gale", "clip": "gust", "name": "Vendaval / Gale", "label": "Vendaval", "unlock_level": 1, "mana": 16.0,
			"info": "Rajada em cone que empurra e atrasa. / A cone of wind that pushes and slows.",
			"cooldown": 8.0, "cast": 0.5, "delay": 0.23, "lock": 0.2, "range": 7.0, "arc": 80.0, "damage": 20.0, "slow": 2.0},
		{"id": "skyclaw", "clip": "talon", "name": "Garras do Céu / Sky Talons", "label": "Garras", "unlock_level": 1, "mana": 28.0,
			"info": "Garras espirituais descem sobre até quatro inimigos perto da mira. / Spirit talons strike up to four enemies near your aim.",
			"cooldown": 13.0, "cast": 0.6, "delay": 0.3, "lock": 0.25, "range": 10.0, "radius": 4.5, "targets": 4, "damage": 24.0},
		HUMAN,
	],
	"dolphin": [
		{"id": "waterjet", "clip": "sonar", "name": "Jato d'Água / Water Jet", "label": "Jato", "unlock_level": 1, "mana": 18.0,
			"info": "Um jato reto que fere quatro vezes. / A straight jet that hits four times.",
			"cooldown": 8.0, "cast": 0.75, "delay": 0.2, "range": 9.0, "width": 0.6, "ticks": 4, "duration": 0.55, "damage": 9.0},
		{"id": "tide", "clip": "slap", "name": "Onda da Maré / Tidal Wave", "label": "Onda", "unlock_level": 1, "mana": 20.0,
			"info": "Uma onda avança, empurra inimigos e cura 10 em aliados. / A wave rolls ahead, pushes enemies and heals allies for 10.",
			"cooldown": 9.0, "cast": 0.6, "delay": 0.3, "range": 8.0, "width": 2.0, "flight": 0.6, "damage": 24.0, "heal": 10.0},
		{"id": "whirlpool", "clip": "dash", "name": "Redemoinho / Whirlpool", "label": "Redemoinho", "unlock_level": 8, "mana": 28.0,
			"info": "Água gira onde você mira, puxa e atrasa. / Water spins where you aim, pulling and slowing.",
			"cooldown": 13.0, "cast": 0.6, "delay": 0.3, "range": 9.0, "radius": 3.4, "ticks": 6, "duration": 2.4, "damage": 7.0, "slow": 0.8},
		HUMAN,
	],
	# --- Poderes exclusivos de cada Fera Primal ---
	"gorilla": [
		{"id": "seismic_punch", "clip": "frenzy", "name": "Soco Sísmico / Seismic Punch", "label": "Soco", "unlock_level": 1, "mana": 17.0,
			"info": "Dois socos pesados que esmagam à frente e atrasam inimigos. / Two heavy blows ahead that crush and slow foes.",
			"cooldown": 6.5, "cast": 0.60, "delay": 0.18, "beat": 0.20, "lock": 0.35, "range": 2.9, "arc": 145.0, "damage": 19.0, "slow": 2.0},
		{"id": "boulder_toss", "clip": "slam", "name": "Arremesso de Rocha / Boulder Toss", "label": "Rocha", "unlock_level": 3, "mana": 20.0,
			"info": "Lança uma rocha rúnica na mira: dano pesado, empurrão e prende por 1 s. / Hurls a runic boulder where you aim: heavy damage, knockback and 1s root.",
			"cooldown": 9.0, "cast": 0.65, "delay": 0.30, "range": 9.0, "radius": 2.6, "damage": 34.0, "root": 1.0},
		{"id": "chest_drum", "clip": "frenzy", "name": "Tambor no Peito / Chest Drum", "label": "Tambor", "unlock_level": 7, "mana": 26.0,
			"info": "Cinco ondas de choque em volta; a última arremessa todos para longe. / Five shockwave pulses around you; the last knocks everyone back.",
			"cooldown": 12.0, "cast": 1.05, "delay": 0.15, "beat": 0.18, "ticks": 5, "lock": 0.2, "radius": 3.2, "damage": 14.0},
		HUMAN,
	],
	"elephant": [
		{"id": "runic_quake", "clip": "slam", "name": "Terremoto Rúnico / Runic Quake", "label": "Terremoto", "unlock_level": 1, "mana": 22.0,
			"info": "Pisão colossal que racha o chão em 4,4 m: prende e atrasa inimigos. / Colossal stomp cracking 4.4 m of earth: roots and slows foes.",
			"cooldown": 8.5, "cast": 0.88, "delay": 0.44, "radius": 4.4, "damage": 32.0, "root": 1.4, "slow": 2.5},
		{"id": "behemoth_charge", "clip": "run", "name": "Carga do Behemoth / Behemoth Charge", "label": "Carga", "unlock_level": 3, "mana": 18.0,
			"info": "Avança em linha reta atropelando e arremessando tudo no caminho. / Charges straight ahead, trampling and throwing everyone aside.",
			"cooldown": 10.0, "cast": 0.64, "delay": 0.05, "range": 7.5, "width": 1.4, "damage": 28.0, "move": {"distance": 7.5, "time": 0.52, "at": 0.05}},
		{"id": "tusk_roots", "clip": "slam", "name": "Presas e Raízes / Tusk Roots", "label": "Presas", "unlock_level": 7, "mana": 26.0,
			"info": "Fenda rúnica rasga o chão até 9,5 m à frente e prende os inimigos. / Runic fissure tears 9.5 m ahead and roots enemies.",
			"cooldown": 13.0, "cast": 0.85, "delay": 0.42, "range": 9.5, "width": 1.25, "damage": 35.0, "root": 2.0},
		HUMAN,
	],
	"griffin": [
		{"id": "rune_feathers", "clip": "gust", "name": "Tempestade Rúnica / Rune Storm", "label": "Tempestade", "unlock_level": 1, "mana": 24.0,
			"info": "Penas rúnicas caem em chuva contínua onde você mira. / Runic feathers rain down continuously where you aim.",
			"cooldown": 10.0, "cast": 0.6, "delay": 0.32, "lock": 0.2, "range": 11.5, "radius": 3.0, "ticks": 6, "duration": 1.5, "damage": 9.0},
		{"id": "tempest_gale", "clip": "gust", "name": "Vendaval Rúnico / Runic Gale", "label": "Vendaval", "unlock_level": 1, "mana": 16.0,
			"info": "Rajada rúnica em cone largo que empurra e atrasa inimigos. / Wide runic wind cone that pushes and slows enemies.",
			"cooldown": 8.0, "cast": 0.5, "delay": 0.23, "lock": 0.2, "range": 7.5, "arc": 85.0, "damage": 23.0, "slow": 2.2},
		{"id": "storm_talons", "clip": "talon", "name": "Garras do Trovão / Storm Talons", "label": "Garras", "unlock_level": 1, "mana": 28.0,
			"info": "Garras rúnicas descem sobre até quatro inimigos perto da mira. / Runic talons strike up to four foes near your aim.",
			"cooldown": 13.0, "cast": 0.6, "delay": 0.3, "lock": 0.25, "range": 10.5, "radius": 4.8, "targets": 4, "damage": 27.0},
		HUMAN,
	],
	"shark": [
		{"id": "rending_bite", "clip": "sonar", "name": "Mordida Dilacerante / Rending Bite", "label": "Mordida", "unlock_level": 1, "mana": 17.0,
			"info": "Dois ataques ferozes à frente que deixam sangrando por 4 s. / Two fierce lunges ahead that leave a 4s bleed.",
			"cooldown": 6.5, "cast": 0.58, "delay": 0.16, "beat": 0.18, "lock": 0.30, "range": 3.2, "arc": 135.0, "damage": 19.0, "bleed": 6.0},
		{"id": "hammer_wave", "clip": "slap", "name": "Onda do Martelo / Hammer Wave", "label": "Onda", "unlock_level": 1, "mana": 20.0,
			"info": "Uma onda pesada avança, empurra inimigos e cura 10 em aliados. / A heavy wave surges ahead, shoving enemies and healing allies for 10.",
			"cooldown": 9.0, "cast": 0.6, "delay": 0.3, "range": 8.5, "width": 2.2, "flight": 0.58, "damage": 27.0, "heal": 10.0},
		{"id": "abyss_whirl", "clip": "dash", "name": "Turbilhão Abissal / Abyssal Maelstrom", "label": "Turbilhão", "unlock_level": 8, "mana": 28.0,
			"info": "Redemoinho rúnico gira na mira, puxa, atrasa e fere continuamente. / Runic whirlpool spins at your aim, pulling, slowing and damaging foes.",
			"cooldown": 13.0, "cast": 0.6, "delay": 0.3, "range": 9.5, "radius": 3.6, "ticks": 6, "duration": 2.4, "damage": 8.5, "slow": 0.9},
		HUMAN,
	],
}


static func is_form(style: String) -> bool:
	return style in FORMS


static func is_primal_form(style: String) -> bool:
	return style in PRIMAL_FORMS


static func is_flyer(form: String) -> bool:
	return form in FLYERS


static func is_swimmer(form: String) -> bool:
	return form in SWIMMERS


## O kit do Druida com o ataque e o Q da forma.
static func kit(base: Dictionary, style: String) -> Dictionary:
	if not KITS.has(style):
		return base
	return base.merged({"basic": KITS[style]["basic"], "special": KITS[style]["special"],
			"speed": float(base["speed"]) * float(FORM[style]["speed"])}, true)
