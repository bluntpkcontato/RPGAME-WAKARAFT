extends RefCounted
## Levels, experience and the power trees (docs/design/progressao_e_classes.md §4).
## Free points with rows unlocked by level: 1 point per level, rows open at
## levels 1/3/5/7/10, a row needs a point in the row above of the same branch,
## and row 3 picks the subclass (the other branches close from row 3 down).
## The same rules run on the host (to validate) and on every client (to draw).

const MAX_LEVEL := 10
const ROW_LEVELS := [1, 3, 5, 7, 10]
const SUBCLASS_ROW := 3
const ROWS := 5
## Experience is shared by the whole room: every kill and every dawn.
const DAWN_XP := 30
const RESPEC_COST := {"essence": 6}
const RESPEC_RADIUS := 3.6
const AURA_RADIUS := 8.0
const SMOKE_SECONDS := 2.0
const EXECUTE_BELOW := 0.35
const LOW_HEALTH := 0.5
const RALLY_SECONDS := 6.0
const BEAR_SECONDS := 6.0
const BEAR_LONG_SECONDS := 10.0
const BEAR_TAKEN := 0.4
const BEAR_DAMAGE := 0.3
## Druid Summoner spirits (scripts/game/spirits.gd).
const SPIRITS := {
	"wolf": {"seconds": 20.0, "speed": 6.8, "damage": 9.0, "rate": 0.75, "reach": 1.5, "splash": 0.0, "scale": 1.0},
	"bear": {"seconds": 30.0, "speed": 5.6, "damage": 20.0, "rate": 1.15, "reach": 1.9, "splash": 2.2, "scale": 1.0},
}
const SPIRIT_HUNT_RADIUS := 10.0

