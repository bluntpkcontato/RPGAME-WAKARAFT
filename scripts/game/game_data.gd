extends RefCounted
## Data tables for classes, races, creatures, fires and the day plan.
## Tune the game here: every value is read at runtime by the player, the
## enemies and the GameDirector.

# --- Classes -----------------------------------------------------------------
# basic.steps: one entry per combo hit. "melee" hits an arc in front of the
# player; "projectile" fires `count` shots spread over `spread` degrees.
const CLASSES := {
	"guardian": {
		"name": "Guardião / Guardian",
		"max_health": 150.0,
		"max_mana": 70.0,
		"mana_regen": 1.5,
		"speed": 5.2,
		"basic": {
			"type": "melee", "range": 2.0, "arc": 120.0, "combo_window": 0.7,
			"steps": [
				{"damage": 14.0, "time": 0.32, "contact": 0.06},
				{"damage": 14.0, "time": 0.32, "contact": 0.075},
				{"damage": 26.0, "time": 0.52, "contact": 0.17, "knockback": 3.4},
			],
		},
		"dodge": {"style": "shield_dash", "distance": 3.8, "time": 0.40, "charges": 2, "recharge": 2.2},
		"special": {
			"id": "war_cry", "name": "Brado / War Cry", "cooldown": 10.0, "mana": 18.0,
			"radius": 6.0, "taunt": 4.0, "damage": 10.0, "guard": 4.0,
		},
	},
	"arcanist": {
		"name": "Arcanista / Arcanist",
		"max_health": 95.0,
		"max_mana": 120.0,
		"mana_regen": 2.5,
		"speed": 5.4,
		"basic": {
			"type": "projectile", "range": 11.0, "combo_window": 0.75,
			"steps": [
				{"damage": 9.5, "time": 0.34, "contact": 0.09, "projectile": "bolt", "speed": 15.0},
				{"damage": 9.5, "time": 0.34, "contact": 0.105, "projectile": "bolt", "speed": 15.0},
				{"damage": 17.5, "time": 0.50, "contact": 0.22, "projectile": "orb", "speed": 12.5, "splash": 1.8},
			],
		},
		"dodge": {"style": "blink", "distance": 4.5, "time": 0.20, "charges": 2, "recharge": 2.6},
		"special": {
			"id": "frost_nova", "name": "Nova Gélida / Frost Nova", "cooldown": 9.0, "mana": 24.0,
			"radius": 3.8, "damage": 21.0, "slow": 3.0,
		},
	},
	"ranger": {
		"name": "Patrulheiro / Ranger",
		"max_health": 105.0,
		"max_mana": 85.0,
		"mana_regen": 1.8,
		"speed": 5.8,
		"basic": {
			"type": "projectile", "range": 14.0, "combo_window": 0.7,
			"steps": [
				{"damage": 8.0, "time": 0.28, "contact": 0.065, "projectile": "arrow", "speed": 25.0},
				{"damage": 8.0, "time": 0.28, "contact": 0.065, "projectile": "arrow", "speed": 25.0},
				{"damage": 7.0, "time": 0.46, "contact": 0.105, "projectile": "arrow", "speed": 25.0, "count": 3, "spread": 26.0},
			],
		},
		"dodge": {"style": "roll", "distance": 4.7, "time": 0.40, "charges": 2, "recharge": 2.0},
		"special": {
			"id": "snare_trap", "name": "Armadilha / Snare Trap", "cooldown": 8.0, "mana": 20.0,
			"radius": 1.7, "damage": 22.0, "root": 2.8, "lifetime": 25.0,
		},
	},
	"druid": {
		"name": "Druida / Druid",
		"max_health": 110.0,
		"max_mana": 110.0,
		"mana_regen": 2.3,
		"speed": 5.0,
		"basic": {
			"type": "projectile", "range": 9.0, "combo_window": 0.75,
			"steps": [
				{"damage": 10.0, "time": 0.34, "contact": 0.09, "projectile": "thorn", "speed": 16.0},
				{"damage": 10.0, "time": 0.34, "contact": 0.105, "projectile": "thorn", "speed": 16.0},
				{"damage": 16.0, "time": 0.50, "contact": 0.2, "projectile": "thorn", "speed": 14.0, "count": 2, "spread": 14.0, "heal_on_hit": 6.0},
			],
		},
		"dodge": {"style": "roll", "distance": 4.1, "time": 0.39, "charges": 2, "recharge": 2.4},
		"special": {
			"id": "grove", "name": "Bosque Vital / Living Grove", "cooldown": 12.0, "mana": 26.0,
			"radius": 3.4, "heal_per_second": 9.0, "duration": 5.0,
		},
	},
	"necromancer": {
		"name": "Necromante / Necromancer",
		"max_health": 98.0,
		"max_mana": 125.0,
		"mana_regen": 2.6,
		"speed": 5.3,
		"basic": {
			"type": "projectile", "range": 11.5, "combo_window": 0.75,
			"steps": [
				{"damage": 8.5, "time": 0.34, "contact": 0.09, "projectile": "necro_bolt", "speed": 16.5, "decay": 3.5},
				{"damage": 8.5, "time": 0.34, "contact": 0.105, "projectile": "necro_bolt", "speed": 16.5, "decay": 3.5},
				{"damage": 14.5, "time": 0.50, "contact": 0.22, "projectile": "necro_plague", "speed": 14.0, "splash": 1.9, "decay": 6.0},
			],
		},
		"dodge": {"style": "blink", "distance": 4.4, "time": 0.20, "charges": 2, "recharge": 2.5},
		"special": {
			"id": "plague", "name": "Peste Necrótica / Necrotic Plague", "label": "Peste", "cooldown": 9.0, "mana": 24.0,
			"radius": 4.6, "damage": 20.0, "dps": 6.5, "duration": 8.0, "slow": 2.0, "spread": 4,
		},
	},
}

## Classes fora da escolha de herói por enquanto. O código delas continua no jogo;
## para trazer de volta, é só tirar daqui.
const HIDDEN_CLASSES: Array[String] = []

## Formas de bicho do Druida: dados à parte.
const DruidData = preload("res://scripts/game/druid_data.gd")
## Golpes básicos à escolha.
const Basics = preload("res://scripts/game/basics.gd")
const ExtraPowers = preload("res://scripts/game/extra_powers.gd")
## Passiva de combate de cada classe.
const Passives = preload("res://scripts/game/passives.gd")


## Poderes das teclas 1 a 5 (regra em scripts/game/class_powers.gd, efeitos em
## scripts/combat/power_fx.gd). clip = animação; cast = duração da pose; delay = quando o
## efeito sai; lock = tempo sem andar (padrão: quase a pose toda); move = o herói se
## desloca junto (distância, duração, começo; sign -1 = para trás). O resto é do poder.
const CLASS_POWERS := {
	"arcanist": [
		{"id": "comet", "clip": "Comet", "name": "Cometa de Gelo / Ice Comet", "label": "Cometa", "unlock_level": 1, "mana": 28.0,
			"info": "Cai um bloco de gelo onde você mira. / An ice boulder falls where you aim.",
			"cooldown": 12.0, "cast": 0.8, "delay": 0.55, "range": 11.0, "radius": 3.0, "damage": 44.0, "slow": 2.0},
		{"id": "beam", "clip": "Beam", "name": "Raio Glacial / Glacial Ray", "label": "Raio", "unlock_level": 3, "mana": 32.0,
			"info": "Feixe contínuo à frente que fere e atrasa. / A steady beam that damages and slows.",
			"cooldown": 10.0, "cast": 1.4, "delay": 0.26, "duration": 1.0, "tick": 0.25, "range": 10.0, "width": 0.45, "damage": 11.0},
		{"id": "barrier", "clip": "Barrier", "name": "Barreira Arcana / Arcane Barrier", "label": "Barreira", "unlock_level": 6, "mana": 36.0,
			"info": "Você recebe metade do dano por 5 s; aliados perto, por 3 s. / Half damage for 5s; nearby allies for 3s.",
			"cooldown": 18.0, "cast": 0.65, "delay": 0.32, "duration": 5.0, "radius": 4.0},
		{"id": "wave", "clip": "Wave", "name": "Onda Arcana / Arcane Wave", "label": "Onda", "unlock_level": 10, "mana": 24.0,
			"info": "Empurra para longe tudo em volta. / Pushes away everything around you.",
			"cooldown": 9.0, "cast": 0.55, "delay": 0.38, "radius": 4.5, "damage": 13.0, "push": 12.0},
		{"id": "spikes", "clip": "Spikes", "name": "Espinhos de Gelo / Ice Spikes", "label": "Espinhos", "unlock_level": 14, "mana": 38.0,
			"info": "Fileira de estacas que prende os inimigos. / A row of spikes that roots enemies.",
			"cooldown": 11.0, "cast": 0.6, "delay": 0.16, "range": 9.0, "radius": 1.0, "damage": 27.0, "root": 1.6},
	],
	"guardian": [
		{"id": "leap", "clip": "LeapSlam", "name": "Salto Esmagador / Crushing Leap", "label": "Salto", "unlock_level": 1, "mana": 20.0,
			"info": "Salta até a mira e esmaga o chão. / Leap to the aim and smash the ground.",
			"cooldown": 11.0, "cast": 0.95, "delay": 0.66, "range": 7.0, "radius": 2.8, "damage": 45.0, "root": 1.0,
			"move": {"time": 0.5, "at": 0.16}},
		{"id": "whirl", "clip": "Whirl", "name": "Redemoinho de Aço / Steel Whirl", "label": "Redemoinho", "unlock_level": 3, "mana": 22.0,
			"info": "Gira golpeando tudo em volta, andando. / Spin through enemies while moving.",
			"cooldown": 9.0, "cast": 1.0, "delay": 0.12, "lock": 0.0, "radius": 2.6, "damage": 13.0, "ticks": 4, "duration": 0.8},
		{"id": "charge", "clip": "Charge", "name": "Investida do Escudo / Shield Charge", "label": "Investida", "unlock_level": 6, "mana": 24.0,
			"info": "Avança com o escudo, derrubando quem estiver no caminho. / Rush forward, knocking enemies down.",
			"cooldown": 10.0, "cast": 0.45, "delay": 0.05, "range": 6.5, "width": 1.0, "damage": 26.0, "root": 0.9, "push": 9.0,
			"move": {"time": 0.38, "at": 0.05}},
		{"id": "warcry", "clip": "WarCry", "name": "Grito de Guerra / War Shout", "label": "Grito", "unlock_level": 10, "mana": 30.0,
			"info": "+30% de dano e metade do dano sofrido para você e aliados. / +30% damage and guard for you and allies.",
			"cooldown": 24.0, "cast": 0.8, "delay": 0.16, "radius": 7.0, "duration": 7.0, "bonus": 0.3},
		{"id": "judgment", "clip": "Judgment", "name": "Julgamento / Judgment", "label": "Julgamento", "unlock_level": 14, "mana": 36.0,
			"info": "Colunas de luz ferem inimigos na mira e curam aliados. / Pillars of light smite foes and heal allies.",
			"cooldown": 20.0, "cast": 1.0, "delay": 0.78, "range": 9.0, "radius": 3.2, "damage": 52.0, "heal": 30.0},
	],
	"ranger": [
		{"id": "rain", "clip": "BowDraw", "name": "Chuva de Flechas / Arrow Rain", "label": "Chuva", "unlock_level": 1, "mana": 24.0,
			"info": "Flechas caem onde você mira. / Arrows rain where you aim.",
			"cooldown": 13.0, "cast": 0.5, "delay": 0.42, "range": 12.0, "radius": 3.0, "damage": 10.0, "ticks": 6, "duration": 1.8, "slow": 0.8},
		{"id": "pierce", "clip": "BowCharge", "name": "Flecha Perfurante / Piercing Arrow", "label": "Perfurar", "unlock_level": 3, "mana": 22.0,
			"info": "Flecha carregada que atravessa tudo em linha. / A charged arrow that pierces everything.",
			"cooldown": 10.0, "cast": 0.8, "delay": 0.7, "range": 15.0, "width": 0.6, "damage": 52.0},
		{"id": "leapshot", "clip": "BowLeap", "name": "Salto em Leque / Leaping Volley", "label": "Leque", "unlock_level": 6, "mana": 20.0,
			"info": "Salta para trás atirando cinco flechas. / Leap back and loose five arrows.",
			"cooldown": 9.0, "cast": 0.6, "delay": 0.22, "range": 10.0, "arc": 56.0, "damage": 15.0,
			"move": {"time": 0.42, "at": 0.03, "distance": 4.5, "sign": -1.0}},
		{"id": "kick", "clip": "BowKick", "name": "Pontapé / Boot", "label": "Pontapé", "unlock_level": 10, "mana": 16.0,
			"info": "Chuta para longe quem chegou perto. / Kick away whoever got close.",
			"cooldown": 7.0, "cast": 0.6, "delay": 0.24, "radius": 2.4, "arc": 120.0, "damage": 20.0, "push": 15.0, "root": 1.1},
		{"id": "blast", "clip": "BowDraw", "name": "Flecha Explosiva / Blast Arrow", "label": "Explosiva", "unlock_level": 14, "mana": 34.0,
			"info": "Flecha que explode e deixa o chão queimando. / An arrow that explodes and leaves fire.",
			"cooldown": 14.0, "cast": 0.55, "delay": 0.38, "flight": 0.4, "range": 12.0, "radius": 2.8, "damage": 40.0, "burn": 6.0, "ticks": 3},
	],
	"necromancer": [
		{"id": "necro_warrior", "clip": "Barrier", "name": "Esqueleto Guerreiro / Skeleton Warrior", "label": "Guerreiro", "unlock_level": 1, "mana": 24.0,
			"info": "Guerreiros provocam e atacam por 8 s. Manter lacaios custa 4 de mana/s pelo grupo inteiro. / Warriors taunt and strike for 8s. All active minions together cost 4 mana/s.",
			"cooldown": 12.0, "cast": 0.65, "delay": 0.32, "lock": 0.25, "range": 6.0, "minion": "warrior"},
		{"id": "soul_drain", "clip": "Beam", "name": "Drenar Alma / Soul Drain", "label": "Drenar", "unlock_level": 3, "mana": 28.0,
			"info": "Feixe sombrio contínuo que fere, cura você e acelera maldições no alvo. / A steady shadow beam that damages, heals you and accelerates curses on targets.",
			"cooldown": 10.0, "cast": 1.5, "delay": 0.24, "duration": 1.2, "tick": 0.24, "range": 10.5, "width": 0.5, "damage": 10.5, "heal": 6.0},
		{"id": "necro_mage", "clip": "CastArea", "name": "Mago Ósseo / Bone Mage", "label": "Mago", "unlock_level": 6, "mana": 28.0,
			"info": "Magos disparam rajadas por 9 s. Manter lacaios custa 4 de mana/s pelo grupo inteiro. / Mages fire bolts for 9s. All active minions together cost 4 mana/s.",
			"cooldown": 14.0, "cast": 0.65, "delay": 0.32, "lock": 0.25, "range": 7.0, "minion": "mage"},
		{"id": "bone_detonate", "clip": "Wave", "name": "Detonação Óssea / Bone Detonation", "label": "Detonar", "unlock_level": 10, "mana": 26.0,
			"info": "Sacrifica o lacaio mais fraco (ou um crânio na mira) numa explosão de ossos e lentidão. / Sacrifices your weakest minion (or a skull at your aim) in an explosion of bone and slow.",
			"cooldown": 11.0, "cast": 0.6, "delay": 0.3, "range": 11.0, "radius": 4.2, "damage": 48.0, "slow": 3.0},
		{"id": "forgotten_army", "clip": "Judgment", "name": "Exército dos Esquecidos / Army of the Forgotten", "label": "Exército", "unlock_level": 14, "mana": 44.0,
			"info": "Invoca 2 guerreiros, 2 magos e uma abominação por 15 s e detona Decomposição. Manutenção de todos os lacaios juntos: 4 mana/s. / Summons 2 warriors, 2 mages and an abomination for 15s and detonates Decay. All active minions together cost 4 mana/s.",
			"cooldown": 26.0, "cast": 0.95, "delay": 0.5, "radius": 8.5, "damage": 28.0},
	],
}


# --- Estilos -----------------------------------------------------------------------
## O estilo diz qual ataque básico, especial (Q), técnica (T) e barra 1 a 5 o herói usa.
## O primeiro de cada classe é o de sempre (CLASSES e CLASS_POWERS); os outros trocam só
## o que está em STYLE_KITS e STYLE_POWERS. Quem usa: GameDirector.style_of.
const CLASS_STYLES := {
	"guardian": ["shield", "dual"], "arcanist": ["ice", "fire", "thunder"], "ranger": ["bow", "guns"], "druid": ["grove", "primal"], "necromancer": ["shadow"],
}
const STYLE_INFO := {
	"shield": {"name": "Espada e Escudo / Sword and Shield", "role": "Defesa: bloqueia e protege o grupo / Defense: blocks and protects the group", "color": Color("#e8c98a")},
	"bow": {"name": "Arco / Bow", "role": "Tiro de longe e armadilhas / Long shots and traps", "color": Color("#a8d97a")},
	"ice": {"name": "Gelo / Ice", "role": "Controle: atrasa e prende / Control: slows and roots", "color": Color("#6fd0ff")},
	"fire": {"name": "Fogo / Fire", "role": "Dano contínuo que se espalha / Burning damage that spreads", "color": Color("#ff9a3c")},
	"dual": {"name": "Duas Espadas / Twin Blades", "role": "Velocidade: Ritmo e contra-corte / Speed: Rhythm and counter-cuts", "color": Color("#a9d4ff")},
	"guns": {"name": "Armas Duplas / Twin Sidearms", "role": "Tiro rápido andando: munição e recarga no tempo / Fast shots on the move: ammo and timed reload", "color": Color("#e8b765")},
	"thunder": {"name": "Raio / Lightning", "role": "Dano rápido que salta entre inimigos / Fast damage that leaps between enemies", "color": Color("#ffe98a")},
	"grove": {"name": "Bosque / Grove", "role": "Espíritos da mata: Tigre, Urso, Águia e Golfinho / Forest spirits: Tiger, Bear, Eagle and Dolphin", "color": Color("#48e58d")},
	"primal": {"name": "Feras Primais / Primal Beasts", "role": "Formas rúnicas ancestrais: Gorila, Elefante, Grifo e Tubarão-Martelo / Ancient runic forms: Gorilla, Elephant, Griffin and Hammerhead", "color": Color("#3ce8ff")},
}
const STYLE_COST := {"essence": 6}
## Tecla H: alterna o jeito de lutar. O Arcanista leva dois elementos a partir deste nível.
const SECOND_ELEMENT_LEVEL := 8
const SWAP_WAIT := 1.0             # segundos entre uma troca e outra
## Duas espadas (estilo "dual"): vale enquanto uma espada estiver na vaga do escudo.
const OFFHAND_LEVEL := 8
const OFFHAND_ITEMS := ["tempered_weapon", "fang_blade", "bone_cleaver", "rift_cleaver", "ember_blade", "frost_blade", "garrison_blade",
	"venom_blade", "sun_blade", "void_blade",
	"tide_blade", "jade_blade", "phoenix_blade", "onyx_blade", "eclipse_blade"]
const OFFHAND_SHARE := 0.35        # parte do bônus de dano da segunda espada que entra
const OFFHAND_PROC := 0.5          # quanto da chance da habilidade ela mantém
const OFFHAND_CALM := 3.0          # segundos fora de combate para trocar de estilo
## Ritmo: cada golpe certeiro acende um ponto; levar um golpe apaga dois.
const RHYTHM_MAX := 5
const RHYTHM_SPEED := 0.05
const RHYTHM_LOSS := 2
const RHYTHM_SECONDS := 4.0
## Contra-corte (botão direito das duas espadas).
const COUNTER_WINDOW := 0.3
const COUNTER_COOLDOWN := 1.6
const COUNTER_DAMAGE := 34.0
const COUNTER_EXPOSED := 0.7       # segundos aberto depois de errar o tempo
const COUNTER_EXPOSED_TAKEN := 1.25
## Armas de mão do Patrulheiro (estilo "guns"): vale enquanto uma receita com "gun" estiver
## na vaga da arma. O tipo da arma muda o tiro comum e quantos tiros cabem.
const GUNS_LEVEL := 8
const GUNS := {
	"pistol": {"ammo": 8, "basic": {"type": "projectile", "range": 8.0, "combo_window": 0.6, "steps": [
		{"damage": 13.5, "time": 0.40, "contact": 0.09, "projectile": "bullet", "speed": 44.0},
		{"damage": 13.5, "time": 0.40, "contact": 0.09, "projectile": "bullet", "speed": 44.0}]}},
	"handbow": {"ammo": 12, "basic": {"type": "projectile", "range": 11.0, "combo_window": 0.6, "steps": [
		{"damage": 7.0, "time": 0.24, "contact": 0.06, "projectile": "quarrel", "speed": 34.0},
		{"damage": 7.0, "time": 0.24, "contact": 0.06, "projectile": "quarrel", "speed": 34.0}]}},
}
const GUN_SIDE := 0.2              # o tiro sai do lado da mão que atirou (m)
## Recarga: apertar o botão direito de novo dentro da faixa termina na hora e carrega tiros.
const RELOAD_SECONDS := 1.2
const RELOAD_ZONE: Array[float] = [0.5, 0.7]
const HOT_SHOTS := 6
const HOT_DAMAGE := 1.3
const ROLL_AMMO := 3
const BREATH_HEAL: Array[float] = [10.0, 8.0]   # técnica: cura fixa e por ponto de Ritmo gasto
## Brasa (marca do fogo): cada marca queima por segundo; quem morre com as três explode.
const EMBER_DPS := 2.0
const EMBER_SECONDS := 4.0
## Fogo em quem está lento (gelo de um aliado): gasta a lentidão e dá este dano a mais.
const THERMAL_SHOCK_DAMAGE := 18.0
const EMBER_BLAST_RADIUS := 2.8
const EMBER_BLAST_DAMAGE := 24.0
## Carga (marca do raio): cada marca posta salta para um vizinho; com três, o próximo
## golpe gasta todas e chama um raio do céu.
const CHARGE_LEAP_RANGE := 4.5
const CHARGE_LEAP_DAMAGE := 5.0
const CHARGE_STRIKE_RADIUS := 1.7
const CHARGE_STRIKE_DAMAGE := 26.0
const CHARGE_STRIKE_ROOT := 0.4
const STYLE_KITS := {
	"dual": {
		"basic": {
			"type": "melee", "range": 2.0, "arc": 130.0, "combo_window": 0.7,
			"steps": [
				{"damage": 11.0, "time": 0.25, "contact": 0.10},
				{"damage": 11.0, "time": 0.25, "contact": 0.10},
				{"damage": 21.0, "time": 0.42, "contact": 0.18, "arc": 220.0, "knockback": 2.4},
			],
		},
		"special": {
			"id": "onslaught", "name": "Rompante / Onslaught", "cooldown": 9.0, "mana": 18.0,
			"radius": 3.4, "taunt": 0.0, "damage": 22.0, "guard": 0.0,
		},
		"technique": {"name": "Fôlego de Batalha / Battle Breath", "label": "Fôlego", "cooldown": 13.0,
			"info": "Gasta todo o Ritmo e cura 10 de vida, mais 8 por ponto. / Spends all Rhythm to heal 10 health, plus 8 per point."},
	},
	"guns": {        # o "basic" vem de GUNS, conforme a arma (kit_for)
		"special": {
			"id": "markshots", "name": "Tiros Marcados / Marked Shots", "label": "Marcados", "cooldown": 9.0, "mana": 18.0,
			"radius": 9.0, "hits": 6, "beat": 0.075, "damage": 20.0,
		},
		"technique": {"name": "Recarga Relâmpago / Quick Load", "label": "Recarga", "cooldown": 10.0,
			"info": "Após rolar: enche a munição e carrega os próximos 6 tiros. / After rolling: fills your ammo and charges the next 6 shots."},
	},
	"thunder": {
		"basic": {
			"type": "projectile", "range": 11.0, "combo_window": 0.75,
			"steps": [
				{"damage": 7.0, "time": 0.31, "contact": 0.09, "projectile": "thunder_bolt", "speed": 24.0},
				{"damage": 7.0, "time": 0.31, "contact": 0.105, "projectile": "thunder_bolt", "speed": 24.0},
				{"damage": 13.5, "time": 0.46, "contact": 0.22, "projectile": "thunder_orb", "speed": 17.0, "splash": 1.8},
			],
		},
		"special": {
			"id": "discharge", "name": "Descarga / Discharge", "cooldown": 9.0, "mana": 24.0,
			"radius": 3.8, "reach": 9.0, "damage": 16.0,
		},
		"technique": {"name": "Passo Estático / Static Step", "label": "Estático", "cooldown": 10.0,
			"info": "Após o lampejo, um choque prende quem ficou onde você estava. / After blinking, a shock roots whoever stood where you were."},
	},
	"fire": {
		"basic": {
			"type": "projectile", "range": 11.0, "combo_window": 0.75,
			"steps": [
				{"damage": 8.0, "time": 0.34, "contact": 0.09, "projectile": "fire_bolt", "speed": 15.0},
				{"damage": 8.0, "time": 0.34, "contact": 0.105, "projectile": "fire_bolt", "speed": 15.0},
				{"damage": 15.0, "time": 0.50, "contact": 0.22, "projectile": "fire_orb", "speed": 12.5, "splash": 1.8},
			],
		},
		"special": {
			"id": "combustion", "name": "Combustão / Combustion", "cooldown": 9.0, "mana": 24.0,
			"radius": 3.8, "damage": 19.0,
		},
		"technique": {"name": "Passo de Brasa / Ember Step", "label": "Brasa", "cooldown": 10.0,
			"info": "Após o lampejo, incendeie o chão que deixou para trás. / After blinking, set fire to the ground you left behind."},
	},
}
const STYLE_POWERS := {
	"dual": [
		{"id": "crosscut", "clip": "DualCross", "name": "Corte Cruzado / Cross Cut", "label": "Cruzado", "unlock_level": 8, "mana": 16.0,
			"info": "Corta em X à frente e põe 2 marcas. / Cut an X ahead and leave 2 marks.",
			"cooldown": 7.0, "cast": 0.5, "delay": 0.21, "range": 3.0, "arc": 130.0, "damage": 38.0, "marks": 2},
		{"id": "bladestep", "clip": "DualDash", "name": "Passo Cortante / Blade Step", "label": "Passo", "unlock_level": 8, "mana": 18.0,
			"info": "Atravessa os inimigos em linha. Se matar, volta a ficar pronto. / Dash through enemies in a line. A kill makes it ready again.",
			"cooldown": 9.0, "cast": 0.42, "delay": 0.1, "range": 6.5, "width": 1.2, "damage": 32.0, "move": {"time": 0.17, "at": 0.1}},
		{"id": "cyclone", "clip": "DualSpin", "name": "Ciclone Duplo / Twin Cyclone", "label": "Ciclone", "unlock_level": 10, "mana": 26.0,
			"info": "Gira andando. Gasta o Ritmo: cada ponto dá um corte a mais. / Spin while moving. Spends Rhythm: each point adds a cut.",
			"cooldown": 11.0, "cast": 1.0, "delay": 0.1, "lock": 0.0, "radius": 2.7, "damage": 13.0, "ticks": 4, "beat": 0.24},
		{"id": "bladethrow", "clip": "DualThrow", "name": "Lâmina Lançada / Thrown Blade", "label": "Lançada", "unlock_level": 14, "mana": 24.0,
			"info": "Arremessa a espada da esquerda: prende o primeiro alvo e corta na volta. / Hurl the left sword: it pins the first target and cuts on the way back.",
			"cooldown": 10.0, "cast": 0.6, "delay": 0.31, "range": 10.0, "width": 0.7, "speed": 24.0, "damage": 40.0, "back": 0.5, "root": 1.5, "pin": 0.3},
		{"id": "bladedance", "clip": "DualDance", "name": "Dança das Lâminas / Blade Dance", "label": "Dança", "unlock_level": 18, "mana": 38.0,
			"info": "Salta entre até 5 inimigos marcados e estoura as marcas. / Leap between up to 5 marked enemies and burst their marks.",
			"cooldown": 18.0, "cast": 1.4, "delay": 0.14, "lock": 0.3, "radius": 9.0, "hits": 5, "beat": 0.24, "damage": 36.0},
	],
	"guns": [
		{"id": "doubletap", "clip": "GunVolley", "name": "Rajada Dupla / Double Tap", "label": "Rajada", "unlock_level": 8, "mana": 18.0,
			"info": "Seis tiros seguidos na mira, andando. Não gasta munição. / Six quick shots at your aim, on the move. Costs no ammo.",
			"cooldown": 8.0, "cast": 0.75, "delay": 0.2, "lock": 0.0, "range": 11.0, "shots": 6, "beat": 0.068, "damage": 11.0, "marks": 2},
		{"id": "ricochet", "clip": "GunBoth", "name": "Ricochete / Ricochet", "label": "Ricochete", "unlock_level": 8, "mana": 20.0,
			"info": "O tiro salta entre 4 inimigos; quem tem marca sofre 50% a mais. / The shot leaps between 4 enemies; marked ones take 50% more.",
			"cooldown": 9.0, "cast": 0.5, "delay": 0.22, "range": 11.0, "leap": 6.0, "hits": 4, "damage": 30.0, "marked": 1.5},
		{"id": "crossfire", "clip": "GunCross", "name": "Deslize Cruzado / Crossfire Slide", "label": "Deslize", "unlock_level": 10, "mana": 22.0,
			"info": "Desliza à frente atirando para os dois lados e termina recarregado. / Slide ahead firing to both sides, and end reloaded.",
			"cooldown": 10.0, "cast": 0.5, "delay": 0.14, "lock": 0.4, "range": 5.0, "reach": 5.0, "shots": 6, "damage": 20.0, "move": {"time": 0.3, "at": 0.1}},
		{"id": "breakshot", "clip": "GunBoth", "name": "Tiro de Quebra / Break Shot", "label": "Quebra", "unlock_level": 14, "mana": 26.0,
			"info": "As duas armas de perto: empurra, interrompe golpes e joga você para trás. / Both barrels up close: pushes, interrupts attacks and kicks you back.",
			"cooldown": 11.0, "cast": 0.5, "delay": 0.23, "range": 4.6, "arc": 64.0, "damage": 62.0, "push": 11.0,
			"move": {"time": 0.16, "at": 0.24, "sign": -1.0, "distance": 1.8}},
		{"id": "deathspin", "clip": "GunSpin", "name": "Giro da Morte / Death Spin", "label": "Giro", "unlock_level": 18, "mana": 36.0,
			"info": "Gira andando e gasta toda a munição nos inimigos em volta. / Spin while moving and spend all your ammo on enemies around you.",
			"cooldown": 18.0, "cast": 1.2, "delay": 0.1, "lock": 0.0, "radius": 8.0, "duration": 1.05, "least": 0.4, "damage": 190.0},
	],
	"thunder": [
		{"id": "thunderclap", "clip": "Comet", "name": "Trovão / Thunderclap", "label": "Trovão", "unlock_level": 1, "mana": 28.0,
			"info": "Um raio cai onde você mira e prende por um instante. / Lightning falls where you aim and briefly roots.",
			"cooldown": 11.0, "cast": 0.7, "delay": 0.45, "range": 12.0, "radius": 2.6, "damage": 40.0, "root": 0.7},
		{"id": "chain", "clip": "Beam", "name": "Corrente / Chain Lightning", "label": "Corrente", "unlock_level": 3, "mana": 30.0,
			"info": "O raio salta por até 6 inimigos e põe Carga em cada um. / Lightning leaps through up to 6 enemies, leaving Charge on each.",
			"cooldown": 9.0, "cast": 0.7, "delay": 0.26, "range": 11.0, "leap": 5.5, "hits": 6, "damage": 25.5, "fade": 0.9},
		{"id": "static", "clip": "Barrier", "name": "Campo Estático / Static Field", "label": "Campo", "unlock_level": 6, "mana": 36.0,
			"info": "Por 6 s, faíscas acertam até 3 inimigos perto de você; metade do dano sofrido por 3 s. / For 6s, sparks strike up to 3 enemies near you; half damage taken for 3s.",
			"cooldown": 18.0, "cast": 0.65, "delay": 0.32, "duration": 6.0, "guard": 3.0, "ticks": 10, "radius": 3.6, "hits": 3, "damage": 7.0},
		{"id": "boltstep", "clip": "Wave", "name": "Passo do Relâmpago / Lightning Step", "label": "Passo", "unlock_level": 10, "mana": 24.0,
			"info": "Vira um raio, atravessa os inimigos à frente e põe Carga. / Become lightning, pass through enemies ahead and leave Charge.",
			"cooldown": 9.0, "cast": 0.4, "delay": 0.1, "range": 7.5, "width": 1.3, "damage": 25.5, "move": {"time": 0.12, "at": 0.1}},
		{"id": "storm", "clip": "Spikes", "name": "Tempestade / Thunderstorm", "label": "Tempest.", "unlock_level": 14, "mana": 40.0,
			"info": "Por 5 s, raios caem sobre os inimigos na área. / For 5s, lightning falls on enemies in the area.",
			"cooldown": 16.0, "cast": 0.7, "delay": 0.4, "range": 10.0, "radius": 5.0, "duration": 5.0, "ticks": 14, "strike": 1.4, "damage": 11.0},
	],
	"fire": [
		{"id": "meteor", "clip": "Comet", "name": "Meteoro / Meteor", "label": "Meteoro", "unlock_level": 1, "mana": 28.0,
			"info": "Cai uma rocha em chamas e o chão fica queimando. / A burning rock falls and the ground keeps burning.",
			"cooldown": 12.0, "cast": 0.8, "delay": 0.55, "range": 11.0, "radius": 3.0, "damage": 38.5, "burn": 6.0, "ticks": 4},
		{"id": "breath", "clip": "Beam", "name": "Sopro de Chamas / Flame Breath", "label": "Sopro", "unlock_level": 3, "mana": 32.0,
			"info": "Cone de fogo à frente que põe Brasa em todos. / A cone of fire that puts Ember on everyone in it.",
			"cooldown": 10.0, "cast": 1.4, "delay": 0.26, "duration": 1.0, "ticks": 5, "range": 6.5, "arc": 56.0, "damage": 8.0},
		{"id": "mantle", "clip": "Barrier", "name": "Manto de Brasas / Ember Mantle", "label": "Manto", "unlock_level": 6, "mana": 36.0,
			"info": "Chamas em volta de você por 6 s ferem quem chega perto; metade do dano sofrido por 3 s. / Flames around you hurt whoever gets close for 6s; half damage taken for 3s.",
			"cooldown": 18.0, "cast": 0.65, "delay": 0.32, "duration": 6.0, "guard": 3.0, "ticks": 8, "radius": 2.6, "damage": 7.0},
		{"id": "flamering", "clip": "Wave", "name": "Anel de Fogo / Ring of Fire", "label": "Anel", "unlock_level": 10, "mana": 24.0,
			"info": "Uma onda de fogo se abre em volta e põe Brasa. / A wave of fire opens around you and leaves Ember.",
			"cooldown": 9.0, "cast": 0.55, "delay": 0.38, "radius": 4.8, "damage": 21.0, "push": 5.0},
		{"id": "firewall", "clip": "Spikes", "name": "Muralha de Fogo / Wall of Fire", "label": "Muralha", "unlock_level": 14, "mana": 38.0,
			"info": "Parede de fogo na mira por 5 s: queima quem atravessa. / A wall of fire at your aim for 5s: burns whoever crosses it.",
			"cooldown": 14.0, "cast": 0.6, "delay": 0.2, "range": 8.0, "length": 7.0, "width": 0.8, "duration": 5.0, "ticks": 10, "damage": 7.0},
	],
}


## O estilo pedido, se a classe o tiver; senão, o primeiro da classe.
static func clean_style(class_id: String, style: String) -> String:
	if class_id == "druid" and DruidData.is_form(style):
		return style
	var styles: Array = CLASS_STYLES.get(class_id, [""])
	return style if styles.has(style) else str(styles[0])


## Espada que pode ir na mão esquerda do Guardião.
static func is_offhand(item_id: String) -> bool:
	return item_id in OFFHAND_ITEMS


## "pistol" ou "handbow"; "" para as outras armas.
static func gun_kind(item_id: String) -> String:
	return str(RECIPES.get(item_id, {}).get("gun", ""))


## class_kit com o tiro comum da arma que está na mão.
## `basics` são os golpes escolhidos para os dois botões do mouse (basics.gd).
static func kit_for(class_id: String, style: String, weapon: String, basics := []) -> Dictionary:
	var kit := class_kit(class_id, style)
	if style == "guns" and class_id == "ranger":
		kit = kit.merged({"basic": GUNS.get(gun_kind(weapon), GUNS["pistol"])["basic"]}, true)
	return Basics.fit(kit, clean_style(class_id, style), basics)


static func class_powers(class_id: String, style := "") -> Array:
	style = clean_style(class_id, style)
	var usual := classic_powers(class_id, style)
	if DruidData.is_form(style) or not ExtraPowers.LIST.has(class_id):
		return usual
	var key := class_id + "/" + style
	if not _all_powers.has(key):
		_all_powers[key] = usual + ExtraPowers.of(class_id, style)
	return _all_powers[key]


static var _all_powers := {}      # "classe/estilo" -> lista pronta


## Só os cinco de fábrica do estilo: é o que a barra traz sozinha.
static func classic_powers(class_id: String, style := "") -> Array:
	style = clean_style(class_id, style)
	if class_id == "druid":
		return DruidData.POWERS[style]
	return STYLE_POWERS.get(style, CLASS_POWERS.get(class_id, []))


static func technique(class_id: String, style := "") -> Dictionary:
	if class_id == "druid" and DruidData.is_form(style):
		return DruidData.KITS[style]["technique"]
	return STYLE_KITS.get(clean_style(class_id, style), {}).get("technique", TECHNIQUES.get(class_id, {}))


