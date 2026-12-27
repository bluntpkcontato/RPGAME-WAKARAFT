extends RefCounted
## Golpes básicos: cada botão do mouse leva um. Cada jeito de lutar (key_of) tem a sua lista e
## o jogador escolhe dois, um por botão, de graça em qualquer fogueira. O id "" é o combo de
## sempre (CLASSES e STYLE_KITS). Bloqueio, contra-corte e recarga entram na lista como
## opções ("guard": true): quem não os põe num botão fica sem eles. A escolha vai em
## GameDirector.progress[peer]["basic"] = {lista: [esquerdo, direito]}.
## Forma de bicho não escolhe: o direito é o golpe pesado do combo.
## Efeitos em scripts/combat/basic_fx.gd. Números em rascunho, para ajustar jogando.
##
## Campos do passo, além dos de CLASSES: clip = [animação, começo, fim] em segundos do clipe
## (o contato cai em começo + (fim - começo) * contact / time); push = [m/s, quando]: impulso
## do corpo na mira (negativo = coice); slam = metros à frente onde o golpe cai no chão (aí
## "range" vale em volta desse ponto); fx = efeito do golpe corpo a corpo.
## Campos do golpe: roam = atira andando sem perder velocidade.
## Armas duplas: "gun" = [dano, tempo] sobre o tiro da arma na mão; ammo = munição gasta;
## reach = metros a mais de alcance.