## Per-rank values; a node's effect is value * rank. "*_pct" stats add up as
## fractions (0.06 = +6%).
const TREES := {
	"ranger": {
		"branches": [
			{"id": "archer", "name": "Arqueiro / Archer", "role": "Distância / Range"},
			{"id": "hunter", "name": "Caçador / Hunter", "role": "Armadilhas / Traps"},
			{"id": "assassin", "name": "Assassino / Assassin", "role": "Furtividade e crítico / Stealth and crits"},
		],
		"nodes": {
			"steady_aim": {"branch": 0, "row": 1, "max": 3, "name": "Mira Firme / Steady Aim",
				"info": "+6% de dano por grau / +6% damage per rank", "stats": {"damage_pct": 0.06}},
			"watchful": {"branch": 0, "row": 2, "max": 2, "name": "Vigia / Lookout",
				"info": "Você e aliados a 8 m: +5% de dano por grau / You and allies within 8 m: +5% damage per rank", "stats": {"ally_damage_pct": 0.05}, "group": true},
			"piercing": {"branch": 0, "row": 3, "max": 1, "name": "Flechas Perfurantes / Piercing Arrows",
				"info": "Cada flecha atravessa mais um inimigo / Each arrow passes through one more enemy", "stats": {"pierce": 1.0}},
			"volley": {"branch": 0, "row": 4, "max": 2, "name": "Saraivada / Volley",
				"info": "O terceiro disparo solta +1 flecha por grau / The third shot looses +1 arrow per rank", "stats": {"volley_extra": 1.0}},
			"hawk_eye": {"branch": 0, "row": 5, "max": 1, "name": "Olho de Falcão / Hawk Eye",
				"info": "+20% de dano; o Disparo de Retorno recarrega 40% mais rápido / +20% damage; Return Shot recharges 40% faster", "stats": {"damage_pct": 0.2, "technique_cd_pct": 0.4}},

			"skinning": {"branch": 1, "row": 1, "max": 2, "name": "Esfolar / Skinning",
				"info": "Lobos deixam +1 pele por grau / Wolves drop +1 hide per rank", "stats": {"hide_bonus": 1.0}, "group": true},
			"strong_snare": {"branch": 1, "row": 2, "max": 2, "name": "Laço Reforçado / Strong Snare",
				"info": "Armadilha: +25% de dano e +0,5 s presa por grau / Trap: +25% damage and +0.5 s root per rank", "stats": {"trap_damage_pct": 0.25, "trap_root": 0.5}},
			"hunter": {"branch": 1, "row": 3, "max": 1, "name": "Caçador / Hunter",
				"info": "A armadilha recarrega 30% mais rápido / The trap recharges 30% faster", "stats": {"special_cd_pct": 0.3}},
			"prey_mark": {"branch": 1, "row": 4, "max": 1, "name": "Presa Marcada / Marked Prey",
				"info": "Inimigos presos sofrem +25% de dano de todo o grupo / Rooted enemies take +25% damage from the whole group", "stats": {"rooted_vuln_pct": 0.25}, "group": true},
			"minefield": {"branch": 1, "row": 5, "max": 1, "name": "Campo Minado / Minefield",
				"info": "A armadilha prende e fere num raio 2 m maior / The trap roots and hurts in a 2 m wider radius", "stats": {"trap_splash": 2.0}},

			"backstab": {"branch": 2, "row": 1, "max": 2, "name": "Golpe Traiçoeiro / Backstab",
				"info": "+30% de dano por grau em quem não está atrás de você / +30% damage per rank to enemies not chasing you", "stats": {"backstab_pct": 0.3}},
			"precision": {"branch": 2, "row": 2, "max": 3, "name": "Precisão / Precision",
				"info": "8% de chance de crítico (dano dobrado) por grau / 8% critical chance (double damage) per rank", "stats": {"crit_chance": 0.08}},
			"smoke": {"branch": 2, "row": 3, "max": 1, "name": "Fumaça / Smoke",
				"info": "Ao rolar, some na fumaça: perdem você de vista e o próximo golpe em 2 s causa +60% / Rolling vanishes in smoke: enemies lose you and your next hit within 2 s deals +60%", "stats": {"smoke": 1.0}},
			"death_mark": {"branch": 2, "row": 4, "max": 1, "name": "Marca da Morte / Death Mark",
				"info": "Cada abate seu cura você e aliados a 8 m em 8 / Each of your kills heals you and allies within 8 m for 8", "stats": {"kill_heal": 8.0}, "group": true},
			"execute": {"branch": 2, "row": 5, "max": 1, "name": "Execução / Execute",
				"info": "+60% de dano abaixo de 35% de vida e +10% de crítico / +60% damage below 35% health and +10% critical chance", "stats": {"execute_pct": 0.6, "crit_chance": 0.1}},
		},
	},
	"guardian": {
		"branches": [
			{"id": "bulwark", "name": "Baluarte / Bulwark", "role": "Defesa / Defense"},
			{"id": "avenger", "name": "Vingador / Avenger", "role": "Dano corpo a corpo / Melee damage"},
			{"id": "builder", "name": "Mestre de Obras / Master Builder", "role": "Construção / Building"},
		],
		"nodes": {
			"iron_skin": {"branch": 0, "row": 1, "max": 3, "name": "Pele de Ferro / Iron Skin",
				"info": "+15 de vida máxima por grau / +15 max health per rank", "stats": {"health_bonus": 15.0}},
			"rallying_cry": {"branch": 0, "row": 2, "max": 2, "name": "Brado Restaurador / Mending Cry",
				"info": "O Brado cura em 10 por grau os aliados no raio / War Cry heals allies in range for 10 per rank", "stats": {"cry_heal": 10.0}, "group": true},
			"bulwark": {"branch": 0, "row": 3, "max": 1, "name": "Baluarte / Bulwark",
				"info": "Você recebe 20% menos dano / You take 20% less damage", "stats": {"damage_taken_pct": 0.2}},
			"challenge": {"branch": 0, "row": 4, "max": 2, "name": "Desafio / Challenge",
				"info": "Brado: +2 s de provocação e +1,5 s de guarda por grau / War Cry: +2 s taunt and +1.5 s guard per rank", "stats": {"cry_taunt": 2.0, "cry_guard": 1.5}},
			"fortress": {"branch": 0, "row": 5, "max": 1, "name": "Fortaleza / Fortress",
				"info": "Brado 50% maior e mais 10% de redução de dano / War Cry 50% wider and 10% more damage reduction", "stats": {"cry_radius_pct": 0.5, "damage_taken_pct": 0.1}},

			"heavy_blow": {"branch": 1, "row": 1, "max": 3, "name": "Golpe Pesado / Heavy Blow",
				"info": "+6% de dano por grau / +6% damage per rank", "stats": {"damage_pct": 0.06}},
			"fury": {"branch": 1, "row": 2, "max": 2, "name": "Fúria / Fury",
				"info": "Abaixo de metade da vida, +20% de dano por grau / Below half health, +20% damage per rank", "stats": {"low_hp_damage_pct": 0.2}},
			"avenger": {"branch": 1, "row": 3, "max": 1, "name": "Vingador / Avenger",
				"info": "15% de chance de crítico (dano dobrado) / 15% critical chance (double damage)", "stats": {"crit_chance": 0.15}},
			"battle_shout": {"branch": 1, "row": 4, "max": 1, "name": "Grito de Guerra / Battle Shout",
				"info": "O Brado dá +15% de dano por 6 s a você e aliados no raio / War Cry gives you and allies in range +15% damage for 6 s", "stats": {"cry_rally": 0.15}, "group": true},
			"judgment": {"branch": 1, "row": 5, "max": 1, "name": "Golpe do Juízo / Judgment",
				"info": "+10% de dano e +50% abaixo de 35% de vida / +10% damage and +50% below 35% health", "stats": {"damage_pct": 0.1, "execute_pct": 0.5}},

			"steady_hands": {"branch": 2, "row": 1, "max": 2, "name": "Mãos Firmes / Steady Hands",
				"info": "Cada reparo restaura +25 por grau / Each repair restores +25 per rank", "stats": {"repair_bonus": 25.0}},
			"sharpened_stakes": {"branch": 2, "row": 2, "max": 2, "name": "Estacas Reforçadas / Reinforced Stakes",
				"info": "Construções do grupo sofrem 15% menos dano por grau / Group structures take 15% less damage per rank", "stats": {"structure_armor_pct": 0.15}, "group": true},
			"master_builder": {"branch": 2, "row": 3, "max": 1, "name": "Mestre de Obras / Master Builder",
				"info": "Torres do grupo causam +40% de dano / Group towers deal +40% damage", "stats": {"tower_damage_pct": 0.4}},
			"engineer": {"branch": 2, "row": 4, "max": 1, "name": "Engenheiro / Engineer",
				"info": "Torres do grupo atiram 30% mais rápido / Group towers shoot 30% faster", "stats": {"tower_rate_pct": 0.3}},
			"citadel": {"branch": 2, "row": 5, "max": 1, "name": "Cidadela / Citadel",
				"info": "Construções sofrem mais 25% menos dano e reparos restauram +40 / Structures take 25% less damage and repairs restore +40", "stats": {"structure_armor_pct": 0.25, "repair_bonus": 40.0}},
		},
	},
	"arcanist": {
		"branches": [
			{"id": "elementalist", "name": "Elementalista / Elementalist", "role": "Dano em área / Area damage"},
			{"id": "enchanter", "name": "Encantador / Enchanter", "role": "Itens e runas / Items and runes"},
			{"id": "wanderer", "name": "Andarilho / Wanderer", "role": "Mobilidade / Mobility"},
		],
		"nodes": {
			"arcane_focus": {"branch": 0, "row": 1, "max": 3, "name": "Foco Arcano / Arcane Focus",
				"info": "+6% de dano por grau / +6% damage per rank", "stats": {"damage_pct": 0.06}},
			"deep_cold": {"branch": 0, "row": 2, "max": 2, "name": "Frio Profundo / Deep Cold",
				"info": "Nova Gélida: +15% de raio e +1 s de lentidão por grau / Frost Nova: +15% radius and +1 s slow per rank", "stats": {"nova_radius_pct": 0.15, "nova_slow": 1.0}},
			"elementalist": {"branch": 0, "row": 3, "max": 1, "name": "Orbe Instável / Unstable Orb",
				"info": "O orbe explode 50% maior e deixa lento por 1,5 s / The orb bursts 50% wider and slows for 1.5 s", "stats": {"splash_pct": 0.5, "orb_slow": 1.5}},
			"biting_frost": {"branch": 0, "row": 4, "max": 2, "name": "Geada Cortante / Biting Frost",
				"info": "Inimigos lentos sofrem +15% de dano de todo o grupo por grau / Slowed enemies take +15% damage from the whole group per rank", "stats": {"chilled_vuln_pct": 0.15}, "group": true},
			"ice_storm": {"branch": 0, "row": 5, "max": 1, "name": "Tempestade de Gelo / Ice Storm",
				"info": "Nova Gélida com o dobro de dano e 25% menos recarga / Frost Nova deals double damage and recharges 25% faster", "stats": {"nova_damage_pct": 1.0, "special_cd_pct": 0.25}},

			"rift_echo": {"branch": 1, "row": 1, "max": 2, "name": "Eco das Fendas / Rift Echo",
				"info": "Cada abate do grupo rende +1 de essência por grau / Each group kill yields +1 essence per rank", "stats": {"essence_bonus": 1.0}, "group": true},
			"ward_rune": {"branch": 1, "row": 2, "max": 2, "name": "Runa de Defesa / Ward Rune",
				"info": "Torres do grupo causam +20% de dano por grau / Group towers deal +20% damage per rank", "stats": {"tower_damage_pct": 0.2}},
			"enchanter": {"branch": 1, "row": 3, "max": 1, "name": "Armas Encantadas / Enchanted Arms",
				"info": "Você e aliados a 8 m causam +8% de dano / You and allies within 8 m deal +8% damage", "stats": {"ally_damage_pct": 0.08}},
			"warding_rune": {"branch": 1, "row": 4, "max": 1, "name": "Runa Protetora / Warding Rune",
				"info": "Construções do grupo sofrem 20% menos dano / Group structures take 20% less damage", "stats": {"structure_armor_pct": 0.2}},
			"runeblade": {"branch": 1, "row": 5, "max": 1, "name": "Lâmina Rúnica / Runeblade",
				"info": "Aura de dano sobe +7% e você ganha 10% de crítico / Damage aura +7% more and 10% critical chance", "stats": {"ally_damage_pct": 0.07, "crit_chance": 0.1}},

			"light_step": {"branch": 2, "row": 1, "max": 2, "name": "Passo Leve / Light Step",
				"info": "+5% de velocidade por grau / +5% speed per rank", "stats": {"speed_pct": 0.05}},
			"far_blink": {"branch": 2, "row": 2, "max": 2, "name": "Lampejo Longo / Far Blink",
				"info": "Lampejo 15% mais longo e 10% menos recarga por grau / Blink 15% farther and recharges 10% faster per rank", "stats": {"dodge_distance_pct": 0.15, "dodge_cd_pct": 0.1}},
			"wanderer": {"branch": 2, "row": 3, "max": 1, "name": "Andarilho / Wanderer",
				"info": "Três cargas de lampejo / Three blink charges", "stats": {"dodge_charges": 1.0}},
			"tailwind": {"branch": 2, "row": 4, "max": 1, "name": "Vento a Favor / Tailwind",
				"info": "Você e aliados a 8 m andam 8% mais rápido / You and allies within 8 m move 8% faster", "stats": {"ally_speed_pct": 0.08}, "group": true},
			"space_fold": {"branch": 2, "row": 5, "max": 1, "name": "Dobra do Espaço / Space Fold",
				"info": "Após o lampejo, o próximo golpe em 2 s causa +60%; Passo Glacial recarrega 30% mais rápido / After a blink your next hit within 2 s deals +60%; Glacial Step recharges 30% faster", "stats": {"blink_power": 1.0, "technique_cd_pct": 0.3}},
		},
	},
	"druid": {
		"branches": [
			{"id": "healer", "name": "Curandeiro / Healer", "role": "Cura do grupo / Group healing"},
			{"id": "summoner", "name": "Invocador / Summoner", "role": "Espíritos e raízes / Spirits and roots"},
			{"id": "shifter", "name": "Metamorfo / Shapeshifter", "role": "Forma de urso / Bear form"},
		],
		"nodes": {
			"sap": {"branch": 0, "row": 1, "max": 3, "name": "Seiva / Sap",
				"info": "Bosque Vital cura 15% mais por grau / Living Grove heals 15% more per rank", "stats": {"grove_heal_pct": 0.15}},
			"herbalism": {"branch": 0, "row": 2, "max": 2, "name": "Ervas / Herbalism",
				"info": "Poções do grupo curam +20% por grau / Group potions heal +20% per rank", "stats": {"potion_heal_pct": 0.2}, "group": true},
			"healer": {"branch": 0, "row": 3, "max": 1, "name": "Curandeiro / Healer",
				"info": "Espinhos curam +4 e o bosque dura +2 s / Thorns heal +4 and the grove lasts +2 s", "stats": {"heal_on_hit_bonus": 4.0, "grove_duration": 2.0}},
			"blessing": {"branch": 0, "row": 4, "max": 1, "name": "Bênção / Blessing",
				"info": "Quem está no bosque recebe metade do dano / Allies in the grove take half damage", "stats": {"grove_guard": 1.0}, "group": true},
			"rebirth": {"branch": 0, "row": 5, "max": 1, "name": "Renascer / Rebirth",
				"info": "O bosque reergue aliados caídos dentro dele / The grove revives downed allies inside it", "stats": {"grove_revive": 1.0}},

			"thorns": {"branch": 1, "row": 1, "max": 3, "name": "Espinhos / Thorns",
				"info": "+6% de dano por grau / +6% damage per rank", "stats": {"damage_pct": 0.06}},
			"hungry_roots": {"branch": 1, "row": 2, "max": 2, "name": "Raízes Famintas / Hungry Roots",
				"info": "O bosque prende quem entra e fere em 4 por segundo por grau / The grove roots whoever enters and hurts for 4 per second per rank", "stats": {"grove_thorns": 4.0, "grove_root": 1.0}},
			"summoner": {"branch": 1, "row": 3, "max": 1, "name": "Lobo Espiritual / Spirit Wolf",
				"info": "O bosque chama um lobo espiritual que caça perto de você por 20 s / The grove calls a spirit wolf that hunts near you for 20 s", "stats": {"spirit": 1.0}},
			"pack": {"branch": 1, "row": 4, "max": 1, "name": "Matilha / Pack",
				"info": "Você e aliados a 8 m causam +6% de dano; o espírito morde 50% mais forte / You and allies within 8 m deal +6% damage; the spirit bites 50% harder", "stats": {"ally_damage_pct": 0.06, "spirit_damage_pct": 0.5}, "group": true},
			"forest_heart": {"branch": 1, "row": 5, "max": 1, "name": "Urso Espiritual / Spirit Bear",
				"info": "O lobo vira um urso que golpeia em área e fica 30 s; bosque 40% maior / The wolf becomes a bear that strikes in an area and stays 30 s; grove 40% wider", "stats": {"spirit_bear": 1.0, "grove_radius_pct": 0.4}},

			"thick_hide": {"branch": 2, "row": 1, "max": 3, "name": "Couro Grosso / Thick Hide",
				"info": "+12 de vida máxima por grau / +12 max health per rank", "stats": {"health_bonus": 12.0}},
			"claws": {"branch": 2, "row": 2, "max": 2, "name": "Garras / Claws",
				"info": "+8% de dano por grau / +8% damage per rank", "stats": {"damage_pct": 0.08}},
			"shifter": {"branch": 2, "row": 3, "max": 1, "name": "Forma de Urso / Bear Form",
				"info": "Ao invocar o bosque, vira urso por 6 s: 40% menos dano recebido e +30% de dano / Calling the grove turns you into a bear for 6 s: 40% less damage taken, +30% damage", "stats": {"bear": 1.0}},
			"roar": {"branch": 2, "row": 4, "max": 1, "name": "Rugido / Roar",
				"info": "A transformação provoca inimigos a 6 m e dá guarda de 2 s aos aliados perto / Transforming taunts enemies within 6 m and guards nearby allies for 2 s", "stats": {"bear_roar": 1.0}, "group": true},
			"ancient_beast": {"branch": 2, "row": 5, "max": 1, "name": "Fera Ancestral / Ancient Beast",
				"info": "O urso dura 10 s e cura 30 ao surgir / The bear lasts 10 s and heals 30 when it appears", "stats": {"bear_long": 1.0}},
		},
	},
}


