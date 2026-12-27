extends Node
## Contratos do mural da praça. Três tipos:
##  deliver: entrega recursos do estoque do grupo (uma vez por dia);
##  hunt: abates de uma espécie desde a última entrega (uma vez por dia);
##  territory: conquistar um território (uma vez por mundo).
## O anfitrião valida e paga; os clientes recebem o estado e desenham.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Territories = preload("res://scripts/game/territories.gd")
## Missões dos mestres de classe: o avanço é por personagem, não do grupo.
const Masteries = preload("res://scripts/game/masteries.gd")
const SnowPeople = preload("res://scripts/game/snow_people.gd")
const FarQuests = preload("res://scripts/game/far_quests.gd")
## Capítulo II (Rei Baltar): missões novas dos moradores da neve.
const SnowStory = preload("res://scripts/game/snow_story.gd")
## Armaduras com máscara: missões de moradores da vila, do porto e da neve, do nível 16 ao 20.
const MaskQuests = preload("res://scripts/game/mask_quests.gd")
const DesertStory = preload("res://scripts/game/desert_story.gd")

signal changed

const CONTRACTS := {
	"tanner": {"type": "deliver", "title": "Peles para o curtidor", "need": {"hide": 8},
		"reward": {"leather": 3, "essence": 2}, "xp": 55},
	"apothecary_venom": {"type": "deliver", "title": "Peçonha para o boticário", "need": {"venom_gland": 3, "spider_silk": 4},
		"reward": {"essence": 6, "gold": 55}, "xp": 90},
	"recovered_goods": {"type": "deliver", "title": "Fardos roubados pelos goblins", "need": {"stolen_supplies": 2},
		"reward": {"gold": 75, "iron": 3}, "xp": 105},
	"wolf_hunt": {"type": "hunt", "title": "Caça aos lobos", "kind": "wolf", "count": 5,
		"reward": {"essence": 4, "meat": 3}, "xp": 75},
	"slime_purge": {"type": "hunt", "title": "Praga de gosmas", "kind": "slime", "count": 6,
		"reward": {"essence": 3, "fiber": 6}, "xp": 65},
	"goblin_bounty": {"type": "hunt", "title": "Recompensa por goblins", "kind": "goblin", "count": 6,
		"reward": {"essence": 5, "iron": 3}, "xp": 100},
	"golem_hunt": {"type": "hunt", "title": "Pedras que andam", "kind": "crystal_golem", "count": 3,
		"reward": {"gold": 90, "crystal": 3}, "xp": 145},
	"raider_bounty": {"type": "hunt", "title": "Cabeça a prêmio: encapuzados", "kind": "hood_raider", "count": 3,
		"reward": {"gold": 120, "leather": 2}, "xp": 155},
	"spider_purge": {"type": "hunt", "title": "Limpeza das teias", "kind": "spider", "count": 5,
		"reward": {"essence": 6, "spider_silk": 3}, "xp": 110},
	"marsh_hunt": {"type": "hunt", "title": "Caçada aos sapos do brejo", "kind": "marsh_toad", "count": 4,
		"reward": {"essence": 7, "gold": 70}, "xp": 135},
	"wraith_watch": {"type": "hunt", "title": "Vigília contra espreitadores", "kind": "rift_wraith", "count": 3,
		"reward": {"essence": 9, "crystal": 2}, "xp": 160},
	"trophy_alpha": {"type": "trophy", "title": "Troféu da Matilha: Presa Alfa & Insígnia", "need": {"alpha_fang": 1, "goblin_badge": 1},
		"reward": {"gold": 120, "essence": 8}, "weapon_reward": {"guardian": "bone_cleaver", "arcanist": "crook_staff", "ranger": "thorn_bow", "druid": "fang_claws", "necromancer": "crook_staff"}, "xp": 140},
	"trophy_bruno": {"type": "trophy", "title": "Relíquia da Mina: O Martelo de Bruno", "need": {"miner_hammer": 1, "brute_totem": 1},
		"reward": {"gold": 180, "iron": 8, "crystal": 3}, "gear_reward": ["real_helm", "real_armor", "real_legs", "real_gloves", "real_boots"], "xp": 225},
	"trophy_waystone": {"type": "trophy", "title": "Segredo das Ruínas: Núcleo do Marco", "need": {"ancient_core": 1, "eyeball_lens": 1},
		"reward": {"gold": 200, "crystal": 5, "essence": 12}, "weapon_reward": {"guardian": "sun_blade", "arcanist": "ring_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "ring_staff"}, "xp": 245},
	"trophy_grimoire": {"type": "trophy", "title": "Arquivo Proibido: Grimório & Selo da Cripta", "need": {"cursed_grimoire": 1, "crypt_seal": 1},
		"reward": {"gold": 260, "crystal": 6, "soul_ember": 3}, "weapon_reward": {"guardian": "void_blade", "arcanist": "soul_staff", "ranger": "venom_bow", "druid": "frost_claws", "necromancer": "soul_staff"}, "xp": 310},
	"trophy_beacon": {"type": "trophy", "title": "Domínio das Fendas: Cristal de Invocação", "need": {"beacon_core": 1, "runic_geode": 1},
		"reward": {"gold": 320, "essence": 20, "crystal": 6}, "weapon_reward": {"guardian": "frost_blade", "arcanist": "horn_staff", "ranger": "amber_bow", "druid": "venom_claws", "necromancer": "horn_staff"}, "xp": 365},
	"clear_goblin_camp": {"type": "territory", "title": "Limpar o Acampamento Goblin", "territory": "goblin_camp",
		"reward": {"essence": 8}, "gear_reward": ["pelagem_armor", "pelagem_boots"], "xp": 105},
	"clear_goblin_warren": {"type": "territory", "title": "Expulsar os goblins do Covil", "territory": "goblin_warren",
		"reward": {"essence": 10, "iron": 3}, "gear_reward": ["pelagem_helm", "pelagem_legs", "pelagem_gloves"], "xp": 155},
	"clear_spider_nest": {"type": "territory", "title": "Queimar o Ninho das Aranhas", "territory": "spider_nest",
		"reward": {"essence": 12, "crystal": 2}, "weapon_reward": {"guardian": "venom_blade", "arcanist": "horn_staff", "ranger": "amber_bow", "druid": "venom_claws", "necromancer": "horn_staff"}, "xp": 180},
	"clear_bone_keep": {"type": "territory", "title": "Tomar o Forte das Ossadas", "territory": "bone_keep",
		"reward": {"essence": 20, "crystal": 5}, "gear_reward": ["carmesim_helm", "carmesim_armor", "carmesim_legs", "carmesim_gloves", "carmesim_boots"], "xp": 350},
}

## Capitão da vila: 0 = ainda não falou, 1 = missão de resgate aceita, 2 = entregue.
const CAPTAIN_REWARD := {"essence": 25, "crystal": 4, "iron": 8}
const CAPTAIN_GEAR := ["pelagem_helm", "pelagem_armor", "pelagem_legs", "pelagem_gloves", "pelagem_boots"]
const CAPTAIN_XP := 420

## Missões secundárias de NPCs encontrados nas rotas. O set "vigia" não
## aparece na forja: só pode ser obtido com a Batedora Sigrid.
const MOUNT_CONTACTS := {"snow_owl": "mount_flight", "snow_hunter": "mount_night", "harbor_nets": "mount_water"}
const SIDE_QUESTS := {
	"mount_flight": {
		"npc": SnowPeople.PEOPLE["snow_owl"]["name"], "region": "Terras Nevadas", "mount": "aeralon",
		"title": "Asas da aurora / Wings of dawn",
		"story": "Traga quatro asas de morcego para alimentar Aeralon. Ele levará você sobre os picos. / Bring four bat wings to feed Aeralon. It will carry you over the peaks.",
		"need": {"bat_wing": 4}, "reward": {}, "gear_reward": [], "xp": 150,
		"done_text": "Aeralon é seu! Fale com Iara no Porto da Foz. / Visit Iara at the harbor."
	},
	"mount_night": {
		"npc": SnowPeople.PEOPLE["snow_hunter"]["name"], "region": "Terras Nevadas", "mount": "umbralisk",
		"title": "Uivo sob as estrelas / Howl beneath the stars",
		"story": "Umbralisk conhece a trilha mesmo no escuro. Traga quatro porções de carne para ganhar sua confiança. / Umbralisk knows the trail even in darkness. Bring four portions of meat to earn its trust.",
		"need": {"meat": 4}, "reward": {}, "gear_reward": [], "xp": 150,
		"done_text": "Umbralisk é seu! Fale com Iara no Porto da Foz. / Visit Iara at the harbor."
	},
	"mount_water": {
		"npc": "Iara, pescadora / Iara, fisherwoman", "region": "Porto da Foz", "mount": "aquorim",
		"title": "Um mergulho com Aquorim / A dive with Aquorim",
		"story": "Aquorim nada junto às minhas redes. Traga três peixes crus e eu apresento vocês. / Aquorim swims beside my nets. Bring three raw fish and I will introduce you.",
		"need": {"raw_fish": 3}, "reward": {}, "gear_reward": [], "xp": 150,
		"done_text": "Aquorim é seu! Monte e entre na água. / Mount up and enter the water."
	},
	"snow_chief": {
		"npc": SnowPeople.PEOPLE["snow_chief"]["name"], "region": "Terras Nevadas",
		"title": "O último rugido / The last roar",
		"story": "O Dragão de Gelo nunca veio tão perto da vila. Parece inquieto, como cão que ouviu barulho no porão. Mas tenho crianças aqui. Derrube. / The Ice Dragon has never come this close to the village. It seems restless, like a dog that heard a noise in the cellar. But I have children here. Bring it down.", "advice": 19,
		"slay": "frost_dragon", "goal": "Derrote o Dragão de Gelo / Defeat the Ice Dragon",
		"reward": {"gold": 300, "essence": 5}, "gear_reward": [], "xp": 350,
		"done_text": "Esta noite as crianças dormem junto ao fogo outra vez. / Tonight the children can sleep by the fire again."
	},
	"snow_elder": {
		"npc": SnowPeople.PEOPLE["snow_elder"]["name"], "region": "Terras Nevadas",
		"title": "Luz presa no gelo / Light caught in ice",
		"story": "Traga três cristais. Quero ver a aurora através deles enquanto ainda é noite. / Bring three crystals. I want to watch the aurora through them before dawn.",
		"need": {"crystal":3},
		"reward": {"gold": 100, "essence": 5}, "gear_reward": [], "xp": 145,
		"done_text": "Olhe pelo menor. Até a neve parece verde! / Look through the smallest one. Even the snow looks green!"
	},
	"snow_seamstress": {
		"npc": SnowPeople.PEOPLE["snow_seamstress"]["name"], "region": "Terras Nevadas",
		"title": "Luvas para a vigia / Mittens for the watch",
		"story": "A sentinela voltou com os dedos roxos. Traga quatro peles para eu costurar luvas. / Our lookout came back with purple fingers. Bring four hides so I can sew mittens.",
		"need": {"hide":4},
		"reward": {"gold": 100, "essence": 5}, "gear_reward": [], "xp": 145,
		"done_text": "Deixei o polegar largo para ela segurar a lança. / I left the thumb wide so she can grip her spear."
	},
	"snow_walrus": {
		"npc": SnowPeople.PEOPLE["snow_walrus"]["name"], "region": "Terras Nevadas",
		"title": "Remo partido / Broken paddle",
		"story": "Meu caiaque ficou na margem. Traga duas tábuas para eu talhar um remo. / My kayak is stranded on the bank. Bring two planks so I can carve a paddle.",
		"need": {"plank":2},
		"reward": {"gold": 100, "essence": 5}, "gear_reward": [], "xp": 145,
		"done_text": "Ouviu a água bater na pá? Que saudade desse som. / Hear the water slap the blade? I missed that sound."
	},
	"snow_hunter": {
		"npc": SnowPeople.PEOPLE["snow_hunter"]["name"], "region": "Terras Nevadas",
		"title": "Pegadas perto do varal / Tracks by the drying rack",
		"story": "Um tigre dente de sabre anda farejando nossa carne seca e uma pegada estranha: bota fina, salto alto. Ninguém aqui usa isso. Derrube a fera antes que ela ache o dono. / A sabertooth caught the scent of our dried meat. Follow its tracks and bring it down.",
		"slay": "frost_sabertooth", "goal": "Derrote um tigre dente de sabre / Defeat a sabertooth tiger",
		"reward": {"gold": 100, "essence": 5}, "gear_reward": [], "xp": 145,
		"done_text": "Posso voltar a pendurar a caça. / I can hang the game out again."
	},
	"snow_fisher": {
		"npc": SnowPeople.PEOPLE["snow_fisher"]["name"], "region": "Terras Nevadas",
		"title": "Linha sob o gelo / A line beneath the ice",
		"story": "O peixe levou a linha inteira. Com seis fibras faço outra antes que o buraco congele. / The fish took my whole line. Bring six fiber so I can braid another before the hole freezes.",
		"need": {"fiber":6},
		"reward": {"gold": 100, "essence": 5}, "gear_reward": [], "xp": 145,
		"done_text": "Segure a ponta enquanto eu dou o nó. / Hold the end while I tie the knot."
	},
	"snow_owl": {
		"npc": SnowPeople.PEOPLE["snow_owl"]["name"], "region": "Terras Nevadas",
		"title": "A neve que anda / Walking snow",
		"story": "Vi um monte de neve subir contra o vento. Derrube o elemental antes que alcance a trilha. / I saw a mound of snow moving into the wind. Stop the elemental before it reaches the trail.",
		"slay": "frost_elemental", "goal": "Derrote um elemental de gelo / Defeat a frost elemental",
		"reward": {"gold": 100, "essence": 5}, "gear_reward": [], "xp": 145,
		"done_text": "Lá de cima já consigo ver a trilha inteira. / From my perch I can see the whole trail again."
	},
	"snow_yeti": {
		"npc": SnowPeople.PEOPLE["snow_yeti"]["name"], "region": "Terras Nevadas",
		"title": "Caldo de Moko / Moko’s broth",
		"story": "Moko prometeu caldo aos viajantes. Faltam três carnes e dois cogumelos. / Moko promised the travellers broth. The pot still needs three meat and two mushrooms.",
		"need": {"meat":3,"mushroom":2},
		"reward": {"gold": 100, "essence": 5}, "gear_reward": [], "xp": 145,
		"done_text": "Moko guardou a maior tigela para você. / Moko saved the biggest bowl for you."
	},
	# A última missão da região: só o Rei Aldemar entrega, a partir de "level". "slay" = chefe a derrotar;
	# quem já o venceu antes de falar com o rei pode entregar na hora.
	"king_dragon": {
		"npc": "Rei Aldemar / King Aldemar", "title": "O Dragão da Baixada / The Lowlands Dragon", "region": "Baixada do Sul",
		"level": 10, "slay": "red_dragon", "goal": "Derrote o Dragão Vermelho no covil da Baixada do Sul / Defeat the Red Dragon in its South Lowlands lair",
		"story": "O Dragão Vermelho está dormindo em cima do MEU tesouro. Quero deixar isso registrado. Minha guarda mal segura as muralhas, e o fogo dele mantém selada a Passagem Gélida, ao norte. Você é a única pessoa neste salão que pode vencê-lo. Vá à Baixada do Sul, derrube o dragão e volte para me contar. / The Red Dragon is sleeping on top of MY treasure. Let the record show it. My guard can barely hold the walls, and its fire keeps the Frost Pass sealed in the north. You are the only one in this hall who can beat it. Go to the South Lowlands, bring the dragon down and return to tell me.",
		"reward": {"gold": 350, "essence": 15, "crystal": 5}, "gear_reward": [], "xp": 250,
		"done_text": "O reino inteiro dorme melhor hoje. Eu também, embora eu nunca tenha tido medo. O caminho do norte é seu. / The whole realm sleeps better tonight. So do I, not that I was ever afraid. The northern road is yours."
	},
	"axle": {
		"npc": "Bruno, o Ferreiro / Bruno the Smith", "title": "O eixo partido / The broken axle",
		"story": "Lia improvisou um eixo para a carroça. Curta couro na bancada com 2 peles e entregue a Bruno 1 couro e 2 tábuas para reforçar as correias. / Lia patched the axle. Tan leather from 2 hides and bring Bruno 1 leather and 2 planks.",
		"need": {"leather": 1, "plank": 2}, "reward": {"gold": 75, "essence": 4}, "gear_reward": [], "xp": 100,
		"done_text": "Bruno confiará a você a próxima escolta. / Bruno trusts you with the next escort."
	},
	"stripes": {
		"npc": "Bruno, o Ferreiro / Bruno the Smith", "title": "Listras na estrada / Stripes on the road",
		"story": "Com o eixo pronto, a caravana volta ao sul. Abata um tigre nas matas ao sul do Pomar ou na Baixada e avise Bruno. / The caravan heads south again. Hunt a tiger south of the Orchard or in the Lowlands and report to Bruno.",
		"search_target": "tiger", "reward": {"gold": 125, "essence": 8}, "gear_reward": [], "xp": 180,
		"done_text": "As carroças voltaram. A guilda reconhece sua escolta. / The wagons are back. The guild honors your escort."
	},
	"echo": {
		"npc": "Mestre Aldren / Master Aldren", "title": "O correio dos mortos / Dead letters",
		"story": "Uma carta do mensageiro desaparecido cita o livro de vigílias no santuário ao norte da clareira, a leste do rio. / A missing courier's letter mentions the vigil book at the shrine north of the clearing, east of the river.",
		"search_target": "cache", "reward": {"gold": 185, "essence": 12}, "gear_reward": [], "xp": 230,
		"done_text": "Aldren quebrou o selo. O mensageiro atravessou a Fenda para salvar a caravana. / Aldren broke the seal. The courier crossed the Rift to save the caravan."
	},
	"watch_supplies": {
		"npc": "Intendente Rovan / Quartermaster Rovan", "title": "Abastecer a Vigia / Supply the Watch",
		"story": "Rovan: precisamos de 2 fardos roubados dos acampamentos goblin e 3 presas de goblin, prova de que a estrada está limpa. Entregue aqui no posto para recompor nossas reservas. / Rovan: recover 2 stolen supplies from goblin camps and 3 goblin fangs, proof that the road is clear. Deliver them to this post to replenish our reserves.",
		"need": {"stolen_supplies": 2, "goblin_fang": 3},
		"reward": {"gold": 120, "essence": 6}, "gear_reward": [], "xp": 155,
		"done_text": "Rovan: reservas abastecidas! A Vigia continua de pé graças a vocês. / Rovan: supplies restored! You kept the Watch standing."
	},
	"caravan_goods": {
		"npc": "Lia, intendente / Lia, quartermaster", "title": "Carga perdida / Lost cargo",
		"story": "Lia: a carroça quebrou a sudoeste da lagoa. Procure os fardos junto da roda caída e traga a carga para nossa barraca no Pomar. / Lia: the cart broke southwest of the pond. Search beside the fallen wheel and return the cargo to our Orchard camp.",
		"search_target": "broken_cart", "reward": {"gold": 90, "essence": 4}, "gear_reward": [], "xp": 125,
		"found_text": "Carga recuperada! Volte à Lia na barraca do Pomar. / Cargo recovered! Return to Lia at the Orchard camp.",
		"done_text": "Lia: a caravana pode seguir viagem. Obrigada! / Lia: the caravan can travel again. Thank you!"
	},
	"harbor_pier": {
		"npc": "Caio, mestre do porto / Caio, harbor master", "title": "O píer que range / The creaking pier",
		"story": "As estacas do píer estão podres e o navio grande não pode embarcar a carga. Traga 2 tábuas e 3 ferros que eu mesmo prego tudo. / The pier is rotting and the big ship cannot load. Bring 2 planks and 3 iron and I will nail it all myself.",
		"need": {"plank": 2, "iron": 3}, "reward": {"gold": 140, "essence": 6}, "gear_reward": [], "xp": 170,
		"done_text": "Agora aguenta até tempestade! O porto deve uma a vocês. / It will hold through any storm! The harbor owes you one."
	},
	"harbor_nets": {
		"npc": "Iara, pescadora / Iara, fisherwoman", "title": "Redes rasgadas / Torn nets",
		"story": "Alguma coisa grande rasgou minhas redes esta noite. Com 6 fibras de junco e 2 sedas de aranha eu remendo tudo e volto para o mar. / Something big tore my nets last night. With 6 reed fiber and 2 spider silk I can mend them and sail again.",
		"need": {"fiber": 6, "spider_silk": 2}, "reward": {"gold": 95, "essence": 4}, "gear_reward": ["fishing_rod"], "xp": 125,
		"done_text": "Ficaram melhores que antes! Hoje tem peixe na brasa para todo mundo. / Better than before! Grilled fish for everyone tonight."
	},
	"ridge_scout": {
		"npc": "Batedora Sigrid",
		"title": "A Chave da Barraca Esquecida / The Forgotten Tent Key",
		"story": "Sigrid: perdi a chave do meu depósito numa barraca abandonada ao norte da ponte, no lado oeste do rio. Procure a barraca caída e traga a chave de volta; sem ela, não consigo terminar seu equipamento de batedor.",
		"search_target": "abandoned_camp_west",
		"reward": {"gold": 180, "essence": 8},
		"gear_reward": ["vigia_helm", "vigia_armor", "vigia_legs", "vigia_gloves", "vigia_boots"],
		"xp": 250,
		"done_text": "Sigrid: agora você enxerga a estrada como uma batedora. O Set da Vigia é seu — e ninguém entrega esse conjunto além de mim."
	},
	# Lugares novos: missões de achar coisas ("finds").
	# Pegadas, isca e a Lumira do bosque: pets.gd.
	"first_mount": {
		"npc": "Tico, o Mascate / Tico the Peddler", "title": "Pegadas douradas / Golden tracks",
		"story": "Toda noite alguma coisa come as frutas da minha barraca e deixa pegada que brilha. Não quero briga, quero um freguês! As pegadas começam a sudoeste do Pomar: siga o rumo delas, leve 3 frutas e chegue devagar. Se ela gostar de você, vai junto. / Every night something eats the fruit off my stall and leaves glowing tracks. I want a customer, not a fight! The tracks start southwest of the Orchard: follow where they lead, bring 3 fruit and go slowly. If she likes you, she will come along.",
		"search_target": "pet", "reward": {"gold": 60, "raw_fish": 3}, "gear_reward": [], "xp": 140,
		"done_text": "Tico: então era ela! Aperte G para montar. Há outros sete por aí, cada um com sua hora e sua comida: pergunte por rumores. / Tico: so it was her! Press G to ride. Seven more are out there, each with its own hour and food: ask around for rumors."
	},
	"mist_candles": FarQuests.MIST_CANDLES,
	"tower_diary": FarQuests.TOWER_DIARY,
	"abbey_name": FarQuests.ABBEY_NAME,
	"mill_grain": FarQuests.MILL_GRAIN,
	"mill_ribbon": FarQuests.MILL_RIBBON,
	"mill_bottle": FarQuests.MILL_BOTTLE,
	"hills_parts": FarQuests.HILLS_PARTS,
	"island_signal": FarQuests.ISLAND_SIGNAL,
	"snow_fire": SnowStory.QUESTS["snow_fire"],
	"snow_patrol": SnowStory.QUESTS["snow_patrol"],
	"snow_wall": SnowStory.QUESTS["snow_wall"],
	"snow_red": SnowStory.QUESTS["snow_red"],
	"snow_crown": SnowStory.QUESTS["snow_crown"],
	"snow_king": SnowStory.QUESTS["snow_king"],
	"snow_boat": SnowStory.QUESTS["snow_boat"],
	"relic_grove": SnowStory.QUESTS["relic_grove"],
	"relic_grove_heart": SnowStory.QUESTS["relic_grove_heart"],
	"relic_tide": SnowStory.QUESTS["relic_tide"],
	"relic_tide_heart": SnowStory.QUESTS["relic_tide_heart"],
	"relic_sun": SnowStory.QUESTS["relic_sun"],
	"relic_sun_heart": SnowStory.QUESTS["relic_sun_heart"],
	"mask_doctor": MaskQuests.QUESTS["mask_doctor"],
	"mask_doctor_coat": MaskQuests.QUESTS["mask_doctor_coat"],
	"mask_wolf": MaskQuests.QUESTS["mask_wolf"],
	"mask_wolf_mane": MaskQuests.QUESTS["mask_wolf_mane"],
	"mask_oracle": MaskQuests.QUESTS["mask_oracle"],
	"mask_oracle_robe": MaskQuests.QUESTS["mask_oracle_robe"],
	"mask_oni": MaskQuests.QUESTS["mask_oni"],
	"mask_oni_plates": MaskQuests.QUESTS["mask_oni_plates"],
	"mask_colossus": MaskQuests.QUESTS["mask_colossus"],
	"mask_colossus_heart": MaskQuests.QUESTS["mask_colossus_heart"],
	"desert_wagon": DesertStory.QUESTS["desert_wagon"],
	"desert_vultures": DesertStory.QUESTS["desert_vultures"],
	"desert_well": DesertStory.QUESTS["desert_well"],
	"desert_hood": DesertStory.QUESTS["desert_hood"],
	"desert_face": DesertStory.QUESTS["desert_face"],
	"desert_court": DesertStory.QUESTS["desert_court"],
	"desert_glass": DesertStory.QUESTS["desert_glass"],
	"desert_worm": DesertStory.QUESTS["desert_worm"],
	"desert_mirror": DesertStory.QUESTS["desert_mirror"],
}

## Mestre Aldren, o Mago (trama "O Selo das Fendas"): 4 atos com itens fáceis de
## coletar e ligados à história. mage_stage par = pronto para aceitar o ato (0,2,4,6),
## ímpar = ato ativo (1,3,5,7), 8 = trama concluída.
const MAGE_QUESTS := [
	{
		"title": "Sinais no Pomar / Signs in the Orchard",
		"story": "Mestre Aldren: as Fendas estão vazando energia pela clareira. Traga 3 geleias de gosma e 2 orelhas de goblin para eu calibrar meu astrolábio.",
		"need": {"slime_gel": 3, "goblin_ear": 2},
		"reward": {"gold": 60, "essence": 5},
		"gear_reward": ["andarilho_helm", "andarilho_armor", "andarilho_legs", "andarilho_gloves", "andarilho_boots"],
		"xp": 85,
		"done_text": "Mestre Aldren: o astrolábio reagiu! Leve o Set do Andarilho na mochila (I) e fale comigo quando estiver pronto.",
	},
	{
		"title": "Os Olhos da Escuridão / Eyes in the Dark",
		"story": "Mestre Aldren: algo vigia a vila! Traga 2 membranas de asa (Olhos Alados) e 3 sedas de aranha para eu tecer uma lente de rastreio.",
		"need": {"bat_wing": 2, "spider_silk": 3},
		"reward": {"gold": 100, "essence": 8, "crystal": 2},
		"gear_reward": ["sombrio_helm", "sombrio_armor", "sombrio_legs", "sombrio_gloves", "sombrio_boots"],
		"xp": 140,
		"done_text": "Mestre Aldren: rastreei a fonte nas Ruínas ao sul! Leve o Set Sombrio para se proteger na próxima etapa.",
	},
	{
		"title": "Ecos das Ruínas / Echoes of the Ruins",
		"story": "Mestre Aldren: os Magos Esqueleto nas Ruínas alimentam o rasgo. Traga 4 pós de osso e 1 brasa de alma para eu inverter o feitiço deles.",
		"need": {"bone_dust": 4, "soul_ember": 1},
		"reward": {"gold": 160, "essence": 12, "crystal": 4},
		"gear_reward": ["safira_helm", "safira_armor", "safira_legs", "safira_gloves", "safira_boots"],
		"xp": 225,
		"done_text": "Mestre Aldren: o contra-feitiço está pronto! Você ganhou o Set de Safira — só falta a âncora mágica final.",
	},
	{
		"title": "A Âncora Arcana / The Arcane Anchor",
		"story": "Mestre Aldren: ato final! Traga 3 cristais e 2 engrenagens de latão (Lobos Mecânicos) para erguermos o Selo Arcano da Vila do Ermo.",
		"need": {"crystal": 3, "brass_gear": 2},
		"reward": {"gold": 300, "essence": 25, "crystal": 6},
		"gear_reward": ["noturno_helm", "noturno_armor", "noturno_legs", "noturno_gloves", "noturno_boots"],
		"xp": 385,
		"done_text": "Mestre Aldren: o Selo Arcano brilha sobre a praça! O Set Noturno é seu — a Vila do Ermo está salva!",
	},
]

## No mundo online cada personagem tem o seu (GameDirector.own); em sala comum é um só, do grupo.
const BLANK := {"discovered": {}, "mystery": 0, "tanned": false, "captain": 0, "mage_stage": 0, "side_quest_stage": {},
	"kills": {}, "done_day": {}, "done_once": {}, "far_found": {}, "accepted": {}}
var _solo := BLANK.duplicate(true)
var discovered: Dictionary:
	get: return _me()["discovered"]
	set(value): _me()["discovered"] = value
var mystery: int:
	get: return _me()["mystery"]
	set(value): _me()["mystery"] = value
var tanned: bool:
	get: return _me()["tanned"]
	set(value): _me()["tanned"] = value
var captain: int:
	get: return _me()["captain"]
	set(value): _me()["captain"] = value
var mage_stage: int:
	get: return _me()["mage_stage"]
	set(value): _me()["mage_stage"] = value
var side_quest_stage: Dictionary:
	get: return _me()["side_quest_stage"]
	set(value): _me()["side_quest_stage"] = value
var kills: Dictionary:       # espécie -> abates desde a última entrega daquele contrato
	get: return _me()["kills"]
	set(value): _me()["kills"] = value
var done_day: Dictionary:    # contrato diário -> dia em que foi entregue
	get: return _me()["done_day"]
	set(value): _me()["done_day"] = value
var done_once: Dictionary:   # contrato de território -> true
	get: return _me()["done_once"]
	set(value): _me()["done_once"] = value
var far_found: Dictionary:   # "missão:passo" ou "lore:id" dos lugares novos -> true
	get: return _me()["far_found"]
	set(value): _me()["far_found"] = value
var accepted: Dictionary:    # contrato aceito no mural -> abates da espécie naquele momento
	get: return _me()["accepted"]
	set(value): _me()["accepted"] = value


func _me() -> Dictionary:
	var director := get_parent()
	return director.call("own", "quests", _solo, BLANK) if director != null and director.has_method("own") else _solo


## Fichas que seguem missões junto com o personagem do momento (o grupo todo, em sala comum).
func _followers(director: Node) -> Array:
	var all: Dictionary = director.get("progress")
	if Online.serving:
		var who := int(director.call("actor"))
		return [all[who]] if all.has(who) else []
	return all.values()


var _visit_clock := 0.0


func _process(delta: float) -> void:
	_visit_clock -= delta
	if _visit_clock > 0.0:
		return
	_visit_clock = 0.5
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and get_parent().call("is_running"):
		Masteries.check_visits(get_parent())
		_king_summons(get_parent())


const SUMMONS_WAIT := 6000    # ms depois de subir de nível: deixa o aviso do nível ser lido
var _summons_at := {}


## O rei manda chamar cada personagem que alcança o nível da missão dele (uma vez só).
func _king_summons(director: Node) -> void:
	for peer: int in (director.get("progress") as Dictionary).keys():
		if Online.serving:
			director.set("_actor", peer)
		if discovered.has("king_summons") or int(side_quest_stage.get("king_dragon", 0)) != 0 \
				or not level_problem("king_dragon", director, peer).is_empty() or director.call("player_for_peer", peer) == null:
			_summons_at.erase(peer)
			continue
		if not _summons_at.has(peer):
			_summons_at[peer] = Time.get_ticks_msec() + SUMMONS_WAIT
		elif Time.get_ticks_msec() >= int(_summons_at[peer]):
			_summons_at.erase(peer)
			discovered["king_summons"] = true
			discovered["king_dragon"] = true
			director.call("tell", "campaign", "O Rei Aldemar mandou chamar você / Ele espera no castelo, ao norte da vila, com a última missão desta região.")
			director.set("_dirty", true)
			_push()
	if Online.serving:
		director.set("_actor", 0)


## Por que esta pessoa ainda não pode aceitar; "" quando pode.
func level_problem(id: String, director: Node, peer := 0) -> String:
	var need := int(SIDE_QUESTS.get(id, {}).get("level", 0))
	var who := peer if peer > 0 else multiplayer.get_unique_id()
	return "" if need <= 0 or int(director.call("level_of", who)) >= need else "Volte no nível %d / Return at level %d" % [need, need]


func on_kill(kind: String, at := Vector3.INF) -> void:
	if not multiplayer.is_server():
		return
	if not Online.serving:   # no mundo online o diretor conta os mestres uma vez só
		Masteries.on_kill(get_parent(), kind, at)
	if kind == "tiger" and int(side_quest_stage.get("stripes", 0)) == 1:
		side_quest_stage["stripes"] = 2
		get_parent().set("_dirty", true)
		get_parent().call("tell", "victory", "Estrada livre. Volte a Bruno. / Road clear. Return to Bruno.")
	kills[kind] = int(kills.get(kind, 0)) + 1
	if kind == "goblin_dark":
		kills["goblin"] = int(kills.get("goblin", 0)) + 1
	_push()


## [feito, preciso] para mostrar no mural.
func progress(id: String, director: Node) -> Array:
	var c: Dictionary = CONTRACTS[id]
	match c["type"]:
		"deliver", "trophy":
			var stash: Dictionary = director.get("stash")
			var have := 0
			var need := 0
			for res: String in c["need"]:
				have += mini(int(stash.get(res, 0)), int(c["need"][res]))
				need += int(c["need"][res])
			return [have, need]
		"hunt":
			# Só contam os abates feitos depois de aceitar.
			var since := int(kills.get(c["kind"], 0)) - int(accepted.get(id, kills.get(c["kind"], 0)))
			return [clampi(since, 0, int(c["count"])), int(c["count"])]
		"territory":
			var terr: Node = director.get("territories")
			return [1 if terr != null and str(terr.call("status", c["territory"])) != "held" else 0, 1]
	return [0, 1]


## Por que não dá para entregar agora; "" quando dá.
func problem(id: String, director: Node) -> String:
	if not CONTRACTS.has(id):
		return "?"
	var c: Dictionary = CONTRACTS[id]
	if c["type"] in ["territory", "trophy"]:
		if done_once.has(id):
			return "Concluído"
	elif int(done_day.get(id, -1)) == int(director.get("day")):
		return "Volte amanhã"
	if not accepted.has(id):
		return "Aceite primeiro"
	var p := progress(id, director)
	if int(p[0]) < int(p[1]) and c["type"] == "territory":
		return "Conquiste"
	if int(p[0]) < int(p[1]):
		return "Falta %d" % (int(p[1]) - int(p[0]))
	return ""


## XP que o contrato paga agora: os diários só valem inteiros na primeira vez; depois, os materiais continuam iguais.
const REPEAT_XP := 0.25
func contract_xp(id: String) -> int:
	var full := int(CONTRACTS[id]["xp"])
	return roundi(full * REPEAT_XP) if done_day.has(id) else full


func claim(id: String, director: Node, at: Vector3) -> void:
	if not multiplayer.is_server() or not problem(id, director).is_empty():
		return
	var c: Dictionary = CONTRACTS[id]
	var earned := contract_xp(id)      # antes de marcar a entrega de hoje
	match c["type"]:
		"deliver":
			director.call("_pay", c["need"])
			done_day[id] = int(director.get("day"))
		"trophy":
			director.call("_pay", c["need"])
			done_once[id] = true
		"hunt":
			done_day[id] = int(director.get("day"))
		"territory":
			done_once[id] = true
	accepted.erase(id)
	_unfollow(id, director)
	pay_reward(c["reward"], director, at, 1.6)
	if c.has("gear_reward"):
		director.call("grant_gear_all", c["gear_reward"])
	if c.has("weapon_reward"):
		director.call("grant_class_weapon", c["weapon_reward"])
	director.call("grant_xp", earned)
	director.call("tell", "victory", "Contrato cumprido: %s" % c["title"])
	director.set("_dirty", true)
	_push()


## Anfitrião: o grupo pega um contrato no mural.
func accept_contract(id: String, director: Node) -> void:
	if not multiplayer.is_server() or not CONTRACTS.has(id) or stage_of(id, director) != 0:
		return
	accepted[id] = int(kills.get(CONTRACTS[id].get("kind", ""), 0))
	discovered[id] = true
	director.set("_dirty", true)
	_push()


## Missão encerrada: quem a seguia volta para a campanha.
func _unfollow(id: String, director: Node) -> void:
	for member: Dictionary in _followers(director):
		if member.get("tracked_quest", "") == id:
			member.erase("tracked_quest")


## Paga a recompensa sem perder nada: o que não couber na mochila fica numa sacolinha no lugar.
func pay_reward(reward: Dictionary, director: Node, at: Vector3, lift := 1.6) -> void:
	var spill := {}
	var i := 0
	for res: String in reward:
		var amount := int(reward[res])
		var fits: int = mini(amount, director.call("room_for", res))
		if fits > 0:
			director.call("add_resource", res, fits, at + Vector3(0, lift + 0.45 * i, 0))
			i += 1
		if fits < amount:
			spill[res] = amount - fits
	if spill.is_empty():
		return
	var loot: Node = director.get("loot")
	loot.call("begin")
	for res: String in spill:
		loot.call("add", res, spill[res])
	loot.call("end", at, true)
	director.call("float_text", at + Vector3(0, lift + 0.45 * i, 0), "Mochila cheia: o resto ficou na sacolinha", "hurt")


## Gente com quem o grupo já conversou (objetivo "met" da campanha).
func people_met() -> int:
	var count := 0
	for id: String in ["captain", "axle", "mage0", "watch_supplies", "caravan_goods", "ridge_scout", "harbor_pier", "harbor_nets"] + SnowPeople.PEOPLE.keys() + FarQuests.QUESTS.keys() + Masteries.MASTERS.keys():
		count += int(discovered.has(id))
	return count


func total_kills() -> int:
	var total := 0
	for kind: String in kills:
		total += int(kills[kind])
	return total


## Texto e se dá para usar, para o aviso de interação do capitão (roda em todos).
func captain_prompt(director: Node) -> Array:
	var terr: Node = director.get("territories")
	var done: int = terr.call("rescued_count")
	var total: int = terr.call("rescue_total")
	match captain:
		0:
			return ["Falar com o Capitão Tarlon: aceitar missão", true]
		1:
			if done >= total:
				return ["Capitão Tarlon: entregar o resgate (%d/%d)" % [done, total], true]
			return ["Capitão Tarlon: resgate %d/%d" % [done, total], true]
	return ["Capitão Tarlon: a vila lhe deve muito", false]


## Anfitrião: o jogador falou com o capitão.
func captain_talk(director: Node, at: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var terr: Node = director.get("territories")
	var done: int = terr.call("rescued_count")
	var total: int = terr.call("rescue_total")
	match captain:
		0:
			captain = 1
			director.call("tell", "warning", "Capitão Tarlon: goblins levaram %d aldeões para as jaulas do Acampamento e do Covil. Limpe os acampamentos e liberte todos." % total)
		1:
			if done < total:
				director.call("tell", "warning", "Capitão Tarlon: ainda faltam %d aldeões nas jaulas." % (total - done))
				return
			captain = 2
			pay_reward(CAPTAIN_REWARD, director, at, 2.0)
			director.call("grant_gear_all", CAPTAIN_GEAR)
			director.call("grant_xp", CAPTAIN_XP)
			director.call("tell", "victory", "Resgate concluído! O Capitão Tarlon agradece: a vila está em dívida com você.")
			director.set("_dirty", true)
		_:
			director.call("tell", "victory", "Capitão Tarlon: a vila não esquece o que você fez.")
			return
	_push()


func mage_progress(director: Node) -> Array:
	var idx := mage_stage / 2
	if idx >= MAGE_QUESTS.size():
		return [1, 1]
	var stash: Dictionary = director.get("stash")
	var need_map: Dictionary = MAGE_QUESTS[idx]["need"]
	var have := 0
	var total := 0
	for res: String in need_map:
		have += mini(int(stash.get(res, 0)), int(need_map[res]))
		total += int(need_map[res])
	return [have, total]


func mage_marker_state(director: Node) -> String:
	if mage_stage >= MAGE_QUESTS.size() * 2:
		return "done"
	if mage_stage % 2 == 0:
		return "new"
	var p := mage_progress(director)
	return "ready" if int(p[0]) >= int(p[1]) else "active"


func mage_prompt(director: Node) -> Array:
	var idx := mage_stage / 2
	if idx >= MAGE_QUESTS.size():
		return ["Mestre Aldren: o Selo Arcano protege a vila", false]
	var q: Dictionary = MAGE_QUESTS[idx]
	if mage_stage % 2 == 0:
		return ["Mestre Aldren: aceitar '%s' (%d/%d)" % [str(q["title"]).get_slice(" / ", 0), idx + 1, MAGE_QUESTS.size()], true]
	var p := mage_progress(director)
	if int(p[0]) >= int(p[1]):
		return ["Mestre Aldren: entregar '%s' (%d/%d)" % [str(q["title"]).get_slice(" / ", 0), int(p[0]), int(p[1])], true]
	return ["Mestre Aldren: '%s' (%d/%d)" % [str(q["title"]).get_slice(" / ", 0), int(p[0]), int(p[1])], true]


func mage_talk(director: Node, at: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var idx := mage_stage / 2
	if idx >= MAGE_QUESTS.size():
		director.call("tell", "victory", "Mestre Aldren: o Selo Arcano está firme. A vila agradece, viajante.")
		return
	var q: Dictionary = MAGE_QUESTS[idx]
	if mage_stage % 2 == 0:
		mage_stage += 1
		director.call("tell", "warning", "Nova missão: %s / New quest: %s" % [str(q["title"]).get_slice(" / ", 0), str(q["title"]).get_slice(" / ", 1)])
		director.set("_dirty", true)
		_push()
		return
	var stash: Dictionary = director.get("stash")
	var missing: Array[String] = []
	for res: String in q["need"]:
		var need := int(q["need"][res])
		var have := int(stash.get(res, 0))
		if have < need:
			var label := str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0)
			missing.append("%s %d/%d" % [label, have, need])
	if not missing.is_empty():
		director.call("tell", "warning", "Mestre Aldren (%s): faltam %s." % [str(q["title"]).get_slice(" / ", 0), ", ".join(missing)])
		return
	director.call("_pay", q["need"])
	mage_stage += 1
	pay_reward(q["reward"], director, at, 2.0)
	if q.has("gear_reward"):
		director.call("grant_gear_all", q["gear_reward"])
	director.call("grant_xp", int(q["xp"]))
	director.call("tell", "victory", "Missão concluída: %s / Quest complete: %s" % [str(q["title"]).get_slice(" / ", 0), str(q["title"]).get_slice(" / ", 1)])
	director.set("_dirty", true)
	_push()


func side_quest_progress(id: String, director: Node) -> Array:
	var q: Dictionary = SIDE_QUESTS.get(id, {})
	if q.is_empty():
		return [0, 1]
	if q.has("finds"):
		return [far_count(id), (q["finds"] as Array).size()]
	if q.has("slay"):
		var count := int(q.get("count", 1))
		var beaten := mini(int(kills.get(q["slay"], 0)), count)
		return [beaten + int(far_found.has("lore:" + str(q["reads"]))), count + 1] if q.has("reads") else [beaten, count]
	if q.has("search_target"):
		return [1 if int(side_quest_stage.get(id, 0)) >= 2 else 0, 1]
	var stash: Dictionary = director.get("stash")
	var have := 0
	var total := 0
	for resource: String in q["need"]:
		have += mini(int(stash.get(resource, 0)), int(q["need"][resource]))
		total += int(q["need"][resource])
	if id == "axle":
		total += 1
		have += int(tanned)
	return [have, total]


func side_quest_marker_state(id: String, director: Node) -> String:
	var stage := int(side_quest_stage.get(id, 0))
	if stage >= 3:
		return "done"
	if stage == 0:
		return "new"
	if stage == 2:
		return "ready"
	if SIDE_QUESTS.get(id, {}).has("search_target"):
		return "active"
	var p := side_quest_progress(id, director)
	return "ready" if int(p[0]) >= int(p[1]) else "active"


func side_quest_prompt(id: String, director: Node) -> Array:
	var q: Dictionary = SIDE_QUESTS.get(id, {})
	if q.is_empty():
		return ["", false]
	var stage := int(side_quest_stage.get(id, 0))
	if stage == 0:
		return ["%s: aceitar '%s'" % [q["npc"], q["title"]], true]
	if stage >= 3:
		return ["%s: missão concluída" % q["npc"], false]
	if q.has("search_target"):
		if stage == 1:
			return ["%s: repetir pista / Repeat clue" % q["npc"], true]
		return ["%s: entregar missão / Turn in quest" % q["npc"], true]
	if q.has("taker"):
		return ["%s: '%s'" % [q["taker_name"], q["title"]], true]
	var p := side_quest_progress(id, director)
	if int(p[0]) >= int(p[1]):
		return ["%s: entregar '%s' (%d/%d)" % [q["npc"], q["title"], p[0], p[1]], true]
	return ["%s: '%s' (%d/%d)" % [q["npc"], q["title"], p[0], p[1]], true]


func side_quest_talk(id: String, director: Node, at: Vector3) -> void:
	if not multiplayer.is_server() or not SIDE_QUESTS.has(id) or not mount_available(id):
		return
	var q: Dictionary = SIDE_QUESTS[id]
	var stage := int(side_quest_stage.get(id, 0))
	if id == "stripes" and reputation() < 1 or id == "echo" and mystery == 0:
		return
	if id == "axle" and stage == 1 and not tanned:
		return
	if stage == 0:
		side_quest_stage[id] = 1
		director.call("tell", "warning", "Nova missão: %s / New quest: %s" % [str(q["title"]).get_slice(" / ", 0), str(q["title"]).get_slice(" / ", 1)])
		director.set("_dirty", true)
		_push()
		return
	if stage >= 3:
		director.call("tell", "victory", str(q["done_text"]))
		return
	if q.has("search_target") or q.has("slay"):
		if side_quest_marker_state(id, director) != "ready":
			director.call("tell", "warning", str(q["story"]))
			return
		side_quest_stage[id] = 3
		pay_reward(q["reward"], director, at, 2.0)
		director.call("grant_gear_all", q["gear_reward"])
		director.call("grant_xp", int(q["xp"]))
		director.call("tell", "victory", "Missão concluída: %s / Quest complete: %s" % [str(q["title"]).get_slice(" / ", 0), str(q["title"]).get_slice(" / ", 1)])
		director.set("_dirty", true)
		_push()
		return
	var stash: Dictionary = director.get("stash")
	var missing: Array[String] = []
	for resource: String in q["need"]:
		var need := int(q["need"][resource])
		var have := int(stash.get(resource, 0))
		if have < need:
			var label := str(GameData.RESOURCES[resource]["name"]).get_slice(" / ", 0)
			missing.append("%s %d/%d" % [label, have, need])
	if not missing.is_empty():
		director.call("tell", "warning", "%s (%s): faltam %s." % [q["npc"], q["title"], ", ".join(missing)])
		return
	director.call("_pay", q["need"])
	side_quest_stage[id] = 3
	if q.has("mount"):
		for peer: int in director.call("_reward_peers"):
			director.get("pets").call("grant", peer, q["mount"])
		if id != "mount_water":
			discovered["mount_water"] = true
	pay_reward(q["reward"], director, at, 2.0)
	director.call("grant_gear_all", q["gear_reward"])
	director.call("grant_xp", int(q["xp"]))
	if q.has("mount"):
		director.call("tell", "victory", q["done_text"])
	else:
		director.call("tell", "victory", "Missão concluída: %s / Quest complete: %s" % [str(q["title"]).get_slice(" / ", 0), str(q["title"]).get_slice(" / ", 1)])
	director.set("_dirty", true)
	_push()


func side_quest_search_prompt(id: String, director: Node) -> Array:
	var q: Dictionary = SIDE_QUESTS.get(id, {})
	if id not in ["ridge_scout", "caravan_goods"] or int(side_quest_stage.get(id, 0)) >= 2:
		return ["", false]
	if int(side_quest_stage.get(id, 0)) == 0:
		return ["Examinar vestígios / Inspect traces", true]
	return ["Investigar: %s / Investigate" % q["title"], true]


func side_quest_search(id: String, director: Node, at: Vector3) -> void:
	if not multiplayer.is_server() or not SIDE_QUESTS.has(id) or not mount_available(id):
		return
	var q: Dictionary = SIDE_QUESTS[id]
	if not side_quest_search_prompt(id, director)[1]:
		return
	side_quest_stage[id] = 2
	director.call("tell", "victory", str(q.get("found_text", "Chave encontrada! Volte para Sigrid. / Key found! Return to Sigrid.")))
	director.call("add_resource", "essence", 2, at + Vector3(0, 1.4, 0))
	director.call("grant_xp", 80)
	director.set("_dirty", true)
	_push()


func far_count(id: String) -> int:
	var count := 0
	for i in (FarQuests.QUESTS[id]["finds"] as Array).size():
		count += int(far_found.has("%s:%d" % [id, i]))
	return count


## Primeiro achado que falta; -1 quando já foram todos.
func far_next(id: String) -> int:
	for i in (FarQuests.QUESTS[id]["finds"] as Array).size():
		if not far_found.has("%s:%d" % [id, i]):
			return i
	return -1


## "unknown" = missão não aceita, "open" = pode examinar agora, "wait" = falta o passo anterior, "done".
func far_state(id: String, step: int) -> String:
	if far_found.has("%s:%d" % [id, step]):
		return "done"
	match int(side_quest_stage.get(id, 0)):
		0:
			return "unknown"
		1:
			return "wait" if FarQuests.QUESTS[id].get("ordered", false) and far_next(id) != step else "open"
	return "done"


## Objetivo no diário e no quadro da tela.
func far_goal(id: String) -> String:
	var q: Dictionary = FarQuests.QUESTS[id]
	var total := (q["finds"] as Array).size()
	if q.get("ordered", false):
		return "%s · %d/%d" % [str(q["finds"][maxi(far_next(id), 0)]["hint"]).get_slice(" / ", 0), far_count(id), total]
	return "%s · %d/%d" % [str(q["goal"]).get_slice(" / ", 0), far_count(id), total]


## Pistas do que falta achar, para o diário (em ordem livre; em fila, a pista já é o objetivo).
func far_hints(id: String) -> Array[String]:
	var out: Array[String] = []
	var q: Dictionary = FarQuests.QUESTS[id]
	if not q.get("ordered", false):
		for i in (q["finds"] as Array).size():
			if not far_found.has("%s:%d" % [id, i]):
				out.append(str(q["finds"][i]["hint"]).get_slice(" / ", 0))
	return out


## Anfitrião: alguém examinou um achado. Devolve o texto que essa pessoa vai ler ("" = nada).
func far_search(spot: Node3D, director: Node) -> String:
	if not multiplayer.is_server():
		return ""
	var at := spot.global_position
	var id := str(spot.get("quest_id"))
	var find: Dictionary = spot.get("data")
	if id.is_empty():
		var key := "lore:" + str(spot.get("lore_id"))
		if not far_found.has(key):
			far_found[key] = true
			director.call("grant_xp", 30)
			director.call("add_resource", "essence", 1, at + Vector3(0, 1.4, 0))
			var seen := far_found.keys().filter(func(k: String) -> bool: return k.begins_with("lore:")).size()
			var names := str(find["name"]).split(" / ")
			director.call("tell", "victory", "Descoberta %d/%d: %s / Discovery %d/%d: %s" % [seen, FarQuests.LORE.size(), names[0], seen, FarQuests.LORE.size(), names[1]])
			director.set("_dirty", true)
			_push()
		return str(find["read"])
	var step := int(spot.get("step"))
	var quest: Dictionary = FarQuests.QUESTS[id]
	match far_state(id, step):
		"unknown":
			if not discovered.has(id):
				discovered[id] = true
				director.set("_dirty", true)
				_push()
			var who := str(quest["npc"]).split(" / ")
			var place := str(quest["region"])
			return "Isto parece importante para alguém. Procure %s, em %s. / This looks important to someone. Look for %s, at %s." % [who[0], place, who[1], place]
		"done":
			return str(find.get("read", ""))
		"wait":
			return ""
	far_found["%s:%d" % [id, step]] = true
	director.call("grant_xp", 40)
	var left := far_next(id)
	if left < 0:
		side_quest_stage[id] = 2
	director.call("tell", "victory", str(find["found"]))
	director.set("_dirty", true)
	_push()
	return str(find.get("read", ""))


func snapshot() -> Dictionary:
	return {"far_found": far_found.keys(), "discovered": discovered.keys(), "mystery": mystery, "tanned": tanned, "kills": kills, "done_day": done_day, "done_once": done_once.keys(), "accepted": accepted, "captain": captain, "mage_stage": mage_stage, "side_quest_stage": side_quest_stage}


func restore(data: Variant) -> void:
	kills = {}
	done_day = {}
	done_once = {}
	accepted = {}
	captain = 0
	mage_stage = 0
	side_quest_stage = {}
	discovered = {}
	far_found = {}
	tanned = false
	mystery = 0
	if data is Dictionary:
		mystery = clampi(int(data.get("mystery", 0)), 0, 3)
		tanned = bool(data.get("tanned", false))
		for id in data.get("discovered", []):
			discovered[str(id)] = true
		for key: Variant in data.get("far_found", []):
			far_found[str(key)] = true
		captain = clampi(int(data.get("captain", 0)), 0, 2)
		mage_stage = clampi(int(data.get("mage_stage", 0)), 0, MAGE_QUESTS.size() * 2)
		var side_data: Variant = data.get("side_quest_stage", {})
		if side_data is Dictionary:
			for key: Variant in side_data:
				if SIDE_QUESTS.has(str(key)):
					side_quest_stage[str(key)] = clampi(int(side_data[key]), 0, 3)
		var k: Variant = data.get("kills", {})
		if k is Dictionary:
			for key: Variant in k:
				kills[str(key)] = maxi(int(k[key]), 0)
		var d: Variant = data.get("done_day", {})
		if d is Dictionary:
			for key: Variant in d:
				if CONTRACTS.has(str(key)):
					done_day[str(key)] = int(d[key])
		var taken: Variant = data.get("accepted", {})
		if taken is Dictionary:
			for key: Variant in taken:
				if CONTRACTS.has(str(key)):
					accepted[str(key)] = maxi(int(taken[key]), 0)
		for key: Variant in data.get("done_once", []):
			if CONTRACTS.has(str(key)):
				done_once[str(key)] = true
	changed.emit()


func reset_state() -> void:
	restore({})


## Conclui todas as missões do mundo, achados, contratos e chefes que liberam receitas.
func complete_all(day_num := 1) -> void:
	captain = 2
	mage_stage = MAGE_QUESTS.size() * 2
	mystery = 3
	tanned = true
	accepted.clear()
	for id: String in SIDE_QUESTS:
		side_quest_stage[id] = 3
		discovered[id] = true
	for id: String in FarQuests.QUESTS:
		for i in (FarQuests.QUESTS[id]["finds"] as Array).size():
			far_found["%s:%d" % [id, i]] = true
	for i in 2:
		far_found["first_mount:%d" % i] = true
	for lore_id: String in FarQuests.LORE:
		far_found["lore:" + lore_id] = true
	for id: String in CONTRACTS:
		discovered[id] = true
		if CONTRACTS[id]["type"] in ["territory", "trophy"]:
			done_once[id] = true
		else:
			done_day[id] = day_num
	for id: String in ["captain", "mage0", "mage1", "mage2", "mage3"] + Masteries.MASTERS.keys() + Masteries.QUESTS.keys():
		discovered[id] = true
	for set_id: String in GameData.SETS:
		for kind: String in GameData.SETS[set_id].get("unlock", []):
			kills[kind] = maxi(int(kills.get(kind, 0)), 1)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_push()
	else:
		changed.emit()


func send_to(peer_id: int) -> void:
	_sync_state.rpc_id(peer_id, snapshot())


func _push() -> void:
	if not Online.serving:
		_sync_state.rpc(snapshot())
		return
	var who := int(get_parent().call("actor"))
	if who in multiplayer.get_peers():
		_sync_state.rpc_id(who, snapshot())
	changed.emit()


@rpc("authority", "call_local", "reliable")
func _sync_state(data: Dictionary) -> void:
	if not multiplayer.is_server():
		restore(data)
	else:
		changed.emit()


func reputation() -> int:
	return int(int(side_quest_stage.get("axle", 0)) == 3) + int(int(side_quest_stage.get("stripes", 0)) == 3)


func on_crafted(item: String) -> void:
	if multiplayer.is_server() and item == "tanned_leather" and not tanned and int(side_quest_stage.get("axle", 0)) == 1:
		tanned = true
		_push()


func investigate(step: int, director: Node, at: Vector3) -> void:
	if not multiplayer.is_server() or step != mystery or step not in [0, 1, 2]:
		return
	if step == 2 and director.get("phase") != "night":
		return
	mystery += 1
	side_quest_stage["echo"] = 2 if mystery == 3 else 1
	director.call("tell", "victory", clue())
	director.set("_dirty", true)
	_push()


## O cofre do poço antes da hora: conta o que falta e põe a busca no diário.
func examine_locked_chest(director: Node) -> void:
	if not multiplayer.is_server() or mystery >= 2:
		return
	var hint := clue().split(" / ")
	director.call("tell", "warning", "Cofre trancado com o selo de um mensageiro. %s / Chest locked with a courier's seal. %s" % [hint[0], hint[-1]])
	if not discovered.has("echo"):
		discovered["echo"] = true
		director.set("_dirty", true)
		_push()


func clue() -> String:
	match mystery:
		1: return SIDE_QUESTS.echo.story
		2: return "O livro diz que a lua abre o cofre junto ao poço a sudeste do Pomar, na margem oeste. / Moonlight unlocks the chest at the well southeast of the Orchard, on the west bank."
		3: return "Leve o selo do mensageiro a Aldren na praça. / Bring the courier's seal to Aldren in the square."
	return "Uma carta ficou junto da carroça quebrada a sudoeste da lagoa. / A letter lies by the wreck southwest of the pond."


## peer 0 = quem joga nesta máquina (só muda a resposta dos mestres de classe).
func contact_ids(source: String, peer := 0) -> Array:
	match source:
		"blacksmith": return (["axle", "stripes"] if reputation() > 0 else ["axle"]) + MaskQuests.contact_ids(source, side_quest_stage)
		"mage":
			var ids: Array = []
			if mage_stage < MAGE_QUESTS.size() * 2:
				ids.append("mage%d" % (mage_stage / 2))
			if mystery > 0:
				ids.append("echo")
			return ids
		"captain": return ["captain"]
		"merchant": return ["first_mount"]
		"king": return ["king_dragon"]
		"board": return CONTRACTS.keys()
	if Masteries.MASTERS.has(source):
		var who := peer if peer > 0 else multiplayer.get_unique_id()
		return Masteries.quests_of(source).filter(func(id: String) -> bool: return Masteries.stage(get_parent(), who, id) >= 0)
	var story := SnowStory.contact_ids(source, side_quest_stage) + MaskQuests.contact_ids(source, side_quest_stage) + DesertStory.contact_ids(source, side_quest_stage)
	if MOUNT_CONTACTS.has(source) and mount_available(MOUNT_CONTACTS[source]):
		return story + [source, MOUNT_CONTACTS[source]]
	return story + [source] if SnowPeople.PEOPLE.has(source) or FarQuests.QUESTS.has(source) or source in ["watch_supplies", "caravan_goods", "ridge_scout", "harbor_pier", "harbor_nets"] else story


func mount_available(id: String) -> bool:
	return id != "mount_water" or int(side_quest_stage.get("mount_flight", 0)) == 3 or int(side_quest_stage.get("mount_night", 0)) == 3


func stage_of(id: String, director: Node, peer := 0) -> int:
	if Masteries.QUESTS.has(id):
		return Masteries.stage(director, peer if peer > 0 else multiplayer.get_unique_id(), id)
	if id == "captain":
		if captain == 2:
			return 3
		var terr: Node = director.get("territories")
		return 2 if captain == 1 and terr.call("rescued_count") >= terr.call("rescue_total") else captain
	if id.begins_with("mage"):
		var start := id.trim_prefix("mage").to_int() * 2
		if mage_stage >= start + 2:
			return 3
		if mage_stage <= start:
			return 0
		return 2 if mage_marker_state(director) == "ready" else 1
	if CONTRACTS.has(id):
		if done_once.has(id) or int(done_day.get(id, -1)) == int(director.get("day")):
			return 3
		if not accepted.has(id):
			return 0
		return 2 if problem(id, director).is_empty() else 1
	if SIDE_QUESTS.has(id):
		return 2 if side_quest_marker_state(id, director) == "ready" else int(side_quest_stage.get(id, 0))
	return -1


func known(id: String, director: Node, peer := 0) -> bool:
	if id == "main":
		return true
	if Masteries.QUESTS.has(id):
		var at := stage_of(id, director, peer)
		return at > 0 or (at == 0 and discovered.has(id))
	if not (SIDE_QUESTS.has(id) or CONTRACTS.has(id) or id in ["captain", "mage0", "mage1", "mage2", "mage3"]):
		return false
	return discovered.has(id) or stage_of(id, director) > 0


@rpc("any_peer", "call_local", "reliable")
func request_journal(action: String, id: String, source := "") -> void:
	var director := get_parent()
	if not multiplayer.is_server() or not director.call("is_running"):
		return
	var peer := maxi(1, multiplayer.get_remote_sender_id())
	var player: Node3D = director.call("player_for_peer", peer)
	if player == null or player.get("downed") or not director.get("progress").has(peer):
		return
	var record: Dictionary = director.get("progress")[peer]
	if action == "forge":   # peça encomendada ao ferreiro; "" desiste dela
		if not id.is_empty() and not GameData.RECIPES.has(id):
			return
		if str(record.get("tracked_quest", "")).begins_with("forge:"):
			record.erase("tracked_quest")
		record["forge_goal"] = id
		if not id.is_empty():
			record["tracked_quest"] = "forge:" + id
		director.set("_dirty", true)
		return
	if action == "track":
		if id.is_empty() or id == "forge:" + str(record.get("forge_goal", "-")) or known(id, director, peer) and stage_of(id, director, peer) != 3:
			record["tracked_quest"] = id
			director.set("_dirty", true)
		return
	if action == "abandon" and Masteries.QUESTS.has(id):
		Masteries.abandon(director, peer, id)
		if record.get("tracked_quest", "") == id:
			record.erase("tracked_quest")
		return
	if action == "abandon":
		var may_drop := peer == 1 or Online.serving
		if may_drop and accepted.has(id):
			accepted.erase(id)
			_unfollow(id, director)
			director.set("_dirty", true)
			_push()
			return
		# Apenas o anfitrião pode cancelar tarefas compartilhadas ainda sem descoberta física.
		if not may_drop or not (id in MOUNT_CONTACTS.values() or SnowPeople.PEOPLE.has(id) or SnowStory.QUESTS.has(id) or MaskQuests.QUESTS.has(id) or DesertStory.QUESTS.has(id) or FarQuests.QUESTS.has(id) or id in ["king_dragon", "first_mount", "axle", "stripes", "watch_supplies", "ridge_scout", "caravan_goods", "harbor_pier", "harbor_nets"]) or int(side_quest_stage.get(id, 0)) != 1:
			return
		side_quest_stage.erase(id)
		for key: String in far_found.keys():
			if key.begins_with(id + ":"):
				far_found.erase(key)
		if id == "axle":
			tanned = false
		for member: Dictionary in _followers(director):
			if member.get("tracked_quest", "") == id:
				member.erase("tracked_quest")
		director.set("_dirty", true)
		_push()
		return
	var contact: Node3D
	for node: Node3D in get_tree().get_nodes_in_group("journal_contacts"):
		if node.get_meta("contact", "") == source and node.global_position.distance_to(player.global_position) <= 4.0:
			contact = node
			break
	if contact == null:
		return
	var ids := contact_ids(source, peer)
	if action == "rumor":   # ouvir falar de uma missão põe a pista no diário
		var heard_of := SIDE_QUESTS.has(id) or CONTRACTS.has(id) or Masteries.QUESTS.has(id) or id in ["captain", "mage0", "mage1", "mage2", "mage3"]
		if heard_of and not discovered.has(id) and stage_of(id, director, peer) == 0:
			discovered[id] = true
			director.set("_dirty", true)
			_push()
		return
	if action == "meet":
		var changed_any := false
		for entry: String in ids + ([source] if Masteries.MASTERS.has(source) else []):
			if not discovered.has(entry):
				discovered[entry] = true
				changed_any = true
		if changed_any:
			director.set("_dirty", true)
			_push()
		return
	if action == "repair" and source in ["blacksmith", "local_blacksmith"]:
		if record.get("worn_weapon", "") != "" and director.call("can_afford", {"gold": 5}):
			director.call("_pay", {"gold": 5})
			record.erase("worn_weapon")
			director.set("_dirty", true)
			director.rpc_id(peer, "_rpc_event", "built", "Arma reparada / Weapon repaired")
		return
	if action == "fetch" and Masteries.QUESTS.has(id):
		Masteries.fetch(director, peer, id, source)
		return
	if not ids.has(id):
		return
	if CONTRACTS.has(id):
		if action == "accept" and stage_of(id, director) == 0:
			accept_contract(id, director)
			# Pegar vários de uma vez não troca a missão que a pessoa já seguia.
			if str(record.get("tracked_quest", "")) in ["", "main"]:
				record["tracked_quest"] = id
		return
	if Masteries.QUESTS.has(id):
		if action == "accept":
			Masteries.accept(director, peer, id)
			if stage_of(id, director, peer) in [1, 2]:
				record["tracked_quest"] = id
		elif action.get_slice(":", 0) == "deliver":     # "deliver:tormenta" leva a pedra escolhida
			Masteries.deliver(director, peer, id, contact.global_position, action.get_slice(":", 1) if action.contains(":") else "")
			if record.get("tracked_quest", "") == id and stage_of(id, director, peer) == 3:
				record.erase("tracked_quest")
		return
	var stage := stage_of(id, director)
	if action == "accept" and not level_problem(id, director, peer).is_empty():
		return
	if not ((action == "accept" and stage == 0) or (action == "deliver" and stage == 2)):
		return
	discovered[id] = true
	if source == "captain":
		captain_talk(director, contact.global_position)
	elif id.begins_with("mage"):
		mage_talk(director, contact.global_position)
	else:
		side_quest_talk(id, director, contact.global_position)
	if action == "accept":
		record["tracked_quest"] = id
	elif stage_of(id, director) == 3:
		for member: Dictionary in _followers(director):
			if member.get("tracked_quest", "") == id:
				member.erase("tracked_quest")
	director.set("_dirty", true)