const LIST := {
	"shield": [
		{"id": "", "name": "Lâmina Firme / Steady Blade", "label": "Lâmina", "art": "attack",
			"info": "Dois cortes e um golpe giratório que empurra todos em volta. / Two cuts, then a spinning blow that pushes everyone around."},
		{"id": "shieldblade", "name": "Escudo e Lâmina / Shield and Blade", "label": "Escudo",
			"info": "Dois cortes curtos e uma pancada de escudo. Acertar a pancada dá +25% de chance de defesa automática por 4 s. / Two short cuts and a shield bash. Landing the bash gives +25% auto-block for 4s.",
			"basic": {"type": "melee", "range": 2.0, "arc": 110.0, "combo_window": 0.7, "steps": [
				{"damage": 12.0, "time": 0.30, "contact": 0.06, "clip": ["Attack1", 0.06, 0.57], "fx": "cut"},
				{"damage": 12.0, "time": 0.30, "contact": 0.07, "clip": ["Attack2", 0.06, 0.57], "fx": "cut"},
				{"damage": 18.0, "time": 0.50, "contact": 0.18, "clip": ["Charge", 0.0, 0.63], "fx": "bash", "range": 2.3, "arc": 100.0,
					"knockback": 4.2, "push": [6.5, 0.06], "ward": 4.0}]}},
		{"id": "groundbreaker", "level": 5, "name": "Quebra-Chão / Groundbreaker", "label": "Tremor",
			"info": "Dois golpes lentos que racham o chão e ferem todos na área. / Two slow blows that crack the ground and hurt everyone in the area.",
			"basic": {"type": "melee", "range": 2.0, "arc": 360.0, "combo_window": 0.9, "steps": [
				{"damage": 29.0, "time": 0.72, "contact": 0.32, "clip": ["Attack3", 0.0, 0.63], "fx": "crack", "slam": 1.4,
					"push": [4.0, 0.12], "knockback": 1.6, "big": true},
				{"damage": 42.0, "time": 1.0, "contact": 0.56, "clip": ["LeapSlam", 0.35, 1.37], "fx": "quake", "slam": 1.6, "range": 2.8,
					"push": [7.5, 0.22], "knockback": 3.0, "big": true}]}},
		{"id": "skewer", "name": "Estocada Longa / Long Thrust", "label": "Estocada",
			"info": "Duas estocadas que alcançam 3 m num corredor estreito: fere sem deixar o inimigo encostar. / Two thrusts that reach 3 m in a narrow lane: hurt enemies before they reach you.",
			"basic": {"type": "melee", "range": 3.1, "arc": 44.0, "combo_window": 0.75, "steps": [
				{"damage": 16.0, "time": 0.38, "contact": 0.12, "clip": ["Cast1", 0.06, 0.70], "fx": "pierce", "push": [3.0, 0.06], "knockback": 0.6},
				{"damage": 26.0, "time": 0.56, "contact": 0.20, "clip": ["Charge", 0.0, 0.63], "fx": "pierce_big", "range": 3.4, "push": [5.5, 0.10], "knockback": 2.2, "big": true}]}},
		{"id": "windblade", "level": 8, "name": "Lâmina de Vento / Wind Blade", "label": "Vento",
			"info": "Cada corte solta uma lâmina de luz que voa 6,5 m e atravessa dois inimigos. Menos dano, de longe. / Each cut throws a blade of light that flies 6.5 m and passes through two enemies. Less damage, from afar.",
			"basic": {"type": "projectile", "range": 6.5, "combo_window": 0.8, "steps": [
				{"damage": 14.0, "time": 0.48, "contact": 0.14, "clip": ["Attack1", 0.0, 0.57], "projectile": "wind_blade", "speed": 19.0, "pierce": 1},
				{"damage": 14.0, "time": 0.48, "contact": 0.14, "clip": ["Attack2", 0.0, 0.57], "projectile": "wind_blade", "speed": 19.0, "pierce": 1},
				{"damage": 21.0, "time": 0.70, "contact": 0.24, "clip": ["Attack3", 0.0, 0.63], "projectile": "wind_blade", "speed": 21.0, "pierce": 2, "big": true}]}},
		{"id": "block", "guard": true, "name": "Bloqueio / Block", "label": "Bloqueio", "art": "block",
			"info": "Segure para bloquear; dois cliques rápidos aparam e desequilibram o inimigo. / Hold to block; a quick double click parries and staggers the enemy."},
	],
	"dual": [
		{"id": "", "name": "Lâminas Gêmeas / Twin Blades", "label": "Gêmeas", "art": "attack_dual",
			"info": "Dois cortes velozes e um giro com as duas lâminas. / Two quick cuts, then a spin with both blades."},
		{"id": "thrust", "name": "Estocada Dupla / Twin Thrust", "label": "Estocada",
			"info": "Avança e crava as duas espadas à frente: alcança longe, num corredor estreito. / Step in and drive both swords forward: long reach in a narrow lane.",
			"basic": {"type": "melee", "range": 3.0, "arc": 60.0, "combo_window": 0.7, "steps": [
				{"damage": 26.0, "time": 0.60, "contact": 0.22, "clip": ["DualCross", 0.0, 0.0], "fx": "thrust", "push": [8.0, 0.10], "knockback": 2.4, "big": true}]}},
		{"id": "dervish", "name": "Dervixe / Dervish", "label": "Dervixe",
			"info": "Cada golpe é um giro completo: fere todos em volta, bom para quem está cercado. / Every blow is a full spin: hurts everyone around you, good when surrounded.",
			"basic": {"type": "melee", "range": 2.3, "arc": 360.0, "combo_window": 0.7, "steps": [
				{"damage": 14.0, "time": 0.40, "contact": 0.14, "clip": ["Dual3", 0.0, 0.0], "fx": "dervish", "push": [2.5, 0.04], "knockback": 0.5},
				{"damage": 14.0, "time": 0.40, "contact": 0.14, "clip": ["Whirl", 0.12, 0.80], "fx": "dervish", "push": [2.5, 0.04], "knockback": 0.5}]}},
		{"id": "crossblade", "level": 10, "name": "Corte Voador / Flying Cross", "label": "Voador",
			"info": "Cruza as espadas e lança um X de aço a 6,5 m. Também enche o Ritmo. / Cross your swords and hurl an X of steel 6.5 m. Fills Rhythm too.",
			"basic": {"type": "projectile", "range": 6.5, "combo_window": 0.75, "steps": [
				{"damage": 16.0, "time": 0.52, "contact": 0.20, "clip": ["DualCross", 0.0, 0.0], "projectile": "cross_blade", "speed": 20.0, "pierce": 1, "big": true}]}},
		{"id": "counter", "guard": true, "name": "Contra-corte / Counter-cut", "label": "Contra", "art": "counter",
			"info": "Um clique na hora do golpe devolve o dano e enche o Ritmo; errar deixa você exposto. / One click as the blow lands returns the damage and fills Rhythm; missing leaves you exposed."},
	],
	"mage": [
		{"id": "", "name": "Trio Arcano / Arcane Trio", "label": "Trio", "art": "attack",
			"info": "Dois tiros e uma esfera que explode em área. / Two bolts, then a sphere that bursts in an area."},
		{"id": "shards", "name": "Estilhaços / Shards", "label": "Estilhaços",
			"info": "Leque curto: de perto todos os cacos acertam o mesmo alvo; de longe quase nada. / A short fan: up close every shard hits the same target; from afar almost none.",
			"basic": {"type": "projectile", "range": 6.0, "combo_window": 0.75, "steps": [
				{"damage": 3.2, "time": 0.40, "contact": 0.10, "clip": ["Cast1", 0.06, 0.70], "projectile": "shard", "speed": 21.0, "count": 5, "spread": 40.0, "gather": true},
				{"damage": 3.2, "time": 0.40, "contact": 0.12, "clip": ["Cast2", 0.06, 0.63], "projectile": "shard", "speed": 21.0, "count": 5, "spread": 40.0, "gather": true},
				{"damage": 3.9, "time": 0.62, "contact": 0.34, "clip": ["Wave", 0.30, 1.10], "projectile": "shard", "speed": 23.0, "count": 8, "spread": 64.0, "gather": true,
					"push": [-4.5, 0.34], "big": true}]}},
		{"id": "lance", "level": 5, "name": "Lança / Lance", "label": "Lança",
			"info": "Tiro lento e longo que atravessa até quatro inimigos em fila. / A slow, long shot that passes through up to four enemies in a row.",
			"basic": {"type": "projectile", "range": 15.0, "combo_window": 0.9, "steps": [
				{"damage": 26.0, "time": 0.82, "contact": 0.40, "clip": ["Cast3", 0.0, 0.83], "projectile": "lance", "speed": 30.0, "pierce": 3,
					"push": [-2.8, 0.40], "big": true}]}},
		{"id": "dart", "name": "Dardos Ligeiros / Quick Darts", "label": "Dardos",
			"info": "Dardos fracos e muito rápidos, lançados sem perder velocidade ao andar. / Weak, very fast darts, cast without slowing your walk.",
			"basic": {"type": "projectile", "range": 8.5, "combo_window": 0.6, "roam": true, "steps": [
				{"damage": 6.0, "time": 0.23, "contact": 0.06, "clip": ["Cast1", 0.10, 0.60], "projectile": "dart", "speed": 27.0},
				{"damage": 6.0, "time": 0.23, "contact": 0.06, "clip": ["Cast2", 0.10, 0.56], "projectile": "dart", "speed": 27.0}]}},
		{"id": "blast", "level": 8, "name": "Explosão Próxima / Close Burst", "label": "Explosão",
			"info": "O elemento estoura no chão logo à frente e empurra todos na área. Curto, para quem luta de perto. / Your element bursts on the ground just ahead, pushing everyone in the area. Short range, for close fighting.",
			"basic": {"type": "melee", "range": 1.9, "arc": 360.0, "combo_window": 0.8, "steps": [
				{"damage": 21.0, "time": 0.62, "contact": 0.24, "clip": ["Spikes", 0.10, 0.90], "fx": "blast", "slam": 1.7, "push": [-1.5, 0.24], "knockback": 2.0, "big": true}]}},
	],
	"bow": [
		{"id": "", "name": "Flechas e Leque / Arrows and Fan", "label": "Leque", "art": "attack",
			"info": "Duas flechas e uma rajada de três em leque. / Two arrows, then a fan of three."},
		{"id": "longshot", "name": "Tiro Longo / Long Shot", "label": "Tiro Longo",
			"info": "Puxa a corda até o fim. Quanto mais longe o alvo, mais forte: até +70%. / A full draw. The farther the target, the harder it hits: up to +70%.",
			"basic": {"type": "projectile", "range": 18.0, "combo_window": 0.9, "steps": [
				{"damage": 20.0, "time": 0.85, "contact": 0.60, "clip": ["BowDraw", 0.10, 0.57], "projectile": "long_arrow", "speed": 38.0,
					"far": 0.7, "push": [-4.0, 0.60], "big": true}]}},
		{"id": "swift", "level": 5, "name": "Flecha Ligeira / Swift Arrow", "label": "Ligeira",
			"info": "Tiro curto e rápido, sem perder velocidade ao andar. Cada acerto seguido no mesmo alvo acelera, até +30%. / A short, quick shot that never slows your run. Each hit in a row on the same target speeds you up, to +30%.",
			"basic": {"type": "projectile", "range": 9.0, "combo_window": 0.6, "roam": true, "steps": [
				{"damage": 5.8, "time": 0.22, "contact": 0.05, "clip": ["BowShot", 0.04, 0.38], "projectile": "swift_arrow", "speed": 32.0, "swift": true}]}},
		{"id": "splinter", "name": "Flecha Estilhaço / Splinter Arrow", "label": "Estilhaço",
			"info": "Uma flecha pesada que se parte ao acertar e fere quem está em volta do alvo. / A heavy arrow that shatters on impact, hurting enemies around the target.",
			"basic": {"type": "projectile", "range": 11.0, "combo_window": 0.75, "steps": [
				{"damage": 16.5, "time": 0.58, "contact": 0.30, "clip": ["BowDraw", 0.18, 0.57], "projectile": "splinter_arrow", "speed": 26.0, "splash": 1.8, "big": true}]}},
		{"id": "piercer", "level": 8, "name": "Flecha Atravessadora / Piercing Arrow", "label": "Fura-fila",
			"info": "Atravessa até três inimigos em fila. / Passes through up to three enemies in a row.",
			"basic": {"type": "projectile", "range": 13.0, "combo_window": 0.8, "steps": [
				{"damage": 19.0, "time": 0.62, "contact": 0.34, "clip": ["BowDraw", 0.14, 0.57], "projectile": "pierce_arrow", "speed": 36.0, "pierce": 2, "push": [-2.0, 0.34], "big": true}]}},
	],
	"guns": [
		{"id": "", "name": "Tiro Alternado / Alternating Fire", "label": "Alternado", "art": "attack_guns",
			"info": "Uma arma de cada vez, sem parar de andar. / One gun at a time, without breaking stride."},
		{"id": "double", "name": "Tiro Duplo / Double Shot", "label": "Tiro Duplo",
			"info": "As duas armas juntas: mais dano por disparo, com coice, e gasta duas munições. / Both guns at once: more damage per shot, with a kick, and costs two rounds.",
			"basic": {"type": "projectile", "combo_window": 0.6, "roam": true, "steps": [
				{"contact": 0.16, "clip": ["GunBoth", 0.0, 0.0], "gun": [1.05, 1.9], "ammo": 2, "count": 2, "spread": 3.0, "gather": true, "push": [-3.0, 0.16], "big": true}]}},
		{"id": "buckshot", "name": "Chumbo Grosso / Buckshot", "label": "Chumbo",
			"info": "As duas armas cospem seis chumbos num leque curto: colado no alvo é o maior dano por disparo. Gasta duas munições. / Both guns spit six pellets in a short fan: point-blank it is the hardest hit of all. Costs two rounds.",
			"basic": {"type": "projectile", "range": 5.0, "combo_window": 0.6, "roam": true, "steps": [
				{"contact": 0.16, "clip": ["GunBoth", 0.0, 0.0], "gun": [0.42, 2.0], "ammo": 2, "count": 6, "spread": 34.0, "gather": true, "push": [-4.5, 0.16], "big": true}]}},
		{"id": "deadeye", "level": 10, "name": "Tiro Certeiro / Deadeye", "label": "Certeiro",
			"info": "Mira com calma: um tiro lento e forte que rende até +50% de longe. Uma munição só. / Take careful aim: one slow, strong shot worth up to +50% from afar. A single round.",
			"basic": {"type": "projectile", "reach": 6.0, "combo_window": 0.8, "steps": [
				{"contact": 0.30, "clip": ["GunVolley", 0.0, 0.50], "gun": [1.95, 2.1], "ammo": 1, "projectile": "deadeye", "speed": 56.0, "far": 0.5, "push": [-3.0, 0.30], "big": true}]}},
		{"id": "reload", "guard": true, "name": "Recarga / Reload", "label": "Recarga", "art": "reload",
			"info": "Recarrega; clique de novo na faixa clara para carregar os próximos tiros. Sem ela, a arma só recarrega quando esvazia. / Reloads; click again in the bright zone to charge your next shots. Without it, guns reload only when empty."},
	],
	"grove": [
		{"id": "", "name": "Espinhos / Thorns", "label": "Espinhos", "art": "attack",
			"info": "Três espinhos; o último dispara dois e cura você ao acertar. / Three thorns; the last fires two and heals you on hit."},
		{"id": "rake", "name": "Garras / Claws", "label": "Garras", "art": "rend",
			"info": "De perto: rasga com uma mão, com a outra e fecha com as duas, empurrando. / Up close: rakes with one hand, then the other, and ends with both, pushing back.",
			"basic": {"type": "melee", "range": 2.2, "arc": 120.0, "combo_window": 0.7, "steps": [
				{"damage": 13.0, "time": 0.32, "contact": 0.128, "clip": ["Dual1", 0.0, 0.0], "fx": "rake", "push": [4.0, 0.05], "knockback": 0.6},
				{"damage": 13.0, "time": 0.32, "contact": 0.128, "clip": ["Dual2", 0.0, 0.0], "fx": "rake", "push": [4.0, 0.05], "knockback": 0.6},
				{"damage": 24.0, "time": 0.50, "contact": 0.215, "clip": ["Dual3", 0.0, 0.0], "fx": "rake_both", "arc": 150.0, "push": [5.5, 0.10], "knockback": 2.2, "big": true}]}},
		{"id": "vinewhip", "name": "Chicote de Cipó / Vine Whip", "label": "Cipó",
			"info": "Varre uma área larga à frente; o terceiro golpe gira em volta e puxa os inimigos. / Sweeps a wide area ahead; the third lash spins around you and pulls enemies in.",
			"basic": {"type": "melee", "range": 3.7, "arc": 130.0, "combo_window": 0.75, "steps": [
				{"damage": 13.0, "time": 0.44, "contact": 0.13, "clip": ["Attack1", 0.0, 0.57], "fx": "vine", "knockback": 0.4},
				{"damage": 13.0, "time": 0.44, "contact": 0.14, "clip": ["Dual2", 0.0, 0.0], "fx": "vine", "knockback": 0.4},
				{"damage": 20.0, "time": 0.64, "contact": 0.20, "clip": ["Whirl", 0.10, 0.90], "fx": "vine_spin", "arc": 360.0, "knockback": -2.2, "big": true}]}},
		{"id": "lifeseed", "level": 5, "name": "Sementes da Vida / Seeds of Life", "label": "Sementes",
			"info": "Causa menos dano, mas cada acerto cura quem estiver mais ferido: você ou um aliado a 10 m. / Deals less damage, but each hit heals whoever is most hurt: you or an ally within 10 m.",
			"basic": {"type": "projectile", "range": 9.5, "combo_window": 0.75, "steps": [
				{"damage": 7.5, "time": 0.36, "contact": 0.10, "clip": ["Cast2", 0.06, 0.63], "projectile": "life_seed", "speed": 15.0, "mend": 5.0},
				{"damage": 7.5, "time": 0.36, "contact": 0.10, "clip": ["Cast1", 0.06, 0.70], "projectile": "life_seed", "speed": 15.0, "mend": 5.0},
				{"damage": 12.0, "time": 0.55, "contact": 0.25, "clip": ["CastArea", 0.05, 0.77], "projectile": "life_seed", "speed": 13.0, "mend": 10.0, "big": true}]}},
		{"id": "thornfan", "name": "Leque de Espinhos / Thorn Fan", "label": "Leque",
			"info": "Cinco espinhos abertos num leque: pega vários de uma vez, e todos num só alvo de perto. / Five thorns in a fan: catches several at once, or all of them on a single target up close.",
			"basic": {"type": "projectile", "range": 6.5, "combo_window": 0.75, "steps": [
				{"damage": 4.8, "time": 0.52, "contact": 0.16, "clip": ["Cast3", 0.10, 0.83], "projectile": "thorn", "speed": 19.0, "count": 5, "spread": 46.0, "gather": true, "big": true}]}},
		{"id": "stone", "level": 8, "name": "Pedra Viva / Living Stone", "label": "Pedra",
			"info": "Arranca uma pedra do chão e arremessa: lenta, pesada, fere em área. / Tears a rock from the ground and hurls it: slow, heavy, hurts in an area.",
			"basic": {"type": "projectile", "range": 9.0, "combo_window": 0.9, "steps": [
				{"damage": 27.0, "time": 0.88, "contact": 0.36, "clip": ["Comet", 0.10, 0.90], "projectile": "stone", "speed": 15.0, "splash": 2.0, "push": [-1.5, 0.36], "big": true}]}},
	],
	"shadow": [
		{"id": "", "name": "Toque da Decomposição / Touch of Decay", "label": "Toque", "art": "attack",
			"info": "Dois projéteis sombrios e um pulso pútrido que aplica Decomposição em área e gera Essência. / Two shadow bolts, then a putrid pulse that applies Decay in an area and builds Essence."},
		{"id": "reap", "name": "Foice Espectral / Spectral Scythe", "label": "Foice",
			"info": "Corte largo com foice sombria de perto: drena vida ao acertar e o terceiro golpe gira puxando inimigos. / Wide spectral scythe sweep up close: drains health on hit and the third blow spins, pulling foes in.",
			"basic": {"type": "melee", "range": 3.2, "arc": 135.0, "combo_window": 0.75, "steps": [
				{"damage": 12.5, "time": 0.40, "contact": 0.13, "clip": ["Attack1", 0.0, 0.57], "fx": "reap", "heal_on_hit": 3.5, "decay": 3.5, "knockback": 0.4},
				{"damage": 12.5, "time": 0.40, "contact": 0.13, "clip": ["Attack2", 0.0, 0.57], "fx": "reap_flip", "heal_on_hit": 3.5, "decay": 3.5, "knockback": 0.4},
				{"damage": 21.0, "time": 0.58, "contact": 0.20, "clip": ["Whirl", 0.10, 0.86], "fx": "reap_spin", "arc": 360.0, "heal_on_hit": 6.5, "decay": 5.5, "knockback": -2.0, "big": true}]}},
		{"id": "bonebolt", "level": 5, "name": "Lança de Ossos / Bone Spear", "label": "Lança",
			"info": "Lança óssea veloz e perfurante que atravessa até três inimigos em fila. / A swift, piercing bone spear that passes through up to three enemies in a row.",
			"basic": {"type": "projectile", "range": 14.0, "combo_window": 0.85, "steps": [
				{"damage": 23.0, "time": 0.74, "contact": 0.34, "clip": ["Cast3", 0.0, 0.83], "projectile": "bone_bolt", "speed": 30.0, "pierce": 2, "decay": 4.0,
					"push": [-2.4, 0.34], "big": true}]}},
		{"id": "blightfan", "name": "Sopro Pútrido / Putrid Fan", "label": "Pútrido",
			"info": "Cinco estilhaços necróticos em leque curto que espalham Decomposição. / Five necrotic shards in a short fan that spread Decay.",
			"basic": {"type": "projectile", "range": 6.5, "combo_window": 0.75, "steps": [
				{"damage": 4.2, "time": 0.48, "contact": 0.14, "clip": ["Cast2", 0.06, 0.63], "projectile": "blight_shard", "speed": 20.0, "count": 5, "spread": 44.0, "gather": true, "decay": 4.5, "big": true}]}},
		{"id": "skull", "level": 8, "name": "Crânio Explosivo / Explosive Skull", "label": "Crânio",
			"info": "Arremessa um crânio espectral lento e pesado que explode em área e amaldiçoa. / Hurls a heavy spectral skull that bursts in an area and curses.",
			"basic": {"type": "projectile", "range": 10.0, "combo_window": 0.9, "steps": [
				{"damage": 26.0, "time": 0.84, "contact": 0.34, "clip": ["Comet", 0.10, 0.90], "projectile": "necro_skull", "speed": 15.0, "splash": 2.3, "decay": 6.0, "push": [-1.5, 0.34], "big": true}]}},
	],
}
## O que cada lista traz de fábrica: [esquerdo, direito].
const START := {"shield": ["", "block"], "dual": ["", "counter"], "mage": ["", "shards"], "bow": ["", "longshot"],
		"guns": ["", "reload"], "grove": ["rake", ""], "shadow": ["", "reap"]}      # Druida: garras/espinhos; Necromante: decomposição/foice