static func has_tree(class_id: String) -> bool:
	return TREES.has(class_id)


## Experience needed to go from `level` to the next one.
static func xp_to_next(level: int) -> int:
	return 60 * level


static func level_for(xp: int) -> int:
	var level := 1
	var left := xp
	while level < MAX_LEVEL and left >= xp_to_next(level):
		left -= xp_to_next(level)
		level += 1
	return level


## [xp into the current level, xp the level needs] (need is 0 at the cap).
static func level_progress(xp: int) -> Array:
	var level := 1
	var left := xp
	while level < MAX_LEVEL and left >= xp_to_next(level):
		left -= xp_to_next(level)
		level += 1
	return [left, 0 if level >= MAX_LEVEL else xp_to_next(level)]


static func spent(talents: Dictionary) -> int:
	var total := 0
	for id: String in talents:
		total += int(talents[id])
	return total


static func points_left(xp: int, talents: Dictionary) -> int:
	return level_for(xp) - spent(talents)


static func node(class_id: String, id: String) -> Dictionary:
	return TREES.get(class_id, {}).get("nodes", {}).get(id, {})


## The branch picked as subclass (a point in row 3+), or -1.
static func subclass_branch(class_id: String, talents: Dictionary) -> int:
	for id: String in talents:
		var data := node(class_id, id)
		if not data.is_empty() and int(data["row"]) >= SUBCLASS_ROW and int(talents[id]) > 0:
			return int(data["branch"])
	return -1