const TECHNIQUES := {
	"guardian": {"name": "Bastião / Bastion", "info": "Protege você e aliados atrás do escudo por 3 s. / Protects you and allies behind the shield for 3s.", "cooldown": 13.0},
	"arcanist": {"name": "Passo Glacial / Glacial Step", "info": "Após o lampejo, congele o chão que deixou para trás. / After blinking, freeze the ground you left behind.", "cooldown": 10.0},
	"ranger": {"name": "Disparo de Retorno / Return Shot", "info": "Após rolar, dispare uma flecha potente na direção da mira. / After rolling, fire a powerful arrow where you aim.", "cooldown": 8.0},
	"druid": {"name": "Raízes Protetoras / Warding Roots", "info": "Prende inimigos e restaura vida perto de você. / Roots enemies and heals nearby allies.", "cooldown": 13.0},
	"necromancer": {"name": "Pacto de Ossos / Bone Pact", "info": "Cura você e seus lacaios, prolonga cada invocação em até 5 s no total e atrasa inimigos próximos. / Heals you and your minions, extends each summon by up to 5s total and slows nearby enemies.", "cooldown": 12.0},
}
const HEALTH_POTION_HEAL := 42.0
const MANA_POTION_RESTORE := 50.0
## Quanto cabe na bolsa de cada um: poções e antídoto, e bandagens.
const POTION_CAP := 15
const BANDAGE_CAP := 30
## Todo personagem começa com isto; quem já existia recebe a diferença uma vez só.
const STARTER_KIT := {"health_potion": 5, "mana_potion": 5, "bandage": 5}
## Buff potions: personal bag (survival status), drunk from the backpack (I) or
## from the backpack (I). Effects last BUFF_SECONDS.
const BUFF_POTIONS := {
	"strength": "strength_potion",
	"defense": "defense_potion",
	"regen": "regen_elixir",
	"fire_ward": "fire_ward_potion",
}
const BUFF_SECONDS := 60.0
const REGEN_HPS := 3.0
const FIRE_WARD_TAKEN := 0.55
## Spider venom: damage each second while poisoned (never kills, leaves 1 hp).
const POISON_DPS := 3.0
## Bandage: heals BANDAGE_HEAL over BANDAGE_SECONDS. Antidote: cures venom and
## wards it off for ANTIDOTE_WARD seconds.
const BANDAGE_HEAL := 36.0
const BANDAGE_SECONDS := 6.0
const ANTIDOTE_WARD := 90.0
## First-aid items in the bag, used by Z (antidote when poisoned, else bandage).
const AID_ITEMS := ["antidote", "bandage"]
## Itens da bolsa pessoal, que dá para largar e pegar do chão.
const CONSUMABLES := ["health_potion", "mana_potion", "strength_potion", "defense_potion", "regen_elixir", "fire_ward_potion", "bandage", "antidote"]


static func consumable_cap(item: String) -> int:
	return BANDAGE_CAP if item == "bandage" else POTION_CAP


const STRENGTH_DAMAGE := 1.25
const DEFENSE_TAKEN := 0.7

# --- Races -------------------------------------------------------------------
const RACES := {
	"human": {"name": "Humano / Human", "perk": "Descansa 50% mais rápido na fogueira / Rests 50% faster by a fire", "rest_mult": 1.5},
	"dwarf": {"name": "Anão / Dwarf", "perk": "+1 pedra ou minério por golpe / +1 stone or ore per swing", "stone_bonus": 1, "ore_bonus": 1},
	"elf": {"name": "Elfo / Elf", "perk": "+5% de velocidade / +5% movement speed", "speed_mult": 1.05},
	"orc": {"name": "Orc / Orc", "perk": "+1 madeira por golpe / +1 wood per swing", "wood_bonus": 1},
}

const RESOURCES := {
	# Cai na sacolinha dos bichos; sem limite de estoque.
	"gold": {"name": "Ouro / Gold", "color": Color("#f2b83a")},
	"wood": {"name": "Madeira / Wood", "color": Color("#b47b4e")},
	"stone": {"name": "Pedra / Stone", "color": Color("#a4adba")},
	"essence": {"name": "Essência / Essence", "color": Color("#bc91ed")},
	"hide": {"name": "Pele / Hide", "color": Color("#c89972")},
	"fiber": {"name": "Fibra / Fiber", "color": Color("#a5ae62")},
	"copper": {"name": "Cobre / Copper", "color": Color("#e18a56"), "tool": "stone_pick"},
	"iron": {"name": "Ferro / Iron", "color": Color("#c2c9d1"), "tool": "copper_pick"},
	"crystal": {"name": "Cristal / Crystal", "color": Color("#62d7c6"), "tool": "iron_pick"},
	# Processed at the smith's workbench (RECIPES with "yield"); never gathered.
	"plank": {"name": "Tábua / Plank", "color": Color("#d9a566"), "processed": true},
	"leather": {"name": "Couro / Leather", "color": Color("#9a6440"), "processed": true},
	"cursed_grimoire": {"name": "Grimório Restaurado / Restored Grimoire", "color": Color("#7c4ec4"), "processed": true},
	"beacon_core": {"name": "Cristal de Invocação / Summoning Core", "color": Color("#b85cff"), "processed": true},
	# Creature drops (enemy_killed).
	"meat": {"name": "Carne / Meat", "color": Color("#c4574f"), "drop": true},
	"alpha_fang": {"name": "Presa Alfa / Alpha Fang", "color": Color("#dfe6ee"), "drop": true},
	"goblin_ear": {"name": "Orelha de Goblin / Goblin Ear", "color": Color("#7fb04a"), "drop": true},
	"goblin_fang": {"name": "Presa de Goblin / Goblin Fang", "color": Color("#e6dcc0"), "drop": true},
	"goblin_badge": {"name": "Insígnia Saqueada / Looted Badge", "color": Color("#c9944c"), "drop": true},
	"brute_totem": {"name": "Totem Xamânico / Shamanic Totem", "color": Color("#63b86c"), "drop": true},
	"stolen_supplies": {"name": "Fardo da Vila / Village Bundle", "color": Color("#c49a68"), "drop": true},
	"spider_silk": {"name": "Seda de Aranha / Spider Silk", "color": Color("#e5e9f0"), "drop": true},
	"venom_gland": {"name": "Glândula de Veneno / Venom Gland", "color": Color("#8fd14f"), "drop": true},
	"venom_fang": {"name": "Quelícera Peçonhenta / Venomous Fang", "color": Color("#54e07a"), "drop": true},
	"bog_hide": {"name": "Couro do Brejo / Bog Hide", "color": Color("#68854b"), "drop": true},
	"marsh_amber": {"name": "Pérola de Âmbar / Marsh Amber", "color": Color("#f0ad38"), "drop": true},
	"troll_goo": {"name": "Meleca de Troll / Troll Goo", "color": Color("#9be04a"), "drop": true},
	"slime_gel": {"name": "Geleia de Gosma / Slime Gel", "color": Color("#8fd45a"), "drop": true},
	"slime_core": {"name": "Núcleo de Gosma / Slime Core", "color": Color("#d8e86a"), "drop": true},
	"bone_dust": {"name": "Pó de Osso / Bone Dust", "color": Color("#e8e0c8"), "drop": true},
	"soul_ember": {"name": "Brasa de Alma / Soul Ember", "color": Color("#6ff0b8"), "drop": true},
	"cursed_page": {"name": "Página Amaldiçoada / Cursed Page", "color": Color("#8a5cc7"), "drop": true},
	"crypt_seal": {"name": "Selo da Cripta / Crypt Seal", "color": Color("#8b8fa8"), "drop": true},
	"brass_gear": {"name": "Engrenagem de Latão / Brass Gear", "color": Color("#d4a259"), "drop": true},
	"energy_condenser": {"name": "Condensador de Energia / Energy Condenser", "color": Color("#5cecff"), "drop": true},
	"bat_wing": {"name": "Membrana de Asa / Bat-Wing Membrane", "color": Color("#7c596e"), "drop": true},
	"eyeball_lens": {"name": "Lente de Olho Alado / Winged Eye Lens", "color": Color("#ff6a2b"), "drop": true},
	"molten_stinger": {"name": "Ferrão Incandescente / Molten Stinger", "color": Color("#ff7b1c"), "drop": true},
	"obsidian_scale": {"name": "Escama de Obsidiana / Obsidian Scale", "color": Color("#4a3a3a"), "drop": true},
	"runic_geode": {"name": "Geodo Rúnico / Runic Geode", "color": Color("#a26eff"), "drop": true},
	"rift_shard": {"name": "Fragmento da Fenda / Rift Shard", "color": Color("#79d8ff"), "drop": true},
	"ancient_core": {"name": "Núcleo do Marco / Waystone Core", "color": Color("#ff9e44"), "drop": true},
	"miner_hammer": {"name": "Martelo Perdido de Bruno / Bruno's Lost Hammer", "color": Color("#c88a55"), "drop": true},
	"queen_chitin": {"name": "Coroa de Quitina Real / Royal Chitin Crown", "color": Color("#46c978"), "drop": true},
	"lich_phylactery": {"name": "Filactério Rachado / Cracked Phylactery", "color": Color("#9d6bff"), "drop": true},
	"troll_tusk": {"name": "Presa de Troll / Troll Tusk", "color": Color("#e8dec0"), "drop": true},
	"troll_hide": {"name": "Pele de Troll / Troll Hide", "color": Color("#7f8c4a"), "drop": true},
	"troll_skull": {"name": "Crânio de Troll / Troll Skull", "color": Color("#c8c2a0"), "drop": true},
	# Terras Nevadas.
	"yeti_hide": {"name": "Pele de Yeti / Yeti Hide", "color": Color("#dcebf7"), "drop": true},
	"yeti_tusk": {"name": "Presa de Yeti / Yeti Tusk", "color": Color("#9fd0f2"), "drop": true},
	"walrus_ivory": {"name": "Marfim de Morsa / Walrus Ivory", "color": Color("#f0e4c8"), "drop": true},
	"living_ice": {"name": "Gelo Vivo / Living Ice", "color": Color("#63d8ff"), "drop": true},
	"dragon_scale": {"name": "Escama de Dragão / Dragon Scale", "color": Color("#c92a22"), "drop": true},
	"dragon_fang": {"name": "Presa de Dragão / Dragon Fang", "color": Color("#f0e6cc"), "drop": true},
	"dragon_heart": {"name": "Coração de Dragão / Dragon Heart", "color": Color("#ff541c"), "drop": true},
	# Ingredientes de poção: pescados, colhidos ou de frutas do pomar.
	"fruit": {"name": "Fruta Silvestre / Wild Fruit", "color": Color("#e65b4f")},
	"raw_fish": {"name": "Peixe Cru / Raw Fish", "color": Color("#8fb4c8")},
	"mushroom": {"name": "Cogumelo / Mushroom", "color": Color("#c9a07a")},
	"honey": {"name": "Favo de Mel / Honeycomb", "color": Color("#f1b53c")},
}

## Itens que saíram do jogo com a construção e a comida: num mundo antigo viram isto,
## [recurso, quantos por unidade].
const RETIRED_RESOURCES := {
	"apple": ["fruit", 1], "orange": ["fruit", 1], "pear": ["fruit", 1],
	"grilled_fish": ["raw_fish", 1], "roasted_meat": ["meat", 1], "block": ["stone", 2],
}


static func convert_retired(bag: Dictionary) -> void:
	for old: String in RETIRED_RESOURCES:
		if bag.has(old):
			var into: Array = RETIRED_RESOURCES[old]
			bag[into[0]] = int(bag.get(into[0], 0)) + int(bag[old]) * int(into[1])
			bag.erase(old)


## Fishing: seconds the fish takes to bite, and how long you have to strike.
const FISH_BITE_WAIT := Vector2(2.4, 6.0)
const FISH_STRIKE_WINDOW := 0.95

const SnowMap = preload("res://scripts/world/snow_map.gd")
const Desert = preload("res://scripts/world/desert_map.gd")
const MAP_LANDMARKS := {
	"Portão do Sol / Sun Gate": Desert.LAND_GATE,
	"Ponte / Bridge": Vector3(-45, 0, 4),
	"Bosque / Grove": Vector3(13, 0, 34),
	"Caverna do Ferro / Iron Cave": Vector3(90, 0, -38),
	"Toca do Brejo / Marsh Den": Vector3(-134, 0, 182),
	"Cripta / Crypt": Vector3(2, 0, 134),
	"Pomar / Orchard": Vector3(-105, 0, 4),
	"Vigia / Lookout": Vector3(105, 4.5, -92),
	"Mirante / Lookout": Vector3(32, 0, 21),
	"Ruínas / Ruins": Vector3(28, 2.8, 107),
	"Lagoa / Pond": Vector3(104, 0, 51),
	"Vila / Village": Vector3(-196, 2.6, 4),
	"Baixada / Lowlands": Vector3(40, 0, 192),
	"Brejo / Marsh": Vector3(-108, 0, 214),
	"Ponte Sul / South Bridge": Vector3(-45, 0, 200),
	"Bosque das Brumas / Mistwood": Vector3(-165, 4.4, -182),
	"Torre dos Cristais / Crystal Tower": Vector3(112, 5.2, -187),
	"Abadia das Fitas / Ribbon Abbey": Vector3(-190, 3.4, 110),
	"Moinho dos Ventos / Windmill Hamlet": Vector3(-188, 0.5, 205),
	"Colinas do Bule / Teapot Hills": Vector3(110, 1, 205),
	"Ilha dos Náufragos / Castaway Isle": Vector3(78, 1.7, 394),
	"Passagem Gélida / Frost Pass": Vector3(28, 3.6, -206),
	"Enseada do Naufrágio / Shipwreck Cove": Vector3(-162, 0.7, 314),
	"Acampamento das Marés / Tide Camp": Vector3(-104, 0.7, 306),
	"Mirante dos Rochedos / Sea-Stack Overlook": Vector3(106, 2.6, 321),
	"Mina Desabada / Collapsed Mine": Vector3(38, 0, -36),
	"Vila dos Mineiros (Ruínas) / Miners' Ruins": Vector3(33, 8.5, -100),
}
## Lugares de 2026-12-22, com relevo e mato próprios (scripts/world/far_places.gd).
const FAR_LANDMARKS := ["Bosque das Brumas / Mistwood", "Torre dos Cristais / Crystal Tower", "Abadia das Fitas / Ribbon Abbey", "Moinho dos Ventos / Windmill Hamlet", "Colinas do Bule / Teapot Hills", "Ilha dos Náufragos / Castaway Isle", "Passagem Gélida / Frost Pass", "Enseada do Naufrágio / Shipwreck Cove", "Acampamento das Marés / Tide Camp", "Mirante dos Rochedos / Sea-Stack Overlook", "Mina Desabada / Collapsed Mine", "Vila dos Mineiros (Ruínas) / Miners' Ruins"]

## Playable world rectangle on X/Z (walls sit just outside). The west strip
## beyond x = -160 holds the village (expanded 2026-12-10).
## 2026-12-15: o mundo cresceu 120 m para o sul (Baixada do Sul, níveis 8–10).
const WORLD_MIN := Vector2(-280, -250)
const WORLD_MAX := Vector2(240, 510)
## Legacy symmetric extents of the original map (east/north/south unchanged).
const WORLD_HALF_EXTENTS := Vector2(160, 150)
const VILLAGE_CENTER := Vector3(-196, 2.6, 4)


## True when `flat` (x, z) lies inside the world shrunk by `margin` metres.
static func in_world(flat: Vector2, margin := 0.0) -> bool:
	if Desert.holds(flat.x):
		var local := (flat - Desert.CENTER).abs()
		return local.x < Desert.PLAY.x-margin and local.y < Desert.PLAY.y-margin
	if SnowMap.holds(flat.y):
		return SnowMap.in_play(flat, margin)
	return flat.x > WORLD_MIN.x + margin and flat.x < WORLD_MAX.x - margin and flat.y > WORLD_MIN.y + margin and flat.y < WORLD_MAX.y - margin

const WAYSTONE_CENTER := Vector3(28, 2.8, 118.8)

## Estas espécies andam em dupla; os encontros de dia voltam depois de um tempo.
const WILD_PACK_KINDS := ["goblin", "slime", "wolf", "boar", "spider", "marsh_toad", "frost_slime", "frost_wolf"]
## Bando de dia já cheio: estes não ganham reforço à noite, que segue do mesmo tamanho.
const WILD_DAY_CROWD := {"slime": 3, "frost_slime": 3, "goblin_dark": 2, "zoifly": 2}
## À noite os bandos soltos crescem e ficam mais agressivos: percebem de mais longe,
## correm mais, voltam a atacar mais cedo e até três batem juntos. Chefes, cavernas e
## as ruínas ficam de fora.
const NIGHT_EXTRA_PACK := 1       # bandos (WILD_PACK_KINDS); era 2: a noite enchia demais (usuário, 22/12)
const NIGHT_EXTRA_LONE := 1       # os demais, menos os solitários
const NIGHT_EXTRA_CLEARANCE := 13.0   # reforço não nasce na cara do jogador
const NIGHT_AGGRO := 1.5
const NIGHT_SPEED := 1.12
const NIGHT_RECOVER := 0.7
const NIGHT_ATTACKERS := 3
## O tempo corre desde a morte, com ou sem gente por perto (usuário, 26/12: esperava o Yeti no covil e
## ele nunca voltava, porque a presença do jogador reiniciava a contagem).
const WILD_RESPAWN_TIME := 120.0
const WILD_BOSS_RESPAWN_TIME := 600.0   # dragões; quem tem "respawn" em ENEMIES segue o próprio tempo
const RESPAWN_CLEARANCE := 13.0         # ninguém renasce na cara do jogador
const RESPAWN_BOSS_CLEARANCE := 16.0
## Raio de ativação dos encontros terrestres. Um pouco maior que o raio de
## perseguição para que as rotas tenham presença antes de o jogador chegar ao
## centro do encontro.
const WILD_ACTIVATION_RADIUS := 42.0
const LAIR_ACTIVATION_RADIUS := 170.0   # dono de covil (dragão): já está lá, e voando, antes de alguém chegar

const WILD_ENCOUNTERS := [
	# Zona 1 — Arredores da Vila & Pomar (Nv. 1–3, logo saindo pelo portão leste da Vila)
	{"kind": "slime", "pos": Vector3(-152, 0, 10), "at_night": false},
	{"kind": "slime", "pos": Vector3(-144, 0, -10), "at_night": false},
	{"kind": "wolf", "pos": Vector3(-136, 0, 22), "at_night": false},
	{"kind": "wolf", "pos": Vector3(-122, 0, 14), "at_night": false},
	{"kind": "boar", "pos": Vector3(-110, 0, 34), "at_night": false},
	{"kind": "goblin", "pos": Vector3(-118, 0, -18), "at_night": false},
	{"kind": "slime", "pos": Vector3(-106, 0, 18), "at_night": false},
	{"kind": "goblin", "pos": Vector3(-92, 0, -8), "at_night": false},
	# Zona 2 — Ponte, Clareira Antiga, Bosque & Lagoa (Nv. 3–6)
	{"kind": "boar", "pos": Vector3(6, 0, 28), "at_night": false},
	{"kind": "wolf", "pos": Vector3(17, 0, 48), "at_night": false},
	{"kind": "zoifly", "pos": Vector3(28, 0, 44), "at_night": false},
	{"kind": "boar", "pos": Vector3(40, 0, 46), "at_night": false},
	{"kind": "boar", "pos": Vector3(-30, 0, -16), "at_night": false},
	{"kind": "goblin", "pos": Vector3(29, 0, -14), "at_night": false},
	{"kind": "spider", "pos": Vector3(38, 0, -40), "at_night": false},
	{"kind": "spider", "pos": Vector3(-55, 0, 12), "at_night": false},
	{"kind": "wolf", "pos": Vector3(6, 0, -11), "at_night": true},
	{"kind": "wolf", "pos": Vector3(-22, 0, 9), "at_night": true},
	{"kind": "goblin", "pos": Vector3(22, 0, -11), "at_night": true},
	{"kind": "goblin", "pos": Vector3(-18, 0, 24), "at_night": true},
	{"kind": "spider", "pos": Vector3(-56, 0, 27), "at_night": true},
	{"kind": "boar", "pos": Vector3(-54, 0, 78), "at_night": false, "far": true},
	{"kind": "goblin", "pos": Vector3(19, 0, 90), "at_night": false},
	{"kind": "spider", "pos": Vector3(51, 0, 125), "at_night": true},
	{"kind": "boar", "pos": Vector3(88, 0, 49), "at_night": false},
	{"kind": "goblin_dark", "pos": Vector3(113, 0, -102), "at_night": true},
	# Baixada do Sul (níveis 8–10)
	{"kind": "boar", "pos": Vector3(58, 0, 160), "at_night": false},
	{"kind": "hood_raider", "pos": Vector3(22, 0, 178), "at_night": false},
	{"kind": "goblin_dark", "pos": Vector3(30, 0, 206), "at_night": false},
	{"kind": "spider", "pos": Vector3(-20, 0, 214), "at_night": false},
	{"kind": "spider", "pos": Vector3(-96, 0, 226), "at_night": true},
	{"kind": "skeleton_mage", "pos": Vector3(-72, 0, 196), "at_night": true},
	{"kind": "goblin", "pos": Vector3(96, 0, 210), "at_night": false},
	{"kind": "goblin_dark", "pos": Vector3(118, 0, 180), "at_night": true},
	# Bandos de dia em volta do acampamento, para sempre ter o que caçar.
	# Covil do Dragão Vermelho, numa clareira no fundo sul da Baixada.
	{"kind": "red_dragon", "pos": Vector3(-14, 0, 234), "at_night": false},
	{"kind": "slime", "pos": Vector3(26, 0, 10), "at_night": false},
	{"kind": "marsh_toad", "pos": Vector3(-28, 0, 32), "at_night": false},
	{"kind": "goblin", "pos": Vector3(-30, 0, -28), "at_night": false},
	{"kind": "slime", "pos": Vector3(-10, 0, -32), "at_night": false},
	{"kind": "goblin", "pos": Vector3(16, 0, -32), "at_night": false},
	# Orchard slimes ooze around the clearing by day.
	{"kind": "slime", "pos": Vector3(12, 0, 34), "at_night": false},
	{"kind": "slime", "pos": Vector3(-26, 0, -22), "at_night": false},
	{"kind": "slime", "pos": Vector3(36, 0, -30), "at_night": false},
	# Skeleton mages haunt the edge of the Waystone Ruins (28, 0, 107), outside the guardian fight.
	{"kind": "skeleton_mage", "pos": Vector3(8, 0, 94), "at_night": false},
	{"kind": "skeleton_mage", "pos": Vector3(44, 0, 92), "at_night": true},
	{"kind": "hood_raider", "pos": Vector3(86, 0, 134), "at_night": false},
	{"kind": "hood_raider", "pos": Vector3(132, 0, 176), "at_night": true},
	{"kind": "skeleton_mage", "pos": Vector3(-48, 0, 30), "at_night": true},
	# Mecawolves prowl the cave ridge and ruined outskirts.
	{"kind": "mecawolf", "pos": Vector3(48, 0, -28), "at_night": false},
	{"kind": "mecawolf", "pos": Vector3(96, 0, -82), "at_night": false},
	{"kind": "mecawolf", "pos": Vector3(20, 0, 82), "at_night": true},
	# Zoiflies hover over the pond, cave approaches and night woods.
	{"kind": "zoifly", "pos": Vector3(92, 0, 56), "at_night": false},
	{"kind": "zoifly", "pos": Vector3(32, 0, -34), "at_night": false},
	{"kind": "zoifly", "pos": Vector3(-38, 0, 18), "at_night": true},
	# Scorpion foxes stalk the rocky ridges and ruins outskirts.
	{"kind": "scorpion_fox", "pos": Vector3(62, 0, -45), "at_night": false},
	{"kind": "scorpion_fox", "pos": Vector3(88, 0, -78), "at_night": false},
	{"kind": "scorpion_fox", "pos": Vector3(36, 0, 74), "at_night": true},
	# Sapos-espinho habitam o Brejo Sul e as margens da Lagoa.
	{"kind": "marsh_toad", "pos": Vector3(-114, 0, 198), "at_night": false},
	{"kind": "marsh_toad", "pos": Vector3(-86, 0, 212), "at_night": false},
	{"kind": "marsh_toad", "pos": Vector3(112, 0, 44), "at_night": false},
	# Golens de cristal guardam a Encosta Norte, a Caverna do Ferro e as Ruínas do Marco.
	{"kind": "crystal_golem", "pos": Vector3(82, 0, -54), "at_night": false},
	{"kind": "crystal_golem", "pos": Vector3(116, 0, -76), "at_night": false},
	{"kind": "boar", "pos": Vector3(64, 0, -68), "at_night": false},
	{"kind": "crystal_golem", "pos": Vector3(98, 0, -40), "at_night": false},
	{"kind": "crystal_golem", "pos": Vector3(124, 0, -96), "at_night": false},
	{"kind": "crystal_golem", "pos": Vector3(18, 0, 102), "at_night": false},
	{"kind": "crystal_golem", "pos": Vector3(38, 0, 114), "at_night": false},
	{"kind": "skeleton_mage", "pos": Vector3(24, 0, 126), "at_night": false},
	{"kind": "crystal_golem", "pos": Vector3(46, 0, 96), "at_night": false},
	# Povoamento extra das rotas e clareiras antes vazias (Oeste, Norte, Leste e Sul).
	{"kind": "slime", "pos": Vector3(-162, 0, -24), "at_night": false},
	{"kind": "boar", "pos": Vector3(-134, 0, -34), "at_night": false},
	{"kind": "goblin", "pos": Vector3(-108, 0, -44), "at_night": false},
	{"kind": "spider", "pos": Vector3(-84, 0, 26), "at_night": false},
	{"kind": "slime", "pos": Vector3(-70, 0, -22), "at_night": false},
	{"kind": "goblin", "pos": Vector3(-44, 0, -48), "at_night": false},
	{"kind": "spider", "pos": Vector3(-90, 0, -75), "at_night": false},
	{"kind": "wolf", "pos": Vector3(-52, 0, -82), "at_night": false},
	{"kind": "goblin", "pos": Vector3(-14, 0, -76), "at_night": false},
	{"kind": "zoifly", "pos": Vector3(24, 0, -72), "at_night": false},
	{"kind": "tiger", "pos": Vector3(72, 0, 12), "at_night": false, "solo": true},
	{"kind": "boar", "pos": Vector3(92, 0, 16), "at_night": false, "solo": true},
	{"kind": "marsh_toad", "pos": Vector3(108, 0, 18), "at_night": false},
	{"kind": "spider", "pos": Vector3(124, 0, 72), "at_night": false},
	{"kind": "goblin", "pos": Vector3(78, 0, 96), "at_night": false},
	{"kind": "goblin_dark", "pos": Vector3(64, 0, 134), "at_night": false},
	{"kind": "wolf", "pos": Vector3(-126, 0, 86), "at_night": false},
	{"kind": "tiger", "pos": Vector3(-122, 0, 108), "at_night": false, "solo": true},
	{"kind": "spider", "pos": Vector3(-92, 0, 118), "at_night": false},
	{"kind": "marsh_toad", "pos": Vector3(-54, 0, 132), "at_night": false},
	{"kind": "marsh_toad", "pos": Vector3(-130, 0, 154), "at_night": false},
	{"kind": "skeleton_mage", "pos": Vector3(-64, 0, 168), "at_night": false},
	{"kind": "goblin_dark", "pos": Vector3(10, 0, 148), "at_night": false},
	{"kind": "scorpion_fox", "pos": Vector3(84, 0, 168), "at_night": false},
	{"kind": "tiger", "pos": Vector3(74, 0, 182), "at_night": false, "solo": true},
	{"kind": "crystal_golem", "pos": Vector3(-42, 0, 204), "at_night": false},
	{"kind": "spider", "pos": Vector3(44, 0, 188), "at_night": false},
	{"kind": "mecawolf", "pos": Vector3(74, 0, 220), "at_night": false},
	# Espreitadores da fenda vagam à noite perto das Ruínas e da Baixada.
	{"kind": "rift_wraith", "pos": Vector3(18, 0, 118), "at_night": true},
	{"kind": "rift_wraith", "pos": Vector3(-36, 0, 148), "at_night": true},
	{"kind": "rift_wraith", "pos": Vector3(54, 0, 184), "at_night": true},
	# Presença leve nas bordas e nas rotas longas. São encontros solo para
	# preencher o mapa sem criar uma parede contínua de combate.
	{"kind": "slime", "pos": Vector3(-150, 0, -70), "at_night": false, "solo": true},
	{"kind": "wolf", "pos": Vector3(-118, 0, -104), "at_night": false, "solo": true},
	{"kind": "goblin", "pos": Vector3(-68, 0, -112), "at_night": false, "solo": true},
	{"kind": "spider", "pos": Vector3(-8, 0, -108), "at_night": false, "solo": true},
	{"kind": "mecawolf", "pos": Vector3(54, 0, -116), "at_night": false, "solo": true},
	{"kind": "goblin_dark", "pos": Vector3(112, 0, -118), "at_night": true, "solo": true},
	{"kind": "spider", "pos": Vector3(142, 0, -72), "at_night": false, "solo": true},
	{"kind": "slime", "pos": Vector3(-154, 0, -50), "at_night": false, "solo": true},
	{"kind": "boar", "pos": Vector3(-154, 0, 68), "at_night": false, "solo": true},
	{"kind": "goblin", "pos": Vector3(-150, 0, 116), "at_night": false, "solo": true},
	{"kind": "marsh_toad", "pos": Vector3(142, 0, 4), "at_night": false, "solo": true},
	{"kind": "spider", "pos": Vector3(146, 0, 116), "at_night": false, "solo": true},
	{"kind": "goblin_dark", "pos": Vector3(142, 0, 154), "at_night": false, "solo": true},
	{"kind": "mecawolf", "pos": Vector3(142, 0, 208), "at_night": false, "solo": true},
	{"kind": "marsh_toad", "pos": Vector3(-148, 0, 246), "at_night": false, "solo": true},
	{"kind": "skeleton_mage", "pos": Vector3(-92, 0, 252), "at_night": true, "solo": true},
	{"kind": "crystal_golem", "pos": Vector3(50, 0, 252), "at_night": false, "solo": true},
	{"kind": "scorpion_fox", "pos": Vector3(112, 0, 252), "at_night": false, "solo": true},
	{"kind": "mecawolf", "pos": Vector3(145, 0, 236), "at_night": false, "solo": true},
	{"kind": "zoifly", "pos": Vector3(-148, 0, 92), "at_night": false, "solo": true},
	{"kind": "zoifly", "pos": Vector3(98, 0, -120), "at_night": false, "solo": true},
	{"kind": "spider", "pos": Vector3(140, 0, 28), "at_night": false, "solo": true},
	{"kind": "goblin", "pos": Vector3(112, 0, 118), "at_night": false, "solo": true},
	{"kind": "marsh_toad", "pos": Vector3(-112, 0, 134), "at_night": false, "solo": true},
	{"kind": "tiger", "pos": Vector3(116, 0, 142), "at_night": true, "solo": true},
	{"kind": "marsh_toad", "pos": Vector3(-18, 0, 252), "at_night": false, "solo": true},
	# Lugares novos do norte e do oeste. Sempre no fim: o índice identifica o encontro.
	{"kind": "wolf", "pos": Vector3(-136, 0, -134), "at_night": false, "far": true},
	{"kind": "spider", "pos": Vector3(-184, 0, -166), "at_night": false, "far": true},
	{"kind": "zoifly", "pos": Vector3(-146, 0, -184), "at_night": false, "far": true},
	{"kind": "skeleton_mage", "pos": Vector3(-184, 0, -204), "at_night": true, "far": true},
	{"kind": "scorpion_fox", "pos": Vector3(126, 0, -148), "at_night": false, "far": true},
	{"kind": "crystal_golem", "pos": Vector3(92, 0, -176), "at_night": false, "far": true},
	{"kind": "crystal_golem", "pos": Vector3(135, 0, -192), "at_night": false, "far": true},
	{"kind": "rift_wraith", "pos": Vector3(105, 0, -162), "at_night": true, "far": true},
	{"kind": "skeleton_mage", "pos": Vector3(-208, 0, 126), "at_night": false, "far": true},
	{"kind": "hood_raider", "pos": Vector3(-168, 0, 122), "at_night": false, "far": true},
	{"kind": "rift_wraith", "pos": Vector3(-190, 0, 126), "at_night": true, "far": true},
	# Estrada norte rumo à Passagem Gélida (quadrante vazio entre Cachoeira e Torre).
	{"kind": "scorpion_fox", "pos": Vector3(30, 0, -152), "at_night": false, "solo": true, "far": true},
	{"kind": "crystal_golem", "pos": Vector3(24, 0, -178), "at_night": false, "solo": true, "far": true},
	# Terras Nevadas: ao longo das trilhas; o dragão de gelo guarda o Lago Espelhado.
	{"kind": "frost_slime", "pos": Vector3(-17, 0, -777), "at_night": false, "far": true},
	{"kind": "frost_slime", "pos": Vector3(31, 0, -781), "at_night": false, "far": true},
	{"kind": "frost_slime", "pos": Vector3(61, 0, -813), "at_night": false, "far": true},
	{"kind": "frost_slime", "pos": Vector3(71, 0, -866), "at_night": false, "far": true},
	{"kind": "frost_wolf", "pos": Vector3(-35, 0, -797), "at_night": false, "far": true},
	{"kind": "frost_wolf", "pos": Vector3(54, 0, -792), "at_night": false, "far": true},
	{"kind": "frost_wolf", "pos": Vector3(-62, 0, -880), "at_night": false, "far": true},
	{"kind": "frost_sabertooth", "pos": Vector3(70, 0, -926), "at_night": false, "far": true},
	{"kind": "frost_owl", "pos": Vector3(-28, 0, -968), "at_night": false, "far": true},
	{"kind": "frost_wolf", "pos": Vector3(-26, 0, -761), "at_night": true, "far": true},
	{"kind": "frost_sabertooth", "pos": Vector3(-54, 0, -916), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_sabertooth", "pos": Vector3(40, 0, -966), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_sabertooth", "pos": Vector3(64, 0, -846), "at_night": true, "solo": true, "far": true},
	{"kind": "frost_dragon", "pos": Vector3(18, 0, -834), "at_night": false, "far": true},
	# Yeti nos Picos de Gelo, morsas na Enseada Turquesa, corujas na mata, elementais no planalto e no Arco Partido.
	{"kind": "frost_yeti", "pos": Vector3(6, 0, -962), "at_night": false, "far": true},
	{"kind": "frost_walrus", "pos": Vector3(96, 0, -775), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_walrus", "pos": Vector3(74, 0, -821), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_walrus", "pos": Vector3(113, 0, -831), "at_night": false, "solo": true, "far": true},
	# Ursos-polares perto da água: a margem do rio, a encosta a leste dele e a praia norte da Enseada; à noite um ronda o Forte Caído.
	{"kind": "frost_bear", "pos": Vector3(-28, 0, -856), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_bear", "pos": Vector3(104, 0, -744), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_bear", "pos": Vector3(40, 0, -890), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_bear", "pos": Vector3(-62, 0, -786), "at_night": true, "solo": true, "far": true},
	{"kind": "frost_owl", "pos": Vector3(-72, 0, -902), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_owl", "pos": Vector3(-88, 0, -800), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_owl", "pos": Vector3(102, 0, -918), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_owl", "pos": Vector3(-100, 0, -762), "at_night": true, "solo": true, "far": true},
	{"kind": "frost_elemental", "pos": Vector3(-46, 0, -954), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_elemental", "pos": Vector3(84, 0, -884), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_elemental", "pos": Vector3(88, 0, -966), "at_night": true, "solo": true, "far": true},
	# Vazios preenchidos em 2026-12-23, quando os lobos deixaram de estar em todo canto.
	{"kind": "slime", "pos": Vector3(-90, 0, 66), "at_night": false, "far": true},
	{"kind": "slime", "pos": Vector3(-18, 0, 66), "at_night": false, "far": true},
	{"kind": "zoifly", "pos": Vector3(-36, 0, -146), "at_night": false, "far": true},
	{"kind": "goblin", "pos": Vector3(-89, 0, -148), "at_night": false, "far": true},
	{"kind": "marsh_toad", "pos": Vector3(-162, 0, 192), "at_night": false, "far": true},
	{"kind": "boar", "pos": Vector3(-66, 0, 256), "at_night": false, "far": true},
	{"kind": "goblin", "pos": Vector3(-24, 0, 168), "at_night": false, "far": true},
	{"kind": "scorpion_fox", "pos": Vector3(140, 0, -36), "at_night": false, "solo": true, "far": true},
	{"kind": "mecawolf", "pos": Vector3(66, 0, -148), "at_night": false, "solo": true, "far": true},
	# O tigre que fareja o varal do Ivaro: a primeira caçada da neve fica perto do acampamento, no nível de quem chega.
	{"kind": "frost_sabertooth", "pos": Vector3(64, 0, -752), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_sabertooth", "pos": Vector3(12, 0, -898), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_owl", "pos": Vector3(-114, 0, -934), "at_night": false, "solo": true, "far": true},
	{"kind": "frost_elemental", "pos": Vector3(30, 0, -928), "at_night": false, "solo": true, "far": true},
	# Guarda-eco em volta do Santuário da Aurora, à noite; "after" = só depois dessa missão entregue.
	{"kind": "echo_guard", "pos": Vector3(-48, 0, -949), "at_night": true, "solo": true, "far": true, "after": "snow_wall"},
	{"kind": "echo_guard", "pos": Vector3(-68, 0, -950), "at_night": true, "solo": true, "far": true, "after": "snow_wall"},
	{"kind": "echo_guard", "pos": Vector3(-54, 0, -932), "at_night": true, "solo": true, "far": true, "after": "snow_wall"},
	{"kind": "echo_guard", "pos": Vector3(-36, 0, -962), "at_night": true, "solo": true, "far": true, "after": "snow_wall"},
	{"kind": "echo_guard", "pos": Vector3(-58, 0, -906), "at_night": true, "solo": true, "far": true, "after": "snow_wall"},
	{"kind": "echo_guard", "pos": Vector3(-20, 0, -974), "at_night": true, "solo": true, "far": true, "after": "snow_wall"},
	# Azhar. A chegada e o mercado ficam livres. O encontro do norte é único.
	{"kind":"sun_scarab","pos":Vector3(-710,0,56),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_scarab","pos":Vector3(-735,0,48),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-690,0,48),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_scarab","pos":Vector3(-678,0,39),"at_night":false,"solo":true,"far":true},
	{"kind":"azhar_warden","pos":Vector3(-661,0,26),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-661.7,0,4.28),"at_night":false,"solo":true,"far":true},
	{"kind":"azhar_warden","pos":Vector3(-663,0,-24),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-687,0,-32),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_scarab","pos":Vector3(-726,0,9),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-731,0,-12),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_scarab","pos":Vector3(-781,0,-14),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-790,0,-42),"at_night":false,"solo":true,"far":true},
	{"kind":"azhar_warden","pos":Vector3(-764,0,-51),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_devourer","pos":Vector3(-720,0,-43),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_mummy","pos":Vector3(-740,0,-57),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_mummy","pos":Vector3(-696,0,-49),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_mummy","pos":Vector3(-669,0,-9),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_mummy","pos":Vector3(-729,0,-25),"at_night":false,"solo":true,"far":true},
	# Cantos sem trilha: quem os vê já saiu do caminho, e o caminho fora do mapa dá na miragem.
	{"kind":"glass_basilisk","pos":Vector3(-795,0,70),"at_night":false,"solo":true,"far":true},
	{"kind":"glass_basilisk","pos":Vector3(-812,0,-20),"at_night":false,"solo":true,"far":true},
	{"kind":"glass_basilisk","pos":Vector3(-632,0,-80),"at_night":false,"solo":true,"far":true},
	{"kind":"bone_vulture","pos":Vector3(-775,0,82),"at_night":false,"solo":true,"far":true},
	{"kind":"bone_vulture","pos":Vector3(-682,0,-66),"at_night":false,"solo":true,"far":true},
	{"kind":"bone_vulture","pos":Vector3(-625,0,-8),"at_night":false,"solo":true,"far":true},
	{"kind":"mirage_djinn","pos":Vector3(-686,0,88),"at_night":false,"solo":true,"far":true},
	{"kind":"mirage_djinn","pos":Vector3(-625,0,14),"at_night":false,"solo":true,"far":true},
	{"kind":"mirage_djinn","pos":Vector3(-815,0,-80),"at_night":false,"solo":true,"far":true},
	# Deserto de fora (desert_map.gd, segunda leva). Sempre no fim: o salvamento guarda a posição na lista.
	{"kind":"dune_scorpion","pos":Vector3(-836,0,-76),"at_night":false,"solo":true,"far":true},
	{"kind":"bone_vulture","pos":Vector3(-862,0,-72),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_mummy","pos":Vector3(-840,0,-112),"at_night":false,"solo":true,"far":true},
	{"kind":"glass_basilisk","pos":Vector3(-604,0,-78),"at_night":false,"solo":true,"far":true},
	{"kind":"glass_basilisk","pos":Vector3(-584,0,-120),"at_night":false,"solo":true,"far":true},
	{"kind":"mirage_djinn","pos":Vector3(-622,0,-126),"at_night":false,"solo":true,"far":true},
	{"kind":"azhar_warden","pos":Vector3(-588,0,-28),"at_night":false,"solo":true,"far":true},
	{"kind":"azhar_warden","pos":Vector3(-576,0,24),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_mummy","pos":Vector3(-768,0,-116),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_mummy","pos":Vector3(-734,0,-130),"at_night":false,"solo":true,"far":true},
	{"kind":"azhar_warden","pos":Vector3(-712,0,-114),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_scarab","pos":Vector3(-822,0,30),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_scarab","pos":Vector3(-640,0,112),"at_night":false,"solo":true,"far":true},
	{"kind":"bone_vulture","pos":Vector3(-604,0,92),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-592,0,56),"at_night":false,"solo":true,"far":true},
	{"kind":"sun_scarab","pos":Vector3(-696,0,112),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-782,0,112),"at_night":false,"solo":true,"far":true},
	{"kind":"mirage_djinn","pos":Vector3(-852,0,-24),"at_night":false,"solo":true,"far":true},
	{"kind":"bone_vulture","pos":Vector3(-690,0,-98),"at_night":false,"solo":true,"far":true},
	{"kind":"glass_basilisk","pos":Vector3(-850,0,112),"at_night":false,"solo":true,"far":true},
	{"kind":"dune_scorpion","pos":Vector3(-622,0,-62),"at_night":false,"solo":true,"far":true},
]