## Botão direito das formas de bicho.
const BEAST_LABEL := {
	"tiger": "Patada", "bear": "Patada", "eagle": "Rajada", "dolphin": "Cauda",
	"gorilla": "Soco", "elephant": "Pisão", "griffin": "Rajada", "shark": "Mordida",
}

const WARD_CHANCE := 0.25
const FAR_FROM := 4.0          # o bônus de distância começa aqui (m)...
const FAR_FULL := 14.0         # ...e fica cheio aqui
const SWIFT_MAX := 5
const SWIFT_SPEED := 0.06
const SWIFT_SECONDS := 1.6
const MEND_REACH := 10.0


## Lista de golpes deste estilo ("" = forma de bicho, sem escolha).
static func key_of(style: String) -> String:
	if style in ["ice", "fire", "thunder"]:
		return "mage"
	if style == "primal":
		return "grove"
	return style if LIST.has(style) else ""


static func entry(key: String, id: String) -> Dictionary:
	for item: Dictionary in LIST.get(key, []):
		if item["id"] == id:
			return item
	return {}


static func level_of(key: String, id: String) -> int:
	return int(entry(key, id).get("level", 1))


## [esquerdo, direito] de uma lista: sempre dois golpes diferentes que ela tem.
static func pair(key: String, raw: Variant) -> Array:
	var start: Array = START.get(key, ["", ""])
	if not raw is Array or (raw as Array).size() != 2 or raw[0] == raw[1]:
		return start.duplicate()
	for id: Variant in raw:
		if not id is String or entry(key, id).is_empty():
			return start.duplicate()
	return (raw as Array).duplicate()


