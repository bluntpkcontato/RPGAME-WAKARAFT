extends RefCounted
## Poderes à escolha: cinco por classe, além dos cinco de cada estilo. Valem em todos os estilos
## da classe e entram na mesma lista (GameData.class_powers); o jogador monta a barra 1 a 5 na
## tecla P. Regras em extra_rules.gd, efeitos em scripts/combat/extra_fx.gd, ícones em
## tools/make_extra_icons.py. No Arcanista o elemento em uso muda a cor e o que o golpe deixa:
## gelo atrasa, fogo põe Brasa, raio põe Carga.
## "styles" troca campos num estilo. Números em rascunho, para ajustar jogando.

const LIST := {
	"guardian": [
		{"id": "shockwave", "clip": "Attack3", "name": "Fenda da Terra / Earth Rift", "label": "Fenda", "unlock_level": 2, "mana": 18.0,
			"info": "Bate no chão e uma fenda corre 8 m à frente, ferindo e atrasando todos na linha. / Strike the ground: a rift runs 8 m ahead, hurting and slowing everyone in line.",
			"cooldown": 8.0, "cast": 0.62, "delay": 0.24, "range": 8.0, "width": 1.0, "damage": 30.0, "slow": 2.0},
		{"id": "hook", "clip": "Cast1", "name": "Corrente do Carcereiro / Jailer's Chain", "label": "Corrente", "unlock_level": 5, "mana": 16.0,
			"info": "A corrente agarra o primeiro inimigo a até 9 m e puxa para perto de você. / A chain grabs the first enemy within 9 m and pulls it to you.",
			"cooldown": 9.0, "cast": 0.55, "delay": 0.2, "range": 9.0, "width": 0.6, "speed": 32.0, "damage": 20.0, "taunt": 3.0},
		{"id": "hammer", "clip": "Judgment", "name": "Martelo de Luz / Hammer of Light", "label": "Martelo", "unlock_level": 8, "mana": 26.0,
			"info": "Arremessa um martelo de luz onde você mira: fere e atordoa em área. / Hurl a hammer of light at your aim: damages and stuns in an area.",
			"cooldown": 11.0, "cast": 0.8, "delay": 0.42, "flight": 0.4, "range": 10.0, "radius": 2.4, "damage": 38.0, "root": 1.4},
		{"id": "hallow", "clip": "WarCry", "name": "Solo Sagrado / Hallowed Ground", "label": "Solo", "unlock_level": 12, "mana": 32.0,
			"info": "Por 6 s o chão onde você está queima inimigos e cura você e aliados dentro dele. / For 6s the ground where you stand burns enemies and heals you and allies inside.",
			"cooldown": 18.0, "cast": 0.8, "delay": 0.24, "radius": 3.6, "duration": 6.0, "ticks": 12, "damage": 6.5, "heal": 2.5},
		{"id": "swordrain", "clip": "Judgment", "name": "Chuva de Espadas / Rain of Swords", "label": "Espadas", "unlock_level": 16, "mana": 38.0,
			"info": "Dez espadas de luz caem na área da mira, buscando os inimigos. / Ten swords of light fall around your aim, seeking enemies.",
			"cooldown": 18.0, "cast": 0.9, "delay": 0.55, "range": 10.0, "radius": 4.2, "strike": 1.3, "duration": 1.8, "ticks": 10, "damage": 14.0},
	],
	"arcanist": [
		{"id": "seekers", "clip": "Cast2", "name": "Orbes Caçadoras / Seeking Orbs", "label": "Caçadoras", "unlock_level": 2, "mana": 16.0,
			"info": "Cinco orbes perseguem os inimigos perto da mira. / Five orbs chase the enemies near your aim.",
			"cooldown": 8.0, "cast": 0.5, "delay": 0.17, "range": 12.0, "radius": 5.0, "hits": 5, "beat": 0.07, "flight": 0.45, "damage": 9.0},
		{"id": "vortex", "clip": "Comet", "name": "Vórtice / Vortex", "label": "Vórtice", "unlock_level": 5, "mana": 30.0,
			"info": "Puxa os inimigos para o centro por 2 s e explode. Junte tudo e emende outro poder. / Pulls enemies to its center for 2s, then bursts. Gather them and follow with another power.",
			"cooldown": 14.0, "cast": 0.75, "delay": 0.45, "range": 11.0, "radius": 4.0, "duration": 2.0, "ticks": 8, "damage": 3.0, "burst": 24.0},
		{"id": "rune", "clip": "Spikes", "name": "Runa Armada / Armed Rune", "label": "Runa", "unlock_level": 8, "mana": 24.0,
			"info": "Deixa uma runa no chão por 14 s. O primeiro inimigo que pisar explode tudo em volta. / Leaves a rune on the ground for 14s. The first enemy to step on it blows up the area.",
			"cooldown": 10.0, "cast": 0.55, "delay": 0.2, "range": 9.0, "radius": 2.7, "trigger": 1.1, "arm": 0.45, "life": 14.0, "damage": 50.0, "root": 0.8},
		{"id": "disc", "clip": "Cast3", "name": "Disco Arcano / Arcane Disc", "label": "Disco", "unlock_level": 12, "mana": 28.0,
			"info": "O disco corta tudo na ida e corta de novo na volta até você. / The disc cuts everything on its way out, and again on its way back to you.",
			"cooldown": 11.0, "cast": 0.65, "delay": 0.27, "range": 10.0, "width": 0.9, "speed": 17.0, "damage": 23.0},
		{"id": "cataclysm", "clip": "CastArea", "name": "Cataclisma / Cataclysm", "label": "Cataclisma", "unlock_level": 16, "mana": 42.0,
			"info": "Três fileiras de explosões avançam à sua frente, cada vez mais largas. / Three rows of blasts march ahead of you, each wider than the last.",
			"cooldown": 17.0, "cast": 0.85, "delay": 0.36, "range": 9.5, "radius": 1.9, "rows": 3, "gap": 2.8, "beat": 0.24, "damage": 52.0},
	],
	"ranger": [
		{"id": "knives", "clip": "Whirl", "name": "Leque de Facas / Fan of Knives", "label": "Facas", "unlock_level": 2, "mana": 16.0,
			"info": "Gira lançando facas para todos os lados: fere e deixa sangrando por 4 s. / Spin, throwing knives all around: damages and leaves a 4s bleed.",
			"cooldown": 8.0, "cast": 0.6, "delay": 0.2, "lock": 0.2, "radius": 5.0, "damage": 20.0, "bleed": 3.0,
			"styles": {"guns": {"clip": "GunSpin"}}},
		{"id": "net", "clip": "Cast1", "name": "Rede / Net", "label": "Rede", "unlock_level": 5, "mana": 18.0,
			"info": "A rede prende por 2,6 s todos onde ela cair. / The net holds everyone it lands on for 2.6s.",
			"cooldown": 12.0, "cast": 0.55, "delay": 0.2, "flight": 0.38, "range": 10.0, "radius": 2.5, "damage": 12.0, "root": 2.6},
		{"id": "venom", "clip": "Cast2", "name": "Frasco de Veneno / Venom Flask", "label": "Veneno", "unlock_level": 8, "mana": 24.0,
			"info": "Uma nuvem de veneno fica 5 s no lugar: envenena e atrasa quem passar. / A venom cloud lingers for 5s, poisoning and slowing whoever walks in.",
			"cooldown": 13.0, "cast": 0.55, "delay": 0.2, "flight": 0.4, "range": 11.0, "radius": 3.0, "duration": 5.0, "ticks": 10, "damage": 4.5, "poison": 4.0, "slow": 0.7},
		{"id": "falcon", "clip": "WarCry", "name": "Falcão Caçador / Hunting Falcon", "label": "Falcão", "unlock_level": 12, "mana": 26.0,
			"info": "Assobia e o falcão mergulha em até 5 inimigos perto da mira. Sozinho, o alvo leva dois mergulhos. / Whistle and a falcon dives on up to 5 enemies near your aim. A lone target is struck twice.",
			"cooldown": 11.0, "cast": 0.6, "delay": 0.25, "lock": 0.25, "range": 13.0, "radius": 5.5, "hits": 5, "beat": 0.2, "damage": 26.0},
		{"id": "cluster", "clip": "Cast3", "name": "Bombas de Estilhaço / Cluster Bombs", "label": "Bombas", "unlock_level": 16, "mana": 36.0,
			"info": "Sete bombas se espalham na mira e estouram uma atrás da outra. / Seven bombs scatter around your aim and go off one after another.",
			"cooldown": 16.0, "cast": 0.65, "delay": 0.27, "flight": 0.45, "beat": 0.11, "range": 11.0, "radius": 3.0, "strike": 1.5, "hits": 7, "damage": 16.0},
	],
	"druid": [
		{"id": "thornburst", "clip": "CastArea", "name": "Coroa de Espinhos / Crown of Thorns", "label": "Coroa", "unlock_level": 2, "mana": 20.0,
			"info": "Espinhos rompem o chão em volta de você e empurram os inimigos. / Thorns break the ground around you and push enemies back.",
			"cooldown": 8.0, "cast": 0.6, "delay": 0.26, "radius": 3.8, "damage": 27.0, "push": 8.0},
		{"id": "swarm", "clip": "Cast2", "name": "Enxame / Swarm", "label": "Enxame", "unlock_level": 5, "mana": 24.0,
			"info": "Vespas perseguem os inimigos da mira por 5 s, passando para outro quando um cai. / Wasps hound the enemies at your aim for 5s, moving on when one falls.",
			"cooldown": 11.0, "cast": 0.5, "delay": 0.17, "range": 12.0, "radius": 1.8, "leap": 7.0, "duration": 5.0, "ticks": 10, "damage": 6.0, "slow": 0.6},
		{"id": "strangle", "clip": "Spikes", "name": "Cipós Esmagadores / Crushing Vines", "label": "Cipós", "unlock_level": 8, "mana": 28.0,
			"info": "Cipós prendem por 2,2 s quem está na mira e apertam quatro vezes. / Vines hold everyone at your aim for 2.2s and squeeze four times.",
			"cooldown": 13.0, "cast": 0.6, "delay": 0.24, "range": 10.0, "radius": 2.6, "root": 2.2, "ticks": 4, "beat": 0.5, "damage": 11.0},
		{"id": "moonbeam", "clip": "Comet", "name": "Raio da Lua / Moonbeam", "label": "Lua", "unlock_level": 12, "mana": 32.0,
			"info": "Uma coluna de luar cai na mira e segue o inimigo mais próximo por 4 s. / A pillar of moonlight falls at your aim and follows the nearest enemy for 4s.",
			"cooldown": 14.0, "cast": 0.7, "delay": 0.42, "range": 12.0, "radius": 1.9, "seek": 7.0, "speed": 4.4, "duration": 4.0, "ticks": 12, "damage": 7.5},
		{"id": "stampede", "clip": "Wave", "name": "Estouro da Manada / Stampede", "label": "Manada", "unlock_level": 16, "mana": 40.0,
			"info": "Tigres e urso espirituais correm 11 m à frente, atropelando tudo. / Spirit tigers and a bear charge 11 m ahead, trampling everything.",
			"cooldown": 18.0, "cast": 0.7, "delay": 0.42, "range": 11.0, "width": 1.9, "flight": 0.85, "damage": 56.0, "push": 9.0},
	],
	"necromancer": [
		{"id": "crypt_hands", "clip": "Spikes", "name": "Mãos da Cripta / Crypt Hands", "label": "Mãos", "unlock_level": 2, "mana": 20.0,
			"info": "Mãos esqueléticas rompem o chão na mira, prendendo por 2 s e causando Decomposição. / Skeletal hands erupt at your aim, rooting for 2s and applying Decay.",
			"cooldown": 10.0, "cast": 0.6, "delay": 0.24, "range": 10.5, "radius": 2.8, "damage": 24.0, "root": 2.0, "decay": 5.5},
		{"id": "soul_spiral", "clip": "Cast2", "name": "Espiral de Almas / Soul Spiral", "label": "Almas", "unlock_level": 5, "mana": 22.0,
			"info": "Cinco almas atormentadas perseguem inimigos perto da mira e drenam vida para você. / Five restless souls chase enemies near your aim and siphon health back to you.",
			"cooldown": 9.0, "cast": 0.55, "delay": 0.18, "range": 12.0, "radius": 5.5, "hits": 5, "beat": 0.08, "flight": 0.45, "damage": 10.5, "heal": 3.5},
		{"id": "bone_prison", "clip": "CastArea", "name": "Prisão de Ossos / Bone Prison", "label": "Prisão", "unlock_level": 8, "mana": 28.0,
			"info": "Um anel de estacas de osso fecha na mira: prende por 2,5 s e fere quatro vezes. / A ring of bone spikes closes at your aim: roots for 2.5s and strikes four times.",
			"cooldown": 13.0, "cast": 0.65, "delay": 0.26, "range": 10.0, "radius": 2.9, "root": 2.5, "ticks": 4, "beat": 0.55, "damage": 12.0},
		{"id": "reaper_scythe", "clip": "Cast3", "name": "Foice do Ceifador / Reaper's Scythe", "label": "Ceifador", "unlock_level": 12, "mana": 30.0,
			"info": "Lança uma foice espectral que corta na ida e na volta, deixando Decomposição. / Hurls a spectral scythe that cuts out and back, leaving Decay.",
			"cooldown": 11.0, "cast": 0.65, "delay": 0.25, "range": 10.5, "width": 1.0, "speed": 17.5, "damage": 24.0, "decay": 6.5},
		{"id": "plague_nova", "clip": "Comet", "name": "Nova da Peste / Plague Nova", "label": "Nova", "unlock_level": 16, "mana": 40.0,
			"info": "Poça necrótica fica 5 s na mira atrasando e corroendo, e explode no final. / A necrotic pool lingers 5s at your aim slowing and corroding, then bursts at the end.",
			"cooldown": 16.0, "cast": 0.8, "delay": 0.38, "range": 11.0, "radius": 3.6, "duration": 5.0, "ticks": 10, "damage": 5.5, "burst": 36.0, "slow": 0.8, "decay": 7.0},
	],
}
## Fogo e raio já ganham dano pela marca que deixam.
const STYLE_DAMAGE := {"fire": 0.88, "thunder": 0.9}


## Os poderes à escolha de uma classe, já com o que o estilo muda.
static func of(class_id: String, style: String) -> Array:
	var out := []
	for power: Dictionary in LIST.get(class_id, []):
		var mine := power.duplicate(true)
		mine["extra"] = true
		if style in ["fire", "thunder"]:
			mine["art"] = "%s_%s" % [mine["id"], style]      # ícone na cor do elemento
		mine.merge((power.get("styles", {}) as Dictionary).get(style, {}), true)
		for key: String in ["damage", "burst"]:
			if mine.has(key):
				mine[key] = float(mine[key]) * float(STYLE_DAMAGE.get(style, 1.0))
		out.append(mine)
	return out


static func has(id: String) -> bool:
	for class_id: String in LIST:
		for power: Dictionary in LIST[class_id]:
			if power["id"] == id:
				return true
	return false