# --- Creatures ---------------------------------------------------------------
# body: [frente, trás] em metros: bicho comprido. O corpo que os golpes do herói acertam é uma
# cápsula com esse eixo e a largura de radius (sem isso, um círculo de raio radius).
# attack.shape: "circle" (radius, offset ahead), "cone" (range, angle) or
# "line" (length, width). "echo" é a segunda etapa do golpe: zonas que estouram depois, cada uma com
# aviso próprio (fan = fileiras para a frente, ring = anéis, rain = chuva em volta do alvo, chase =
# uma de cada vez onde o alvo estiver); damage é fração do golpe e "poison", o veneno da zona.
# "follow" é um golpe emendado: sai "follow_at" segundos (0.3) depois do primeiro, se o alvo estiver ao alcance.
# "under_hp": só abaixo dessa vida.
# windup is how long the ground warning is shown.
const RECOVERY_DAMAGE_MULT := 1.25
## Marcas: cada acerto do combo básico põe uma no inimigo; o especial (Q), a
## armadilha e a flecha da técnica do Patrulheiro estouram todas de uma vez.
const MARK_MAX := 3
const MARK_SECONDS := 8.0
const MARK_BURST_DAMAGE := 10.0
const LUNGE_TIME := 0.24
const RAMP_HEIGHT := 3.2
const RAMP_LENGTH := 6.0
const BUILDER_LOOKOUT := Vector3(32, 0, 21)

const ENEMIES := {
	"sun_scarab": {
		"name":"Escaravelho Solar / Sun Scarab","health":1500.0,"speed":3.98,"radius":.74,"fixed_level":15,
		"aggro":10.0,"prefers_structures":false,"essence":3,"xp":24,"gold":22,"respawn":55.0,
		"attacks":[
			{"shape":"line","length":7.2,"width":1.7,"windup":.87,"recover":1.12,"damage":100.0,"trigger":6.5,"lunge":true,"lunge_time":.45,"cue":"charge",
			 "follow":{"shape":"cone","angle":145.0,"range":2.8,"trigger":2.55,"windup":.47,"recover":1.3,"damage":75.0,"cue":"sweep"}},
			{"shape":"cone","range":2.65,"angle":106.0,"windup":.59,"recover":.91,"damage":80.0,"trigger":2.4,"cue":"sweep"},
			{"shape":"circle","radius":1.35,"offset":1.5,"windup":.86,"recover":1.05,"damage":61.0,"trigger":8.2,"min_reach":2.4,"every":8.0,"cue":"slam",
			 "echo":{"fx":"sunball","pattern":"fan","spread":.0,"count":1,"rows":5,"from":3.0,"step":1.5,"radius":1.05,"delay":.30,"gap":.19,"damage":1.1}}]},
	"dune_scorpion": {
		"name":"Escorpião das Dunas / Dune Scorpion","health":1750.0,"speed":4.31,"radius":.85,"fixed_level":16,
		"aggro":12.0,"prefers_structures":false,"essence":4,"xp":30,"gold":28,"respawn":65.0,
		"attacks":[
			{"shape":"cone","range":3.1,"angle":127.0,"windup":.58,"recover":.81,"damage":102.0,"trigger":2.9,"cue":"sweep"},
			{"shape":"circle","radius":1.92,"offset":2.18,"windup":.94,"recover":1.36,"damage":122.0,"trigger":3.65,"poison":8.0,"cue":"venom",
			 "echo":{"fx":"venom","pattern":"fan","spread":85.,"from":4.4,"count":3,"radius":1.18,"delay":.72,"damage":.6,"poison":4.}},
			{"shape":"cone","range":3.2,"angle":74.0,"windup":.72,"recover":.45,"damage":64.0,"trigger":3.0,"every":9.0,"key":"pinca","cue":"sweep","root":.75,
			 "follow":{"shape":"circle","radius":1.35,"offset":2.1,"windup":.88,"recover":1.5,"damage":112.0,"trigger":3.9,"poison":6.0,"cue":"venom"}}]},
	"azhar_warden": {
		"name":"Vigia de Azhar / Azhar Warden","health":2300.0,"speed":4.02,"radius":.75,"fixed_level":17,
		"aggro":13.0,"prefers_structures":false,"essence":5,"xp":40,"gold":38,"respawn":80.0,
		"attacks":[
			{"shape":"line","length":6.3,"width":1.63,"windup":.86,"recover":1.18,"damage":133.0,"trigger":5.3,"lunge":true,"cue":"charge",
			 "follow":{"shape":"circle","radius":3.25,"offset":.0,"windup":.67,"recover":1.35,"damage":96.0,"trigger":3.25,"cue":"slam"}},
			{"shape":"cone","range":3.7,"angle":134.0,"windup":.75,"recover":.98,"damage":110.0,"trigger":3.4,"cue":"sweep"},
			{"shape":"circle","radius":2.0,"offset":.0,"windup":.98,"recover":1.35,"damage":84.0,"trigger":6.6,"every":9.0,"cue":"slam",
			 "echo":{"fx":"sunspear","pattern":"ring","rows":3,"count":6,"from":2.9,"step":1.45,"radius":.82,"delay":.42,"gap":.26,"damage":.9}}]},
	"sun_mummy": {
		"name":"Múmia do Sol / Sun Mummy","health":1850.0,"speed":3.4,"radius":.63,"fixed_level":18,
		"aggro":13.,"keep_distance":5.4,"prefers_structures":false,"essence":6,"xp":46,"gold":40,"respawn":72.,
		"attacks":[
			{"shape":"line","length":11.,"width":1.55,"windup":.89,"recover":1.22,"damage":121.0,"trigger":10.3,"cue":"aim","fx":"soul_bolt",
			 "follow":{"shape":"cone","angle":124.,"range":3.5,"trigger":3.15,"windup":.62,"recover":1.34,"damage":102.0,"cue":"sweep"}},
			{"shape":"circle","radius":2.8,"windup":1.15,"recover":1.65,"damage":112.0,"trigger":10.,"cue":"quake","every":7.,
			 "echo":{"fx":"wraps","pattern":"cage","from":3.25,"count":5,"radius":1.22,"delay":.92,"gap":.55,"damage":.84}},
			{"shape":"line","length":10.,"width":1.74,"windup":.81,"recover":1.58,"damage":110.0,"trigger":9.7,"under_hp":.55,"cue":"aim","fx":"soul_bolt",
			 "echo":{"fx":"wraps","pattern":"chase","count":3,"radius":1.56,"delay":.91,"gap":.47,"damage":.72}}]},
	"bone_vulture": {
		"name":"Abutre-Rei / King Vulture","health":1600.0,"speed":4.75,"radius":.72,"fixed_level":16,
		"aggro":14.0,"prefers_structures":false,"essence":4,"xp":33,"gold":30,"respawn":70.0,
		"attacks":[
			{"shape":"line","length":8.4,"width":1.7,"windup":.92,"recover":1.25,"damage":112.0,"trigger":7.6,"min_reach":2.6,"lunge":true,"lunge_time":.42,"cue":"charge"},
			{"shape":"cone","range":2.9,"angle":118.0,"windup":.60,"recover":.95,"damage":86.0,"trigger":2.6,"cue":"sweep"},
			{"shape":"circle","radius":1.9,"offset":.0,"windup":1.02,"recover":1.45,"damage":89.0,"trigger":10.0,"every":8.5,"cue":"slam",
			 "echo":{"fx":"plumes","pattern":"rain","count":7,"from":4.2,"radius":1.05,"delay":.80,"gap":.17,"damage":.85}}]},
	"glass_basilisk": {
		"name":"Basilisco de Vidro / Glass Basilisk","health":2300.0,"speed":3.9,"radius":.92,"fixed_level":17,
		"aggro":12.0,"prefers_structures":false,"essence":5,"xp":42,"gold":38,"respawn":80.0,
		"attacks":[
			{"shape":"line","length":5.6,"width":1.7,"windup":.80,"recover":1.10,"damage":127.0,"trigger":5.0,"min_reach":2.2,"lunge":true,"lunge_time":.36,"cue":"charge"},
			{"shape":"circle","radius":2.5,"offset":.6,"windup":.82,"recover":1.15,"damage":102.0,"trigger":2.7,"cue":"slam"},
			{"shape":"cone","range":5.4,"angle":66.0,"windup":1.10,"recover":1.60,"damage":65.0,"trigger":5.2,"every":9.5,"key":"olhar","cue":"sweep","root":.75,
			 "echo":{"fx":"glass","pattern":"fan","spread":44.0,"count":3,"rows":3,"from":2.7,"step":1.75,"radius":.92,"delay":.98,"gap":.20,"damage":1.5}}]},
	"mirage_djinn": {
		"name":"Djinn Renegado / Renegade Djinn","health":2600.0,"speed":4.25,"radius":.70,"fixed_level":18,
		"aggro":13.0,"prefers_structures":false,"essence":7,"xp":55,"gold":50,"respawn":95.0,
		"attacks":[
			{"shape":"cone","range":3.6,"angle":128.0,"windup":.66,"recover":.72,"damage":118.0,"trigger":3.3,"cue":"sweep",
			 "follow":{"shape":"circle","radius":3.1,"offset":.0,"windup":.78,"recover":1.4,"damage":112.0,"trigger":3.4,"cue":"slam"}},
			{"shape":"line","length":7.4,"width":1.6,"windup":.84,"recover":1.2,"damage":128.0,"trigger":6.6,"min_reach":2.8,"lunge":true,"lunge_time":.34,"cue":"charge"},
			{"shape":"circle","radius":2.3,"offset":.0,"windup":1.0,"recover":1.5,"damage":90.0,"trigger":10.0,"every":8.0,"cue":"quake",
			 "echo":{"fx":"dustdevil","pattern":"chase","count":4,"radius":1.25,"delay":.86,"gap":.42,"damage":.9}}]},
	"dune_devourer": {
		"name":"Devorador das Areias / Sand Devourer","health":26000.0,"speed":4.48,"radius":1.75,"fixed_level":22,"party_health":.35,
		"aggro":18.5,"turn_rate":4.7,"prefers_structures":false,"essence":48,"xp":460,"gold":220,"respawn":300.0,"boss":true,"lair":true,
		"weight":{"accel":10.,"brake":16.,"spin":3.5,"spin_accel":17.,"pause":[.16,.51],"pause_fury":[.03,.25],"room":3.6},
		"fury_at":.5,
		"fury":{"fury":true,"shape":"circle","radius":5.75,"offset":0.,"windup":1.41,"recover":.92,"damage":119.0,"trigger":99.,"anim":"roar","cue":"quake",
		 "echo":{"fx":"geyser","pattern":"ring","rows":2,"count":8,"from":6.8,"step":2.65,"radius":1.47,"delay":.86,"gap":.38,"damage":.72}},
		"attacks":[
			{"shape":"cone","range":5.4,"angle":128.0,"windup":1.02,"recover":1.21,"damage":168.0,"trigger":4.8,"anim":"bite","cue":"sweep"},
			{"shape":"line","length":12.,"width":3.2,"windup":1.27,"recover":1.52,"damage":189.0,"trigger":11.5,"lunge":true,"lunge_time":.64,"anim":"pounce","cue":"charge",
			 "echo":{"fx":"geyser","pattern":"trail","count":5,"radius":1.55,"delay":.84,"gap":.09,"damage":.55}},
			{"shape":"circle","radius":4.3,"windup":1.28,"recover":1.69,"damage":160.0,"trigger":7.5,"anim":"tail","cue":"quake","echo":{"fx":"geyser","pattern":"ring","rows":1,"count":8,"from":6.3,"step":0.0,"radius":1.42,"delay":.76,"gap":.06,"damage":.63}},
			{"shape":"circle","radius":3.6,"windup":1.56,"recover":1.94,"damage":142.0,"trigger":15.,"anim":"rain","cue":"quake","under_hp":.5,"echo":{"fx":"geyser","pattern":"rain","count":9,"from":5.5,"radius":1.54,"delay":.88,"gap":.2,"damage":.73}},
			{"shape":"circle","radius":3.1,"range":13.0,"windup":1.15,"recover":1.7,"damage":177.0,"trigger":13.0,"min_reach":4.5,"anim":"dive","dive":true,"dive_time":.85,"dive_height":.0,"cue":"slam","every":9.0}]},
	"waystone_sentinel": {
		"name": "Sentinela do Marco / Waystone Sentinel", "health": 310.0, "speed": 2.85, "radius": 1.13,
		"aggro": 19.0, "boss": true,
		"attacks": [
			{"shape": "cone", "range": 4.45, "angle": 106.0, "windup": 0.88, "recover": 0.82, "damage": 23.0, "trigger": 3.7, "cue": "sweep"},
			{"shape": "line", "length": 8.2, "width": 2.1, "windup": 1.12, "recover": 0.82, "damage": 28.0, "trigger": 7.0, "cue": "rupture"},
			{"shape": "circle", "radius": 3.45, "windup": 1.25, "recover": 1.15, "damage": 32.0, "trigger": 2.85, "cue": "quake"},
		],
		"rupture": {"shape": "circle", "radius": 5.15, "windup": 1.35, "recover": 1.20, "damage": 37.0, "trigger": 4.65, "cue": "quake"},
	},
	"wolf": {
		"name": "Lobo / Wolf", "health": 58.0, "speed": 5.2, "radius": 0.55, "body": [0.5, 0.4],
		"aggro": 14.0, "prefers_structures": false, "essence": 1,
		"attacks": [
			{"shape": "cone", "range": 2.65, "angle": 100.0, "windup": 0.48, "recover": 0.62, "damage": 20.0, "trigger": 2.3, "cue": "sweep"},
			{"shape": "line", "length": 5.0, "width": 1.5, "windup": 0.65, "recover": 0.9, "damage": 26.0, "trigger": 4.6, "lunge": true, "cue": "charge", "follow": {"shape": "cone", "range": 2.65, "angle": 100.0, "windup": 0.42, "recover": 0.75, "damage": 16.0, "trigger": 3.2, "cue": "sweep"}},
			# Uivo: a matilha por perto corre mais e volta a atacar mais cedo.
			{"harmless": true, "shape": "circle", "radius": 1.0, "windup": 0.85, "recover": 0.55, "damage": 0.0, "trigger": 9.0, "min_reach": 2.6, "every": 13.0, "anim": "howl", "cue": "howl", "call": {"reach": 14.0, "seconds": 6.0}},
		],
	},
	"boar": {
		"name": "Javali / Boar", "health": 84.0, "speed": 4.4, "radius": 0.68, "body": [0.4, 0.3],
		"aggro": 12.0, "prefers_structures": false, "essence": 2,
		"attacks": [
			{"shape": "circle", "radius": 2.65, "windup": 0.84, "recover": 0.96, "damage": 23.0, "trigger": 2.4, "cue": "quake", "offset": 0.0},
			{"shape": "line", "length": 7.6, "width": 1.6, "windup": 0.82, "recover": 1.1, "damage": 31.0, "trigger": 7.0, "min_reach": 2.5, "lunge": true, "lunge_time": 0.42, "cue": "charge",
				# Fúria do javali: errou, vira e arranca de novo, até três vezes.
				"follow": {"shape": "line", "length": 6.6, "width": 1.6, "windup": 0.52, "recover": 1.1, "damage": 22.0, "trigger": 7.5, "lunge": true, "lunge_time": 0.36, "cue": "charge",
					"follow": {"shape": "line", "length": 6.0, "width": 1.6, "windup": 0.48, "recover": 1.5, "damage": 18.0, "trigger": 7.5, "lunge": true, "lunge_time": 0.33, "cue": "charge"}}},
		],
	},
	"tiger": {
		"name": "Tigre / Tiger", "health": 165.0, "speed": 5.8, "radius": 0.86, "body": [0.75, 0.45],
		"aggro": 17.0, "prefers_structures": false, "essence": 3,
		"attacks": [
			{"shape": "cone", "range": 3.4, "angle": 115.0, "windup": 0.54, "recover": 0.68, "damage": 35.0, "trigger": 2.9, "cue": "sweep"},
			{"shape": "circle", "radius": 2.05, "range": 6.2, "windup": 0.93, "recover": 1.18, "damage": 44.0, "trigger": 5.4, "min_reach": 2.4, "dive": true, "dive_time": 0.27, "dive_height": 1.55, "cue": "slam"},
		],
	},
	"goblin": {
		"name": "Goblin Batedor / Goblin Scout", "tint": Color(1.06, 1.24, 1.0), "health": 78.0, "speed": 4.0, "radius": 0.5,
		"aggro": 9.0, "prefers_structures": true, "essence": 1,
		"attacks": [
			{"shape": "circle", "radius": 1.65, "offset": 1.15, "windup": 0.58, "recover": 0.65, "damage": 24.0, "trigger": 2.1, "cue": "slam"},
			{"shape": "cone", "range": 3.2, "angle": 145.0, "windup": 0.74, "recover": 0.87, "damage": 19.0, "trigger": 2.8, "cue": "sweep", "follow": {"shape": "circle", "radius": 1.2, "offset": 1.3, "windup": 0.52, "recover": 0.88, "damage": 13.0, "trigger": 2.45, "cue": "slam"}},
			# Bomba de pavio: cai aos pés do herói e explode pouco depois.
			{"harmless": true, "shape": "circle", "radius": 1.0, "windup": 0.6, "recover": 0.9, "damage": 24.0, "trigger": 7.0, "min_reach": 2.8, "every": 4.5, "cue": "bomb", "echo": {"fx": "bomb", "pattern": "chase", "count": 1, "radius": 1.55, "delay": 1.15, "damage": 1.0}},
		],
	},
	# Goblin Bruto: o mesmo bicho em verde escuro, maior e bem mais forte. O goblin
	# comum é o verde claro. "base" aponta para o modelo e para as regras do goblin.
	"goblin_dark": {
		"base": "goblin", "name": "Goblin Bruto / Goblin Brute", "health": 150.0, "speed": 3.6, "radius": 0.62,
		"aggro": 10.0, "prefers_structures": true, "essence": 2, "scale": 1.22, "tint": Color(0.42, 0.6, 0.48),
		"attacks": [
			{"shape": "circle", "radius": 1.9, "offset": 1.3, "windup": 0.62, "recover": 0.7, "damage": 36.0, "trigger": 2.3, "cue": "slam"},
			{"shape": "cone", "range": 3.6, "angle": 150.0, "windup": 1.0, "recover": 1.0, "damage": 48.0, "trigger": 3.0, "cue": "sweep"},
			{"shape": "circle", "radius": 1.7, "offset": 1.3, "windup": 0.85, "recover": 1.1, "damage": 34.0, "trigger": 6.4, "cue": "slam", "echo": {"fx": "rock", "pattern": "fan", "rows": 3, "count": 1, "from": 3.6, "step": 1.7, "spread": 0.0, "radius": 1.0, "delay": 0.28, "gap": 0.2, "damage": 0.6}},
		],
	},
	"hood_raider": {
		"name": "Saqueador Encapuzado / Hooded Raider", "health": 115.0, "speed": 4.2, "radius": 0.52,
		"aggro": 12.0, "prefers_structures": false, "essence": 2,
		"attacks": [
			{"shape": "cone", "range": 2.9, "angle": 115.0, "windup": 0.55, "recover": 0.7, "damage": 27.0, "trigger": 2.5, "cue": "sweep"},
			{"shape": "line", "length": 4.5, "width": 1.2, "windup": 0.75, "recover": 0.85, "damage": 34.0, "trigger": 3.7, "lunge": true, "cue": "charge"},
			# Armadilhas de urso no caminho do herói: ficam no chão e prendem quem pisar.
			{"harmless": true, "shape": "circle", "radius": 1.0, "windup": 0.62, "recover": 0.7, "damage": 18.0, "trigger": 7.5, "min_reach": 2.4, "every": 9.0, "cue": "trap", "trap": {"count": 3, "from": 1.7, "radius": 0.62, "arm": 0.55, "seconds": 9.0, "root": 1.3}},
		],
	},
	"spider": {
		"name": "Aranha Peçonhenta / Venom Spider", "health": 82.0, "speed": 4.8, "radius": 0.72, "scale": 1.18,
		"aggro": 14.0, "prefers_structures": false, "essence": 2,
		"attacks": [
			# Teia: pouco dano, mas prende os pés. A esquiva solta.
			{"shape": "line", "length": 7.4, "width": 1.15, "windup": 0.72, "recover": 0.7, "damage": 9.0, "trigger": 6.8, "min_reach": 2.6, "root": 1.25, "fx": "web_shot", "cue": "aim"},
			{"shape": "line", "length": 5.8, "width": 1.6, "windup": 0.65, "recover": 0.8, "damage": 24.0, "trigger": 4.8, "lunge": true, "poison": 8.0, "cue": "charge"},
			{"shape": "circle", "radius": 2.6, "windup": 0.78, "recover": 0.9, "damage": 19.0, "trigger": 2.3, "poison": 10.0, "cue": "venom", "echo": {"fx": "venom", "pattern": "ring", "rows": 1, "count": 6, "from": 3.7, "step": 0.0, "radius": 1.0, "delay": 0.45, "gap": 0.0, "damage": 0.5, "poison": 4.0}},
		],
	},
	# Small, weak and common (the first enemy of the day): spits acid (line,
	# poisons) from a short distance and hops onto its target (lunge).
	"slime": {
		"name": "Gosma do Pomar / Orchard Slime", "health": 40.0, "speed": 2.6, "radius": 0.45,
		"aggro": 10.0, "prefers_structures": false, "essence": 1,
		"attacks": [
			{"shape": "circle", "radius": 2.25, "offset": 0.0, "windup": 0.86, "recover": 0.98, "damage": 12.0, "trigger": 2.1, "cue": "venom", "pool": {"fx": "gel", "spots": "self", "radius": 2.1, "seconds": 4.5, "tick": 0.6, "damage": 0.2, "slow": 0.8}},
			{"shape": "line", "length": 3.6, "width": 1.4, "windup": 0.6, "recover": 0.9, "damage": 13.0, "trigger": 3.3, "lunge":true, "cue": "charge", "pool": {"fx": "gel", "spots": "path", "count": 3, "radius": 0.85, "seconds": 3.5, "tick": 0.6, "damage": 0.2, "slow": 0.8}, "min_reach": 2.2},
		],
	},
	# Ranged caster: keeps keep_distance from its target, hurls a soul-fire bolt
	# (line) and opens a grave under the target (circle ahead, poisons). "fx"
	# picks the spell effect in enemy._rpc_spell_fx. Lives near the Waystone
	# Ruins and comes through the rifts from the second night.
	"skeleton_mage": {
		"name": "Mago Esqueleto / Skeleton Mage", "health": 70.0, "speed": 3.3, "radius": 0.5,
		"aggro": 16.0, "prefers_structures": false, "essence": 2, "keep_distance": 5.5,
		"attacks": [
			{"shape": "line", "length": 9.5, "width": 1.3, "windup": 0.9, "recover": 0.7, "damage": 19.0, "trigger": 8.5, "fx": "soul_bolt", "cue": "aim"},
			{"shape": "circle", "radius": 2.1, "offset": 5.0, "windup": 1.15, "recover": 0.9, "damage": 15.0, "trigger": 7.0, "poison": 7.0, "fx": "grave_burst", "cue": "grave", "echo": {"fx": "bone", "pattern": "chase", "count": 2, "radius": 1.1, "delay": 0.6, "gap": 0.55, "damage": 0.7}},
		],
	},
	# Armored biomechanical werewolf: heavy melee bruiser with cyan arc-claw cleave
	# and an overcharged lunge. Drops brass gears and energy condensers.
	"mecawolf": {
		"name": "Lobo Mecânico / Mecawolf", "health": 135.0, "speed": 4.6, "radius": 0.85, "body": [0.1, 0.0],
		"aggro": 15.0, "prefers_structures": false, "essence": 3,
		"attacks": [
			{"shape": "cone", "range": 3.1, "angle": 125.0, "windup": 0.62, "recover": 0.72, "damage": 21.0, "trigger": 2.7, "fx": "arc_slash", "cue": "sweep", "echo": {"fx": "arc", "pattern": "fan", "rows": 2, "count": 2, "spread": 65.0, "from": 2.9, "step": 1.45, "radius": 0.8, "delay": 0.52, "gap": 0.21, "damage": 0.38}},
			{"shape": "line", "length": 6.0, "width": 1.6, "windup": 0.78, "recover": 0.92, "damage": 32.0, "trigger": 5.2, "lunge": true, "fx": "arc_slash", "cue": "charge", "echo": {"fx": "arc", "pattern": "ring", "rows": 1, "count": 5, "from": 2.4, "step": 0.0, "radius": 0.95, "delay": 0.42, "gap": 0.0, "damage": 0.45}},
		],
	},
	# Flying bat-winged eyeball: hovers at mid-range, fires a searing crimson eye beam
	# (line projectile) and swoops in with a quick lunge.
	"zoifly": {
		"name": "Olho Alado / Zoifly", "health": 52.0, "speed": 4.8, "radius": 0.45,
		"aggro": 15.5, "prefers_structures": false, "essence": 2, "keep_distance": 4.8,
		"attacks": [
			{"shape": "line", "length": 8.5, "width": 1.0, "windup": 0.72, "recover": 0.68, "damage": 16.0, "trigger": 7.8, "fx": "eye_beam", "cue": "beam", "follow": {"shape": "line", "length": 8.5, "width": 1.0, "windup": 0.5, "recover": 0.8, "damage": 11.0, "trigger": 8.2, "fx": "eye_beam", "cue": "beam"}},
			# Colado nele: bate as asas e joga o herói longe. De longe: o raio varre o chão de lado a lado.
			{"shape": "circle", "radius": 2.0, "offset": 0.0, "windup": 0.62, "recover": 0.82, "damage": 11.0, "trigger": 1.9, "cue": "slam", "shove": 3.4},
			{"harmless": true, "shape": "line", "length": 6.5, "width": 1.0, "windup": 0.7, "recover": 1.5, "damage": 17.0, "trigger": 6.8, "every": 7.0, "cue": "beam", "echo": {"fx": "eye_sweep", "pattern": "sweep", "rows": 2, "count": 7, "spread": 92.0, "from": 3.0, "step": 2.2, "radius": 1.05, "delay": 0.4, "gap": 0.13, "damage": 1.0}},
		],
	},
	# Fast volcanic ambush predator: obsidian-scaled fox with a blazing scorpion
	# tail. Lashes with molten venom (cone) and pounces in a fiery arc (lunge).
	"scorpion_fox": {
		"name": "Raposa-Escorpião / Scorpion Fox", "health": 92.0, "speed": 5.4, "radius": 0.55, "body": [0.2, 0.2],
		"aggro": 15.0, "prefers_structures": false, "essence": 2,
		"attacks": [
			{"shape": "circle", "radius": 1.65, "offset": 4.15, "windup": 0.83, "recover": 0.85, "damage": 21.0, "trigger": 5.0, "cue": "slam", "min_reach": 2.55, "fx": "flame_sting", "echo": {"fx": "flame", "pattern": "chase", "count": 1, "radius": 1.15, "delay": 0.72, "damage": 0.48}},
			{"shape": "line", "length": 5.6, "width": 1.45, "windup": 0.68, "recover": 0.84, "damage": 26.0, "trigger": 5.0, "lunge": true, "fx": "flame_sting", "cue": "charge"},
		],
	},
	# Guardiões das cavernas (um por galeria; "cave" diz qual baú destrancam).
	"cave_troll": {
		"base": "troll", "name": "Troll Minerador / Miner Troll", "health": 430.0, "speed": 3.0, "radius": 1.15,
		"aggro": 14.0, "prefers_structures": false, "essence": 6, "xp": 130, "boss": true, "cave": "ferro",
		"scale": 0.66, "tint": Color(0.86, 0.74, 0.62),
		"attacks": [
			{"shape": "circle", "radius": 2.7, "offset": 1.3, "windup": 1.05, "recover": 0.95, "damage": 28.0, "trigger": 2.9, "cue": "slam"},
			# Desabamento: pisa com tudo e o teto da mina cai em volta do herói.
			{"shape": "circle", "radius": 2.9, "windup": 1.2, "recover": 1.5, "damage": 24.0, "trigger": 9.0, "every": 7.0, "cue": "quake", "echo": {"fx": "stone", "pattern": "rain", "count": 9, "from": 5.0, "radius": 1.3, "delay": 0.95, "gap": 0.2, "damage": 0.85}},
			{"shape": "cone", "range": 3.5, "angle": 150.0, "windup": 0.9, "recover": 0.85, "damage": 22.0, "trigger": 2.8, "cue": "sweep"},
		],
	},
	"cave_queen": {
		"base": "spider", "name": "Rainha do Brejo / Marsh Queen", "health": 560.0, "speed": 3.8, "radius": 1.25,
		"aggro": 14.0, "prefers_structures": false, "essence": 8, "xp": 180, "boss": true, "cave": "brejo",
		"scale": 2.1, "tint": Color(0.62, 0.86, 0.55),
		"attacks": [
			{"shape": "line", "length": 7.0, "width": 2.3, "windup": 0.85, "recover": 0.9, "damage": 34.0, "trigger": 6.0, "lunge": true, "poison": 9.0, "cue": "charge"},
			# Chuva de ovos: cospe os sacos para o alto e eles estouram em peçonha.
			{"shape": "circle", "radius": 3.2, "windup": 1.0, "recover": 1.3, "damage": 24.0, "trigger": 8.5, "poison": 8.0, "cue": "venom", "echo": {"fx": "egg", "pattern": "rain", "count": 9, "from": 5.2, "radius": 1.3, "delay": 0.95, "gap": 0.17, "damage": 0.65, "poison": 5.0}},
			{"shape": "line", "length": 9.0, "width": 2.2, "windup": 0.9, "recover": 0.6, "damage": 14.0, "trigger": 8.2, "min_reach": 3.0, "root": 1.4, "fx": "web_shot", "cue": "aim"},
		],
	},
	"cave_lich": {
		"base": "skeleton_mage", "name": "Senhor das Ossadas / Bone Lord", "health": 620.0, "speed": 3.0, "radius": 0.85,
		"aggro": 16.0, "prefers_structures": false, "essence": 10, "xp": 240, "boss": true, "cave": "cripta",
		"scale": 1.55, "tint": Color(0.75, 0.62, 0.98), "keep_distance": 5.0,
		"attacks": [
			{"shape": "line", "length": 11.0, "width": 1.9, "windup": 0.95, "recover": 0.75, "damage": 30.0, "trigger": 9.5, "fx": "soul_bolt", "cue": "aim"},
			{"shape": "circle", "radius": 3.1, "offset": 5.0, "windup": 1.15, "recover": 0.9, "damage": 26.0, "trigger": 7.5, "poison": 8.0, "fx": "grave_burst", "cue": "grave", "echo": {"fx": "bone", "pattern": "fan", "rows": 4, "count": 3, "from": 3.0, "step": 1.9, "spread": 46.0, "radius": 1.05, "delay": 0.5, "gap": 0.2, "damage": 0.6}},
			# Jaula de ossos: fecha em volta do herói e por último estoura no meio.
			{"harmless": true, "shape": "circle", "radius": 1.0, "windup": 0.85, "recover": 1.4, "damage": 26.0, "trigger": 10.0, "every": 6.5, "cue": "cage", "echo": {"fx": "bone", "pattern": "cage", "count": 9, "from": 2.6, "radius": 0.95, "delay": 0.85, "gap": 0.75, "damage": 0.8}},
		],
	},
	# Masmorra do Forte Caído: a guarnição que congelou de pé (tools/blender/fort_guard.py). Números em rascunho.
	"frost_guard": {
		"base": "hood_raider", "model": "frost_guard", "name": "Soldado Congelado / Frozen Soldier", "health": 210.0, "speed": 3.7, "radius": 0.55,
		"aggro": 13.0, "prefers_structures": false, "xp": 28, "essence": 3, "scale": 1.12,
		"attacks": [
			{"shape": "cone", "range": 3.0, "angle": 115.0, "windup": 0.60, "recover": 0.75, "damage": 33.0, "trigger": 2.6, "cue": "sweep"},
			{"shape": "line", "length": 4.8, "width": 1.3, "windup": 0.78, "recover": 0.95, "damage": 41.0, "trigger": 4.0, "lunge": true, "cue": "charge"},
		],
	},
	# Guarda-eco (missão "Vermelho é Aviso"): a guarnição que Malrik chamou. Poder próprio: o golpe se
	# repete sozinho no mesmo lugar, dado pelo eco que ficou para trás. Vida e dano já são os do nível 16.
	"echo_guard": {
		"base": "hood_raider", "model": "frost_guard", "name": "Guarda-Eco / Echo Guard", "health": 1350.0, "speed": 3.7, "radius": 0.55,
		"aggro": 14.0, "prefers_structures": false, "essence": 4, "xp": 40, "gold": 16, "scale": 1.12, "tint": Color(1.25, 0.84, 1.1), "fixed_level": 16,
		"cries": ["Onde está o rei?", "O rei chama.", "Não o seu. O outro."],
		"attacks": [
			{"shape": "cone", "range": 3.0, "angle": 115.0, "windup": 0.62, "recover": 1.0, "damage": 94.0, "trigger": 2.6, "cue": "sweep", "echo": {"fx": "echo_blade", "pattern": "fan", "rows": 1, "count": 3, "from": 1.9, "spread": 88.0, "radius": 1.05, "delay": 1.0, "damage": 0.7}},
			{"shape": "line", "length": 5.2, "width": 1.3, "windup": 0.8, "recover": 1.15, "damage": 110.0, "trigger": 4.6, "lunge": true, "cue": "charge", "echo": {"fx": "echo_blade", "pattern": "trail", "count": 4, "radius": 0.95, "delay": 0.95, "gap": 0.09, "damage": 0.6}},
		],
	},
	"frost_chaplain": {
		"base": "skeleton_mage", "name": "Capelão Congelado / Frozen Chaplain", "health": 140.0, "speed": 3.2, "radius": 0.5,
		"aggro": 16.0, "prefers_structures": false, "xp": 20, "essence": 3, "keep_distance": 5.5, "tint": Color(0.56, 0.80, 1.0),
		"attacks": [
			{"shape": "line", "length": 9.5, "width": 1.3, "windup": 0.92, "recover": 0.75, "damage": 26.0, "trigger": 8.5, "fx": "ice_shards", "cue": "aim"},
			{"shape": "circle", "radius": 2.0, "offset": 5.0, "windup": 1.15, "recover": 0.95, "damage": 23.0, "trigger": 7.0, "cue": "grave", "echo": {"fx": "spikes", "pattern": "chase", "count": 2, "radius": 1.1, "delay": 0.6, "gap": 0.55, "damage": 0.7}},
		],
	},
	# Vida e dano já são os do nível 12.
	"frost_commander": {
		"base": "hood_raider", "model": "frost_commander", "name": "Comandante Congelado / Frozen Commander", "health": 5000.0, "speed": 3.5, "radius": 1.0,
		"aggro": 20.0, "prefers_structures": false, "essence": 16, "xp": 230, "gold": 90, "boss": true, "cave": "forte",
		"scale": 1.62, "fixed_level": 12, "turn_rate": 6.0,
		"attacks": [
			{"shape": "cone", "range": 4.8, "angle": 140.0, "windup": 0.78, "recover": 0.8, "damage": 72.0, "trigger": 4.0, "cue": "sweep", "echo": {"fx": "spikes", "pattern": "fan", "rows": 2, "count": 3, "from": 5.6, "step": 2.1, "spread": 60.0, "radius": 1.15, "delay": 0.34, "gap": 0.22, "damage": 0.45}},
			{"shape": "line", "length": 9.0, "width": 2.2, "windup": 0.95, "recover": 1.1, "damage": 80.0, "trigger": 8.4, "lunge": true, "lunge_time": 0.55, "cue": "charge"},
			{"shape": "circle", "radius": 3.0, "offset": 2.2, "windup": 1.0, "recover": 1.05, "damage": 88.0, "trigger": 4.4, "cue": "slam", "echo": {"fx": "spikes", "pattern": "chase", "count": 5, "radius": 1.30, "delay": 0.6, "gap": 0.42, "damage": 0.5}},
			{"shape": "circle", "radius": 3.6, "windup": 1.25, "recover": 1.5, "damage": 62.0, "trigger": 11.0, "cue": "quake", "under_hp": 0.6, "echo": {"fx": "spikes", "pattern": "ring", "rows": 2, "count": 7, "from": 4.6, "step": 2.4, "radius": 1.20, "delay": 0.45, "gap": 0.34, "damage": 0.55}},
		],
	},
	# Altar do Inverno (Terras Nevadas): elemental gigante. Vida e dano já são os do nível 13; números em rascunho.
	"cave_warden": {
		"base": "frost_elemental", "model": "frost_elemental", "name": "Guardião do Altar / Altar Warden", "health": 6000.0, "speed": 3.0, "radius": 1.45,
		"aggro": 20.0, "prefers_structures": false, "essence": 18, "xp": 250, "gold": 105, "boss": true, "cave": "altar",
		"scale": 1.6, "tint": Color(0.86, 0.90, 1.0), "fixed_level": 13, "turn_rate": 5.5,
		"attacks": [
			{"shape": "cone", "range": 5.0, "angle": 140.0, "windup": 0.82, "recover": 0.8, "damage": 80.0, "trigger": 4.4, "cue": "sweep", "echo": {"fx": "spikes", "pattern": "fan", "rows": 2, "count": 3, "from": 5.8, "step": 2.1, "spread": 64.0, "radius": 1.15, "delay": 0.34, "gap": 0.22, "damage": 0.45}},
			{"shape": "line", "length": 13.0, "width": 2.0, "windup": 1.0, "recover": 0.9, "damage": 70.0, "trigger": 12.0, "fx": "ice_shards", "cue": "aim"},
			{"shape": "circle", "radius": 3.4, "offset": 2.2, "windup": 1.0, "recover": 1.0, "damage": 96.0, "trigger": 4.8, "cue": "slam", "echo": {"fx": "spikes", "pattern": "chase", "count": 6, "radius": 1.35, "delay": 0.6, "gap": 0.42, "damage": 0.5}},
			{"shape": "circle", "radius": 3.6, "windup": 1.25, "recover": 1.5, "damage": 74.0, "trigger": 6.0, "cue": "quake", "anim": "nova", "under_hp": 0.65, "echo": {"fx": "spikes", "pattern": "ring", "rows": 3, "count": 9, "from": 4.8, "step": 2.3, "radius": 1.2, "delay": 0.32, "gap": 0.30, "damage": 0.5}},
		],
	},
	# Dragão vermelho: guarda um covil na Baixada do Sul. "anim" escolhe o clipe
	# (tools/blender/dragon_rig.py): mordida, sopro de fogo, cauda, investida alada e
	# mergulho aéreo abaixo de 50% de vida.
	"red_dragon": {
		"name": "Dragão Vermelho / Red Dragon", "health": 4600.0, "speed": 5.15, "radius": 2.2, "body": [0.6, 1.6],
		"aggro": 22.0, "prefers_structures": false, "essence": 32, "xp": 206, "gold": 102, "boss": true, "scale": 1.2,
		# Vida e dano abaixo já são os do nível 10; xp e ouro ainda crescem com o nível.
		"fixed_level": 10,
		"lair": true, "turn_rate": 4.4, "music": "dragon",
		# Corpo pesado: ganha e perde velocidade (m/s²), vira o corpo aos poucos (rad/s, rad/s²) e respira entre um golpe e outro (s).
		"weight": {"accel": 9.0, "brake": 14.0, "spin": 3.0, "spin_accel": 14.0, "pause": [0.1, 0.65], "pause_fury": [0.0, 0.35]},
		# Metade da vida: ruge (empurra quem está perto), mergulha, fica mais rápido e passa a fazer chover fogo.
		"fury_at": 0.5,
		"fury": {"fury": true, "shape": "circle", "radius": 5.4, "windup": 1.5, "recover": 0.7, "damage": 34.0, "trigger": 99.0, "anim": "roar", "cue": "quake"},
		"attacks": [
			{"shape": "cone", "range": 5.0, "angle": 82.0, "windup": 0.66, "recover": 0.92, "damage": 68.0, "trigger": 4.6, "anim": "bite", "cue": "sweep"},
			{"shape": "cone", "range": 9.4, "length": 9.4, "angle": 70.0, "windup": 1.3, "recover": 1.6, "damage": 94.0, "trigger": 8.5, "anim": "breath", "fx": "fire_breath",
				"burn": {"count": 3, "from": 3.4, "step": 2.3, "radius": 1.45, "seconds": 4.2, "tick": 0.7, "damage": 0.13}},
			{"shape": "circle", "radius": 4.7, "offset": 0.0, "windup": 0.98, "recover": 1.22, "damage": 62.0, "trigger": 4.4, "anim": "tail"},
			{"shape": "line", "length": 10.4, "width": 3.0, "windup": 0.92, "recover": 1.3, "damage": 80.0, "trigger": 10.6, "anim": "pounce", "lunge": true, "lunge_time": 0.65, "cue": "charge"},
			{"shape": "circle", "radius": 4.5, "range": 12.2, "windup": 1.45, "dive_time": 0.30, "dive_height": 5.2, "recover": 1.7, "damage": 90.0, "trigger": 12.6, "anim": "dive", "dive": true, "below_hp": 0.5, "cue": "slam",
				"echo": {"fx": "flame", "pattern": "ring", "rows": 2, "count": 9, "from": 5.9, "step": 2.2, "radius": 1.2, "delay": 0.5, "gap": 0.38, "damage": 0.4}},
			{"shape": "circle", "radius": 3.4, "windup": 1.35, "recover": 1.7, "damage": 58.0, "trigger": 13.0, "anim": "rain", "cue": "quake", "under_hp": 0.5,
				"echo": {"fx": "meteor", "pattern": "rain", "count": 10, "from": 6.5, "radius": 1.45, "delay": 1.0, "gap": 0.2, "damage": 0.9}},
		],
	},
	# --- Mobs de gelo (Terras Nevadas). "base" dá as regras e os clipes; "model", o GLB próprio
	# (tools/frost_mobs_paint.py e tools/blender/frost_sabertooth.py). Números em rascunho.
	"frost_slime": {
		"base": "slime", "model": "frost_slime", "name": "Gosma de Gelo / Frost Slime", "health": 140.0, "speed": 2.6, "radius": 0.5,
		"aggro": 10.0, "prefers_structures": false, "xp": 12, "essence": 2, "scale": 1.15,
		"attacks": [
			{"shape": "line", "length": 5.4, "width": 0.95, "windup": 0.75, "recover": 0.8, "damage": 16.0, "trigger": 5.0, "fx": "frost_spit", "cue": "aim"},
			{"shape": "line", "length": 3.8, "width": 1.5, "windup": 0.6, "recover": 0.9, "damage": 21.0, "trigger": 3.4, "lunge": true, "cue": "charge"},
		],
	},
	"frost_wolf": {
		"base": "wolf", "model": "frost_wolf", "name": "Lobo Branco / White Wolf", "health": 150.0, "speed": 5.4, "radius": 0.6, "body": [0.54, 0.43],
		"aggro": 15.0, "prefers_structures": false, "xp": 16, "essence": 2, "scale": 1.08,
		"attacks": [
			{"shape": "cone", "range": 2.8, "angle": 100.0, "windup": 0.48, "recover": 0.62, "damage": 25.0, "trigger": 2.4, "cue": "sweep"},
			{"shape": "line", "length": 5.4, "width": 1.6, "windup": 0.65, "recover": 0.9, "damage": 31.0, "trigger": 5.0, "lunge": true, "cue": "charge"},
		],
	},
	"frost_sabertooth": {
		"base": "tiger", "model": "frost_sabertooth", "name": "Tigre Dente de Sabre / Sabertooth Tiger", "health": 390.0, "speed": 5.8, "radius": 0.95, "body": [0.83, 0.5],
		"aggro": 17.0, "prefers_structures": false, "xp": 46, "essence": 4, "scale": 1.1,
		"attacks": [
			{"shape": "cone", "range": 3.7, "angle": 115.0, "windup": 0.56, "recover": 0.7, "damage": 38.0, "trigger": 3.1, "cue": "sweep"},
			{"shape": "line", "length": 6.6, "width": 2.0, "windup": 0.74, "recover": 1.0, "damage": 50.0, "trigger": 5.8, "lunge": true, "cue": "charge"},
		],
	},
	# Mesmos golpes do dragão vermelho, com sopro de gelo. Vida e dano já são os do nível 19 (fim do Capítulo II).
	"frost_dragon": {
		"base": "red_dragon", "model": "frost_dragon", "name": "Dragão de Gelo / Ice Dragon", "health": 17000.0, "speed": 5.15, "radius": 2.2, "body": [0.6, 1.6],
		"aggro": 22.0, "prefers_structures": false, "essence": 40, "xp": 360, "gold": 180, "boss": true, "scale": 1.2,
		"fixed_level": 19, "lair": true, "turn_rate": 4.4, "music": "dragon",
		# Corpo pesado: ganha e perde velocidade (m/s²), vira o corpo aos poucos (rad/s, rad/s²) e respira entre um golpe e outro (s).
		"weight": {"accel": 9.0, "brake": 14.0, "spin": 3.0, "spin_accel": 14.0, "pause": [0.1, 0.65], "pause_fury": [0.0, 0.35]},
		# Metade da vida: ruge (empurra quem está perto), mergulha, fica mais rápido e passa a fazer chover gelo.
		"fury_at": 0.5,
		"fury": {"fury": true, "shape": "circle", "radius": 5.4, "windup": 1.5, "recover": 0.7, "damage": 56.0, "trigger": 99.0, "anim": "roar", "cue": "quake"},
		"attacks": [
			{"shape": "cone", "range": 5.0, "angle": 82.0, "windup": 0.66, "recover": 0.92, "damage": 115.0, "trigger": 4.6, "anim": "bite", "cue": "sweep"},
			{"shape": "cone", "range": 9.4, "length": 9.4, "angle": 70.0, "windup": 1.3, "recover": 1.6, "damage": 158.0, "trigger": 8.5, "anim": "breath", "fx": "fire_breath",
				"echo": {"fx": "spikes", "pattern": "fan", "rows": 3, "count": 3, "from": 3.6, "step": 2.3, "spread": 48.0, "radius": 1.15, "delay": 0.55, "gap": 0.24, "damage": 0.35}},
			{"shape": "circle", "radius": 4.7, "offset": 0.0, "windup": 0.98, "recover": 1.22, "damage": 105.0, "trigger": 4.4, "anim": "tail"},
			{"shape": "line", "length": 10.4, "width": 3.0, "windup": 0.92, "recover": 1.3, "damage": 134.0, "trigger": 10.6, "anim": "pounce", "lunge": true, "lunge_time": 0.65, "cue": "charge"},
			{"shape": "circle", "radius": 4.5, "range": 12.2, "windup": 1.45, "dive_time": 0.30, "dive_height": 5.2, "recover": 1.7, "damage": 150.0, "trigger": 12.6, "anim": "dive", "dive": true, "below_hp": 0.5, "cue": "slam",
				"echo": {"fx": "spikes", "pattern": "ring", "rows": 2, "count": 9, "from": 5.9, "step": 2.2, "radius": 1.2, "delay": 0.5, "gap": 0.38, "damage": 0.4}},
			{"shape": "circle", "radius": 3.4, "windup": 1.35, "recover": 1.7, "damage": 96.0, "trigger": 13.0, "anim": "rain", "cue": "quake", "under_hp": 0.5,
				"echo": {"fx": "icicle", "pattern": "rain", "count": 10, "from": 6.5, "radius": 1.45, "delay": 1.0, "gap": 0.2, "damage": 0.9}},
		],
	},
	# Modelados no Blender: tools/blender/frost_yeti.py, frost_walrus.py, frost_owl.py e frost_elemental.py. Números em rascunho.
	"frost_yeti": {
		"base": "troll", "model": "frost_yeti", "name": "Yeti / Yeti", "health": 9500.0, "speed": 3.6, "radius": 1.6,
		"aggro": 19.0, "prefers_structures": false, "essence": 18, "xp": 250, "gold": 105, "boss": true,
		"fixed_level": 18, "lair": true, "turn_rate": 6.0, "respawn": 240.0,   # vida e dano já são os do nível 18
		"attacks": [
			{"shape": "cone", "range": 4.7, "angle": 160.0, "windup": 0.8, "recover": 0.8, "damage": 119.0, "trigger": 3.9, "cue": "sweep", "echo": {"fx": "spikes", "pattern": "fan", "rows": 2, "count": 3, "from": 5.4, "step": 2.1, "spread": 64.0, "radius": 1.15, "delay": 0.34, "gap": 0.22, "damage": 0.45}},
			{"shape": "line", "length": 13.0, "width": 1.7, "windup": 1.05, "recover": 0.9, "damage": 104.0, "trigger": 12.0, "fx": "snowball", "cue": "aim", "echo": {"fx": "snow", "pattern": "ring", "rows": 1, "count": 5, "from": 2.7, "step": 0.0, "radius": 1.15, "delay": 0.62, "gap": 0.07, "damage": 0.45}},
			{"shape": "circle", "radius": 3.5, "offset": 2.0, "windup": 1.0, "recover": 1.0, "damage": 145.0, "trigger": 4.2, "cue": "slam", "echo": {"fx": "spikes", "pattern": "fan", "rows": 4, "count": 3, "from": 5.2, "step": 2.3, "spread": 52.0, "radius": 1.20, "delay": 0.30, "gap": 0.17, "damage": 0.45}},
			{"shape": "circle", "radius": 3.2, "windup": 1.25, "recover": 1.7, "damage": 86.0, "trigger": 13.0, "cue": "quake", "anim": "roar", "under_hp": 0.65, "echo": {"fx": "boulder", "pattern": "rain", "count": 11, "from": 6.0, "radius": 1.45, "delay": 0.9, "gap": 0.17, "damage": 1.0}},
		],
	},
	"frost_walrus": {
		"name": "Morsa Couraçada / Armored Walrus", "health": 470.0, "speed": 2.9, "radius": 1.05, "body": [1.0, 1.2],
		"aggro": 13.0, "prefers_structures": false, "xp": 54, "essence": 4, "turn_rate": 5.0,
		"attacks": [
			{"shape": "line", "length": 8.5, "width": 2.2, "windup": 0.95, "recover": 1.2, "damage": 46.0, "trigger": 7.6, "lunge": true, "lunge_time": 0.62, "cue": "charge", "echo": {"fx": "spikes", "pattern": "ring", "rows": 1, "count": 6, "from": 2.6, "step": 0.0, "radius": 1.10, "delay": 0.42, "gap": 0.04, "damage": 0.50}},
			{"shape": "cone", "range": 3.5, "angle": 120.0, "windup": 0.62, "recover": 0.8, "damage": 34.0, "trigger": 3.0, "cue": "sweep"},
			{"shape": "circle", "radius": 2.3, "offset": 1.7, "windup": 0.95, "recover": 0.95, "damage": 44.0, "trigger": 3.0, "cue": "slam", "echo": {"fx": "spikes", "pattern": "ring", "rows": 2, "count": 6, "from": 3.1, "step": 2.0, "radius": 1.05, "delay": 0.36, "gap": 0.30, "damage": 0.50}},
		],
	},
	# Urso Polar: aproveita a malha do urso do Druida com pintura ártica e golpes de quebra-gelo (tools/blender/frost_polar_bear.py).
	"frost_bear": {
		"name": "Urso Polar / Polar Bear", "health": 510.0, "speed": 4.2, "radius": 1.12, "body": [0.92, 0.96],
		"aggro": 16.0, "prefers_structures": false, "xp": 64, "essence": 5, "scale": 1.12, "turn_rate": 6.2,
		"attacks": [
			{"shape": "cone", "range": 3.8, "angle": 128.0, "windup": 0.58, "recover": 0.74, "damage": 38.0, "trigger": 3.2, "cue": "sweep"},
			{"shape": "circle", "radius": 2.8, "offset": 1.7, "windup": 0.95, "recover": 0.92, "damage": 50.0, "trigger": 3.4, "cue": "slam", "echo": {"fx": "spikes", "pattern": "ring", "rows": 2, "count": 6, "from": 3.2, "step": 1.9, "radius": 1.05, "delay": 0.34, "gap": 0.24, "damage": 0.45}},
			{"shape": "line", "length": 6.8, "width": 2.1, "windup": 0.72, "recover": 0.95, "damage": 46.0, "trigger": 6.0, "lunge": true, "lunge_time": 0.55, "cue": "charge"},
		],
	},
	"frost_owl": {
		"name": "Coruja das Neves / Snowy Owl", "health": 230.0, "speed": 5.0, "radius": 0.6,
		"aggro": 16.0, "prefers_structures": false, "xp": 24, "essence": 3, "keep_distance": 4.2,
		"attacks": [
			{"shape": "circle", "radius": 1.9, "range": 9.0, "windup": 1.25, "dive_time": 0.34, "dive_height": 4.0, "recover": 1.05, "damage": 34.0, "trigger": 8.6, "anim": "dive", "dive": true, "cue": "slam", "echo": {"fx": "icicle", "pattern": "ring", "rows": 1, "count": 5, "from": 3.0, "step": 0.0, "radius": 0.95, "delay": 0.55, "gap": 0.08, "damage": 0.50}},
			{"shape": "cone", "range": 7.0, "length": 7.0, "angle": 48.0, "windup": 0.75, "recover": 0.85, "damage": 23.0, "trigger": 6.4, "anim": "gust", "fx": "feathers", "cue": "sweep"},
			{"shape": "line", "length": 5.6, "width": 1.4, "windup": 0.6, "recover": 0.8, "damage": 25.0, "trigger": 5.0, "lunge": true, "cue": "swoop"},
		],
	},
	"frost_elemental": {
		"name": "Elemental de Gelo / Ice Elemental", "health": 400.0, "speed": 3.1, "radius": 0.95,
		"aggro": 15.0, "prefers_structures": false, "xp": 50, "essence": 5,
		"attacks": [
			{"shape": "line", "length": 9.5, "width": 1.5, "windup": 0.85, "recover": 0.85, "damage": 31.0, "trigger": 9.0, "fx": "ice_shards", "cue": "aim"},
			{"shape": "cone", "range": 3.6, "angle": 125.0, "windup": 0.65, "recover": 0.75, "damage": 36.0, "trigger": 3.1, "cue": "sweep"},
			{"shape": "circle", "radius": 2.6, "offset": 1.6, "windup": 0.95, "recover": 0.95, "damage": 47.0, "trigger": 3.4, "cue": "slam", "echo": {"fx": "spikes", "pattern": "chase", "count": 4, "radius": 1.25, "delay": 0.6, "gap": 0.45, "damage": 0.55}},
			{"shape": "circle", "radius": 2.7, "windup": 1.1, "recover": 1.25, "damage": 38.0, "trigger": 3.6, "cue": "quake", "anim": "nova", "echo": {"fx": "spikes", "pattern": "ring", "rows": 2, "count": 7, "from": 3.9, "step": 2.1, "radius": 1.10, "delay": 0.30, "gap": 0.28, "damage": 0.55}},
		],
	},
	"troll": {
		"name": "Troll das Fendas / Rift Troll", "health": 950.0, "speed": 3.0, "radius": 1.75,
		"aggro": 18.0, "prefers_structures": false, "essence": 15, "boss": true,
		"attacks": [
			# "cue": how the warning is shown (diegetic shadow + tremor, see SlamCue).
			{"shape": "circle", "radius": 3.3, "offset": 1.8, "windup": 1.05, "recover": 0.85, "damage": 46.0, "trigger": 3.8, "cue": "slam", "echo": {"fx": "rock", "pattern": "fan", "rows": 3, "count": 3, "from": 6.0, "step": 2.2, "spread": 50.0, "radius": 1.2, "delay": 0.32, "gap": 0.2, "damage": 0.45}},
			{"shape": "cone", "range": 4.4, "angle": 160.0, "windup": 0.82, "recover": 0.72, "damage": 34.0, "trigger": 3.6, "cue": "sweep"},
		],
	},
	"marsh_toad": {
		"name": "Sapo-Espinho do Brejo / Marsh Thorn-Toad", "health": 115.0, "speed": 3.4, "radius": 0.65,
		"aggro": 13.5, "prefers_structures": false, "essence": 2, "scale": 2.1,
		"attacks": [
			{"shape": "line", "length": 6.2, "width": 1.15, "windup": 0.72, "recover": 0.8, "damage": 18.0, "trigger": 5.5, "poison": 6.0, "fx": "acid_spit", "cue": "aim"},
			{"shape": "circle", "radius": 2.3, "offset": 1.1, "windup": 0.68, "recover": 0.85, "damage": 24.0, "trigger": 3.2, "lunge": true, "cue": "slam", "follow": {"shape": "circle", "radius": 2.6, "offset": 1.1, "windup": 0.5, "recover": 1.1, "damage": 20.0, "trigger": 4.4, "lunge": true, "cue": "slam"}},
			# Linguada: agarra e puxa o herói para perto.
			{"shape": "line", "length": 7.0, "width": 0.95, "windup": 0.7, "recover": 0.55, "damage": 13.0, "trigger": 6.4, "min_reach": 2.4, "shove": -5.5, "fx": "tongue", "cue": "aim"},
		],
	},
	"crystal_golem": {
		"name": "Golem de Cristal / Crystal Golem", "health": 185.0, "speed": 2.7, "radius": 1.35,
		"aggro": 13.5, "prefers_structures": false, "essence": 3, "scale": 1.65,
		# Pedra: demora a embalar, demora a parar e vira o corpo pisando.
		"weight": {"accel": 4.5, "brake": 8.0, "spin": 2.3, "spin_accel": 8.0, "pause": [0.15, 0.7], "pause_fury": [0.0, 0.3], "room": 1.6, "prowls": false},
		"attacks": [
			{"shape": "cone", "range": 4.2, "angle": 115.0, "windup": 0.85, "recover": 0.85, "damage": 28.0, "trigger": 3.6, "cue": "sweep", "likes": 1.2},
			{"shape": "circle", "radius": 3.5, "windup": 1.05, "recover": 1.0, "damage": 34.0, "trigger": 3.0, "cue": "quake"},
			{"shape": "circle", "radius": 1.9, "offset": 1.8, "windup": 0.95, "recover": 1.1, "damage": 30.0, "trigger": 8.2, "cue": "slam", "best_from": 2.8, "echo": {"fx": "crystal", "pattern": "fan", "rows": 4, "count": 1, "from": 4.4, "step": 1.8, "spread": 0.0, "radius": 1.05, "delay": 0.28, "gap": 0.18, "damage": 0.6}},
		],
	},
	"rift_wraith": {
		"base": "skeleton_mage", "name": "Espreitador da Fenda / Rift Wraith", "health": 96.0, "speed": 4.4, "radius": 0.52,
		"aggro": 16.5, "prefers_structures": false, "essence": 3, "scale": 1.12, "tint": Color(0.48, 0.38, 0.94), "keep_distance": 4.2,
		"attacks": [
			# Some e reaparece atrás do herói; o caminho por onde passou se rasga e ele golpeia pelas costas.
			{"harmless": true, "shape": "circle", "radius": 1.0, "windup": 0.6, "recover": 0.8, "damage": 22.0, "trigger": 8.0, "min_reach": 2.0, "every": 4.5, "cue": "blink", "blink": 1.9, "follow_at": 0.2,
				"echo": {"fx": "rift", "pattern": "trail", "count": 4, "radius": 0.95, "delay": 0.85, "gap": 0.1, "damage": 0.6},
				"follow": {"shape": "cone", "range": 3.0, "angle": 120.0, "windup": 0.55, "recover": 0.9, "damage": 23.0, "trigger": 3.6, "cue": "sweep"}},
			# Fenda que corre pelo chão até o herói.
			{"harmless": true, "shape": "line", "length": 8.0, "width": 1.0, "windup": 0.6, "recover": 0.9, "damage": 21.0, "trigger": 7.8, "min_reach": 2.4, "cue": "rift", "echo": {"fx": "rift", "pattern": "fan", "rows": 5, "count": 1, "from": 2.0, "step": 1.6, "spread": 0.0, "radius": 0.95, "delay": 0.45, "gap": 0.13, "damage": 1.0}},
			{"shape": "line", "length": 5.4, "width": 1.4, "windup": 0.58, "recover": 0.8, "damage": 25.0, "trigger": 4.6, "lunge": true, "cue": "charge"},
		],
	},
}