## Escolhas guardadas, só com listas e golpes que existem.
static func clean(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for key: Variant in raw:
			if key is String and LIST.has(key):
				out[key] = pair(key, raw[key])
	return out


## Põe `id` no botão; se ele já estava no outro, os dois trocam de lugar.
static func put(now: Array, button: int, id: String) -> Array:
	var out := now.duplicate()
	if out[1 - button] == id:
		out[1 - button] = out[button]
	out[button] = id
	return out


## Ícone do golpe em assets/ui/skills, sem a classe na frente.
static func art(style: String, id: String) -> String:
	var name := str(entry(key_of(style), id).get("art", "basic_" + id))
	return name + "_" + style if style in ["fire", "thunder"] else name


## O kit com o golpe de cada botão: "basic" no esquerdo e "basic2" no direito. Vazio = o botão
## bloqueia, contra-corta ou recarrega.
static func fit(kit: Dictionary, style: String, picked: Array) -> Dictionary:
	var usual: Dictionary = kit["basic"]
	var key := key_of(style)
	if key.is_empty():      # forma de bicho: o golpe pesado do combo, solto e um pouco mais lento
		var heavy: Dictionary = (usual["steps"] as Array)[-1].duplicate()
		heavy["time"] = float(heavy["time"]) * 1.25
		heavy["big"] = true
		return kit.merged({"basic2": usual.merged({"steps": [heavy]}, true)}, true)
	var hands := []
	for id: String in pair(key, picked):
		var item := entry(key, id)
		var blow: Dictionary = usual if id.is_empty() else item.get("basic", {})
		if key == "mage" and not id.is_empty():      # o tiro leva o elemento
			blow = blow.duplicate(true)
			for step: Dictionary in blow["steps"]:
				if step.has("projectile"):
					step["projectile"] = style + "_" + str(step["projectile"])
				else:
					step["fx"] = str(step["fx"]) + "_" + style
		elif key == "guns" and not blow.is_empty() and not id.is_empty():      # parte do tiro da arma que está na mão
			blow = blow.duplicate(true)
			var shot: Dictionary = usual["steps"][0]
			blow["range"] = float(blow.get("range", float(usual["range"]) + float(blow.get("reach", 0.0))))
			var step: Dictionary = blow["steps"][0]
			step.merge({"projectile": shot["projectile"], "speed": shot["speed"],
					"damage": float(shot["damage"]) * float(step["gun"][0]), "time": float(shot["time"]) * float(step["gun"][1])})
			step["contact"] = minf(float(step["contact"]), float(step["time"]) * 0.5)
		hands.append(blow)
	return kit.merged({"basic": hands[0], "basic2": hands[1]}, true)