static func _row_points(class_id: String, talents: Dictionary, branch: int, row: int) -> int:
	var total := 0
	for id: String in talents:
		var data := node(class_id, id)
		if not data.is_empty() and int(data["branch"]) == branch and int(data["row"]) == row:
			total += int(talents[id])
	return total


## Why this node cannot take a point now, or "" when it can.
static func learn_problem(class_id: String, xp: int, talents: Dictionary, id: String) -> String:
	var data := node(class_id, id)
	if data.is_empty():
		return "?"
	var rank := int(talents.get(id, 0))
	if rank >= int(data["max"]):
		return "Grau máximo / Max rank"
	var row := int(data["row"])
	var branch := int(data["branch"])
	var level := level_for(xp)
	if level < int(ROW_LEVELS[row - 1]):
		return "Libera no nível %d / Unlocks at level %d" % [ROW_LEVELS[row - 1], ROW_LEVELS[row - 1]]
	if row > 1 and _row_points(class_id, talents, branch, row - 1) <= 0:
		return "Ponha um ponto na fileira de cima / Put a point in the row above"
	if row >= SUBCLASS_ROW:
		var chosen := subclass_branch(class_id, talents)
		if chosen >= 0 and chosen != branch:
			return "Outra subclasse escolhida / Another subclass was chosen"
	if points_left(xp, talents) <= 0:
		return "Sem pontos livres / No free points"
	return ""


## Sum of one stat over the learned nodes (value * rank).
static func stat(class_id: String, talents: Dictionary, name: String) -> float:
	var total := 0.0
	for id: String in talents:
		var data := node(class_id, id)
		if not data.is_empty():
			total += float(data["stats"].get(name, 0.0)) * int(talents[id])
	return total


## Keeps only nodes of this class's tree with legal ranks (for saves and RPCs).
static func clean(class_id: String, raw: Variant) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	for id: Variant in raw:
		if not id is String:
			continue
		var data := node(class_id, id)
		if data.is_empty():
			continue
		var rank: int = clampi(int(raw[id]) if (raw[id] is int or raw[id] is float) else 0, 0, int(data["max"]))
		if rank > 0:
			out[id] = rank
	return out