# --- Fogueiras ---------------------------------------------------------------
## A fogueira grande da clareira: fixa, chama as ondas da noite e aguenta o ataque delas.
const HEARTH := {"name": "Fogueira da Clareira / Clearing Hearth", "kind": "hearth", "pos": Vector3(-2.85, 0, -0.65), "yaw": 0.0, "health": 360.0}
## A fogueira que cada um acende (B): cozinha poções, descansa e serve de ponto de volta.
## Uma por jogador; acender outra apaga a anterior. Não fica salva no mundo.
const CAMPFIRE := {"name": "Fogueira / Campfire", "kind": "campfire", "footprint": Vector2(1.3, 1.3), "cost": {"wood": 5}}
const CAMPFIRE_REACH := 3.0
const CAMPFIRE_REST_RADIUS := 3.6
## Com inimigo mais perto que isto ninguém acende nem descansa (chefes contam de mais longe).
const CAMPFIRE_DANGER := 12.0
const CAMPFIRE_BOSS_DANGER := 40.0
## Vida a cada meio segundo ao lado do fogo.
const HEARTH_REST := 4.0
const CAMPFIRE_REST := 3.0
## Fora de combate a vida volta sozinha: segundos sem dar nem levar golpe até começar
## e parte da vida máxima por segundo. O descanso no fogo soma com isto.
const CALM_REST_DELAY := 6.0
const CALM_REST_PCT := 0.02

# --- Storage and crafting ----------------------------------------------------------
## The group stash holds this much of each resource.
const STASH_BASE := 120

## Personal gear crafted with the village smith, and potions brewed at any fire. Paid from the group
## stash, kept by the crafter for the whole session; the host applies the effects.
const RECIPES := {
	"stone_axe": {"name": "Machado de Pedra / Stone Axe", "cost": {"wood": 4, "stone": 3},
		"info": "+1 madeira por golpe / +1 wood per swing", "slot": "axe", "tier": 1, "wood_bonus": 1},
	"sharp_axe": {"name": "Machado Afiado / Sharp Axe", "cost": {"wood": 6, "stone": 4},
		"info": "+1 madeira por golpe / +1 wood per swing", "slot": "axe", "tier": 2, "wood_bonus": 1},
	"stone_pick": {"name": "Picareta de Pedra / Stone Pick", "cost": {"wood": 4, "stone": 5},
		"info": "Extrai cobre, +1 pedra / Mines copper, +1 stone", "slot": "pick", "tier": 1, "stone_bonus": 1},
	"tempered_weapon": {"name": "Arma Temperada / Tempered Weapon", "cost": {"wood": 4, "stone": 8, "essence": 2},
		"info": "+20% de dano / +20% damage", "slot": "weapon", "tier": 1, "damage_mult": 1.2},
	"leather_armor": {"name": "Peitoral de Couro / Leather Chestpiece", "set": "couro", "look": "couro", "cost": {"fiber": 3, "leather": 2},
		"info": "+25 de vida máxima / +25 max health", "station": "smith", "slot": "armor", "armor": 1, "tier": 1, "health_bonus": 25.0},
	"copper_axe": {"name": "Machado de Cobre / Copper Axe", "cost": {"wood": 4, "copper": 6}, "requires": "sharp_axe", "station": "forge", "level": 3,
		"info": "+2 madeira por golpe / +2 wood per swing", "slot": "axe", "tier": 3, "wood_bonus": 2},
	"copper_pick": {"name": "Picareta de Cobre / Copper Pick", "cost": {"wood": 4, "copper": 5}, "requires": "stone_pick", "station": "forge", "level": 3,
		"info": "Extrai ferro, +1 pedra e minério / Mines iron, +1 stone and ore", "slot": "pick", "tier": 2, "stone_bonus": 1, "ore_bonus": 1},
	"iron_axe": {"name": "Machado de Ferro / Iron Axe", "cost": {"wood": 4, "iron": 6}, "requires": "copper_axe", "station": "forge", "level": 5,
		"info": "+2 madeira por golpe / +2 wood per swing", "slot": "axe", "tier": 4, "wood_bonus": 2},
	"iron_pick": {"name": "Picareta de Ferro / Iron Pick", "cost": {"wood": 4, "iron": 5}, "requires": "copper_pick", "station": "forge", "level": 5,
		"info": "Extrai cristal, +2 pedra e +1 minério / Mines crystal, +2 stone, +1 ore", "slot": "pick", "tier": 3, "stone_bonus": 2, "ore_bonus": 1},
	"iron_armor": {"name": "Peitoral de Ferro / Iron Breastplate", "set": "ferro", "look": "ferro", "cost": {"iron": 8, "leather": 1}, "station": "smith", "level": 5,
		"info": "+45 de vida máxima / +45 max health", "slot": "armor", "armor": 2, "tier": 2, "health_bonus": 45.0},
	"diamond_axe": {"name": "Machado de Diamante / Diamond Axe", "cost": {"crystal": 5, "iron": 3, "essence": 4}, "requires": "iron_axe", "station": "forge", "level": 8,
		"info": "+3 madeira e +5% de dano / +3 wood, +5% damage", "slot": "axe", "tier": 5, "wood_bonus": 3, "damage_mult": 1.05},
	"fang_blade": {"name": "Espada Presa-Alfa / Alpha-Fang Blade", "cost": {"alpha_fang": 1, "goblin_fang": 3, "leather": 2}, "level": 2,
		"info": "+26% de dano / +26% damage", "slot": "weapon", "tier": 2, "damage_mult": 1.26},
	"voltaic_hammer": {"name": "Martelo Voltaico / Voltaic Hammer", "cost": {"iron": 6, "brass_gear": 4, "energy_condenser": 1, "miner_hammer": 1}, "station": "forge", "level": 5,
		"info": "+34% de dano e +15 de vida / +34% damage, +15 max health", "slot": "weapon", "tier": 3, "damage_mult": 1.34, "health_bonus": 15.0},
	"rift_cleaver": {"name": "Cutelo Quebra-Fendas / Rift Cleaver", "cost": {"troll_skull": 1, "troll_tusk": 2, "troll_hide": 2, "iron": 4}, "station": "forge", "level": 5,
		"info": "+36% de dano e +10 de vida / +36% damage, +10 max health", "slot": "weapon", "tier": 3, "damage_mult": 1.36, "health_bonus": 10.0},
	"venom_bow": {"name": "Arco da Rainha / Marsh Queen Bow", "cost": {"queen_chitin": 1, "venom_fang": 2, "spider_silk": 5, "eyeball_lens": 1}, "station": "forge", "level": 6,
		"info": "+42% de dano / +42% damage", "slot": "weapon", "tier": 4, "damage_mult": 1.42},
	"soul_staff": {"name": "Cajado das Ossadas / Bone Lord Staff", "cost": {"cursed_grimoire": 1, "soul_ember": 3, "runic_geode": 1, "crystal": 3}, "station": "forge", "level": 7,
		"info": "+45% de dano / +45% damage", "slot": "weapon", "tier": 4, "damage_mult": 1.45},
	"dragon_greatsword": {"name": "Espadão Coração de Dragão / Dragonheart Greatsword", "cost": {"dragon_heart": 1, "dragon_fang": 2, "obsidian_scale": 3, "runic_geode": 1}, "station": "forge", "level": 8,
		"info": "+55% de dano e +20 de vida / +55% damage, +20 max health", "slot": "weapon", "tier": 5, "damage_mult": 1.55, "health_bonus": 20.0},
	"iron_shield": {"name": "Escudo de Ferro / Iron Shield", "cost": {"iron": 3, "leather": 1, "gold": 40}, "station": "forge", "level": 2,
		"info": "Bloqueio segura 48% do dano; 18% de chance de defender sozinho / Block stops 48% of damage; 18% chance to auto-block", "slot": "shield", "tier": 1, "skin": "shield_iron"},
	"marsh_shield": {"name": "Escudo de Quitina / Chitin Shield", "cost": {"bog_hide": 3, "spider_silk": 3, "iron": 3, "gold": 90}, "station": "forge", "level": 4,
		"info": "Bloqueio segura 55% do dano; 21% de chance de defender sozinho / Block stops 55% of damage; 21% chance to auto-block", "slot": "shield", "tier": 2, "skin": "shield_marsh"},
	"troll_shield": {"name": "Escudo do Troll / Troll Shield", "cost": {"troll_hide": 2, "troll_tusk": 1, "iron": 4, "gold": 130}, "station": "forge", "level": 6,
		"info": "Bloqueio segura 62% do dano; 24% de chance de defender sozinho / Block stops 62% of damage; 24% chance to auto-block", "slot": "shield", "tier": 3, "skin": "shield_troll"},
	"runic_shield": {"name": "Escudo Rúnico / Runic Shield", "cost": {"iron": 6, "crystal": 5, "runic_geode": 1, "gold": 200}, "station": "forge", "level": 8,
		"info": "Bloqueio segura 69% do dano; 27% de chance de defender sozinho / Block stops 69% of damage; 27% chance to auto-block", "slot": "shield", "tier": 4, "skin": "shield_runic"},
	"dragon_shield": {"name": "Escudo do Dragão / Dragon Shield", "cost": {"dragon_scale": 3, "obsidian_scale": 2, "crystal": 4, "gold": 320}, "station": "forge", "level": 10,
		"info": "Bloqueio segura 76% do dano; 30% de chance de defender sozinho / Block stops 76% of damage; 30% chance to auto-block", "slot": "shield", "tier": 5, "skin": "shield_dragon"},
	"hunter_trophy": {"name": "Colar de Troféus / Trophy Necklace", "cost": {"alpha_fang": 1, "goblin_badge": 1, "hide": 3},
		"info": "+12 de vida e +4% de dano / +12 max health, +4% damage", "health_bonus": 12.0, "damage_mult": 1.04},
	"runic_armor": {"name": "Peitoral de Dragão / Dragon Breastplate", "set": "dragao", "look": "dragao", "cost": {"dragon_heart": 1, "dragon_scale": 6, "gold": 300}, "station": "smith", "level": 8,
		"info": "+60 de vida e +10% de dano / +60 max health, +10% damage", "slot": "armor", "armor": 3, "tier": 4, "health_bonus": 60.0, "damage_mult": 1.1},
	"health_potion": {"name": "Poção de Cura / Healing Potion", "cost": {"fruit": 2, "essence": 1}, "station": "alchemy", "also_at": "workbench",
		"info": "Restaura 42 de vida · Atalho R / Restores 42 health · Key R", "consumable": true},
	"mana_potion": {"name": "Poção de Mana / Mana Potion", "cost": {"mushroom": 2, "essence": 1}, "station": "alchemy", "also_at": "workbench",
		"info": "Restaura 50 de mana · Atalho F / Restores 50 mana · Key F", "consumable": true},
	"strength_potion": {"name": "Poção de Força / Strength Potion", "cost": {"goblin_fang": 2, "meat": 1, "essence": 1}, "station": "alchemy",
		"info": "+25% de dano por 60 s / +25% damage for 60 s", "consumable": true, "buff": "strength"},
	"defense_potion": {"name": "Poção de Defesa / Defense Potion", "cost": {"goblin_ear": 2, "troll_goo": 1, "raw_fish": 1}, "station": "alchemy",
		"info": "-30% de dano recebido por 60 s / -30% damage taken for 60 s", "consumable": true, "buff": "defense"},
	"regen_elixir": {"name": "Elixir de Gosma Real / Royal Slime Elixir", "cost": {"slime_core": 1, "slime_gel": 2, "honey": 1}, "station": "alchemy",
		"info": "Regenera 3 de vida/s por 60 s / Regenerates 3 health/s for 60 s", "consumable": true, "buff": "regen"},
	"fire_ward_potion": {"name": "Elixir Corta-Chamas / Fire-Ward Elixir", "cost": {"obsidian_scale": 1, "molten_stinger": 2, "essence": 2}, "station": "alchemy",
		"info": "-45% de dano recebido por 60 s / -45% damage taken for 60 s", "consumable": true, "buff": "fire_ward"},
	"bandage": {"name": "Bandagem / Bandage", "cost": {"fiber": 3, "hide": 1}, "station": "alchemy", "also_at": "workbench", "consumable": true,
		"info": "Cura 36 de vida em 6 s · Atalho Z / Heals 36 health over 6 s · Key Z"},
	"antidote": {"name": "Antídoto / Antidote", "cost": {"mushroom": 2, "honey": 1}, "station": "alchemy", "consumable": true,
		"info": "Cura veneno e protege por 90 s · Atalho Z / Cures venom, wards it for 90 s · Key Z"},
	"fishing_rod": {"name": "Vara de Pesca / Fishing Rod", "cost": {"wood": 3, "fiber": 3},
		"info": "Pesque nas margens de rios e lagoas (E) / Fish from river and pond banks (E)"},
	# Processed materials: they go to the group stash, any number of times.
	"planks": {"name": "Tábuas / Planks", "cost": {"wood": 4}, "yield": {"plank": 2},
		"info": "Para contratos e missões da vila / For village contracts and quests"},
	"tanned_leather": {"name": "Couro Curtido / Tanned Leather", "cost": {"hide": 2}, "yield": {"leather": 1},
		"info": "Para armaduras / For armor"},
	"restored_grimoire": {"name": "Grimório Restaurado / Restored Grimoire", "cost": {"cursed_page": 3, "soul_ember": 1}, "yield": {"cursed_grimoire": 1},
		"info": "Para o Cajado das Ossadas e contratos / For Bone Lord Staff and contracts"},
	"summoning_core": {"name": "Cristal de Invocação / Summoning Core", "cost": {"rift_shard": 2, "crystal": 2, "essence": 4}, "yield": {"beacon_core": 1},
		"info": "Relíquia de fenda para contratos da vila / Rift relic for village contracts"},
	# Peças dos sets (o peitoral de cada set é leather_armor, iron_armor e runic_armor).
	"leather_helm": {"name": "Capuz de Couro / Leather Hood", "cost": {"hide": 3, "goblin_ear": 3, "gold": 20},
		"info": "+6 de vida máxima / +6 max health", "station": "smith", "slot": "helm", "set": "couro", "look": "couro", "tier": 1, "health_bonus": 6.0},
	"leather_legs": {"name": "Calça de Couro / Leather Pants", "cost": {"hide": 4, "leather": 1, "gold": 25},
		"info": "+8 de vida máxima / +8 max health", "station": "smith", "slot": "bottom", "set": "couro", "look": "couro", "tier": 1, "health_bonus": 8.0},
	"leather_gloves": {"name": "Braçadeiras de Couro / Leather Bracers", "cost": {"goblin_fang": 2, "hide": 2, "gold": 15},
		"info": "+4 de vida máxima / +4 max health", "station": "smith", "slot": "gloves", "set": "couro", "look": "couro", "tier": 1, "health_bonus": 4.0},
	"leather_boots": {"name": "Botas de Couro / Leather Boots", "cost": {"hide": 3, "fiber": 2, "gold": 15},
		"info": "+4 de vida máxima / +4 max health", "station": "smith", "slot": "feet", "set": "couro", "look": "couro", "tier": 1, "health_bonus": 4.0},
	"iron_helm": {"name": "Elmo de Ferro / Iron Helm", "cost": {"iron": 4, "bone_dust": 4, "gold": 60}, "station": "smith", "level": 5,
		"info": "+10 de vida máxima / +10 max health", "slot": "helm", "set": "ferro", "look": "ferro", "tier": 2, "health_bonus": 10.0},
	"iron_legs": {"name": "Calça de Ferro / Iron Legguards", "cost": {"iron": 6, "brass_gear": 3, "gold": 70}, "station": "smith", "level": 5,
		"info": "+14 de vida máxima / +14 max health", "slot": "bottom", "set": "ferro", "look": "ferro", "tier": 2, "health_bonus": 14.0},
	"iron_gloves": {"name": "Manoplas de Ferro / Iron Gauntlets", "cost": {"iron": 3, "bone_dust": 3, "gold": 45}, "station": "smith", "level": 5,
		"info": "+8 de vida máxima / +8 max health", "slot": "gloves", "set": "ferro", "look": "ferro", "tier": 2, "health_bonus": 8.0},
	"iron_boots": {"name": "Botas de Ferro / Iron Boots", "cost": {"iron": 3, "brass_gear": 2, "gold": 45}, "station": "smith", "level": 5,
		"info": "+8 de vida máxima / +8 max health", "slot": "feet", "set": "ferro", "look": "ferro", "tier": 2, "health_bonus": 8.0},
	# Ferro azulado: o mesmo modelo do ferro, temperado com cristal (números em rascunho).
	"blue_iron_helm": {"name": "Elmo de Ferro Azulado / Blue Steel Helm", "cost": {"iron": 5, "crystal": 1, "troll_tusk": 1, "gold": 85}, "station": "smith", "level": 6,
		"info": "+11 de vida máxima / +11 max health", "slot": "helm", "set": "ferro_azul", "look": "cavaleiro", "tier": 3, "health_bonus": 11.0},
	"blue_iron_armor": {"name": "Peitoral de Ferro Azulado / Blue Steel Breastplate", "cost": {"iron": 9, "crystal": 2, "troll_hide": 1, "gold": 130}, "station": "smith", "level": 6,
		"info": "+47 de vida máxima e +3% de dano / +47 max health and +3% damage", "slot": "armor", "armor": 2, "set": "ferro_azul", "look": "cavaleiro", "tier": 3, "health_bonus": 47.0, "damage_mult": 1.03},
	"blue_iron_legs": {"name": "Calça de Ferro Azulado / Blue Steel Legguards", "cost": {"iron": 7, "crystal": 1, "brass_gear": 3, "gold": 100}, "station": "smith", "level": 6,
		"info": "+14 de vida máxima / +14 max health", "slot": "bottom", "set": "ferro_azul", "look": "cavaleiro", "tier": 3, "health_bonus": 14.0},
	"blue_iron_gloves": {"name": "Manoplas de Ferro Azulado / Blue Steel Gauntlets", "cost": {"iron": 4, "crystal": 1, "gold": 70}, "station": "smith", "level": 6,
		"info": "+8 de vida máxima / +8 max health", "slot": "gloves", "set": "ferro_azul", "look": "cavaleiro", "tier": 3, "health_bonus": 8.0},
	"blue_iron_boots": {"name": "Botas de Ferro Azulado / Blue Steel Boots", "cost": {"iron": 4, "crystal": 1, "gold": 70}, "station": "smith", "level": 6,
		"info": "+8 de vida máxima / +8 max health", "slot": "feet", "set": "ferro_azul", "look": "cavaleiro", "tier": 3, "health_bonus": 8.0},
	"marsh_helm": {"name": "Capuz do Brejo / Marsh Hood", "cost": {"spider_silk": 4, "eyeball_lens": 1, "gold": 110}, "station": "smith", "level": 6,
		"info": "+12 de vida máxima e +2% de dano / +12 max health and +2% damage", "slot": "helm", "set": "brejo", "look": "musgo", "tier": 3, "health_bonus": 12.0, "damage_mult": 1.02},
	"marsh_armor": {"name": "Gibão do Brejo / Marsh Jerkin", "cost": {"queen_chitin": 1, "bog_hide": 4, "spider_silk": 4, "gold": 180}, "station": "smith", "level": 6,
		"info": "+50 de vida máxima e +5% de dano / +50 max health and +5% damage", "slot": "armor", "armor": 2, "set": "brejo", "look": "musgo", "tier": 3, "health_bonus": 50.0, "damage_mult": 1.05},
	"marsh_legs": {"name": "Calça do Brejo / Marsh Trousers", "cost": {"bog_hide": 4, "spider_silk": 3, "marsh_amber": 1, "gold": 130}, "station": "smith", "level": 6,
		"info": "+15 de vida máxima / +15 max health", "slot": "bottom", "set": "brejo", "look": "musgo", "tier": 3, "health_bonus": 15.0},
	"marsh_gloves": {"name": "Manoplas do Brejo / Marsh Grips", "cost": {"venom_fang": 1, "venom_gland": 2, "bat_wing": 2, "gold": 95}, "station": "smith", "level": 6,
		"info": "+9 de vida máxima e +2% de dano / +9 max health and +2% damage", "slot": "gloves", "set": "brejo", "look": "musgo", "tier": 3, "health_bonus": 9.0, "damage_mult": 1.02},
	"marsh_boots": {"name": "Botas do Brejo / Marsh Boots", "cost": {"bog_hide": 3, "slime_core": 1, "spider_silk": 2, "gold": 95}, "station": "smith", "level": 6,
		"info": "+9 de vida máxima / +9 max health", "slot": "feet", "set": "brejo", "look": "musgo", "tier": 3, "health_bonus": 9.0},
	"crypt_helm": {"name": "Coroa da Cripta / Crypt Crown", "cost": {"bone_dust": 5, "cursed_page": 1, "crypt_seal": 1, "gold": 130}, "station": "smith", "level": 7,
		"info": "+11 de vida máxima e +3% de dano / +11 max health and +3% damage", "slot": "helm", "set": "cripta", "look": "violeta", "tier": 3, "health_bonus": 11.0, "damage_mult": 1.03},
	"crypt_armor": {"name": "Manto da Cripta / Crypt Vestments", "cost": {"lich_phylactery": 1, "soul_ember": 3, "cursed_page": 2, "gold": 210}, "station": "smith", "level": 7,
		"info": "+48 de vida máxima e +7% de dano / +48 max health and +7% damage", "slot": "armor", "armor": 2, "set": "cripta", "look": "violeta", "tier": 3, "health_bonus": 48.0, "damage_mult": 1.07},
	"crypt_legs": {"name": "Grevas da Cripta / Crypt Leggings", "cost": {"bone_dust": 5, "soul_ember": 2, "rift_shard": 1, "gold": 145}, "station": "smith", "level": 7,
		"info": "+14 de vida máxima e +2% de dano / +14 max health and +2% damage", "slot": "bottom", "set": "cripta", "look": "violeta", "tier": 3, "health_bonus": 14.0, "damage_mult": 1.02},
	"crypt_gloves": {"name": "Luvas da Cripta / Crypt Gloves", "cost": {"soul_ember": 2, "bat_wing": 3, "rift_shard": 1, "gold": 105}, "station": "smith", "level": 7,
		"info": "+8 de vida máxima e +3% de dano / +8 max health and +3% damage", "slot": "gloves", "set": "cripta", "look": "violeta", "tier": 3, "health_bonus": 8.0, "damage_mult": 1.03},
	"crypt_boots": {"name": "Botas da Cripta / Crypt Boots", "cost": {"bone_dust": 4, "soul_ember": 2, "leather": 2, "gold": 105}, "station": "smith", "level": 7,
		"info": "+9 de vida máxima / +9 max health", "slot": "feet", "set": "cripta", "look": "violeta", "tier": 3, "health_bonus": 9.0},
	# Sets 3D de recompensa de missões (4 peças: peitoral, calça, braçadeiras, botas).
	"andarilho_helm": {"name": "Turbante do Andarilho / Wayfarer Turban", "cost": {"fiber": 4, "hide": 1, "gold": 30}, "station": "smith", "level": 1,
		"info": "+7 de vida máxima / +7 max health", "slot": "helm", "set": "andarilho", "look": "andarilho", "tier": 1, "health_bonus": 7.0},
	"andarilho_armor": {"name": "Peitoral do Andarilho / Wayfarer Chest", "cost": {"leather": 3, "fiber": 4, "gold": 40}, "station": "smith", "level": 1,
		"info": "+28 de vida máxima / +28 max health", "slot": "armor", "armor": 1, "set": "andarilho", "look": "andarilho", "tier": 1, "health_bonus": 28.0},
	"andarilho_legs": {"name": "Calça do Andarilho / Wayfarer Legs", "cost": {"leather": 2, "hide": 3, "gold": 30}, "station": "smith", "level": 1,
		"info": "+9 de vida máxima / +9 max health", "slot": "bottom", "set": "andarilho", "look": "andarilho", "tier": 1, "health_bonus": 9.0},
	"andarilho_gloves": {"name": "Braçadeiras do Andarilho / Wayfarer Bracers", "cost": {"hide": 2, "fiber": 2, "gold": 25}, "station": "smith", "level": 1,
		"info": "+5 de vida máxima / +5 max health", "slot": "gloves", "set": "andarilho", "look": "andarilho", "tier": 1, "health_bonus": 5.0},
	"andarilho_boots": {"name": "Botas do Andarilho / Wayfarer Boots", "cost": {"hide": 2, "fiber": 2, "gold": 25}, "station": "smith", "level": 1,
		"info": "+5 de vida máxima / +5 max health", "slot": "feet", "set": "andarilho", "look": "andarilho", "tier": 1, "health_bonus": 5.0},
	"pelagem_helm": {"name": "Crânio de Fera / Beast Skull", "cost": {"hide": 4, "alpha_fang": 1, "gold": 60}, "station": "smith", "level": 3,
		"info": "+9 de vida máxima / +9 max health", "slot": "helm", "set": "pelagem", "look": "pelagem", "tier": 2, "health_bonus": 9.0},
	"pelagem_armor": {"name": "Peitoral de Pelagem / Fur Chest", "cost": {"hide": 6, "leather": 2, "gold": 80}, "station": "smith", "level": 3,
		"info": "+38 de vida máxima / +38 max health", "slot": "armor", "armor": 1, "set": "pelagem", "look": "pelagem", "tier": 2, "health_bonus": 38.0},
	"pelagem_legs": {"name": "Calça de Pelagem / Fur Legs", "cost": {"hide": 5, "leather": 1, "gold": 60}, "station": "smith", "level": 3,
		"info": "+12 de vida máxima / +12 max health", "slot": "bottom", "set": "pelagem", "look": "pelagem", "tier": 2, "health_bonus": 12.0},
	"pelagem_gloves": {"name": "Braçadeiras de Pelagem / Fur Bracers", "cost": {"hide": 4, "alpha_fang": 1, "gold": 50}, "station": "smith", "level": 3,
		"info": "+7 de vida máxima / +7 max health", "slot": "gloves", "set": "pelagem", "look": "pelagem", "tier": 2, "health_bonus": 7.0},
	"pelagem_boots": {"name": "Botas de Pelagem / Fur Boots", "cost": {"hide": 4, "fiber": 3, "gold": 50}, "station": "smith", "level": 3,
		"info": "+7 de vida máxima / +7 max health", "slot": "feet", "set": "pelagem", "look": "pelagem", "tier": 2, "health_bonus": 7.0},
	"sombrio_helm": {"name": "Elmo de Chifres Sombrio / Horned Shadow Helm", "cost": {"iron": 4, "bat_wing": 2, "gold": 85}, "station": "smith", "level": 4,
		"info": "+10 de vida máxima e +2% de dano / +10 max health, +2% damage", "slot": "helm", "set": "sombrio", "look": "sombrio", "tier": 2, "health_bonus": 10.0, "damage_mult": 1.02},
	"sombrio_armor": {"name": "Peitoral Sombrio / Shadow Chest", "cost": {"spider_silk": 5, "bat_wing": 3, "gold": 110}, "station": "smith", "level": 4,
		"info": "+42 de vida máxima e +3% de dano / +42 max health, +3% damage", "slot": "armor", "armor": 2, "set": "sombrio", "look": "sombrio", "tier": 2, "health_bonus": 42.0, "damage_mult": 1.03},
	"sombrio_legs": {"name": "Calça Sombria / Shadow Legs", "cost": {"spider_silk": 4, "leather": 2, "gold": 80}, "station": "smith", "level": 4,
		"info": "+13 de vida máxima / +13 max health", "slot": "bottom", "set": "sombrio", "look": "sombrio", "tier": 2, "health_bonus": 13.0},
	"sombrio_gloves": {"name": "Braçadeiras Sombrias / Shadow Bracers", "cost": {"bat_wing": 3, "venom_gland": 2, "gold": 70}, "station": "smith", "level": 4,
		"info": "+8 de vida máxima e +2% de dano / +8 max health, +2% damage", "slot": "gloves", "set": "sombrio", "look": "sombrio", "tier": 2, "health_bonus": 8.0, "damage_mult": 1.02},
	"sombrio_boots": {"name": "Botas Sombrias / Shadow Boots", "cost": {"spider_silk": 3, "leather": 2, "gold": 70}, "station": "smith", "level": 4,
		"info": "+8 de vida máxima / +8 max health", "slot": "feet", "set": "sombrio", "look": "sombrio", "tier": 2, "health_bonus": 8.0},
	"safira_helm": {"name": "Elmo Alado de Safira / Winged Sapphire Helm", "cost": {"crystal": 3, "iron": 4, "gold": 130}, "station": "smith", "level": 6,
		"info": "+12 de vida máxima e +2% de dano / +12 max health, +2% damage", "slot": "helm", "set": "safira", "look": "safira", "tier": 3, "health_bonus": 12.0, "damage_mult": 1.02},
	"safira_armor": {"name": "Peitoral de Safira / Sapphire Chest", "cost": {"crystal": 4, "iron": 6, "gold": 170}, "station": "smith", "level": 6,
		"info": "+52 de vida máxima e +5% de dano / +52 max health, +5% damage", "slot": "armor", "armor": 2, "set": "safira", "look": "safira", "tier": 3, "health_bonus": 52.0, "damage_mult": 1.05},
	"safira_legs": {"name": "Calça de Safira / Sapphire Legs", "cost": {"crystal": 3, "iron": 5, "gold": 130}, "station": "smith", "level": 6,
		"info": "+16 de vida máxima / +16 max health", "slot": "bottom", "set": "safira", "look": "safira", "tier": 3, "health_bonus": 16.0},
	"safira_gloves": {"name": "Braçadeiras de Safira / Sapphire Bracers", "cost": {"crystal": 2, "iron": 3, "gold": 100}, "station": "smith", "level": 6,
		"info": "+9 de vida máxima e +2% de dano / +9 max health, +2% damage", "slot": "gloves", "set": "safira", "look": "safira", "tier": 3, "health_bonus": 9.0, "damage_mult": 1.02},
	"safira_boots": {"name": "Botas de Safira / Sapphire Boots", "cost": {"crystal": 2, "iron": 3, "gold": 100}, "station": "smith", "level": 6,
		"info": "+9 de vida máxima / +9 max health", "slot": "feet", "set": "safira", "look": "safira", "tier": 3, "health_bonus": 9.0},
	"noturno_helm": {"name": "Capuz Noturno / Nightfall Hood", "cost": {"soul_ember": 2, "spider_silk": 3, "gold": 140}, "station": "smith", "level": 7,
		"info": "+12 de vida máxima e +2% de dano / +12 max health, +2% damage", "slot": "helm", "set": "noturno", "look": "noturno", "tier": 3, "health_bonus": 12.0, "damage_mult": 1.02},
	"noturno_armor": {"name": "Peitoral Noturno / Nightfall Chest", "cost": {"rift_shard": 2, "soul_ember": 3, "gold": 190}, "station": "smith", "level": 7,
		"info": "+54 de vida máxima e +6% de dano / +54 max health, +6% damage", "slot": "armor", "armor": 2, "set": "noturno", "look": "noturno", "tier": 3, "health_bonus": 54.0, "damage_mult": 1.06},
	"noturno_legs": {"name": "Calça Noturna / Nightfall Legs", "cost": {"rift_shard": 1, "bone_dust": 4, "gold": 140}, "station": "smith", "level": 7,
		"info": "+16 de vida máxima / +16 max health", "slot": "bottom", "set": "noturno", "look": "noturno", "tier": 3, "health_bonus": 16.0},
	"noturno_gloves": {"name": "Braçadeiras Noturnas / Nightfall Bracers", "cost": {"soul_ember": 2, "brass_gear": 2, "gold": 110}, "station": "smith", "level": 7,
		"info": "+10 de vida máxima e +2% de dano / +10 max health, +2% damage", "slot": "gloves", "set": "noturno", "look": "noturno", "tier": 3, "health_bonus": 10.0, "damage_mult": 1.02},
	"noturno_boots": {"name": "Botas Noturnas / Nightfall Boots", "cost": {"soul_ember": 2, "leather": 2, "gold": 110}, "station": "smith", "level": 7,
		"info": "+10 de vida máxima / +10 max health", "slot": "feet", "set": "noturno", "look": "noturno", "tier": 3, "health_bonus": 10.0},
	"carmesim_helm": {"name": "Máscara Carmesim / Crimson Mask", "cost": {"obsidian_scale": 2, "molten_stinger": 1, "gold": 170}, "station": "smith", "level": 8,
		"info": "+14 de vida máxima e +3% de dano / +14 max health, +3% damage", "slot": "helm", "set": "carmesim", "look": "carmesim", "tier": 4, "health_bonus": 14.0, "damage_mult": 1.03},
	"carmesim_armor": {"name": "Peitoral Carmesim / Crimson Chest", "cost": {"obsidian_scale": 3, "iron": 6, "gold": 230}, "station": "smith", "level": 8,
		"info": "+58 de vida máxima e +8% de dano / +58 max health, +8% damage", "slot": "armor", "armor": 3, "set": "carmesim", "look": "carmesim", "tier": 4, "health_bonus": 58.0, "damage_mult": 1.08},
	"carmesim_legs": {"name": "Calça Carmesim / Crimson Legs", "cost": {"obsidian_scale": 2, "iron": 5, "gold": 170}, "station": "smith", "level": 8,
		"info": "+17 de vida máxima / +17 max health", "slot": "bottom", "set": "carmesim", "look": "carmesim", "tier": 4, "health_bonus": 17.0},
	"carmesim_gloves": {"name": "Braçadeiras Carmesim / Crimson Bracers", "cost": {"molten_stinger": 3, "iron": 3, "gold": 130}, "station": "smith", "level": 8,
		"info": "+10 de vida máxima e +3% de dano / +10 max health, +3% damage", "slot": "gloves", "set": "carmesim", "look": "carmesim", "tier": 4, "health_bonus": 10.0, "damage_mult": 1.03},
	"carmesim_boots": {"name": "Botas Carmesim / Crimson Boots", "cost": {"obsidian_scale": 2, "iron": 3, "gold": 130}, "station": "smith", "level": 8,
		"info": "+10 de vida máxima / +10 max health", "slot": "feet", "set": "carmesim", "look": "carmesim", "tier": 4, "health_bonus": 10.0},
	"real_helm": {"name": "Elmo Real / Royal Helm", "cost": {"crystal": 3, "iron": 5, "gold": 210}, "station": "smith", "level": 9,
		"info": "+15 de vida máxima e +3% de dano / +15 max health, +3% damage", "slot": "helm", "set": "real", "look": "real", "tier": 4, "health_bonus": 15.0, "damage_mult": 1.03},
	"real_armor": {"name": "Peitoral Real / Royal Chest", "cost": {"crystal": 5, "iron": 8, "gold": 280}, "station": "smith", "level": 9,
		"info": "+62 de vida máxima e +10% de dano / +62 max health, +10% damage", "slot": "armor", "armor": 3, "set": "real", "look": "real", "tier": 4, "health_bonus": 62.0, "damage_mult": 1.10},
	"real_legs": {"name": "Calça Real / Royal Legs", "cost": {"crystal": 4, "iron": 6, "gold": 210}, "station": "smith", "level": 9,
		"info": "+18 de vida máxima / +18 max health", "slot": "bottom", "set": "real", "look": "real", "tier": 4, "health_bonus": 18.0},
	"real_gloves": {"name": "Braçadeiras Reais / Royal Bracers", "cost": {"crystal": 3, "brass_gear": 3, "gold": 160}, "station": "smith", "level": 9,
		"info": "+11 de vida máxima e +3% de dano / +11 max health, +3% damage", "slot": "gloves", "set": "real", "look": "real", "tier": 4, "health_bonus": 11.0, "damage_mult": 1.03},
	"real_boots": {"name": "Botas Reais / Royal Boots", "cost": {"crystal": 3, "iron": 4, "gold": 160}, "station": "smith", "level": 9,
		"info": "+11 de vida máxima / +11 max health", "slot": "feet", "set": "real", "look": "real", "tier": 4, "health_bonus": 11.0},
	"vigia_helm": {"name": "Máscara da Vigia / Watcher's Mask", "cost": {}, "station": "smith", "level": 8,
		"info": "+14 de vida máxima e +2% de dano / +14 max health, +2% damage", "slot": "helm", "set": "vigia", "look": "carmesim", "tier": 4, "health_bonus": 14.0, "damage_mult": 1.02},
	"vigia_armor": {"name": "Peitoral da Vigia / Watcher's Chest", "cost": {}, "station": "smith", "level": 8,
		"info": "+56 de vida máxima e +7% de dano / +56 max health, +7% damage", "slot": "armor", "armor": 3, "set": "vigia", "look": "carmesim", "tier": 4, "health_bonus": 56.0, "damage_mult": 1.07},
	"vigia_legs": {"name": "Calça da Vigia / Watcher's Legs", "cost": {}, "station": "smith", "level": 8,
		"info": "+17 de vida máxima / +17 max health", "slot": "bottom", "set": "vigia", "look": "carmesim", "tier": 4, "health_bonus": 17.0},
	"vigia_gloves": {"name": "Braçadeiras da Vigia / Watcher's Bracers", "cost": {}, "station": "smith", "level": 8,
		"info": "+10 de vida máxima e +2% de dano / +10 max health, +2% damage", "slot": "gloves", "set": "vigia", "look": "carmesim", "tier": 4, "health_bonus": 10.0, "damage_mult": 1.02},
	"vigia_boots": {"name": "Botas da Vigia / Watcher's Boots", "cost": {}, "station": "smith", "level": 8,
		"info": "+10 de vida máxima / +10 max health", "slot": "feet", "set": "vigia", "look": "carmesim", "tier": 4, "health_bonus": 10.0},
	"dragon_helm": {"name": "Elmo de Dragão / Dragon Helm", "cost": {"dragon_scale": 5, "gold": 200}, "station": "smith", "level": 8,
		"info": "+14 de vida máxima / +14 max health", "slot": "helm", "set": "dragao", "look": "dragao", "tier": 4, "health_bonus": 14.0},
	"dragon_legs": {"name": "Calça de Dragão / Dragon Legguards", "cost": {"dragon_scale": 4, "obsidian_scale": 3, "gold": 220}, "station": "smith", "level": 8,
		"info": "+18 de vida máxima / +18 max health", "slot": "bottom", "set": "dragao", "look": "dragao", "tier": 4, "health_bonus": 18.0},
	"dragon_gloves": {"name": "Luvas de Dragão / Dragon Gauntlets", "cost": {"dragon_fang": 1, "molten_stinger": 3, "gold": 150}, "station": "smith", "level": 8,
		"info": "+10 de vida máxima e +3% de dano / +10 max health and +3% damage", "slot": "gloves", "set": "dragao", "look": "dragao", "tier": 4, "health_bonus": 10.0, "damage_mult": 1.03},
	"dragon_boots": {"name": "Botas de Dragão / Dragon Boots", "cost": {"dragon_fang": 1, "dragon_scale": 2, "gold": 150}, "station": "smith", "level": 8,
		"info": "+10 de vida máxima / +10 max health", "slot": "feet", "set": "dragao", "look": "dragao", "tier": 4, "health_bonus": 10.0},
	# Armadura do Dragão Espiritual (set mítico espectral: forjado no ferreiro depois do Dragão Vermelho e do Senhor das Ossadas)
	"spirit_dragon_helm": {"name": "Elmo do Dragão Espiritual / Spirit Dragon Helm", "cost": {"dragon_scale": 4, "soul_ember": 4, "crystal": 3, "gold": 260}, "station": "smith", "level": 9,
		"info": "+16 de vida máxima e +3% de dano / +16 max health and +3% damage", "slot": "helm", "set": "dragao_espiritual", "look": "dragao_espiritual", "tier": 5, "health_bonus": 16.0, "damage_mult": 1.03},
	"spirit_dragon_armor": {"name": "Peitoral do Dragão Espiritual / Spirit Dragon Breastplate", "cost": {"dragon_heart": 1, "dragon_scale": 5, "soul_ember": 6, "rift_shard": 2, "gold": 380}, "station": "smith", "level": 9,
		"info": "+68 de vida máxima e +12% de dano / +68 max health and +12% damage", "slot": "armor", "armor": 3, "set": "dragao_espiritual", "look": "dragao_espiritual", "tier": 5, "health_bonus": 68.0, "damage_mult": 1.12},
	"spirit_dragon_legs": {"name": "Calça do Dragão Espiritual / Spirit Dragon Legguards", "cost": {"dragon_scale": 4, "soul_ember": 4, "rift_shard": 1, "gold": 280}, "station": "smith", "level": 9,
		"info": "+20 de vida máxima e +2% de dano / +20 max health and +2% damage", "slot": "bottom", "set": "dragao_espiritual", "look": "dragao_espiritual", "tier": 5, "health_bonus": 20.0, "damage_mult": 1.02},
	"spirit_dragon_gloves": {"name": "Manoplas do Dragão Espiritual / Spirit Dragon Gauntlets", "cost": {"dragon_fang": 1, "soul_ember": 3, "crystal": 2, "gold": 210}, "station": "smith", "level": 9,
		"info": "+12 de vida máxima e +4% de dano / +12 max health and +4% damage", "slot": "gloves", "set": "dragao_espiritual", "look": "dragao_espiritual", "tier": 5, "health_bonus": 12.0, "damage_mult": 1.04},
	"spirit_dragon_boots": {"name": "Botas do Dragão Espiritual / Spirit Dragon Boots", "cost": {"dragon_fang": 1, "soul_ember": 3, "crystal": 2, "gold": 210}, "station": "smith", "level": 9,
		"info": "+12 de vida máxima / +12 max health", "slot": "feet", "set": "dragao_espiritual", "look": "dragao_espiritual", "tier": 5, "health_bonus": 12.0},
	# --- Armaduras com máscara: missões do nível 16 ao 20 (scripts/game/mask_quests.gd) ---
	# Dos ferreiros de fora da vila (tools/alfaiate/regionais.py): só Dário (Porto) e Borin (Terras Nevadas) sabem forjar.
	"escafandro_helm": {"name": "Escafandro de Latão / Brass Diving Helm", "cost": {"brass_gear": 6, "copper": 10, "crystal": 3, "raw_fish": 3, "gold": 300}, "station": "smith_harbor", "level": 13,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "escafandro", "look": "escafandro", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"escafandro_armor": {"name": "Corselete do Escafandrista / Diver's Breastplate", "cost": {"brass_gear": 8, "copper": 12, "leather": 8, "raw_fish": 4, "gold": 430}, "station": "smith_harbor", "level": 13,
		"info": "+75 de vida máxima e +11% de dano / +75 max health, +11% damage", "slot": "armor", "armor": 3, "set": "escafandro", "look": "escafandro", "tier": 6, "health_bonus": 75.0, "damage_mult": 1.11},
	"escafandro_legs": {"name": "Casaca do Escafandrista / Diver's Coat", "cost": {"brass_gear": 5, "leather": 8, "fiber": 10, "gold": 310}, "station": "smith_harbor", "level": 13,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "escafandro", "look": "escafandro", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"escafandro_gloves": {"name": "Luvas do Escafandrista / Diver's Gloves", "cost": {"brass_gear": 3, "copper": 8, "leather": 5, "gold": 250}, "station": "smith_harbor", "level": 13,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "escafandro", "look": "escafandro", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"escafandro_boots": {"name": "Botas do Escafandrista / Diver's Boots", "cost": {"copper": 8, "iron": 4, "leather": 5, "gold": 250}, "station": "smith_harbor", "level": 13,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "escafandro", "look": "escafandro", "tier": 6, "health_bonus": 13.0},
	"jarl_gelo_helm": {"name": "Elmo do Jarl do Gelo / Ice Jarl Helm", "cost": {"yeti_tusk": 1, "walrus_ivory": 2, "iron": 8, "leather": 5, "gold": 330}, "station": "smith_snow", "level": 14,
		"info": "+17 de vida máxima e +4% de dano / +17 max health, +4% damage", "slot": "helm", "set": "jarl_gelo", "look": "jarl_gelo", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.04},
	"jarl_gelo_armor": {"name": "Peitoral do Jarl do Gelo / Ice Jarl Breastplate", "cost": {"yeti_hide": 2, "living_ice": 3, "iron": 12, "leather": 10, "gold": 460}, "station": "smith_snow", "level": 14,
		"info": "+75 de vida máxima e +12% de dano / +75 max health, +12% damage", "slot": "armor", "armor": 3, "set": "jarl_gelo", "look": "jarl_gelo", "tier": 6, "health_bonus": 75.0, "damage_mult": 1.12},
	"jarl_gelo_legs": {"name": "Calça do Jarl do Gelo / Ice Jarl Legguards", "cost": {"yeti_hide": 1, "iron": 8, "leather": 8, "gold": 340}, "station": "smith_snow", "level": 14,
		"info": "+22 de vida máxima e +3% de dano / +22 max health, +3% damage", "slot": "bottom", "set": "jarl_gelo", "look": "jarl_gelo", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.03},
	"jarl_gelo_gloves": {"name": "Manoplas do Jarl do Gelo / Ice Jarl Gauntlets", "cost": {"walrus_ivory": 3, "living_ice": 1, "iron": 6, "leather": 5, "gold": 270}, "station": "smith_snow", "level": 14,
		"info": "+13 de vida máxima e +5% de dano / +13 max health, +5% damage", "slot": "gloves", "set": "jarl_gelo", "look": "jarl_gelo", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.05},
	"jarl_gelo_boots": {"name": "Botas do Jarl do Gelo / Ice Jarl Boots", "cost": {"living_ice": 2, "iron": 6, "leather": 6, "gold": 270}, "station": "smith_snow", "level": 14,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "jarl_gelo", "look": "jarl_gelo", "tier": 6, "health_bonus": 13.0},
	"medico_cobre_helm": {"name": "Máscara de Cobre / Copper Mask", "cost": {"brass_gear": 10, "venom_gland": 5, "gold": 450}, "station": "smith", "level": 16,
		"info": "+17 de vida máxima e +4% de dano / +17 max health, +4% damage", "slot": "helm", "set": "medico_cobre", "look": "medico_cobre", "tier": 7, "health_bonus": 17.0, "damage_mult": 1.04},
	"medico_cobre_armor": {"name": "Casaco de Cobre / Copper Coat", "cost": {"brass_gear": 10, "venom_gland": 5, "gold": 450}, "station": "smith", "level": 16,
		"info": "+78 de vida máxima e +12% de dano / +78 max health, +12% damage", "slot": "armor", "armor": 3, "set": "medico_cobre", "look": "medico_cobre", "tier": 7, "health_bonus": 78.0, "damage_mult": 1.12},
	"medico_cobre_legs": {"name": "Abas de Cobre / Copper Coattails", "cost": {"brass_gear": 10, "venom_gland": 5, "gold": 450}, "station": "smith", "level": 16,
		"info": "+22 de vida máxima e +3% de dano / +22 max health, +3% damage", "slot": "bottom", "set": "medico_cobre", "look": "medico_cobre", "tier": 7, "health_bonus": 22.0, "damage_mult": 1.03},
	"medico_cobre_gloves": {"name": "Luvas de Cobre / Copper Gloves", "cost": {"brass_gear": 10, "venom_gland": 5, "gold": 450}, "station": "smith", "level": 16,
		"info": "+14 de vida máxima e +4% de dano / +14 max health, +4% damage", "slot": "gloves", "set": "medico_cobre", "look": "medico_cobre", "tier": 7, "health_bonus": 14.0, "damage_mult": 1.04},
	"medico_cobre_boots": {"name": "Botas de Cobre / Copper Boots", "cost": {"brass_gear": 10, "venom_gland": 5, "gold": 450}, "station": "smith", "level": 16,
		"info": "+14 de vida máxima / +14 max health", "slot": "feet", "set": "medico_cobre", "look": "medico_cobre", "tier": 7, "health_bonus": 14.0},
	"lobo_boreal_helm": {"name": "Elmo do Lobo Boreal / Boreal Wolf Helm", "cost": {"hide": 20, "alpha_fang": 2, "gold": 450}, "station": "smith", "level": 17,
		"info": "+17 de vida máxima e +4% de dano / +17 max health, +4% damage", "slot": "helm", "set": "lobo_boreal", "look": "lobo_boreal", "tier": 7, "health_bonus": 17.0, "damage_mult": 1.04},
	"lobo_boreal_armor": {"name": "Manto do Lobo Boreal / Boreal Wolf Mantle", "cost": {"hide": 20, "alpha_fang": 2, "gold": 450}, "station": "smith", "level": 17,
		"info": "+77 de vida máxima e +13% de dano / +77 max health, +13% damage", "slot": "armor", "armor": 3, "set": "lobo_boreal", "look": "lobo_boreal", "tier": 7, "health_bonus": 77.0, "damage_mult": 1.13},
	"lobo_boreal_legs": {"name": "Calça do Lobo Boreal / Boreal Wolf Legguards", "cost": {"hide": 20, "alpha_fang": 2, "gold": 450}, "station": "smith", "level": 17,
		"info": "+22 de vida máxima e +3% de dano / +22 max health, +3% damage", "slot": "bottom", "set": "lobo_boreal", "look": "lobo_boreal", "tier": 7, "health_bonus": 22.0, "damage_mult": 1.03},
	"lobo_boreal_gloves": {"name": "Garras do Lobo Boreal / Boreal Wolf Claws", "cost": {"hide": 20, "alpha_fang": 2, "gold": 450}, "station": "smith", "level": 17,
		"info": "+14 de vida máxima e +5% de dano / +14 max health, +5% damage", "slot": "gloves", "set": "lobo_boreal", "look": "lobo_boreal", "tier": 7, "health_bonus": 14.0, "damage_mult": 1.05},
	"lobo_boreal_boots": {"name": "Botas do Lobo Boreal / Boreal Wolf Boots", "cost": {"hide": 20, "alpha_fang": 2, "gold": 450}, "station": "smith", "level": 17,
		"info": "+14 de vida máxima / +14 max health", "slot": "feet", "set": "lobo_boreal", "look": "lobo_boreal", "tier": 7, "health_bonus": 14.0},
	"oraculo_violeta_helm": {"name": "Chapéu do Oráculo / Oracle Hat", "cost": {"crystal": 10, "spider_silk": 12, "gold": 450}, "station": "smith", "level": 18,
		"info": "+17 de vida máxima e +5% de dano / +17 max health, +5% damage", "slot": "helm", "set": "oraculo_violeta", "look": "oraculo_violeta", "tier": 7, "health_bonus": 17.0, "damage_mult": 1.05},
	"oraculo_violeta_armor": {"name": "Manto do Oráculo / Oracle Mantle", "cost": {"crystal": 10, "spider_silk": 12, "gold": 450}, "station": "smith", "level": 18,
		"info": "+75 de vida máxima e +14% de dano / +75 max health, +14% damage", "slot": "armor", "armor": 3, "set": "oraculo_violeta", "look": "oraculo_violeta", "tier": 7, "health_bonus": 75.0, "damage_mult": 1.14},
	"oraculo_violeta_legs": {"name": "Túnica do Oráculo / Oracle Robe", "cost": {"crystal": 10, "spider_silk": 12, "gold": 450}, "station": "smith", "level": 18,
		"info": "+22 de vida máxima e +3% de dano / +22 max health, +3% damage", "slot": "bottom", "set": "oraculo_violeta", "look": "oraculo_violeta", "tier": 7, "health_bonus": 22.0, "damage_mult": 1.03},
	"oraculo_violeta_gloves": {"name": "Braçadeiras do Oráculo / Oracle Bracers", "cost": {"crystal": 10, "spider_silk": 12, "gold": 450}, "station": "smith", "level": 18,
		"info": "+13 de vida máxima e +5% de dano / +13 max health, +5% damage", "slot": "gloves", "set": "oraculo_violeta", "look": "oraculo_violeta", "tier": 7, "health_bonus": 13.0, "damage_mult": 1.05},
	"oraculo_violeta_boots": {"name": "Botas do Oráculo / Oracle Boots", "cost": {"crystal": 10, "spider_silk": 12, "gold": 450}, "station": "smith", "level": 18,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "oraculo_violeta", "look": "oraculo_violeta", "tier": 7, "health_bonus": 13.0},
	"oni_rubro_helm": {"name": "Kabuto do Oni Rubro / Crimson Oni Kabuto", "cost": {"leather": 8, "iron": 14, "gold": 450}, "station": "smith", "level": 19,
		"info": "+17 de vida máxima e +5% de dano / +17 max health, +5% damage", "slot": "helm", "set": "oni_rubro", "look": "oni_rubro", "tier": 7, "health_bonus": 17.0, "damage_mult": 1.05},
	"oni_rubro_armor": {"name": "Peitoral do Oni Rubro / Crimson Oni Breastplate", "cost": {"leather": 8, "iron": 14, "gold": 450}, "station": "smith", "level": 19,
		"info": "+79 de vida máxima e +14% de dano / +79 max health, +14% damage", "slot": "armor", "armor": 3, "set": "oni_rubro", "look": "oni_rubro", "tier": 7, "health_bonus": 79.0, "damage_mult": 1.14},
	"oni_rubro_legs": {"name": "Saiote do Oni Rubro / Crimson Oni Tassets", "cost": {"leather": 8, "iron": 14, "gold": 450}, "station": "smith", "level": 19,
		"info": "+23 de vida máxima e +3% de dano / +23 max health, +3% damage", "slot": "bottom", "set": "oni_rubro", "look": "oni_rubro", "tier": 7, "health_bonus": 23.0, "damage_mult": 1.03},
	"oni_rubro_gloves": {"name": "Manoplas do Oni Rubro / Crimson Oni Gauntlets", "cost": {"leather": 8, "iron": 14, "gold": 450}, "station": "smith", "level": 19,
		"info": "+14 de vida máxima e +5% de dano / +14 max health, +5% damage", "slot": "gloves", "set": "oni_rubro", "look": "oni_rubro", "tier": 7, "health_bonus": 14.0, "damage_mult": 1.05},
	"oni_rubro_boots": {"name": "Botas do Oni Rubro / Crimson Oni Boots", "cost": {"leather": 8, "iron": 14, "gold": 450}, "station": "smith", "level": 19,
		"info": "+14 de vida máxima / +14 max health", "slot": "feet", "set": "oni_rubro", "look": "oni_rubro", "tier": 7, "health_bonus": 14.0},
	"colosso_magma_helm": {"name": "Elmo do Colosso / Colossus Helm", "cost": {"molten_stinger": 12, "obsidian_scale": 5, "gold": 450}, "station": "smith", "level": 20,
		"info": "+17 de vida máxima e +4% de dano / +17 max health, +4% damage", "slot": "helm", "set": "colosso_magma", "look": "colosso_magma", "tier": 7, "health_bonus": 17.0, "damage_mult": 1.04},
	"colosso_magma_armor": {"name": "Peitoral do Colosso / Colossus Breastplate", "cost": {"molten_stinger": 12, "obsidian_scale": 5, "gold": 450}, "station": "smith", "level": 20,
		"info": "+81 de vida máxima e +12% de dano / +81 max health, +12% damage", "slot": "armor", "armor": 3, "set": "colosso_magma", "look": "colosso_magma", "tier": 7, "health_bonus": 81.0, "damage_mult": 1.12},
	"colosso_magma_legs": {"name": "Calça do Colosso / Colossus Legguards", "cost": {"molten_stinger": 12, "obsidian_scale": 5, "gold": 450}, "station": "smith", "level": 20,
		"info": "+23 de vida máxima e +3% de dano / +23 max health, +3% damage", "slot": "bottom", "set": "colosso_magma", "look": "colosso_magma", "tier": 7, "health_bonus": 23.0, "damage_mult": 1.03},
	"colosso_magma_gloves": {"name": "Manoplas do Colosso / Colossus Gauntlets", "cost": {"molten_stinger": 12, "obsidian_scale": 5, "gold": 450}, "station": "smith", "level": 20,
		"info": "+14 de vida máxima e +5% de dano / +14 max health, +5% damage", "slot": "gloves", "set": "colosso_magma", "look": "colosso_magma", "tier": 7, "health_bonus": 14.0, "damage_mult": 1.05},
	"colosso_magma_boots": {"name": "Botas do Colosso / Colossus Boots", "cost": {"molten_stinger": 12, "obsidian_scale": 5, "gold": 450}, "station": "smith", "level": 20,
		"info": "+14 de vida máxima / +14 max health", "slot": "feet", "set": "colosso_magma", "look": "colosso_magma", "tier": 7, "health_bonus": 14.0},
	# --- Lendários: relíquias que o Rei Baltar entrega no fim do jogo atual ---
	"jade_lendario_helm": {"name": "Coroa do Bosque Eterno / Eternal Grove Crown", "cost": {"runic_geode": 4, "soul_ember": 10, "gold": 600}, "station": "smith", "level": 22,
		"info": "+22 de vida máxima e +4% de dano / +22 max health, +4% damage", "slot": "helm", "set": "jade_lendario", "look": "jade_lendario", "tier": 8, "health_bonus": 22.0, "damage_mult": 1.04},
	"jade_lendario_armor": {"name": "Peitoral do Bosque Eterno / Eternal Grove Breastplate", "cost": {"runic_geode": 4, "soul_ember": 10, "gold": 600}, "station": "smith", "level": 23,
		"info": "+100 de vida máxima e +11% de dano / +100 max health, +11% damage", "slot": "armor", "armor": 3, "set": "jade_lendario", "look": "jade_lendario", "tier": 8, "health_bonus": 100.0, "damage_mult": 1.11},
	"jade_lendario_legs": {"name": "Calça do Bosque Eterno / Eternal Grove Legguards", "cost": {"runic_geode": 4, "soul_ember": 10, "gold": 600}, "station": "smith", "level": 23,
		"info": "+30 de vida máxima e +3% de dano / +30 max health, +3% damage", "slot": "bottom", "set": "jade_lendario", "look": "jade_lendario", "tier": 8, "health_bonus": 30.0, "damage_mult": 1.03},
	"jade_lendario_gloves": {"name": "Manoplas do Bosque Eterno / Eternal Grove Gauntlets", "cost": {"runic_geode": 4, "soul_ember": 10, "gold": 600}, "station": "smith", "level": 22,
		"info": "+18 de vida máxima e +4% de dano / +18 max health, +4% damage", "slot": "gloves", "set": "jade_lendario", "look": "jade_lendario", "tier": 8, "health_bonus": 18.0, "damage_mult": 1.04},
	"jade_lendario_boots": {"name": "Botas do Bosque Eterno / Eternal Grove Boots", "cost": {"runic_geode": 4, "soul_ember": 10, "gold": 600}, "station": "smith", "level": 22,
		"info": "+18 de vida máxima / +18 max health", "slot": "feet", "set": "jade_lendario", "look": "jade_lendario", "tier": 8, "health_bonus": 18.0},
	"mare_lendaria_helm": {"name": "Elmo das Profundezas / Helm of the Deep", "cost": {"rift_shard": 5, "bog_hide": 10, "gold": 600}, "station": "smith", "level": 25,
		"info": "+20 de vida máxima e +4% de dano / +20 max health, +4% damage", "slot": "helm", "set": "mare_lendaria", "look": "mare_lendaria", "tier": 8, "health_bonus": 20.0, "damage_mult": 1.04},
	"mare_lendaria_armor": {"name": "Peitoral das Profundezas / Breastplate of the Deep", "cost": {"rift_shard": 5, "bog_hide": 10, "gold": 600}, "station": "smith", "level": 26,
		"info": "+92 de vida máxima e +13% de dano / +92 max health, +13% damage", "slot": "armor", "armor": 3, "set": "mare_lendaria", "look": "mare_lendaria", "tier": 8, "health_bonus": 92.0, "damage_mult": 1.13},
	"mare_lendaria_legs": {"name": "Calça das Profundezas / Legguards of the Deep", "cost": {"rift_shard": 5, "bog_hide": 10, "gold": 600}, "station": "smith", "level": 26,
		"info": "+27 de vida máxima e +3% de dano / +27 max health, +3% damage", "slot": "bottom", "set": "mare_lendaria", "look": "mare_lendaria", "tier": 8, "health_bonus": 27.0, "damage_mult": 1.03},
	"mare_lendaria_gloves": {"name": "Manoplas das Profundezas / Gauntlets of the Deep", "cost": {"rift_shard": 5, "bog_hide": 10, "gold": 600}, "station": "smith", "level": 25,
		"info": "+16 de vida máxima e +5% de dano / +16 max health, +5% damage", "slot": "gloves", "set": "mare_lendaria", "look": "mare_lendaria", "tier": 8, "health_bonus": 16.0, "damage_mult": 1.05},
	"mare_lendaria_boots": {"name": "Botas das Profundezas / Boots of the Deep", "cost": {"rift_shard": 5, "bog_hide": 10, "gold": 600}, "station": "smith", "level": 25,
		"info": "+16 de vida máxima / +16 max health", "slot": "feet", "set": "mare_lendaria", "look": "mare_lendaria", "tier": 8, "health_bonus": 16.0},
	"onix_lendario_helm": {"name": "Coroa do Sol Negro / Black Sun Crown", "cost": {"dragon_heart": 3, "dragon_fang": 6, "gold": 600}, "station": "smith", "level": 28,
		"info": "+18 de vida máxima e +5% de dano / +18 max health, +5% damage", "slot": "helm", "set": "onix_lendario", "look": "onix_lendario", "tier": 8, "health_bonus": 18.0, "damage_mult": 1.05},
	"onix_lendario_armor": {"name": "Peitoral do Sol Negro / Black Sun Breastplate", "cost": {"dragon_heart": 3, "dragon_fang": 6, "gold": 600}, "station": "smith", "level": 30,
		"info": "+82 de vida máxima e +15% de dano / +82 max health, +15% damage", "slot": "armor", "armor": 3, "set": "onix_lendario", "look": "onix_lendario", "tier": 8, "health_bonus": 82.0, "damage_mult": 1.15},
	"onix_lendario_legs": {"name": "Calça do Sol Negro / Black Sun Legguards", "cost": {"dragon_heart": 3, "dragon_fang": 6, "gold": 600}, "station": "smith", "level": 30,
		"info": "+24 de vida máxima e +4% de dano / +24 max health, +4% damage", "slot": "bottom", "set": "onix_lendario", "look": "onix_lendario", "tier": 8, "health_bonus": 24.0, "damage_mult": 1.04},
	"onix_lendario_gloves": {"name": "Manoplas do Sol Negro / Black Sun Gauntlets", "cost": {"dragon_heart": 3, "dragon_fang": 6, "gold": 600}, "station": "smith", "level": 28,
		"info": "+15 de vida máxima e +6% de dano / +15 max health, +6% damage", "slot": "gloves", "set": "onix_lendario", "look": "onix_lendario", "tier": 8, "health_bonus": 15.0, "damage_mult": 1.06},
	"onix_lendario_boots": {"name": "Botas do Sol Negro / Black Sun Boots", "cost": {"dragon_heart": 3, "dragon_fang": 6, "gold": 600}, "station": "smith", "level": 28,
		"info": "+15 de vida máxima / +15 max health", "slot": "feet", "set": "onix_lendario", "look": "onix_lendario", "tier": 8, "health_bonus": 15.0},
	# --- Sets de classe: só a classe de "class" forja e veste (tools/alfaiate/classes.py) ---
	"alvorada_helm": {"name": "Elmo da Alvorada / Dawn Helm", "class": "guardian", "cost": {"iron": 8, "runic_geode": 2, "gold": 280}, "station": "smith", "level": 10,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "alvorada", "look": "alvorada", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"alvorada_armor": {"name": "Couraça da Alvorada / Dawn Breastplate", "class": "guardian", "cost": {"iron": 12, "runic_geode": 3, "ancient_core": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+74 de vida máxima e +11% de dano / +74 max health, +11% damage", "slot": "armor", "armor": 3, "set": "alvorada", "look": "alvorada", "tier": 6, "health_bonus": 74.0, "damage_mult": 1.11},
	"alvorada_legs": {"name": "Escarcelas da Alvorada / Dawn Tassets", "class": "guardian", "cost": {"iron": 10, "crystal": 4, "gold": 300}, "station": "smith", "level": 10,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "alvorada", "look": "alvorada", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"alvorada_gloves": {"name": "Manoplas da Alvorada / Dawn Gauntlets", "class": "guardian", "cost": {"iron": 6, "crystal": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "alvorada", "look": "alvorada", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"alvorada_boots": {"name": "Grevas da Alvorada / Dawn Greaves", "class": "guardian", "cost": {"iron": 7, "crystal": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "alvorada", "look": "alvorada", "tier": 6, "health_bonus": 13.0},
	"astral_helm": {"name": "Coroa Astral / Astral Crown", "class": "arcanist", "cost": {"crystal": 5, "soul_ember": 3, "gold": 280}, "station": "smith", "level": 10,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "astral", "look": "astral", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"ossario_helm": {"name": "Crânio do Ossário / Ossuary Skull", "class": "necromancer", "cost": {"crystal": 5, "soul_ember": 3, "gold": 280}, "station": "smith", "level": 10,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "ossario", "look": "ossario", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"astral_armor": {"name": "Mantelete Astral / Astral Mantle", "class": "arcanist", "cost": {"spider_silk": 10, "rift_shard": 3, "lich_phylactery": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+74 de vida máxima e +11% de dano / +74 max health, +11% damage", "slot": "armor", "armor": 3, "set": "astral", "look": "astral", "tier": 6, "health_bonus": 74.0, "damage_mult": 1.11},
	"ossario_armor": {"name": "Couraça do Ossário / Ossuary Cuirass", "class": "necromancer", "cost": {"spider_silk": 10, "rift_shard": 3, "lich_phylactery": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+74 de vida máxima e +11% de dano / +74 max health, +11% damage", "slot": "armor", "armor": 3, "set": "ossario", "look": "ossario", "tier": 6, "health_bonus": 74.0, "damage_mult": 1.11},
	"astral_legs": {"name": "Túnica Astral / Astral Robe", "class": "arcanist", "cost": {"spider_silk": 8, "cursed_page": 2, "soul_ember": 3, "gold": 300}, "station": "smith", "level": 10,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "astral", "look": "astral", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"ossario_legs": {"name": "Grevas do Ossário / Ossuary Greaves", "class": "necromancer", "cost": {"spider_silk": 8, "cursed_page": 2, "soul_ember": 3, "gold": 300}, "station": "smith", "level": 10,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "ossario", "look": "ossario", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"astral_gloves": {"name": "Braceletes Astrais / Astral Bracers", "class": "arcanist", "cost": {"crystal": 3, "rift_shard": 1, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "astral", "look": "astral", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"ossario_gloves": {"name": "Braçadeiras do Ossário / Ossuary Bracers", "class": "necromancer", "cost": {"crystal": 3, "rift_shard": 1, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "ossario", "look": "ossario", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"astral_boots": {"name": "Botas Astrais / Astral Boots", "class": "arcanist", "cost": {"spider_silk": 5, "crystal": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "astral", "look": "astral", "tier": 6, "health_bonus": 13.0},
	"ossario_boots": {"name": "Botas do Ossário / Ossuary Boots", "class": "necromancer", "cost": {"spider_silk": 5, "crystal": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "ossario", "look": "ossario", "tier": 6, "health_bonus": 13.0},
	"fenix_helm": {"name": "Tiara da Fênix / Phoenix Tiara", "class": "arcanist", "cost": {"molten_stinger": 4, "crystal": 3, "gold": 280}, "station": "smith", "level": 10,
		"info": "+14 de vida máxima e +4% de dano / +14 max health, +4% damage", "slot": "helm", "set": "fenix", "look": "fenix", "tier": 6, "health_bonus": 14.0, "damage_mult": 1.04},
	"ceifador_helm": {"name": "Máscara do Ceifador / Reaper Mask", "class": "necromancer", "cost": {"bone_dust": 4, "crystal": 3, "gold": 280}, "station": "smith", "level": 10,
		"info": "+14 de vida máxima e +4% de dano / +14 max health, +4% damage", "slot": "helm", "set": "ceifador", "look": "ceifador", "tier": 6, "health_bonus": 14.0, "damage_mult": 1.04},
	"fenix_armor": {"name": "Casaco da Fênix / Phoenix Coat", "class": "arcanist", "cost": {"spider_silk": 8, "molten_stinger": 6, "dragon_heart": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+62 de vida máxima e +13% de dano / +62 max health, +13% damage", "slot": "armor", "armor": 3, "set": "fenix", "look": "fenix", "tier": 6, "health_bonus": 62.0, "damage_mult": 1.13},
	"ceifador_armor": {"name": "Manto do Ceifador / Reaper Mantle", "class": "necromancer", "cost": {"spider_silk": 8, "bone_dust": 6, "lich_phylactery": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+62 de vida máxima e +13% de dano / +62 max health, +13% damage", "slot": "armor", "armor": 3, "set": "ceifador", "look": "ceifador", "tier": 6, "health_bonus": 62.0, "damage_mult": 1.13},
	"fenix_legs": {"name": "Abas da Fênix / Phoenix Coattails", "class": "arcanist", "cost": {"spider_silk": 8, "molten_stinger": 4, "gold": 300}, "station": "smith", "level": 10,
		"info": "+18 de vida máxima e +3% de dano / +18 max health, +3% damage", "slot": "bottom", "set": "fenix", "look": "fenix", "tier": 6, "health_bonus": 18.0, "damage_mult": 1.03},
	"ceifador_legs": {"name": "Túnica do Ceifador / Reaper Robe", "class": "necromancer", "cost": {"spider_silk": 8, "bone_dust": 4, "gold": 300}, "station": "smith", "level": 10,
		"info": "+18 de vida máxima e +3% de dano / +18 max health, +3% damage", "slot": "bottom", "set": "ceifador", "look": "ceifador", "tier": 6, "health_bonus": 18.0, "damage_mult": 1.03},
	"fenix_gloves": {"name": "Luvas da Fênix / Phoenix Gloves", "class": "arcanist", "cost": {"leather": 5, "molten_stinger": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima e +5% de dano / +11 max health, +5% damage", "slot": "gloves", "set": "fenix", "look": "fenix", "tier": 6, "health_bonus": 11.0, "damage_mult": 1.05},
	"ceifador_gloves": {"name": "Luvas do Ceifador / Reaper Gloves", "class": "necromancer", "cost": {"leather": 5, "bone_dust": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima e +5% de dano / +11 max health, +5% damage", "slot": "gloves", "set": "ceifador", "look": "ceifador", "tier": 6, "health_bonus": 11.0, "damage_mult": 1.05},
	"fenix_boots": {"name": "Botas da Fênix / Phoenix Boots", "class": "arcanist", "cost": {"leather": 6, "obsidian_scale": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima / +11 max health", "slot": "feet", "set": "fenix", "look": "fenix", "tier": 6, "health_bonus": 11.0},
	"ceifador_boots": {"name": "Botas do Ceifador / Reaper Boots", "class": "necromancer", "cost": {"leather": 6, "cursed_page": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima / +11 max health", "slot": "feet", "set": "ceifador", "look": "ceifador", "tier": 6, "health_bonus": 11.0},
	"falcao_helm": {"name": "Capuz do Falcão / Falcon Hood", "class": "ranger", "cost": {"leather": 6, "bat_wing": 4, "marsh_amber": 1, "gold": 280}, "station": "smith", "level": 10,
		"info": "+14 de vida máxima e +4% de dano / +14 max health, +4% damage", "slot": "helm", "set": "falcao", "look": "falcao", "tier": 6, "health_bonus": 14.0, "damage_mult": 1.04},
	"falcao_armor": {"name": "Gibão do Falcão / Falcon Jerkin", "class": "ranger", "cost": {"leather": 10, "bat_wing": 6, "troll_hide": 2, "gold": 420}, "station": "smith", "level": 10,
		"info": "+62 de vida máxima e +13% de dano / +62 max health, +13% damage", "slot": "armor", "armor": 3, "set": "falcao", "look": "falcao", "tier": 6, "health_bonus": 62.0, "damage_mult": 1.13},
	"falcao_legs": {"name": "Abas do Falcão / Falcon Faulds", "class": "ranger", "cost": {"leather": 8, "bat_wing": 4, "gold": 300}, "station": "smith", "level": 10,
		"info": "+18 de vida máxima e +3% de dano / +18 max health, +3% damage", "slot": "bottom", "set": "falcao", "look": "falcao", "tier": 6, "health_bonus": 18.0, "damage_mult": 1.03},
	"falcao_gloves": {"name": "Braçadeiras do Falcão / Falcon Bracers", "class": "ranger", "cost": {"leather": 5, "copper": 6, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima e +5% de dano / +11 max health, +5% damage", "slot": "gloves", "set": "falcao", "look": "falcao", "tier": 6, "health_bonus": 11.0, "damage_mult": 1.05},
	"falcao_boots": {"name": "Botas do Falcão / Falcon Boots", "class": "ranger", "cost": {"leather": 6, "alpha_fang": 2, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima / +11 max health", "slot": "feet", "set": "falcao", "look": "falcao", "tier": 6, "health_bonus": 11.0},
	"serpe_helm": {"name": "Diadema da Serpe / Wyrm Diadem", "class": "ranger", "cost": {"bog_hide": 5, "crystal": 4, "gold": 280}, "station": "smith", "level": 10,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "serpe", "look": "serpe", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"serpe_armor": {"name": "Couraça da Serpe / Wyrm Cuirass", "class": "ranger", "cost": {"bog_hide": 10, "obsidian_scale": 6, "queen_chitin": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+74 de vida máxima e +11% de dano / +74 max health, +11% damage", "slot": "armor", "armor": 3, "set": "serpe", "look": "serpe", "tier": 6, "health_bonus": 74.0, "damage_mult": 1.11},
	"serpe_legs": {"name": "Saia da Serpe / Wyrm Scale Skirt", "class": "ranger", "cost": {"bog_hide": 8, "obsidian_scale": 4, "gold": 300}, "station": "smith", "level": 10,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "serpe", "look": "serpe", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"serpe_gloves": {"name": "Braçadeiras da Serpe / Wyrm Bracers", "class": "ranger", "cost": {"bog_hide": 5, "venom_fang": 2, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "serpe", "look": "serpe", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"serpe_boots": {"name": "Botas da Serpe / Wyrm Boots", "class": "ranger", "cost": {"bog_hide": 6, "crystal": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "serpe", "look": "serpe", "tier": 6, "health_bonus": 13.0},
	"raizes_helm": {"name": "Galhada da Mata / Wildwood Antlers", "class": "druid", "cost": {"wood": 12, "fiber": 10, "marsh_amber": 1, "gold": 280}, "station": "smith", "level": 10,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "raizes", "look": "raizes", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"raizes_armor": {"name": "Manto da Mata / Wildwood Mantle", "class": "druid", "cost": {"fiber": 12, "wood": 12, "queen_chitin": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+74 de vida máxima e +11% de dano / +74 max health, +11% damage", "slot": "armor", "armor": 3, "set": "raizes", "look": "raizes", "tier": 6, "health_bonus": 74.0, "damage_mult": 1.11},
	"raizes_legs": {"name": "Saia de Folhas / Leafweave Skirt", "class": "druid", "cost": {"fiber": 12, "marsh_amber": 2, "gold": 300}, "station": "smith", "level": 10,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "raizes", "look": "raizes", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"raizes_gloves": {"name": "Braçadeiras de Raiz / Root Bracers", "class": "druid", "cost": {"wood": 10, "venom_gland": 4, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "raizes", "look": "raizes", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"raizes_boots": {"name": "Botas de Raiz / Root Boots", "class": "druid", "cost": {"wood": 10, "leather": 5, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "raizes", "look": "raizes", "tier": 6, "health_bonus": 13.0},
	"lunar_helm": {"name": "Chapéu do Bosque Lunar / Moonlit Cap", "class": "druid", "cost": {"mushroom": 10, "soul_ember": 3, "gold": 280}, "station": "smith", "level": 10,
		"info": "+14 de vida máxima e +4% de dano / +14 max health, +4% damage", "slot": "helm", "set": "lunar", "look": "lunar", "tier": 6, "health_bonus": 14.0, "damage_mult": 1.04},
	"lunar_armor": {"name": "Manto do Bosque Lunar / Moonlit Mantle", "class": "druid", "cost": {"mushroom": 12, "soul_ember": 5, "brute_totem": 1, "gold": 420}, "station": "smith", "level": 10,
		"info": "+62 de vida máxima e +13% de dano / +62 max health, +13% damage", "slot": "armor", "armor": 3, "set": "lunar", "look": "lunar", "tier": 6, "health_bonus": 62.0, "damage_mult": 1.13},
	"lunar_legs": {"name": "Saia do Bosque Lunar / Moonlit Skirt", "class": "druid", "cost": {"mushroom": 10, "slime_core": 2, "gold": 300}, "station": "smith", "level": 10,
		"info": "+18 de vida máxima e +3% de dano / +18 max health, +3% damage", "slot": "bottom", "set": "lunar", "look": "lunar", "tier": 6, "health_bonus": 18.0, "damage_mult": 1.03},
	"lunar_gloves": {"name": "Braçadeiras do Bosque Lunar / Moonlit Bracers", "class": "druid", "cost": {"mushroom": 8, "rift_shard": 1, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima e +5% de dano / +11 max health, +5% damage", "slot": "gloves", "set": "lunar", "look": "lunar", "tier": 6, "health_bonus": 11.0, "damage_mult": 1.05},
	"lunar_boots": {"name": "Botas do Bosque Lunar / Moonlit Boots", "class": "druid", "cost": {"mushroom": 8, "leather": 5, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima / +11 max health", "slot": "feet", "set": "lunar", "look": "lunar", "tier": 6, "health_bonus": 11.0},
	"urso_helm": {"name": "Cabeça do Urso-Ancião / Elder Bear Hood", "class": "druid", "cost": {"hide": 10, "runic_geode": 2, "gold": 280}, "station": "smith", "level": 10,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "urso", "look": "urso", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"urso_armor": {"name": "Manto do Urso-Ancião / Elder Bear Mantle", "class": "druid", "cost": {"hide": 14, "troll_hide": 3, "gold": 420}, "station": "smith", "level": 10,
		"info": "+74 de vida máxima e +11% de dano / +74 max health, +11% damage", "slot": "armor", "armor": 3, "set": "urso", "look": "urso", "tier": 6, "health_bonus": 74.0, "damage_mult": 1.11},
	"urso_legs": {"name": "Pele do Urso-Ancião / Elder Bear Hides", "class": "druid", "cost": {"hide": 10, "leather": 5, "gold": 300}, "station": "smith", "level": 10,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "urso", "look": "urso", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"urso_gloves": {"name": "Patas do Urso-Ancião / Elder Bear Paws", "class": "druid", "cost": {"hide": 8, "alpha_fang": 1, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "urso", "look": "urso", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"urso_boots": {"name": "Botas do Urso-Ancião / Elder Bear Boots", "class": "druid", "cost": {"hide": 8, "leather": 5, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "urso", "look": "urso", "tier": 6, "health_bonus": 13.0},
	"tigre_helm": {"name": "Tiara do Tigre / Tiger Circlet", "class": "druid", "cost": {"hide": 8, "alpha_fang": 1, "gold": 280}, "station": "smith", "level": 10,
		"info": "+14 de vida máxima e +4% de dano / +14 max health, +4% damage", "slot": "helm", "set": "tigre", "look": "tigre", "tier": 6, "health_bonus": 14.0, "damage_mult": 1.04},
	"tigre_armor": {"name": "Couro do Tigre / Tiger Hide", "class": "druid", "cost": {"hide": 12, "alpha_fang": 2, "gold": 420}, "station": "smith", "level": 10,
		"info": "+62 de vida máxima e +13% de dano / +62 max health, +13% damage", "slot": "armor", "armor": 3, "set": "tigre", "look": "tigre", "tier": 6, "health_bonus": 62.0, "damage_mult": 1.13},
	"tigre_legs": {"name": "Saia do Tigre / Tiger Skirt", "class": "druid", "cost": {"hide": 10, "leather": 5, "gold": 300}, "station": "smith", "level": 10,
		"info": "+18 de vida máxima e +3% de dano / +18 max health, +3% damage", "slot": "bottom", "set": "tigre", "look": "tigre", "tier": 6, "health_bonus": 18.0, "damage_mult": 1.03},
	"tigre_gloves": {"name": "Garras do Tigre / Tiger Claws", "class": "druid", "cost": {"hide": 6, "goblin_fang": 6, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima e +5% de dano / +11 max health, +5% damage", "slot": "gloves", "set": "tigre", "look": "tigre", "tier": 6, "health_bonus": 11.0, "damage_mult": 1.05},
	"tigre_boots": {"name": "Botas do Tigre / Tiger Boots", "class": "druid", "cost": {"hide": 8, "leather": 5, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima / +11 max health", "slot": "feet", "set": "tigre", "look": "tigre", "tier": 6, "health_bonus": 11.0},
	"aguia_helm": {"name": "Cocar da Águia / Eagle Headdress", "class": "druid", "cost": {"bat_wing": 6, "eyeball_lens": 1, "gold": 280}, "station": "smith", "level": 10,
		"info": "+14 de vida máxima e +4% de dano / +14 max health, +4% damage", "slot": "helm", "set": "aguia", "look": "aguia", "tier": 6, "health_bonus": 14.0, "damage_mult": 1.04},
	"aguia_armor": {"name": "Asas da Águia / Eagle Wings", "class": "druid", "cost": {"bat_wing": 10, "eyeball_lens": 2, "gold": 420}, "station": "smith", "level": 10,
		"info": "+62 de vida máxima e +13% de dano / +62 max health, +13% damage", "slot": "armor", "armor": 3, "set": "aguia", "look": "aguia", "tier": 6, "health_bonus": 62.0, "damage_mult": 1.13},
	"aguia_legs": {"name": "Penas da Águia / Eagle Feathers", "class": "druid", "cost": {"bat_wing": 8, "leather": 5, "gold": 300}, "station": "smith", "level": 10,
		"info": "+18 de vida máxima e +3% de dano / +18 max health, +3% damage", "slot": "bottom", "set": "aguia", "look": "aguia", "tier": 6, "health_bonus": 18.0, "damage_mult": 1.03},
	"aguia_gloves": {"name": "Braçadeiras da Águia / Eagle Bracers", "class": "druid", "cost": {"bat_wing": 6, "leather": 4, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima e +5% de dano / +11 max health, +5% damage", "slot": "gloves", "set": "aguia", "look": "aguia", "tier": 6, "health_bonus": 11.0, "damage_mult": 1.05},
	"aguia_boots": {"name": "Garras da Águia / Eagle Talons", "class": "druid", "cost": {"bat_wing": 6, "leather": 5, "gold": 230}, "station": "smith", "level": 10,
		"info": "+11 de vida máxima / +11 max health", "slot": "feet", "set": "aguia", "look": "aguia", "tier": 6, "health_bonus": 11.0},
	"golfinho_helm": {"name": "Capuz do Golfinho / Dolphin Hood", "class": "druid", "cost": {"bog_hide": 8, "crystal": 4, "gold": 280}, "station": "smith", "level": 10,
		"info": "+17 de vida máxima e +3% de dano / +17 max health, +3% damage", "slot": "helm", "set": "golfinho", "look": "golfinho", "tier": 6, "health_bonus": 17.0, "damage_mult": 1.03},
	"golfinho_armor": {"name": "Manto da Enseada / Cove Mantle", "class": "druid", "cost": {"bog_hide": 12, "marsh_amber": 2, "gold": 420}, "station": "smith", "level": 10,
		"info": "+74 de vida máxima e +11% de dano / +74 max health, +11% damage", "slot": "armor", "armor": 3, "set": "golfinho", "look": "golfinho", "tier": 6, "health_bonus": 74.0, "damage_mult": 1.11},
	"golfinho_legs": {"name": "Saia de Ondas / Wave Skirt", "class": "druid", "cost": {"bog_hide": 8, "crystal": 4, "gold": 300}, "station": "smith", "level": 10,
		"info": "+22 de vida máxima e +2% de dano / +22 max health, +2% damage", "slot": "bottom", "set": "golfinho", "look": "golfinho", "tier": 6, "health_bonus": 22.0, "damage_mult": 1.02},
	"golfinho_gloves": {"name": "Nadadeiras da Enseada / Cove Fins", "class": "druid", "cost": {"bog_hide": 6, "crystal": 3, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima e +4% de dano / +13 max health, +4% damage", "slot": "gloves", "set": "golfinho", "look": "golfinho", "tier": 6, "health_bonus": 13.0, "damage_mult": 1.04},
	"golfinho_boots": {"name": "Botas da Enseada / Cove Boots", "class": "druid", "cost": {"bog_hide": 8, "leather": 5, "gold": 230}, "station": "smith", "level": 10,
		"info": "+13 de vida máxima / +13 max health", "slot": "feet", "set": "golfinho", "look": "golfinho", "tier": 6, "health_bonus": 13.0},
	# --- Armas com modelo próprio e habilidade (tools/blender/new_weapons.py) -------------
	# "class": só essa classe veste; "skin": modelo em assets/weapons; "proc": habilidade
	# que dispara no golpe (regra em GameDirector._weapon_proc).
	"bone_cleaver": {"name": "Cutelo de Osso / Bone Cleaver", "class": "guardian", "skin": "bone_cleaver",
		"cost": {"bone_dust": 6, "goblin_fang": 4, "leather": 2, "gold": 40}, "station": "forge", "level": 3,
		"info": "+24% de dano. Quebra-Ossos: 18% de chance de prender o alvo por 1,2 s e golpear +50% / +24% damage. Bonebreaker: 18% chance to pin the target for 1.2 s and hit +50% harder",
		"slot": "weapon", "tier": 2, "damage_mult": 1.24,
		"proc": {"kind": "shatter", "chance": 0.18, "seconds": 1.2, "scale": 0.5, "name": "Quebra-Ossos / Bonebreaker", "color": Color("#e9cf9a")}},
	"ember_blade": {"name": "Lâmina de Brasa / Ember Blade", "class": "guardian", "skin": "ember_blade",
		"cost": {"iron": 5, "molten_stinger": 2, "essence": 2, "gold": 120}, "station": "forge", "level": 5,
		"info": "+34% de dano. Brasa Viva: 30% de chance de incendiar o alvo (120% do golpe em 4 s) / +34% damage. Living Ember: 30% chance to ignite the target (120% of the hit over 4 s)",
		"slot": "weapon", "tier": 3, "damage_mult": 1.34,
		"proc": {"kind": "burn", "chance": 0.30, "seconds": 4.0, "scale": 1.2, "name": "Brasa Viva / Living Ember", "color": Color("#ff7a3a")}},
	"frost_blade": {"name": "Lâmina Glacial / Frost Blade", "class": "guardian", "skin": "frost_blade",
		"cost": {"iron": 5, "rift_shard": 2, "crystal": 3, "gold": 120}, "station": "forge", "level": 5,
		"info": "+30% de dano e +15 de mana. Toque Gélido: 35% de chance de congelar o alvo por 3 s / +30% damage, +15 max mana. Frozen Touch: 35% chance to chill the target for 3 s",
		"slot": "weapon", "tier": 3, "damage_mult": 1.30, "mana_bonus": 15.0,
		"proc": {"kind": "chill", "chance": 0.35, "seconds": 3.0, "name": "Toque Gélido / Frozen Touch", "color": Color("#52c8ff")}},
	"venom_blade": {"name": "Lâmina Peçonhenta / Venomfang Blade", "class": "guardian", "skin": "venom_blade",
		"cost": {"venom_fang": 2, "venom_gland": 4, "iron": 4, "gold": 160}, "station": "forge", "level": 6,
		"info": "+36% de dano e +4% de crítico. Peçonha: 40% de chance de envenenar (110% do golpe em 5 s) / +36% damage, +4% crit. Venom: 40% chance to poison (110% of the hit over 5 s)",
		"slot": "weapon", "tier": 4, "damage_mult": 1.36, "crit_chance": 0.04,
		"proc": {"kind": "poison", "chance": 0.40, "seconds": 5.0, "scale": 1.1, "name": "Peçonha / Venom", "color": Color("#6ee755")}},
	"sun_blade": {"name": "Lâmina Solar / Sun Blade", "class": "guardian", "skin": "sun_blade",
		"cost": {"iron": 6, "runic_geode": 1, "crystal": 4, "gold": 220}, "station": "forge", "level": 7,
		"info": "+40% de dano. Explosão Solar: a cada 5 golpes, um anel de luz fere quem está em volta (70%) e cura 8 / +40% damage. Solar Burst: every 5th hit, a ring of light hurts everyone around (70%) and heals 8",
		"slot": "weapon", "tier": 4, "damage_mult": 1.40,
		"proc": {"kind": "nova", "every": 5, "radius": 3.4, "scale": 0.7, "heal": 8.0, "name": "Explosão Solar / Solar Burst", "color": Color("#ffc94a")}},
	"void_blade": {"name": "Lâmina do Vazio / Void Blade", "class": "guardian", "skin": "void_blade",
		"cost": {"soul_ember": 4, "crypt_seal": 2, "lich_phylactery": 1, "crystal": 4, "gold": 320}, "station": "forge", "level": 9,
		"info": "+50% de dano. Sede do Vazio: cada golpe devolve 9% do dano em vida e 15% de chance de +6 de mana / +50% damage. Void Thirst: every hit heals 9% of its damage, 15% chance of +6 mana",
		"slot": "weapon", "tier": 5, "damage_mult": 1.50,
		"proc": {"kind": "drain", "scale": 0.09, "mana_chance": 0.15, "mana": 6.0, "name": "Sede do Vazio / Void Thirst", "color": Color("#b46bff")}},
	# Guarnição do Forte Caído (tools/blender/fort_weapons.py)
	"garrison_blade": {"name": "Espada da Guarnição / Garrison Blade", "class": "guardian", "skin": "garrison_blade",
		"cost": {"iron": 12, "crystal": 8, "rift_shard": 3, "gold": 420}, "station": "forge", "level": 12,
		"info": "+56% de dano e +24 de vida. Muralha: a cada 5 golpes, o gelo explode em volta do alvo (75%) e cura 12 / +56% damage, +24 max health. Rampart: every 5th hit, ice bursts around the target (75%) and heals 12",
		"slot": "weapon", "tier": 5, "damage_mult": 1.56, "health_bonus": 24.0,
		"proc": {"kind": "nova", "every": 5, "radius": 3.4, "scale": 0.75, "heal": 12.0, "shout": "MURALHA!", "name": "Muralha / Rampart", "color": Color("#7ce8ff")}},
	"crook_staff": {"name": "Cajado do Pastor / Shepherd's Crook", "class": "arcanist", "skin": "crook_staff",
		"cost": {"fiber": 6, "slime_gel": 3, "honey": 1, "gold": 60}, "station": "forge", "level": 3,
		"info": "+22% de dano e +12 de vida. Raízes: 15% de chance de prender o alvo por 1,5 s / +22% damage, +12 max health. Roots: 15% chance to root the target for 1.5 s",
		"slot": "weapon", "tier": 2, "damage_mult": 1.22, "health_bonus": 12.0,
		"proc": {"kind": "root", "chance": 0.15, "seconds": 1.5, "scale": 0.0, "name": "Raízes / Roots", "color": Color("#8fb040")}},
	"horn_staff": {"name": "Cajado Chifre-Lunar / Moonhorn Staff", "class": "arcanist", "skin": "horn_staff",
		"cost": {"crystal": 4, "soul_ember": 2, "bone_dust": 4, "gold": 140}, "station": "forge", "level": 5,
		"info": "+30% de dano e +20 de mana. Eco Arcano: 25% de chance de uma explosão (60%) em volta do alvo e +5 de mana / +30% damage, +20 max mana. Arcane Echo: 25% chance of a burst (60%) around the target, +5 mana",
		"slot": "weapon", "tier": 3, "damage_mult": 1.30, "mana_bonus": 20.0,
		"proc": {"kind": "burst", "chance": 0.25, "radius": 2.6, "scale": 0.6, "mana": 5.0, "name": "Eco Arcano / Arcane Echo", "color": Color("#b46bff")}},
	"ring_staff": {"name": "Cajado Runa Turquesa / Turquoise Rune Staff", "class": "arcanist", "skin": "ring_staff",
		"cost": {"crystal": 5, "runic_geode": 1, "rift_shard": 2, "gold": 200}, "station": "forge", "level": 7,
		"info": "+36% de dano e +1/s de mana. Maré Turquesa: 20% de chance de curar 10 você e os aliados e desacelerar o alvo / +36% damage, +1/s mana regen. Turquoise Tide: 20% chance to heal you and allies for 10 and slow the target",
		"slot": "weapon", "tier": 4, "damage_mult": 1.36, "mana_regen": 1.0,
		"proc": {"kind": "tide", "chance": 0.20, "heal": 10.0, "radius": 6.0, "seconds": 2.5, "name": "Maré Turquesa / Turquoise Tide", "color": Color("#2fd0e6")}},
	"vigil_staff": {"name": "Cajado da Vigília / Vigil Staff", "class": "arcanist", "skin": "vigil_staff",
		"cost": {"crystal": 12, "iron": 6, "soul_ember": 4, "gold": 420}, "station": "forge", "level": 12,
		"info": "+54% de dano e +25 de mana. Lanterna Fria: 25% de chance de uma explosão (65%) em volta do alvo e +6 de mana / +54% damage, +25 max mana. Cold Lantern: 25% chance of a burst (65%) around the target, +6 mana",
		"slot": "weapon", "tier": 5, "damage_mult": 1.54, "mana_bonus": 25.0,
		"proc": {"kind": "burst", "chance": 0.25, "radius": 2.8, "scale": 0.65, "mana": 6.0, "shout": "VIGÍLIA!", "name": "Lanterna Fria / Cold Lantern", "color": Color("#6ce4ff")}},
	# Coleções Maré, Jade, Fênix, Ônix e Eclipse (tools/blender/tide_weapons.py, jade_onyx.py, eclipse_phoenix.py).
	# De onde vêm: Masteries.QUESTS ("arma_..."), WEAPON_DROPS e o baú do Altar do Inverno.
	"tide_blade": {"name": "Lâmina da Ressaca / Undertow Blade", "class": "guardian", "skin": "tide_blade",
		"cost": {"iron": 10, "bog_hide": 4, "crystal": 6, "gold": 340}, "station": "forge", "level": 10,
		"info": "+52% de dano e +15 de vida. Ressaca: 18% de chance de curar 10 você e os aliados e desacelerar o alvo / +52% damage, +15 max health. Undertow: 18% chance to heal you and allies for 10 and slow the target",
		"slot": "weapon", "tier": 5, "damage_mult": 1.52, "health_bonus": 15.0,
		"proc": {"kind": "tide", "chance": 0.18, "heal": 10.0, "radius": 6.0, "seconds": 2.5, "name": "Ressaca / Undertow", "color": Color("#38d6c4")}},
	"tide_staff": {"name": "Cajado da Pérola / Pearl Staff", "class": "arcanist", "skin": "tide_staff",
		"cost": {"crystal": 9, "bog_hide": 4, "soul_ember": 2, "gold": 340}, "station": "forge", "level": 10,
		"info": "+48% de dano e +1/s de mana. Maré de Pérola: 22% de chance de curar 12 você e os aliados e desacelerar o alvo / +48% damage, +1/s mana regen. Pearl Tide: 22% chance to heal you and allies for 12 and slow the target",
		"slot": "weapon", "tier": 5, "damage_mult": 1.48, "mana_regen": 1.0,
		"proc": {"kind": "tide", "chance": 0.22, "heal": 12.0, "radius": 6.0, "seconds": 2.5, "name": "Maré de Pérola / Pearl Tide", "color": Color("#38d6c4")}},
	"tide_bow": {"name": "Arco de Coral / Coral Bow", "class": "ranger", "skin": "tide_bow",
		"cost": {"spider_silk": 8, "bog_hide": 5, "crystal": 6, "gold": 340}, "station": "forge", "level": 10,
		"info": "+48% de dano e +4% de crítico. Água Funda: 30% de chance de desacelerar o alvo por 3,5 s / +48% damage, +4% crit. Deep Water: 30% chance to slow the target for 3.5 s",
		"slot": "weapon", "tier": 5, "damage_mult": 1.48, "crit_chance": 0.04,
		"proc": {"kind": "chill", "chance": 0.3, "seconds": 3.5, "name": "Água Funda / Deep Water", "color": Color("#38d6c4")}},
	"jade_blade": {"name": "Espada da Magnólia / Magnolia Sword", "class": "guardian", "skin": "jade_blade",
		"cost": {"iron": 10, "marsh_amber": 2, "crystal": 8, "gold": 380}, "station": "forge", "level": 11,
		"info": "+54% de dano e +22 de vida. Raiz de Jade: 16% de chance de prender o alvo por 1,3 s e golpear +40% / +54% damage, +22 max health. Jade Root: 16% chance to pin the target for 1.3 s and hit +40% harder",
		"slot": "weapon", "tier": 5, "damage_mult": 1.54, "health_bonus": 22.0,
		"proc": {"kind": "shatter", "chance": 0.16, "seconds": 1.3, "scale": 0.4, "name": "Raiz de Jade / Jade Root", "color": Color("#5fe0a0")}},
	"jade_staff": {"name": "Cajado do Orvalho / Dewdrop Staff", "class": "arcanist", "skin": "jade_staff",
		"cost": {"crystal": 10, "marsh_amber": 2, "honey": 3, "gold": 380}, "station": "forge", "level": 11,
		"info": "+51% de dano e +18 de vida. Orvalho: cada golpe devolve 6% do dano em vida e 20% de chance de +6 de mana / +51% damage, +18 max health. Dew: every hit heals 6% of its damage, 20% chance of +6 mana",
		"slot": "weapon", "tier": 5, "damage_mult": 1.51, "health_bonus": 18.0,
		"proc": {"kind": "drain", "scale": 0.06, "mana_chance": 0.2, "mana": 6.0, "name": "Orvalho / Dew", "color": Color("#5fe0a0")}},
	"jade_bow": {"name": "Arco das Trepadeiras / Vine Bow", "class": "ranger", "skin": "jade_bow",
		"cost": {"spider_silk": 9, "marsh_amber": 2, "fiber": 12, "gold": 380}, "station": "forge", "level": 11,
		"info": "+51% de dano e +15 de vida. Trepadeira: 18% de chance de prender o alvo por 1,4 s / +51% damage, +15 max health. Creeper: 18% chance to root the target for 1.4 s",
		"slot": "weapon", "tier": 5, "damage_mult": 1.51, "health_bonus": 15.0,
		"proc": {"kind": "root", "chance": 0.18, "seconds": 1.4, "name": "Trepadeira / Creeper", "color": Color("#5fe0a0")}},
	"phoenix_blade": {"name": "Sabre da Fênix / Phoenix Saber", "class": "guardian", "skin": "phoenix_blade",
		"cost": {"iron": 14, "molten_stinger": 5, "dragon_scale": 2, "gold": 520}, "station": "forge", "level": 13,
		"info": "+60% de dano. Asa em Chamas: 32% de chance de incendiar o alvo (140% do golpe em 4 s) / +60% damage. Burning Wing: 32% chance to ignite the target (140% of the hit over 4 s)",
		"slot": "weapon", "tier": 6, "damage_mult": 1.60,
		"proc": {"kind": "burn", "chance": 0.32, "seconds": 4.0, "scale": 1.4, "name": "Asa em Chamas / Burning Wing", "color": Color("#ff8a3a")}},
	"phoenix_staff": {"name": "Cajado do Renascimento / Rebirth Staff", "class": "arcanist", "skin": "phoenix_staff",
		"cost": {"crystal": 14, "molten_stinger": 5, "soul_ember": 4, "gold": 520}, "station": "forge", "level": 13,
		"info": "+58% de dano e +25 de mana. Renascer: a cada 6 golpes, um anel de fogo fere quem está em volta (75%) e cura 14 / +58% damage, +25 max mana. Rebirth: every 6th hit, a ring of fire hurts everyone around (75%) and heals 14",
		"slot": "weapon", "tier": 6, "damage_mult": 1.58, "mana_bonus": 25.0,
		"proc": {"kind": "nova", "every": 6, "radius": 3.2, "scale": 0.75, "heal": 14.0, "shout": "RENASCER!", "name": "Renascer / Rebirth", "color": Color("#ff8a3a")}},
	"phoenix_bow": {"name": "Arco das Asas de Fogo / Firewing Bow", "class": "ranger", "skin": "phoenix_bow",
		"cost": {"spider_silk": 10, "molten_stinger": 5, "dragon_scale": 2, "gold": 520}, "station": "forge", "level": 13,
		"info": "+59% de dano e +4% de crítico. Pena Ardente: 30% de chance de incendiar o alvo (120% do tiro em 4 s) / +59% damage, +4% crit. Burning Feather: 30% chance to ignite the target (120% of the shot over 4 s)",
		"slot": "weapon", "tier": 6, "damage_mult": 1.59, "crit_chance": 0.04,
		"proc": {"kind": "burn", "chance": 0.3, "seconds": 4.0, "scale": 1.2, "name": "Pena Ardente / Burning Feather", "color": Color("#ff8a3a")}},
	"onyx_blade": {"name": "Khopesh do Escaravelho / Scarab Khopesh", "class": "guardian", "skin": "onyx_blade",
		"cost": {"iron": 16, "obsidian_scale": 6, "runic_geode": 2, "gold": 600}, "station": "forge", "level": 14,
		"info": "+62% de dano e +25 de vida. Sol Negro: a cada 5 golpes, um anel de luz fere quem está em volta (80%) e cura 12 / +62% damage, +25 max health. Black Sun: every 5th hit, a ring of light hurts everyone around (80%) and heals 12",
		"slot": "weapon", "tier": 6, "damage_mult": 1.62, "health_bonus": 25.0,
		"proc": {"kind": "nova", "every": 5, "radius": 3.4, "scale": 0.8, "heal": 12.0, "shout": "SOL NEGRO!", "name": "Sol Negro / Black Sun", "color": Color("#ffc04a")}},
	"onyx_staff": {"name": "Cajado do Disco Solar / Sun Disk Staff", "class": "arcanist", "skin": "onyx_staff",
		"cost": {"crystal": 16, "obsidian_scale": 5, "runic_geode": 2, "gold": 600}, "station": "forge", "level": 14,
		"info": "+60% de dano e +30 de mana. Meio-Dia: 26% de chance de uma explosão (70%) em volta do alvo e +6 de mana / +60% damage, +30 max mana. High Noon: 26% chance of a burst (70%) around the target, +6 mana",
		"slot": "weapon", "tier": 6, "damage_mult": 1.60, "mana_bonus": 30.0,
		"proc": {"kind": "burst", "chance": 0.26, "radius": 2.9, "scale": 0.7, "mana": 6.0, "shout": "MEIO-DIA!", "name": "Meio-Dia / High Noon", "color": Color("#ffc04a")}},
	"onyx_bow": {"name": "Arco do Falcão / Falcon Bow", "class": "ranger", "skin": "onyx_bow",
		"cost": {"spider_silk": 10, "obsidian_scale": 6, "runic_geode": 2, "gold": 600}, "station": "forge", "level": 14,
		"info": "+61% de dano e +7% de crítico. Olho do Falcão: 20% de chance de prender o alvo por 1 s e acertar +45% / +61% damage, +7% crit. Falcon Eye: 20% chance to pin the target for 1 s and hit +45% harder",
		"slot": "weapon", "tier": 6, "damage_mult": 1.61, "crit_chance": 0.07,
		"proc": {"kind": "shatter", "chance": 0.2, "seconds": 1.0, "scale": 0.45, "name": "Olho do Falcão / Falcon Eye", "color": Color("#ffc04a")}},
	"eclipse_blade": {"name": "Espada do Eclipse / Eclipse Sword", "class": "guardian", "skin": "eclipse_blade",
		"cost": {"iron": 14, "living_ice": 4, "rift_shard": 5, "soul_ember": 6, "gold": 720}, "station": "forge", "level": 15,
		"info": "+66% de dano. Sombra Viva: cada golpe devolve 10% do dano em vida e 15% de chance de +6 de mana / +66% damage. Living Shadow: every hit heals 10% of its damage, 15% chance of +6 mana",
		"slot": "weapon", "tier": 6, "damage_mult": 1.66,
		"proc": {"kind": "drain", "scale": 0.1, "mana_chance": 0.15, "mana": 6.0, "name": "Sombra Viva / Living Shadow", "color": Color("#a98bff")}},
	"eclipse_staff": {"name": "Cajado das Órbitas / Orbital Staff", "class": "arcanist", "skin": "eclipse_staff",
		"cost": {"crystal": 12, "living_ice": 4, "rift_shard": 5, "soul_ember": 6, "gold": 720}, "station": "forge", "level": 15,
		"info": "+64% de dano e +35 de mana. Alinhamento: 28% de chance de uma explosão (75%) em volta do alvo e +7 de mana / +64% damage, +35 max mana. Alignment: 28% chance of a burst (75%) around the target, +7 mana",
		"slot": "weapon", "tier": 6, "damage_mult": 1.64, "mana_bonus": 35.0,
		"proc": {"kind": "burst", "chance": 0.28, "radius": 3.0, "scale": 0.75, "mana": 7.0, "shout": "ECLIPSE!", "name": "Alinhamento / Alignment", "color": Color("#a98bff")}},
	"eclipse_bow": {"name": "Arco Estelar / Star Bow", "class": "ranger", "skin": "eclipse_bow",
		"cost": {"spider_silk": 12, "rift_shard": 5, "crystal": 8, "living_ice": 4, "gold": 720}, "station": "forge", "level": 15,
		"info": "+65% de dano e +6% de crítico. Estrela Cadente: 22% de chance de uma explosão (65%) em volta do alvo e +4 de mana / +65% damage, +6% crit. Falling Star: 22% chance of a burst (65%) around the target, +4 mana",
		"slot": "weapon", "tier": 6, "damage_mult": 1.65, "crit_chance": 0.06,
		"proc": {"kind": "burst", "chance": 0.22, "radius": 2.7, "scale": 0.65, "mana": 4.0, "shout": "ESTRELA!", "name": "Estrela Cadente / Falling Star", "color": Color("#a98bff")}},
	# Garras do Druida: vêm em par (tools/blender/druid_claws.py), no mesmo grau dos cajados
	"fang_claws": {"name": "Garras de Presa / Fang Claws", "class": "druid", "skin": "fang_claws",
		"cost": {"goblin_fang": 4, "hide": 3, "fiber": 6, "gold": 60}, "station": "forge", "level": 3,
		"info": "+22% de dano e +12 de vida. Presas Cravadas: 15% de chance de prender o alvo por 1,5 s / +22% damage, +12 max health. Sunken Fangs: 15% chance to root the target for 1.5 s",
		"slot": "weapon", "tier": 2, "damage_mult": 1.22, "health_bonus": 12.0,
		"proc": {"kind": "root", "chance": 0.15, "seconds": 1.5, "scale": 0.0, "name": "Presas Cravadas / Sunken Fangs", "color": Color("#ffc860")}},
	"venom_claws": {"name": "Garras Peçonhentas / Venom Claws", "class": "druid", "skin": "venom_claws",
		"cost": {"venom_fang": 2, "bog_hide": 3, "spider_silk": 4, "gold": 140}, "station": "forge", "level": 5,
		"info": "+30% de dano e +20 de mana. Peçonha: 30% de chance de envenenar (90% do golpe em 4 s) / +30% damage, +20 max mana. Venom: 30% chance to poison (90% of the hit over 4 s)",
		"slot": "weapon", "tier": 3, "damage_mult": 1.30, "mana_bonus": 20.0,
		"proc": {"kind": "poison", "chance": 0.30, "seconds": 4.0, "scale": 0.9, "name": "Peçonha / Venom", "color": Color("#8dff4a")}},
	"frost_claws": {"name": "Garras Glaciais / Glacial Claws", "class": "druid", "skin": "frost_claws",
		"cost": {"crystal": 5, "rift_shard": 2, "iron": 4, "gold": 200}, "station": "forge", "level": 7,
		"info": "+36% de dano e +1/s de mana. Degelo: 20% de chance de curar 10 você e os aliados e desacelerar o alvo / +36% damage, +1/s mana regen. Thaw: 20% chance to heal you and allies for 10 and slow the target",
		"slot": "weapon", "tier": 4, "damage_mult": 1.36, "mana_regen": 1.0,
		"proc": {"kind": "tide", "chance": 0.20, "heal": 10.0, "radius": 6.0, "seconds": 2.5, "name": "Degelo / Thaw", "color": Color("#8fe6ff")}},
	"dragon_claws": {"name": "Garras do Dragão / Dragon Claws", "class": "druid", "skin": "dragon_claws",
		"cost": {"crystal": 8, "iron": 8, "soul_ember": 4, "gold": 420}, "station": "forge", "level": 12,
		"info": "+54% de dano e +25 de mana. Brasa do Dragão: 25% de chance de uma explosão (65%) em volta do alvo e +6 de mana / +54% damage, +25 max mana. Dragon Ember: 25% chance of a burst (65%) around the target, +6 mana",
		"slot": "weapon", "tier": 5, "damage_mult": 1.54, "mana_bonus": 25.0,
		"proc": {"kind": "burst", "chance": 0.25, "radius": 2.8, "scale": 0.65, "mana": 6.0, "shout": "DRAGÃO!", "name": "Brasa do Dragão / Dragon Ember", "color": Color("#ff8a2c")}},
	"thorn_bow": {"name": "Arco Espinho / Thornwood Bow", "class": "ranger", "skin": "thorn_bow",
		"cost": {"spider_silk": 4, "bog_hide": 2, "goblin_fang": 3, "gold": 50}, "station": "forge", "level": 3,
		"info": "+25% de dano. Espinhos Podres: 30% de chance de envenenar (90% do tiro em 4 s) / +25% damage. Rotthorns: 30% chance to poison (90% of the shot over 4 s)",
		"slot": "weapon", "tier": 2, "damage_mult": 1.25,
		"proc": {"kind": "poison", "chance": 0.30, "seconds": 4.0, "scale": 0.9, "name": "Espinhos Podres / Rotthorns", "color": Color("#6ee755")}},
	"amber_bow": {"name": "Arco Âmbar / Amber Bow", "class": "ranger", "skin": "amber_bow",
		"cost": {"marsh_amber": 2, "spider_silk": 5, "bog_hide": 3, "gold": 130}, "station": "forge", "level": 5,
		"info": "+31% de dano e +6% de crítico. Âmbar Preso: 20% de chance de prender o alvo por 1,2 s e acertar +30% / +31% damage, +6% crit. Trapped in Amber: 20% chance to pin the target for 1.2 s and hit +30% harder",
		"slot": "weapon", "tier": 3, "damage_mult": 1.31, "crit_chance": 0.06,
		"proc": {"kind": "shatter", "chance": 0.20, "seconds": 1.2, "scale": 0.3, "name": "Âmbar Preso / Trapped in Amber", "color": Color("#e0a458")}},
	"glacial_bow": {"name": "Arco Meia-Lua Glacial / Glacial Crescent Bow", "class": "ranger", "skin": "glacial_bow",
		"cost": {"rift_shard": 3, "crystal": 5, "spider_silk": 4, "gold": 180}, "station": "forge", "level": 7,
		"info": "+38% de dano e +4% de crítico. Geada: 30% de chance de congelar o alvo por 3,5 s / +38% damage, +4% crit. Frostbite: 30% chance to chill the target for 3.5 s",
		"slot": "weapon", "tier": 4, "damage_mult": 1.38, "crit_chance": 0.04,
		"proc": {"kind": "chill", "chance": 0.30, "seconds": 3.5, "name": "Geada / Frostbite", "color": Color("#94e0d8")}},
	"sentry_bow": {"name": "Arco da Sentinela / Sentry Bow", "class": "ranger", "skin": "sentry_bow",
		"cost": {"iron": 8, "crystal": 8, "spider_silk": 8, "gold": 420}, "station": "forge", "level": 12,
		"info": "+55% de dano e +5% de crítico. Alto Lá: 20% de chance de prender o alvo por 1,2 s e acertar +40% / +55% damage, +5% crit. Halt: 20% chance to pin the target for 1.2 s and hit +40% harder",
		"slot": "weapon", "tier": 5, "damage_mult": 1.55, "crit_chance": 0.05,
		"proc": {"kind": "shatter", "chance": 0.20, "seconds": 1.2, "scale": 0.4, "name": "Alto Lá / Halt", "color": Color("#8cd8ff")}},
	# Armas de mão do Patrulheiro: vêm em par e mudam o estilo ("gun" = chave de GUNS)
	"briar_handbow": {"name": "Minibestas de Espinho / Briar Handbows", "class": "ranger", "skin": "briar_handbow", "gun": "handbow",
		"cost": {"bog_hide": 3, "spider_silk": 5, "goblin_fang": 4, "gold": 180}, "station": "forge", "level": 8,
		"info": "Par de minibestas: 12 virotes, tiro rápido. +28% de dano. Sarça: 14% de chance de prender por 1 s / Pair of handbows: 12 bolts, fast shots. +28% damage. Briar: 14% chance to root for 1 s",
		"slot": "weapon", "tier": 3, "damage_mult": 1.28,
		"proc": {"kind": "root", "chance": 0.14, "seconds": 1.0, "name": "Sarça / Briar", "color": Color("#7fcf5a")}},
	"gilded_pistol": {"name": "Garruchas Douradas / Gilded Flintlocks", "class": "ranger", "skin": "gilded_pistol", "gun": "pistol",
		"cost": {"iron": 6, "leather": 4, "crystal": 2, "gold": 180}, "station": "forge", "level": 8,
		"info": "Par de garruchas: 8 tiros fortes, alcance curto. +28% de dano. Pólvora Quente: 25% de chance de queimar (80% do tiro em 3 s) / Pair of flintlocks: 8 heavy shots, short range. +28% damage. Hot Powder: 25% chance to burn (80% of the shot over 3 s)",
		"slot": "weapon", "tier": 3, "damage_mult": 1.28,
		"proc": {"kind": "burn", "chance": 0.25, "seconds": 3.0, "scale": 0.8, "name": "Pólvora Quente / Hot Powder", "color": Color("#ffa24a")}},
	"bronze_handbow": {"name": "Minibestas de Bronze / Bronze Handbows", "class": "ranger", "skin": "bronze_handbow", "gun": "handbow",
		"cost": {"copper": 8, "iron": 4, "spider_silk": 5, "gold": 280}, "station": "forge", "level": 10,
		"info": "Par de minibestas: 12 virotes, tiro rápido. +38% de dano e +4% de crítico. Virote Pesado: 14% de chance de travar por 0,6 s e acertar +40% / Pair of handbows: 12 bolts, fast shots. +38% damage, +4% crit. Heavy Bolt: 14% chance to pin for 0.6 s and hit +40% harder",
		"slot": "weapon", "tier": 4, "damage_mult": 1.38, "crit_chance": 0.04,
		"proc": {"kind": "shatter", "chance": 0.14, "seconds": 0.6, "scale": 0.4, "name": "Virote Pesado / Heavy Bolt", "color": Color("#e0b064")}},
	"flare_pistol": {"name": "Bacamartes do Clarão / Flare Blunderbusses", "class": "ranger", "skin": "flare_pistol", "gun": "pistol",
		"cost": {"iron": 8, "rift_shard": 3, "leather": 4, "gold": 280}, "station": "forge", "level": 10,
		"info": "Par de bacamartes: 8 tiros fortes, alcance curto. +40% de dano. Clarão: 20% de chance de explodir em volta do alvo (50% do tiro) / Pair of blunderbusses: 8 heavy shots, short range. +40% damage. Flare: 20% chance to burst around the target (50% of the shot)",
		"slot": "weapon", "tier": 4, "damage_mult": 1.40,
		"proc": {"kind": "burst", "chance": 0.20, "radius": 2.4, "scale": 0.5, "mana": 3.0, "shout": "CLARÃO!", "name": "Clarão / Flare", "color": Color("#ffc46a")}},
}
## Como cada modelo novo se encaixa na mão: espada = onde fica a aura; cajado = ponta de baixo
## (não entra no chão), posição e cor do cristal; arco = amarras da corda e alcance.
const WEAPON_RIG := {
	"tide_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#38d6c4")},
	"tide_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.82, 0.0), "light": Color("#38d6c4")},
	"tide_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	"jade_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#5fe0a0")},
	"jade_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.82, 0.0), "light": Color("#5fe0a0")},
	"jade_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	"phoenix_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#ff8a3a")},
	"phoenix_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.85, 0.0), "light": Color("#ff8a3a")},
	"phoenix_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	"onyx_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#ffc04a")},
	"onyx_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.868, 0.0), "light": Color("#ffc04a")},
	"onyx_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	"eclipse_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#a98bff")},
	"eclipse_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.814, 0.0), "light": Color("#a98bff")},
	"eclipse_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	"bone_cleaver": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.26, "light": Color("#ffb060")},
	"ember_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#ff7a3a")},
	"frost_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#52c8ff")},
	"venom_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#6ee755")},
	"sun_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#ffc94a")},
	"void_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#b46bff")},
	"garrison_blade": {"aura": Vector3(0.0, -0.15, 0.0), "radius": 0.2, "light": Color("#6ce4ff")},
	"vigil_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.77, 0.0), "light": Color("#6ce4ff")},
	"sentry_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	"horn_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.82, 0.0), "light": Color("#b46bff")},
	"ring_staff": {"bottom": 0.94, "crystal": Vector3(0.0, 0.86, 0.0), "light": Color("#2fd0e6")},
	"crook_staff": {"bottom": 0.94, "crystal": Vector3(0.20, 0.72, 0.0), "light": Color("#2fd0e6")},
	"glacial_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	"amber_bow": {"nock_top": Vector3(0.265, 0.606, 0.0), "nock_bottom": Vector3(0.265, -0.606, 0.0), "nock_rest": Vector3(0.265, 0.0, 0.0), "reach": 0.64},
	# garras do Druida: uma em cada mão; "tip" = ponta da lâmina do meio
	"fang_claws": {"claws": true, "tip": Vector3(0.32, 0.0, -0.01)},
	"venom_claws": {"claws": true, "tip": Vector3(0.35, 0.0, -0.02)},
	"frost_claws": {"claws": true, "tip": Vector3(0.36, 0.0, 0.02)},
	"dragon_claws": {"claws": true, "tip": Vector3(0.37, 0.0, -0.02)},
	# armas de uma mão do Patrulheiro (tools/blender/sidearms.py): uma em cada mão, +X = para onde atira
	"gilded_pistol": {"sidearm": true, "muzzle": Vector3(0.50, 0.137, 0.0)},
	"flare_pistol": {"sidearm": true, "muzzle": Vector3(0.40, 0.135, 0.0)},
	"bronze_handbow": {"sidearm": true, "muzzle": Vector3(0.47, 0.150, 0.0)},
	"briar_handbow": {"sidearm": true, "muzzle": Vector3(0.45, 0.147, 0.0)},
	"thorn_bow": {"nock_top": Vector3(0.266, 0.598, 0.0), "nock_bottom": Vector3(0.266, -0.598, 0.0), "nock_rest": Vector3(0.266, 0.0, 0.0), "reach": 0.64},
}
const RECIPE_ORDER := [
	"stone_axe", "sharp_axe", "stone_pick", "tempered_weapon", "fang_blade", "hunter_trophy",
	"leather_armor", "copper_axe", "copper_pick", "iron_axe", "iron_pick", "iron_armor",
	"voltaic_hammer", "rift_cleaver", "venom_bow", "soul_staff", "diamond_axe", "dragon_greatsword",
	"runic_armor", "health_potion", "mana_potion", "strength_potion", "defense_potion", "regen_elixir", "fire_ward_potion",
	"antidote", "bandage", "fishing_rod",
	"planks", "tanned_leather", "restored_grimoire", "summoning_core",
	"iron_shield", "marsh_shield", "troll_shield", "runic_shield", "dragon_shield",
	"leather_helm", "leather_legs", "leather_gloves", "leather_boots",
	"andarilho_helm", "andarilho_armor", "andarilho_legs", "andarilho_gloves", "andarilho_boots",
	"iron_helm", "iron_legs", "iron_gloves", "iron_boots",
	"blue_iron_helm", "blue_iron_armor", "blue_iron_legs", "blue_iron_gloves", "blue_iron_boots",
	"pelagem_helm", "pelagem_armor", "pelagem_legs", "pelagem_gloves", "pelagem_boots",
	"sombrio_helm", "sombrio_armor", "sombrio_legs", "sombrio_gloves", "sombrio_boots",
	"marsh_helm", "marsh_armor", "marsh_legs", "marsh_gloves", "marsh_boots",
	"crypt_helm", "crypt_armor", "crypt_legs", "crypt_gloves", "crypt_boots",
	"safira_helm", "safira_armor", "safira_legs", "safira_gloves", "safira_boots",
	"noturno_helm", "noturno_armor", "noturno_legs", "noturno_gloves", "noturno_boots",
	"carmesim_helm", "carmesim_armor", "carmesim_legs", "carmesim_gloves", "carmesim_boots",
	"real_helm", "real_armor", "real_legs", "real_gloves", "real_boots",
	"vigia_helm", "vigia_armor", "vigia_legs", "vigia_gloves", "vigia_boots",
	"dragon_helm", "dragon_legs", "dragon_gloves", "dragon_boots",
	"spirit_dragon_helm", "spirit_dragon_armor", "spirit_dragon_legs", "spirit_dragon_gloves", "spirit_dragon_boots",
	"alvorada_helm", "alvorada_armor", "alvorada_legs", "alvorada_gloves", "alvorada_boots",
	"astral_helm", "astral_armor", "astral_legs", "astral_gloves", "astral_boots",
	"ossario_helm", "ossario_armor", "ossario_legs", "ossario_gloves", "ossario_boots",
	"fenix_helm", "fenix_armor", "fenix_legs", "fenix_gloves", "fenix_boots",
	"ceifador_helm", "ceifador_armor", "ceifador_legs", "ceifador_gloves", "ceifador_boots",
	"falcao_helm", "falcao_armor", "falcao_legs", "falcao_gloves", "falcao_boots",
	"serpe_helm", "serpe_armor", "serpe_legs", "serpe_gloves", "serpe_boots",
	"raizes_helm", "raizes_armor", "raizes_legs", "raizes_gloves", "raizes_boots",
	"lunar_helm", "lunar_armor", "lunar_legs", "lunar_gloves", "lunar_boots",
	"urso_helm", "urso_armor", "urso_legs", "urso_gloves", "urso_boots",
	"tigre_helm", "tigre_armor", "tigre_legs", "tigre_gloves", "tigre_boots",
	"aguia_helm", "aguia_armor", "aguia_legs", "aguia_gloves", "aguia_boots",
	"golfinho_helm", "golfinho_armor", "golfinho_legs", "golfinho_gloves", "golfinho_boots",
	"escafandro_helm", "escafandro_armor", "escafandro_legs", "escafandro_gloves", "escafandro_boots",
	"jarl_gelo_helm", "jarl_gelo_armor", "jarl_gelo_legs", "jarl_gelo_gloves", "jarl_gelo_boots",
	"medico_cobre_helm", "medico_cobre_armor", "medico_cobre_legs", "medico_cobre_gloves", "medico_cobre_boots",
	"lobo_boreal_helm", "lobo_boreal_armor", "lobo_boreal_legs", "lobo_boreal_gloves", "lobo_boreal_boots",
	"oraculo_violeta_helm", "oraculo_violeta_armor", "oraculo_violeta_legs", "oraculo_violeta_gloves", "oraculo_violeta_boots",
	"oni_rubro_helm", "oni_rubro_armor", "oni_rubro_legs", "oni_rubro_gloves", "oni_rubro_boots",
	"colosso_magma_helm", "colosso_magma_armor", "colosso_magma_legs", "colosso_magma_gloves", "colosso_magma_boots",
	"jade_lendario_helm", "jade_lendario_armor", "jade_lendario_legs", "jade_lendario_gloves", "jade_lendario_boots",
	"mare_lendaria_helm", "mare_lendaria_armor", "mare_lendaria_legs", "mare_lendaria_gloves", "mare_lendaria_boots",
	"onix_lendario_helm", "onix_lendario_armor", "onix_lendario_legs", "onix_lendario_gloves", "onix_lendario_boots",
	"bone_cleaver", "ember_blade", "frost_blade", "venom_blade", "sun_blade", "void_blade", "garrison_blade",
	"crook_staff", "horn_staff", "ring_staff", "vigil_staff", "thorn_bow", "amber_bow", "glacial_bow", "sentry_bow",
	"fang_claws", "venom_claws", "frost_claws", "dragon_claws",
	"briar_handbow", "gilded_pistol", "bronze_handbow", "flare_pistol",
	"tide_blade", "tide_staff", "tide_bow",
	"jade_blade", "jade_staff", "jade_bow",
	"phoenix_blade", "phoenix_staff", "phoenix_bow",
	"onyx_blade", "onyx_staff", "onyx_bow",
	"eclipse_blade", "eclipse_staff", "eclipse_bow",
]

## Equipment slots (backpack, I). Each gear recipe names its "slot" and "tier";
## only the item worn in a slot adds its stats. A slot nobody picked wears the
## highest tier owned, and "" is the starting item named here.
const GEAR_SLOTS := ["helm", "armor", "bottom", "gloves", "feet", "weapon", "shield", "axe", "pick"]
## Vagas vestidas no corpo -> campo da aparência (hero_appearance.gd).
const ARMOR_FIELDS := {"helm": "helm", "armor": "top", "bottom": "bottom", "gloves": "gloves", "feet": "feet"}
## Aprimoramento (+1 a +5) e Encantamentos Elementais (Bruno e Mestre Aldren).
const UPGRADE_MAX := 5
const UPGRADE_WEAPON_DAMAGE := 0.06
const UPGRADE_ARMOR_HEALTH := 10.0
const UPGRADE_SHIELD_BLOCK := 0.01
## Dano que o bloqueio do Guardião segura, pelo grau ("tier") do escudo: 0 = o de madeira inicial.
const SHIELD_BLOCK := [0.40, 0.48, 0.55, 0.62, 0.69, 0.76]
## Teto do bloqueio somando escudo, aprimoramento e Força: sempre passa algum dano.
const SHIELD_BLOCK_MAX := 0.88
## Defesa automática do Guardião: chance, por grau do escudo, de anular sozinho o
## golpe de um inimigo, mesmo atacando. Cada aprimoramento do escudo soma mais um pouco.
const AUTO_BLOCK := [0.15, 0.18, 0.21, 0.24, 0.27, 0.30]
const UPGRADE_AUTO_BLOCK := 0.01
## Aparada: segundos que o inimigo fica aberto (os grandes se recuperam antes).
const PARRY_STUN := 1.5
const PARRY_STUN_BOSS := 0.8
## Custo de uma peça de nível 6 a 10; as outras pagam conforme o nível (upgrade_cost).
const UPGRADE_COSTS := [
	{"gold": 35, "essence": 3, "crystal": 1},
	{"gold": 75, "essence": 6, "crystal": 2},
	{"gold": 140, "essence": 10, "crystal": 4, "iron": 2},
	{"gold": 240, "essence": 16, "crystal": 6, "dragon_scale": 1},
	{"gold": 400, "essence": 25, "crystal": 10, "dragon_heart": 1},
]
## [até o nível, quanto do ouro e da essência de UPGRADE_COSTS]: peça de começo é barata de melhorar, lendária não.
const UPGRADE_SHARE := [[5, 0.7], [10, 1.0], [15, 1.4], [20, 1.8], [99, 2.4]]


## Nível da peça; arma de saque sem nível próprio vale 2 por grau.
static func gear_level(item: String) -> int:
	var recipe: Dictionary = RECIPES.get(item, {})
	return int(recipe.get("level", int(recipe.get("tier", 1)) * 2))


## Custo de levar a peça de +step para +(step + 1).
static func upgrade_cost(item: String, step: int) -> Dictionary:
	var out: Dictionary = UPGRADE_COSTS[step].duplicate()
	var level := gear_level(item)
	for row: Array in UPGRADE_SHARE:
		if level <= int(row[0]):
			for res: String in ["gold", "essence"]:
				out[res] = roundi(int(out[res]) * float(row[1]))
			break
	return out


const ENCHANTS := {
	"fogo": {
		"name": "Fogo / Fire",
		"info": "+12% de dano e aura flamejante / +12% damage & fiery aura",
		"color": Color("#ff6b2b"),
		"damage_mult": 1.12,
		"cost": {"gold": 120, "essence": 10, "molten_stinger": 2},
	},
	"gelo": {
		"name": "Gelo / Frost",
		"info": "+8% de dano e +15 de mana / +8% damage & +15 max mana",
		"color": Color("#52c8ff"),
		"damage_mult": 1.08,
		"mana_bonus": 15.0,
		"cost": {"gold": 120, "essence": 10, "rift_shard": 2},
	},
	"veneno": {
		"name": "Veneno / Venom",
		"info": "+10% de dano e +4% de crítico / +10% damage & +4% crit",
		"color": Color("#6ee755"),
		"damage_mult": 1.10,
		"crit_chance": 0.04,
		"cost": {"gold": 110, "essence": 8, "venom_gland": 3},
	},
	"arcano": {
		"name": "Arcano / Arcane",
		"info": "+25 de mana e +1,5/s de regen / +25 max mana & +1.5/s mana regen",
		"color": Color("#c084fc"),
		"mana_bonus": 25.0,
		"mana_regen": 1.5,
		"cost": {"gold": 140, "essence": 12, "soul_ember": 2},
	},
}
const ENCHANT_ORDER := ["fogo", "gelo", "veneno", "arcano"]
## Bônus de set: com 3 peças e com o set completo (5). "unlock": chefes que o mundo
## precisa ter vencido para o ferreiro aprender a receita.
const SETS := {
	"couro": {"name": "Couro / Leather", "look": "couro", "health3": 10.0, "full_damage": 1.05},
	"ferro": {"name": "Ferro / Iron", "look": "ferro", "health3": 20.0, "full_damage": 1.08},
	"ferro_azul": {"name": "Ferro Azulado / Blue Steel", "look": "cavaleiro", "health3": 22.0, "full_damage": 1.09, "unlock": ["cave_troll"]},
	"brejo": {"name": "Brejo / Marsh", "look": "musgo", "health3": 24.0, "full_damage": 1.10, "unlock": ["cave_queen"]},
	"cripta": {"name": "Cripta / Crypt", "look": "violeta", "health3": 22.0, "full_damage": 1.11, "unlock": ["cave_lich"]},
	"dragao": {"name": "Dragão / Dragon", "look": "dragao", "health3": 30.0, "full_damage": 1.12, "unlock": ["red_dragon"]},
	"dragao_espiritual": {"name": "Dragão Espiritual / Spirit Dragon", "look": "dragao_espiritual", "health3": 36.0, "full_damage": 1.15, "unlock": ["cave_lich", "red_dragon"]},
	"andarilho": {"name": "Andarilho / Wayfarer", "look": "andarilho", "health3": 12.0, "full_damage": 1.06, "full": 4, "quest_only": true},
	"pelagem": {"name": "Pelagem / Fur", "look": "pelagem", "health3": 16.0, "full_damage": 1.07, "full": 4, "quest_only": true},
	"sombrio": {"name": "Sombrio / Shadow", "look": "sombrio", "health3": 18.0, "full_damage": 1.08, "full": 4, "quest_only": true},
	"safira": {"name": "Safira / Sapphire", "look": "safira", "health3": 24.0, "full_damage": 1.10, "full": 4, "quest_only": true},
	"noturno": {"name": "Noturno / Nightfall", "look": "noturno", "health3": 26.0, "full_damage": 1.11, "full": 4, "quest_only": true},
	"carmesim": {"name": "Carmesim / Crimson", "look": "carmesim", "health3": 30.0, "full_damage": 1.13, "full": 4, "quest_only": true},
	"real": {"name": "Real / Royal", "look": "real", "health3": 34.0, "full_damage": 1.15, "full": 4, "quest_only": true},
	"vigia": {"name": "Vigia / Watcher", "look": "carmesim", "health3": 28.0, "full_damage": 1.12, "full": 4, "quest_only": true},
	# Sets de classe: só a classe de "class" veste, e quem entrega é um NPC (Masteries.QUESTS, "gear_reward"); dois por classe têm o mesmo grau (um resiste mais, o outro bate mais).
	"alvorada": {"name": "Sentinela da Alvorada / Dawn Sentinel", "class": "guardian", "look": "alvorada", "health3": 40.0, "full_damage": 1.14, "quest_only": true},
	"astral": {"name": "Tecelão Astral / Astral Weaver", "class": "arcanist", "look": "astral", "health3": 40.0, "full_damage": 1.14, "quest_only": true},
	"ossario": {"name": "Guarda do Ossário / Ossuary Guard", "class": "necromancer", "look": "ossario", "health3": 40.0, "full_damage": 1.14, "quest_only": true},
	"fenix": {"name": "Fênix / Phoenix", "class": "arcanist", "look": "fenix", "health3": 30.0, "full_damage": 1.18, "quest_only": true},
	"ceifador": {"name": "Véu do Ceifador / Reaper’s Veil", "class": "necromancer", "look": "ceifador", "health3": 30.0, "full_damage": 1.18, "quest_only": true},
	"falcao": {"name": "Falcão da Ventania / Gale Falcon", "class": "ranger", "look": "falcao", "health3": 30.0, "full_damage": 1.18, "quest_only": true},
	"serpe": {"name": "Serpe das Marés / Tide Wyrm", "class": "ranger", "look": "serpe", "health3": 40.0, "full_damage": 1.14, "quest_only": true},
	"raizes": {"name": "Coração da Mata / Heart of the Wild", "class": "druid", "look": "raizes", "health3": 40.0, "full_damage": 1.14, "quest_only": true},
	"lunar": {"name": "Bosque Lunar / Moonlit Grove", "class": "druid", "look": "lunar", "health3": 30.0, "full_damage": 1.18, "quest_only": true},
	"urso": {"name": "Urso-Ancião / Elder Bear", "class": "druid", "look": "urso", "health3": 40.0, "full_damage": 1.14, "quest_only": true},
	"tigre": {"name": "Tigre da Clareira / Glade Tiger", "class": "druid", "look": "tigre", "health3": 30.0, "full_damage": 1.18, "quest_only": true},
	"aguia": {"name": "Águia do Cume / Summit Eagle", "class": "druid", "look": "aguia", "health3": 30.0, "full_damage": 1.18, "quest_only": true},
	"golfinho": {"name": "Golfinho da Enseada / Cove Dolphin", "class": "druid", "look": "golfinho", "health3": 40.0, "full_damage": 1.14, "quest_only": true},
	# Dos ferreiros de fora da vila (tools/alfaiate/regionais.py): "smith" é a bancada de quem sabe forjar.
	"escafandro": {"name": "Escafandrista / Deep Diver", "look": "escafandro", "health3": 42.0, "full_damage": 1.15, "smith": "smith_harbor"},
	"jarl_gelo": {"name": "Jarl do Gelo / Ice Jarl", "look": "jarl_gelo", "health3": 38.0, "full_damage": 1.16, "smith": "smith_snow"},
	# Com máscara (tools/alfaiate/cinco.py): qualquer classe veste; missões do nível 16 ao 20 (scripts/game/mask_quests.gd).
	"medico_cobre": {"name": "Médico de Cobre / Copper Plague Doctor", "look": "medico_cobre", "health3": 42.0, "full_damage": 1.17, "quest_only": true},
	"lobo_boreal": {"name": "Lobo Boreal / Boreal Wolf", "look": "lobo_boreal", "health3": 36.0, "full_damage": 1.18, "quest_only": true},
	"oraculo_violeta": {"name": "Oráculo Violeta / Violet Oracle", "look": "oraculo_violeta", "health3": 34.0, "full_damage": 1.20, "quest_only": true},
	"oni_rubro": {"name": "Oni Rubro / Crimson Oni", "look": "oni_rubro", "health3": 38.0, "full_damage": 1.20, "quest_only": true},
	"colosso_magma": {"name": "Colosso de Magma / Magma Colossus", "look": "colosso_magma", "health3": 52.0, "full_damage": 1.16, "quest_only": true},
	# Lendários (tools/alfaiate/lendarias.py): qualquer classe veste; Rei Baltar entrega depois do capítulo da neve, do nível 22 ao 30 (SnowStory.QUESTS, "relic_*").
	"jade_lendario": {"name": "Coroa do Bosque Eterno / Crown of the Eternal Grove", "look": "jade_lendario", "health3": 60.0, "full_damage": 1.15, "quest_only": true},
	"mare_lendaria": {"name": "Tridente das Profundezas / Trident of the Deep", "look": "mare_lendaria", "health3": 50.0, "full_damage": 1.18, "quest_only": true},
	"onix_lendario": {"name": "Soberano do Sol Negro / Sovereign of the Black Sun", "look": "onix_lendario", "health3": 40.0, "full_damage": 1.22, "quest_only": true},
}
const SET_FULL := 5
## Ferreiros de fora da vila: fazem tudo que o Bruno faz e mais o set do lugar deles.
const REGIONAL_SMITHS := {
	"smith_harbor": {"name": "Dário, Ferreiro do Porto / Dario, Harbor Blacksmith", "place": "no Porto / at the Harbor", "region": "Porto"},
	"smith_snow": {"name": "Borin, Ferreiro do Gelo / Borin, Ice Blacksmith", "place": "nas Terras Nevadas / in the Snowy Lands", "region": "Terras Nevadas"},
}
## Mochila: tipos de material que cabem no estoque; cada expansão custa ouro.
## Onde achar cada material das missões do ferreiro.
const SOURCES := {
	"wood": "Árvores, com o machado / Trees, with the axe", "copper": "Veios de cobre / Copper veins",
	"mushroom": "Cogumelos da mata / Forest mushrooms", "troll_hide": "Troll Minerador na Caverna do Ferro / Miner Troll in the Iron Cave",
	"troll_tusk": "Troll Minerador na Caverna do Ferro / Miner Troll in the Iron Cave",
	"yeti_hide": "Yeti nos Picos de Gelo / Yeti at the Ice Peaks", "yeti_tusk": "Yeti nos Picos de Gelo / Yeti at the Ice Peaks",
	"walrus_ivory": "Morsas na Enseada Turquesa / Walruses at the Turquoise Cove",
	"living_ice": "Elementais de gelo, Guardião do Altar e Yeti / Ice elementals, Altar Warden and the Yeti",
	"raw_fish": "Pescando, com a vara / Fishing, with the rod",
	"gold": "Sacolinha de qualquer bicho / Any creature's loot bag",
	"hide": "Lobos e javalis / Wolves and boars", "leather": "Bancada (2 peles) ou ursos e morsas da neve / Bench (2 hides) or snow bears and walruses",
	"fiber": "Juncos e arbustos / Reeds and bushes", "goblin_ear": "Goblins", "goblin_fang": "Goblins",
	"goblin_badge": "Raro dos goblins batedores / Rare drop from goblin scouts",
	"brute_totem": "Raro dos goblins brutos / Rare drop from goblin brutes",
	"stolen_supplies": "Acampamentos de goblins / Goblin camps",
	"alpha_fang": "Raro dos lobos / Rare drop from wolves",
	"iron": "Veios de ferro nas cavernas / Iron veins in the caves",
	"crystal": "Veios de cristal nas ruínas e cavernas / Crystal veins in ruins and caves",
	"bone_dust": "Magos esqueleto / Skeleton mages", "brass_gear": "Lobos mecânicos / Mecha wolves",
	"energy_condenser": "Raro dos lobos mecânicos / Rare drop from mecha wolves",
	"miner_hammer": "Troll Minerador na Caverna do Ferro / Miner Troll in the Iron Cave",
	"spider_silk": "Aranhas da mata e Toca do Brejo / Forest spiders and Marsh Den",
	"venom_gland": "Aranhas da mata / Forest spiders",
	"venom_fang": "Raro das aranhas / Rare drop from spiders",
	"bog_hide": "Sapos-espinho no Brejo Sul / Thorn toads in the South Marsh",
	"marsh_amber": "Raro dos sapos-espinho no Brejo / Rare drop from marsh thorn toads",
	"queen_chitin": "Rainha do Brejo na Toca do Brejo / Marsh Queen in the Marsh Den",
	"slime_gel": "Gosmas do pomar / Orchard slimes",
	"slime_core": "Raro das gosmas do pomar / Rare drop from orchard slimes",
	"bat_wing": "Olhos alados / Winged eyes",
	"eyeball_lens": "Raro dos olhos alados / Rare drop from winged eyes",
	"soul_ember": "Magos esqueleto e espreitadores / Skeleton mages and rift wraiths",
	"cursed_page": "Raro dos magos esqueleto / Rare drop from skeleton mages",
	"cursed_grimoire": "Bancada (3 páginas amaldiçoadas) / Workbench (3 cursed pages)",
	"crypt_seal": "Cripta e Forte das Ossadas / Crypt and Bone Keep",
	"lich_phylactery": "Senhor das Ossadas na Cripta / Bone Lord in the Crypt",
	"rift_shard": "Raro dos espreitadores da fenda à noite / Rare drop from night rift wraiths",
	"beacon_core": "Bancada (fragmento da fenda + cristal) / Workbench (rift shard + crystal)",
	"runic_geode": "Raro dos golens de cristal / Rare drop from crystal golems",
	"ancient_core": "Sentinela do Marco nas Ruínas / Waystone Sentinel at the Ruins",
	"dragon_scale": "Dragão Vermelho, ao sul da Baixada / Red Dragon, south of the lowland",
	"dragon_fang": "Dragão Vermelho / Red Dragon", "dragon_heart": "Dragão Vermelho / Red Dragon",
	"obsidian_scale": "Raposas-escorpião / Scorpion foxes", "molten_stinger": "Raposas-escorpião / Scorpion foxes",
}
const BAG_BASE := 24
const BAG_STEP := 8
const BAG_PRICES := [60, 150, 300]
## Não ocupam espaço na mochila.
const BAG_FREE := ["gold", "essence"]
const SLOT_INFO := {
	"weapon": {"name": "Arma / Weapon", "default": "Arma da classe / Class weapon", "icon": "class_weapon"},
	"shield": {"name": "Escudo / Shield", "default": "Escudo de madeira (bloqueio 40%, defende sozinho 15%) / Wooden shield (40% block, 15% auto-block)", "icon": "wooden_shield"},
	"armor": {"name": "Peitoral / Chest", "default": "Roupa inicial / Starting clothes", "icon": "clothes"},
	"helm": {"name": "Elmo / Helm", "default": "Sem elmo / No helm", "icon": "iron_helm"},
	"bottom": {"name": "Calça / Legs", "default": "Bermuda / Shorts", "icon": "leather_legs"},
	"gloves": {"name": "Luvas / Gloves", "default": "Mãos nuas / Bare hands", "icon": "leather_gloves"},
	"feet": {"name": "Botas / Boots", "default": "Botas simples / Simple boots", "icon": "leather_boots"},
	"axe": {"name": "Machado / Axe", "default": "Machado básico / Basic axe", "icon": "basic_axe"},
	"pick": {"name": "Picareta / Pick", "default": "Sem picareta / No pick", "icon": "no_pick"},
}
const CRAFT_REACH := 2.6

## Armas que os bichos podem soltar, na versão da classe de alguém do grupo. A chance sobe
## WEAPON_DROP_PER_LEVEL por nível do monstro; arma que a pessoa já tem não cai.
const WEAPON_DROP_PER_LEVEL := 0.04
const WEAPON_DROPS := {
	"slime": {"chance": 0.02, "arcanist": "crook_staff", "druid": "fang_claws", "necromancer": "crook_staff"},
	"goblin": {"chance": 0.015, "guardian": "bone_cleaver", "arcanist": "crook_staff", "ranger": "thorn_bow", "druid": "fang_claws", "necromancer": "crook_staff"},
	"goblin_dark": {"chance": 0.04, "guardian": "bone_cleaver", "arcanist": "crook_staff", "ranger": "thorn_bow", "druid": "fang_claws", "necromancer": "crook_staff"},
	"spider": {"chance": 0.025, "ranger": "thorn_bow"},
	"skeleton_mage": {"chance": 0.035, "guardian": "bone_cleaver", "arcanist": "horn_staff", "ranger": "flare_pistol", "druid": "venom_claws", "necromancer": "horn_staff"},
	"marsh_toad": {"chance": 0.035, "ranger": "amber_bow"},
	"scorpion_fox": {"chance": 0.04, "guardian": "ember_blade", "ranger": "bronze_handbow"},
	"hood_raider": {"chance": 0.05, "guardian": "ember_blade", "arcanist": "horn_staff", "ranger": "amber_bow", "druid": "venom_claws", "necromancer": "horn_staff"},
	"mecawolf": {"chance": 0.035, "guardian": "ember_blade", "arcanist": "horn_staff", "ranger": "amber_bow", "druid": "venom_claws", "necromancer": "horn_staff"},
	"crystal_golem": {"chance": 0.025, "guardian": "frost_blade", "arcanist": "ring_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
	"rift_wraith": {"chance": 0.05, "guardian": "frost_blade", "arcanist": "ring_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
	"waystone_sentinel": {"chance": 0.25, "guardian": "sun_blade", "arcanist": "ring_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
	"troll": {"chance": 0.18, "guardian": "sun_blade", "arcanist": "ring_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
	"cave_troll": {"chance": 0.12, "guardian": "ember_blade", "arcanist": "horn_staff", "ranger": "amber_bow", "druid": "venom_claws", "necromancer": "horn_staff"},
	"cave_queen": {"chance": 0.15, "guardian": "venom_blade", "arcanist": "ring_staff", "ranger": "venom_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
	"cave_lich": {"chance": 0.15, "guardian": "void_blade", "arcanist": "soul_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "soul_staff"},
	"frost_commander": {"chance": 0.16, "guardian": "garrison_blade", "arcanist": "vigil_staff", "ranger": "sentry_bow", "druid": "dragon_claws", "necromancer": "vigil_staff"},
	"echo_guard": {"chance": 0.05, "guardian": "garrison_blade", "arcanist": "vigil_staff", "ranger": "sentry_bow", "druid": "frost_claws", "necromancer": "vigil_staff"},
	"frost_guard": {"chance": 0.03, "guardian": "frost_blade", "arcanist": "ring_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
	"cave_warden": {"chance": 0.16, "guardian": "onyx_blade", "arcanist": "onyx_staff", "ranger": "onyx_bow", "druid": "dragon_claws", "necromancer": "onyx_staff"},
	"red_dragon": {"chance": 0.22, "guardian": "void_blade", "arcanist": "soul_staff", "ranger": "venom_bow", "druid": "dragon_claws", "necromancer": "soul_staff"},
	"frost_sabertooth": {"chance": 0.04, "guardian": "phoenix_blade", "arcanist": "phoenix_staff", "ranger": "phoenix_bow", "druid": "dragon_claws", "necromancer": "phoenix_staff"},
	"frost_walrus": {"chance": 0.03, "guardian": "tide_blade", "arcanist": "tide_staff", "ranger": "tide_bow", "druid": "frost_claws", "necromancer": "tide_staff"},
	"frost_bear": {"chance": 0.04, "guardian": "jade_blade", "arcanist": "jade_staff", "ranger": "jade_bow", "druid": "frost_claws", "necromancer": "jade_staff"},
	"frost_elemental": {"chance": 0.03, "guardian": "frost_blade", "arcanist": "ring_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
	"frost_yeti": {"chance": 0.16, "guardian": "onyx_blade", "arcanist": "onyx_staff", "ranger": "onyx_bow", "druid": "dragon_claws", "necromancer": "onyx_staff"},
	"frost_dragon": {"chance": 0.22, "guardian": "eclipse_blade", "arcanist": "eclipse_staff", "ranger": "eclipse_bow", "druid": "dragon_claws", "necromancer": "eclipse_staff"},
}
## Ouro por nível de raridade quando a arma ganha é repetida.
const WEAPON_REPEAT_GOLD := 40
## Coleta difícil: metade do valor nas vendas, e no máximo DROP_MAX coisas por sacolinha ou golpe
## (nos chefes, por tipo de item). DROP_MAIN é a chance do material principal do bicho.
const GOLD_SHARE := 0.5
## Parte do ouro do bicho que cai. O dinheiro vem daqui; a essência é para melhorar equipamento, não para vender.
const KILL_GOLD_SHARE := 0.8
const DROP_MAX := 4
const DROP_MAIN := 0.65
## Bicho forte carrega mais ouro.
const GOLD_PER_LEVEL := 0.08

const EXPLORATION_GOALS := [
	{"type": "territory", "territory": "spider_nest", "text": "Queime o Ninho das Aranhas / Burn the Spider Nest"},
	{"type": "territory", "territory": "bone_keep", "text": "Tome o Forte das Ossadas / Take the Bone Keep"},
	{"type": "territory", "territory": "lowland_fort", "text": "Conquiste o Forte da Baixada / Conquer the Lowland Fort"},
	{"type": "flag", "flag": "north_pass_open", "text": "Siga para a Passagem Gélida ao norte / Head to the Frost Pass in the north"},
]

# --- Day plan ----------------------------------------------------------------
# The night arrives on a timer whether the camp is ready or not. Objectives are
# suggestions.
const DAYS := [
	{
		"title": "Dia 1 — A Clareira / Day 1 — The Clearing",
		"objectives": [
			{"type": "collect", "resource": "wood", "amount": 10, "text": "Colete madeira / Gather wood"},
			{"type": "collect", "resource": "stone", "amount": 6, "text": "Colete pedra / Gather stone"},
			{"type": "campfire", "text": "Acenda uma fogueira (B) / Light a campfire (B)"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": {"wolf": 4, "goblin": 3, "slime": 3, "zoifly": 2},
	},
	{
		"title": "Dia 2 — O Refúgio / Day 2 — The Refuge",
		"objectives": [
			{"type": "collect", "resource": "fruit", "amount": 6, "text": "Colha frutas para poções / Pick fruit for potions"},
			{"type": "craft", "count": 1, "text": "Fabrique um equipamento / Craft a piece of gear"},
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": {"wolf": 5, "goblin": 4, "spider": 3, "skeleton_mage": 1, "zoifly": 2, "mecawolf": 1, "scorpion_fox": 1},
	},
	{
		"title": "Dia 3 — O Troll das Fendas / Day 3 — The Rift Troll",
		"objectives": [
			{"type": "hunt", "count": 10, "text": "Abata 10 criaturas / Slay 10 creatures"},
			{"type": "boss", "text": "Derrote o Troll das Fendas / Defeat the Rift Troll"},
		],
		"wave": {"troll": 1, "wolf": 4, "goblin": 3, "spider": 2, "skeleton_mage": 2, "zoifly": 2, "mecawolf": 2, "scorpion_fox": 2},
	},
]
# Endless nights after the plan: scaled from the last wave.
const ENDLESS_WAVE := {"wolf": 5, "goblin": 4, "spider": 3, "skeleton_mage": 2, "zoifly": 3, "mecawolf": 2, "scorpion_fox": 2, "rift_wraith": 2}

# Rifts open at dusk on the edge of the clearing and spawn the night wave.
const RIFTS: Array[Vector3] = [
	Vector3(11.5, 0, -11.0),
	Vector3(12.0, 0, 9.5),
	Vector3(-11.5, 0, 11.5),
	Vector3(1.5, 0, -13.2),
]

const HEARTH_POS := Vector3(-2.85, 0, -0.65)


## Catalog data for a placed structure entry ({kind, pos, yaw, ...}).
## Gear items of one slot, lowest tier first.
## Aparência base + o que está vestido (armadura só aparece se for equipamento).
static func worn_look(base: Dictionary, worn: Dictionary) -> Dictionary:
	var Look := load("res://scripts/player/hero_appearance.gd")
	var out: Dictionary = Look.without_armor(base)
	for slot: String in ARMOR_FIELDS:
		var look := str(RECIPES.get(worn.get(slot, ""), {}).get("look", ""))
		if Look.CHOICES[ARMOR_FIELDS[slot]].has(look):
			out[ARMOR_FIELDS[slot]] = look
	return out


## A peça serve para a classe? Arma ou armadura sem "class" serve para todas.
static func weapon_usable(item_id: String, class_id: String) -> bool:
	var recipe: Dictionary = RECIPES.get(item_id, {})
	var wielder := str(recipe.get("class", ""))
	if wielder.is_empty() or wielder == class_id:
		return true
	# Necromante também empunha cajados de Arcanista (sets de armadura continuam exclusivos).
	return class_id == "necromancer" and wielder == "arcanist" and str(recipe.get("slot", "")) == "weapon"


## O Druida lutava com os cajados do Arcanista: no personagem salvo, cada um vira a garra do
## mesmo grau, com o reforço e o encanto que tinha.
const STAFF_TO_CLAWS := {"crook_staff": "fang_claws", "horn_staff": "venom_claws", "ring_staff": "frost_claws", "vigil_staff": "dragon_claws"}

static func staffs_to_claws(saved: Dictionary) -> Dictionary:
	var record := saved.duplicate(true)
	var owned: Variant = record.get("gear")
	if not owned is Array:
		return record
	for staff: String in STAFF_TO_CLAWS:
		var claws: String = STAFF_TO_CLAWS[staff]
		if not (owned as Array).has(staff):
			continue
		(owned as Array).erase(staff)
		if not (owned as Array).has(claws):
			(owned as Array).append(claws)
		for field: String in ["gear_upgrades", "gear_enchants"]:
			var kept: Variant = record.get(field)
			if kept is Dictionary and (kept as Dictionary).has(staff):
				if not (kept as Dictionary).has(claws):
					kept[claws] = kept[staff]
				(kept as Dictionary).erase(staff)
		var worn: Variant = record.get("equipped_gear")
		if worn is Dictionary and str((worn as Dictionary).get("weapon", "")) == staff:
			worn["weapon"] = claws
		var progress: Variant = record.get("progress")
		if progress is Dictionary:
			for field: String in ["worn_weapon", "forge_goal"]:
				if str((progress as Dictionary).get(field, "")) == staff:
					progress[field] = claws
	return record


## Modelo da arma (nome em assets/weapons) ou "" quando ela não troca o visual.
static func weapon_skin(item_id: String) -> String:
	return str(RECIPES.get(item_id, {}).get("skin", ""))


## As receitas não mudam durante o jogo: a lista de cada vaga é montada uma vez só. Não alterar o que volta.
static var _slot_items := {}


static func slot_items(slot: String) -> Array[String]:
	if _slot_items.has(slot):
		return _slot_items[slot]
	var items: Array[String] = []
	for id: String in RECIPE_ORDER:
		if str(RECIPES[id].get("slot", "")) == slot:
			items.append(id)
	items.sort_custom(func(a: String, b: String) -> bool: return int(RECIPES[a]["tier"]) < int(RECIPES[b]["tier"]))
	_slot_items[slot] = items
	return items


static func structure_data(entry: Dictionary) -> Dictionary:
	var kind := str(entry.get("kind", ""))
	var data := (HEARTH if kind == "hearth" else CAMPFIRE).duplicate()
	data["pos"] = entry.get("pos", data.get("pos", Vector3.ZERO))
	data["lit"] = int(entry.get("lit", 0))
	return data


const RANGED_DAMAGE_FACTOR := 0.65

## A forma ativa define o papel do druida, inclusive nas formas de voo e de água.
static func role_damage_factor(class_id: String, form := "") -> float:
	var kit: Dictionary = CLASSES.get(class_id, CLASSES["guardian"])
	if class_id == "druid" and DruidData.KITS.has(form):
		kit = DruidData.KITS[form]
	return RANGED_DAMAGE_FACTOR if kit["basic"]["type"] == "projectile" else 1.0


static func class_kit(class_id: String, style := "") -> Dictionary:
	var kit: Dictionary = CLASSES.get(class_id, CLASSES["guardian"])
	if class_id == "druid":
		return DruidData.kit(kit, clean_style(class_id, style))
	var swap: Dictionary = STYLE_KITS.get(clean_style(class_id, style), {})
	return kit if swap.is_empty() else kit.merged(swap, true)


## What each class does better away from the fight (on top of the race perk).
const CLASS_PERKS := {
	"guardian": {"perk": "Sua fogueira cura 50% mais / Your campfire heals 50% more",
		"fire_mult": 1.5},
	"arcanist": {"perk": "+1 essência nos próprios abates e sente as fendas de dia / +1 essence on own kills, senses rifts by day",
		"kill_essence": 1, "rift_sense": true},
	"ranger": {"perk": "+1 pele nos lobos que abate e rastreia inimigos a 30 m / +1 hide from own wolf kills, tracks enemies within 30 m",
		"kill_hide": 1, "track_radius": 30.0},
	"druid": {"perk": "Arbustos rendem +1 fruta / Bushes give +1 fruit",
		"fruit_bonus": 1},
	"necromancer": {"perk": "+1 essência nos próprios abates e sente inimigos a 25 m / +1 essence on own kills and senses enemies within 25 m",
		"kill_essence": 1, "track_radius": 25.0},
}


static func class_perks(class_id: String) -> Dictionary:
	return CLASS_PERKS.get(class_id, {})


static func race_perks(race_id: String) -> Dictionary:
	return RACES.get(race_id, RACES["human"])


static func day_plan(day: int) -> Dictionary:
	if day >= 1 and day <= DAYS.size():
		return DAYS[day - 1]
	var scale := day - DAYS.size()
	var wave := {}
	for kind: String in ENDLESS_WAVE:
		wave[kind] = int(ENDLESS_WAVE[kind]) + scale
	if day % 3 == 0:
		wave["troll"] = 1
	return {
		"title": "Dia %d — O Ermo Desperta / Day %d — The Wilds Awaken" % [day, day],
		"objectives": [
			{"type": "survive", "text": "Sobreviva à noite / Survive the night"},
		],
		"wave": wave,
	}

# --- Níveis de monstro (escalam pela distância a partir da Vila do Ermo) --------
## [distância máxima da Vila do Ermo, nível na borda de dentro, nível na borda de fora]
## Mapa da Terra vai de 1 a 12 (Dragão Vermelho = 10), abrindo o Mapa da Neve no 11+.
const REGION_LEVELS := [[95.0, 1, 3], [190.0, 3, 6], [285.0, 6, 9], [420.0, 9, 12]]
## Mundo online: a cada pessoa a mais na luta (o grupo por perto e quem mais bater no bicho).
const PARTY_HEALTH := 0.6
const PARTY_BOSS_HEALTH := 0.75
## Chefe com "party_health" próprio cresce menos: ir em grupo compensa de verdade (Devorador).
const PARTY_DAMAGE := 0.12
const PARTY_XP := 0.15
const PARTY_POWER_MOST := 8
## Vida de todo inimigo, chefe incluído. Fica fora da tabela para não mexer em XP nem ouro,
## que saem da vida anotada em cada bicho.
const ENEMY_HEALTH := 1.12
const ENEMY_HEALTH_PER_LEVEL := 0.22
const ENEMY_DAMAGE_PER_LEVEL := 0.13
const ENEMY_XP_PER_LEVEL := 0.18
## Mana que o ataque básico devolve, por segundo de golpe acertado: uma vez por golpe,
## não importa quantos inimigos ele pegou. Golpe lento devolve mais, para nenhum estilo
## ganhar só por bater depressa. Poderes não devolvem mana.
const BASIC_MANA_RATE := 3.0


## Quantos níveis contam na vida e no dano do bicho. Do 12 em diante cada um vale menos, para bicho
## comum da neve não bater mais que os chefes de lá; XP e ouro seguem o nível cheio.
const FULL_LEVEL := 12
const LATE_LEVEL := 0.4


static func power_levels(level: int) -> float:
	return minf(level, FULL_LEVEL) - 1.0 + maxf(level - FULL_LEVEL, 0.0) * LATE_LEVEL


static func region_level(away: float) -> int:
	var from := 0.0
	for band: Array in REGION_LEVELS:
		if away <= float(band[0]):
			return roundi(lerpf(band[1], band[2], clampf((away - from) / (float(band[0]) - from), 0.0, 1.0)))
		from = float(band[0])
	return int(REGION_LEVELS[-1][2])


## Catálogo de compra do Elfo Viajante (poções, provisões, materiais e armas simples).
const ELF_SHOP_BUY := [
	# Poções e elixires
	{"id": "health_potion", "kind": "potion", "cat": "potions", "price": 22},
	{"id": "mana_potion", "kind": "potion", "cat": "potions", "price": 22},
	{"id": "bandage", "kind": "potion", "cat": "potions", "price": 16},
	{"id": "antidote", "kind": "potion", "cat": "potions", "price": 20},
	{"id": "strength_potion", "kind": "potion", "cat": "potions", "price": 35},
	{"id": "defense_potion", "kind": "potion", "cat": "potions", "price": 35},
	{"id": "regen_elixir", "kind": "potion", "cat": "potions", "price": 48},
	{"id": "fire_ward_potion", "kind": "potion", "cat": "potions", "price": 55},
	# Provisões e materiais
	{"id": "honey", "kind": "resource", "cat": "items", "price": 16, "info": "Ingrediente de antídotos e elixires / Antidote and elixir ingredient"},
	{"id": "leather", "kind": "resource", "cat": "items", "price": 20, "info": "Material curtido para armaduras / Tanned leather for armor"},
	{"id": "iron", "kind": "resource", "cat": "items", "price": 26, "info": "Minério de ferro refinado / Refined iron ore"},
	{"id": "essence", "kind": "resource", "cat": "items", "price": 12, "info": "Para melhorar e encantar equipamento / For upgrading and enchanting gear"},
	{"id": "crystal", "kind": "resource", "cat": "items", "price": 45, "info": "Cristal raro das cavernas / Rare cave crystal"},
	{"id": "soul_ember", "kind": "resource", "cat": "items", "price": 55, "info": "Brasa espectral para forja mítica / Spectral ember"},
	{"id": "rift_shard", "kind": "resource", "cat": "items", "price": 85, "info": "Fragmento raro da fenda / Rare rift shard"},
	# Armadura não se compra: vem do ferreiro, das missões e dos chefes (SETS "unlock").
	# Armas simples (a loja mostra só as da sua classe); as fortes vêm da forja, missões e chefes
	{"id": "bone_cleaver", "kind": "gear", "cat": "weapons", "price": 240},
	{"id": "crook_staff", "kind": "gear", "cat": "weapons", "price": 240},
	{"id": "thorn_bow", "kind": "gear", "cat": "weapons", "price": 240},
	{"id": "fang_claws", "kind": "gear", "cat": "weapons", "price": 240},
]

## Valor dos itens; o Elfo Viajante paga GOLD_SHARE disso (elf_sell_price).
const ELF_SELL_PRICES := {
	# Coleta básica e ingredientes
	# Madeira e pedra (e o que se faz delas) não têm preço: vendê-las quebrava a economia.
	"wood": 0, "stone": 0, "plank": 0,
	"fiber": 2, "hide": 4, "fruit": 3,
	"raw_fish": 4, "mushroom": 4, "honey": 8, "meat": 5,
	# Processados e minérios
	"leather": 10, "copper": 6, "iron": 11,
	"crystal": 20, "essence": 2, "cursed_grimoire": 45, "beacon_core": 60,
	# Poções vendidas da bolsa pessoal
	"health_potion": 11, "mana_potion": 11, "bandage": 8, "antidote": 10,
	"strength_potion": 18, "defense_potion": 18,
	"regen_elixir": 24, "fire_ward_potion": 28,
	# Saques de criaturas e chefes
	"goblin_ear": 6, "goblin_fang": 7, "goblin_badge": 16, "brute_totem": 24,
	"stolen_supplies": 18, "alpha_fang": 22, "spider_silk": 8, "venom_gland": 10,
	"venom_fang": 20, "bog_hide": 12, "marsh_amber": 28, "troll_goo": 14,
	"slime_gel": 6, "slime_core": 20, "bone_dust": 10, "soul_ember": 26,
	"cursed_page": 22, "crypt_seal": 25, "brass_gear": 15, "energy_condenser": 32,
	"bat_wing": 10, "eyeball_lens": 24, "molten_stinger": 22, "obsidian_scale": 24,
	"runic_geode": 38, "rift_shard": 40, "ancient_core": 75, "miner_hammer": 55,
	"queen_chitin": 80, "lich_phylactery": 90, "troll_tusk": 30, "troll_hide": 28,
	"yeti_hide": 38, "yeti_tusk": 45, "walrus_ivory": 22, "living_ice": 24,
	"troll_skull": 65, "dragon_scale": 45, "dragon_fang": 60, "dragon_heart": 150,
}


static func elf_shop_entry(item_id: String) -> Dictionary:
	for entry: Dictionary in ELF_SHOP_BUY:
		if str(entry["id"]) == item_id:
			return entry
	return {}


static func elf_sell_price(item_id: String) -> int:
	if item_id == "gold":
		return 0
	if ELF_SELL_PRICES.has(item_id):
		return ceili(int(ELF_SELL_PRICES[item_id]) * GOLD_SHARE)
	return 3 if RESOURCES.has(item_id) else 0


## Segundos entre a morte do bando e a volta dele.
static func respawn_time(kind: String) -> float:
	var row: Dictionary = ENEMIES.get(kind, {})
	return float(row.get("respawn", WILD_BOSS_RESPAWN_TIME if row.get("boss", false) else WILD_RESPAWN_TIME))


## Espécie base de um inimigo (modelo, regras de bando e drops): os goblins de cor
## diferente continuam goblins.
static func base_kind(kind: String) -> String:
	return str(ENEMIES.get(kind, {}).get("base", kind))
