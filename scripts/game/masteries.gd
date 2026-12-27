extends RefCounted
## Missões dos mestres: cada classe tem um mestre na vila que ensina o estilo novo
## (GameData.CLASS_STYLES) e entrega armas. O avanço é de cada personagem e fica em
## GameDirector.progress[peer]["mastery"] = {"styles": [...], "quests": {id: {"stage", "n"}}}.
## A conversa e o diário passam por quests.gd, como as outras missões.
##
## Tipos de objetivo ("goals"):
##  kill:  abater "count" de "kind" ("" = qualquer um); com "style", só usando esse estilo;
##  give:  levar os recursos de "res" (ouro também vale); são cobrados na entrega;
##  visit: chegar a "radius" metros de "pos";
##  fetch: buscar "item" com a pessoa "from" (contato do diário), que cobra "cost";
##  craft: ter fabricado a peça "item".
##
## "gear_reward": peças de set de classe (GameData.SETS "class"); quem já tem recebe ouro.
## "class": a classe da missão, quando a pessoa atende mais de uma; sem ele, vale a do mestre.
##
## "stone": "pick" = a entrega pede a escolha de uma pedra de poder; "other" = entrega a que falta.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Stones = preload("res://scripts/game/stones.gd")

const KILL_SHARE := 60.0     # quem do grupo está até aqui também conta o abate

## contato -> mestre. "weapon" e "offhand" são as armas que ele empunha. Com "at" [x, z] mora
## fora da vila (far_people.gd); os da vila nascem em village.gd.
const MASTERS := {
	"master_guardian": {"class": "guardian", "name": "Mestra Ysolda, das Lâminas / Ysolda, Blade Master", "place": "ao lado do quartel", "place_en": "by the barracks",
		"greeting": "Escudo protege. Duas lâminas decidem. Mostre firmeza e eu ensino a diferença. / A shield protects. Two blades decide. Prove yourself and I will teach you the difference.",
		"other": "Meu treino é para Guardiões. Nerissa ensina Arcanistas e Necromantes na praça, Davin arma os Patrulheiros ao lado da feira e Jurema escuta os Druidas na horta. / I train Guardians. Nerissa teaches Arcanists and Necromancers in the square, Davin arms Rangers by the market and Jurema hears Druids by the garden.",
		"look": {"skin": "bronzeada", "hair": "medio", "hair_color": "ruivo", "body_type": "feminino", "height": 1.05, "muscle": 0.7, "top": "carmesim", "bottom": "carmesim", "gloves": "carmesim", "feet": "carmesim"},
		"weapon": "ember_blade", "offhand": "frost_blade"},
	"master_arcanist": {"class": "arcanist", "name": "Mestra Nerissa, Elementalista / Nerissa, Elementalist", "place": "na praça", "place_en": "in the square",
		"greeting": "Os elementos e os mortos têm uma coisa em comum. É preciso saber ouvir antes de dar ordens. / The elements and the dead have one thing in common. Listen before giving orders.",
		"other": "Os elementos só respondem a Arcanistas. Ysolda treina Guardiões ao lado do quartel, Davin arma os Patrulheiros e Jurema escuta os Druidas. / The elements only answer Arcanists. Ysolda trains Guardians by the barracks, Davin arms Rangers and Jurema hears Druids.",
		"look": {"skin": "clara", "hair": "medio", "hair_color": "preto", "body_type": "feminino", "height": 1.0, "top": "arcano", "bottom": "arcano", "feet": "arcano"},
		"weapon": "ring_staff", "offhand": ""},
	"master_ranger": {"class": "ranger", "name": "Mestre Davin, o Armeiro / Davin the Gunsmith", "place": "ao lado da feira", "place_en": "by the market",
		"greeting": "Arco é paciência. Garrucha é decisão. Traga as peças certas e eu monto as duas coisas. / A bow is patience. A flintlock is decision. Bring the right parts and I will build you both.",
		"other": "Só armo Patrulheiros. Guardiões treinam com Ysolda ao lado do quartel; Arcanistas, com Nerissa na praça; Druidas, com Jurema na horta. / I only arm Rangers. Guardians train with Ysolda by the barracks, Arcanists with Nerissa in the square and Druids with Jurema by the garden.",
		"look": {"skin": "morena", "hair": "medio", "hair_color": "castanho", "height": 1.03, "top": "cacador", "bottom": "cacador", "feet": "cacador"},
		"weapon": "gilded_pistol", "offhand": ""},
	"master_druid": {"class": "druid", "name": "Mestra Jurema, Voz da Mata / Jurema, Voice of the Wild", "place": "na horta", "place_en": "by the garden",
		"greeting": "A mata já conhece o seu passo. Pise leve, que hoje ela está de bom humor. / The forest already knows your step. Tread lightly; it is in a good mood today.",
		"other": "Eu só ensino quem escuta árvore. Ysolda treina Guardiões, Nerissa os Arcanistas e Davin os Patrulheiros. / I only teach those who listen to trees. Ysolda trains Guardians, Nerissa Arcanists and Davin Rangers.",
		"look": {"skin": "morena", "hair": "longo", "hair_color": "grisalho", "body_type": "feminino", "height": 0.98, "helm": "raizes", "top": "raizes", "bottom": "raizes", "gloves": "raizes", "feet": "raizes"},
		"weapon": "fang_claws", "offhand": ""},
	# --- Fora da vila: cada um veste e entrega o set do lugar onde mora ---
	"beast_keeper": {"class": "druid", "name": "Ubirajara, Irmão dos Bichos / Ubirajara, Beast-Brother", "place": "nas colmeias a oeste", "place_en": "at the western beehives", "at": Vector2(-110.4, 43.6), "yaw": 2.7,
		"greeting": "O urso me deu paciência e o tigre me deu pressa. Ainda estou decidindo quem mentiu. / The bear gave me patience and the tiger gave me haste. I am still deciding which one lied.",
		"other": "Os bichos só emprestam a pele a Druidas. A você eu ofereço mel, e já é muito. / Beasts lend their skins only to Druids. To you I offer honey, and that is plenty.",
		"look": {"skin": "bronzeada", "hair": "medio", "hair_color": "preto", "height": 1.07, "muscle": 0.8, "weight": 0.6, "helm": "urso", "top": "urso", "bottom": "urso", "gloves": "urso", "feet": "urso"},
		"weapon": "fang_claws", "offhand": ""},
	"falconer": {"class": "ranger", "name": "Ravi, o Falcoeiro / Ravi the Falconer", "place": "perto do Posto da Vigia", "place_en": "near the Watch Post", "at": Vector2(96.0, -94.5), "yaw": 3.4,
		"greeting": "Quem mora no alto enxerga problema chegando. Também enxerga almoço. / Those who live high up see trouble coming. Lunch, too.",
		"other": "Minhas aves escolhem Patrulheiros e Druidas. Não leve para o lado pessoal: elas já bicaram um rei. / My birds choose Rangers and Druids. Do not take it personally: they once pecked a king.",
		"look": {"skin": "oliva", "hair": "medio", "hair_color": "castanho", "height": 1.02, "helm": "falcao", "top": "falcao", "bottom": "falcao", "gloves": "falcao", "feet": "falcao"},
		"weapon": "amber_bow", "offhand": ""},
	"tide_hunter": {"class": "ranger", "name": "Nalu, Caçadora das Marés / Nalu, Tide Huntress", "place": "no Porto da Foz", "place_en": "at the Harbor", "at": Vector2(-8.0, 311.0), "yaw": 2.9,
		"greeting": "O mar tira, o mar devolve. Hoje ele está com cara de quem devolve. / The sea takes, the sea gives back. Today it looks ready to give.",
		"other": "O que eu guardo é para Patrulheiros e Druidas. Você eu aconselho a não cair na água de armadura. / What I keep is for Rangers and Druids. My advice to you: do not fall in wearing armor.",
		"look": {"skin": "escura", "hair": "medio", "hair_color": "preto", "body_type": "feminino", "height": 1.03, "muscle": 0.6, "helm": "serpe", "top": "serpe", "bottom": "serpe", "gloves": "serpe", "feet": "serpe"},
		"weapon": "glacial_bow", "offhand": ""},
	"star_reader": {"class": "arcanist", "name": "Selene, a Astrônoma / Selene the Astronomer", "place": "na Torre dos Cristais", "place_en": "at the Crystal Tower", "at": Vector2(104.0, -163.0), "yaw": 3.5,
		"greeting": "Cheguei pelo céu e fiquei pelos cristais. Você chegou na hora certa: elas começaram a piscar. / I came for the sky and stayed for the crystals. You are right on time: the stars began to blink.",
		"other": "As estrelas falam baixo, e só Arcanista tem paciência para ouvir. / Stars speak softly, and only Arcanists have the patience to listen.",
		"look": {"skin": "clara", "hair": "longo", "hair_color": "loiro", "body_type": "feminino", "height": 1.0, "helm": "astral", "top": "astral", "bottom": "astral", "gloves": "astral", "feet": "astral"},
		"weapon": "vigil_staff", "offhand": ""},
	"moon_keeper": {"class": "druid", "name": "Luma, do Bosque Lunar / Luma of the Moonlit Grove", "place": "no Bosque das Brumas", "place_en": "in the Mistwood", "at": Vector2(-151.5, -157.5), "yaw": 2.8,
		"greeting": "De dia os cogumelos dormem. Fale baixo ou eles acordam de mau humor. / Mushrooms sleep by day. Speak softly or they wake up grumpy.",
		"other": "A lua só costura para Druidas. Mas pode ficar e olhar, ela não cobra. / The moon only sews for Druids. You may stay and watch; she does not charge.",
		"look": {"skin": "clara", "hair": "medio", "hair_color": "ruivo", "body_type": "feminino", "height": 0.96, "helm": "lunar", "top": "lunar", "bottom": "lunar", "gloves": "lunar", "feet": "lunar"},
		"weapon": "frost_claws", "offhand": ""},
	"snow_armorer": {"class": "guardian", "name": "Brenna, a Armeira da Galhada / Brenna, Antler Armorer", "place": "na Vila Galhada", "place_en": "in Antler Village", "at": Vector2(-64.6, -827.0), "yaw": -2.3,
		"greeting": "Aqui o aço racha de frio e o ferreiro também. Traga calor que eu devolvo em forma de arma. / Steel cracks in this cold, and so does the smith. Bring me heat and I will return it as a weapon.",
		"other": "Hoje não tenho nada do seu tamanho. Fique perto da forja, o calor é de graça. / I have nothing your size today. Stay by the forge; the warmth is free.",
		"look": {"skin": "clara", "hair": "medio", "hair_color": "ruivo", "body_type": "feminino", "height": 1.05, "muscle": 0.8, "top": "pelagem", "bottom": "pelagem", "gloves": "pelagem", "feet": "pelagem"},
		"weapon": "phoenix_blade", "offhand": "eclipse_blade"},
}

const QUESTS := {
	# --- Guardião -------------------------------------------------------------------
	"guard_cleaver": {"master": "master_guardian", "level": 3, "title": "Punho firme / Steady grip",
		"story": "Antes de duas lâminas, aprenda a mandar em uma. Limpe a estrada de goblins, traga presas e ferro, e busque com Bruno o cabo que encomendei. / Before two blades, master one. Clear goblins from the road, bring fangs and iron, and collect the grip I ordered from Bruno.",
		"goals": [
			{"type": "kill", "kind": "goblin", "count": 5, "text": "Abata goblins na estrada do Pomar / Slay goblins on the Orchard road"},
			{"type": "fetch", "from": "blacksmith", "who": "Bruno", "item": "Cabo de carvalho / Oak grip", "cost": {"gold": 25},
				"say": "O cabo da Ysolda? Está pronto desde ontem. São 25 de ouro pelo couro novo. / Ysolda's grip? Ready since yesterday. 25 gold for the fresh leather."},
			{"type": "give", "res": {"goblin_fang": 3, "iron": 2}, "hunt": "goblin"}],
		"reward": {"essence": 4}, "weapon_reward": {"guardian": "bone_cleaver"}, "xp": 125,
		"done_text": "Bom corte. Volte no nível 8 e falamos da segunda lâmina. / Clean cut. Return at level 8 and we will talk about the second blade."},
	"guard_dual": {"master": "master_guardian", "level": 8, "style": "dual", "title": "A segunda lâmina / The second blade",
		"story": "Largar o escudo assusta. Tempere uma arma na bancada, busque aço dobrado com Bruno, vença os encapuzados e vá até a Ponte Sul sem recuar. Depois eu ensino. / Dropping the shield is frightening. Temper a weapon at the workbench, fetch folded steel from Bruno, beat the hooded raiders and stand at the South Bridge. Then I will teach you.",
		"goals": [
			{"type": "craft", "item": "tempered_weapon", "text": "Fabrique uma Arma Temperada na bancada / Craft a Tempered Weapon at the workbench"},
			{"type": "fetch", "from": "blacksmith", "who": "Bruno", "item": "Aço dobrado / Folded steel", "cost": {"gold": 80},
				"say": "Aço dobrado sete vezes. Por 80 de ouro ele é seu, e diga à Ysolda que ela me deve uma. / Steel folded seven times. 80 gold and it is yours; tell Ysolda she owes me one."},
			{"type": "kill", "kind": "hood_raider", "count": 2, "text": "Vença encapuzados a sudeste das Ruínas / Defeat hooded raiders southeast of the Ruins"},
			{"type": "visit", "pos": Vector3(-45, 0, 200), "radius": 14.0, "text": "Vá até a Ponte Sul / Reach the South Bridge"}],
		"reward": {"essence": 8}, "weapon_reward": {"guardian": "fang_blade"}, "xp": 365,
		"done_text": "Agora ponha uma espada na mão esquerda pela mochila (I). Sem escudo, o Ritmo é a sua defesa. / Put a sword in your left hand from the backpack (I). Without a shield, Rhythm is your defense."},
	"guard_dance": {"master": "master_guardian", "level": 10, "after": "guard_dual", "title": "Dança de aço / Dance of steel",
		"story": "Treino não vale nada até alguém querer matar você. Lute com duas espadas e traga o que falta para uma lâmina de verdade. / Training means nothing until someone wants you dead. Fight with twin blades and bring what a true blade needs.",
		"goals": [
			{"type": "kill", "kind": "", "style": "dual", "count": 12, "text": "Vença inimigos usando duas espadas / Defeat enemies with twin blades"},
			{"type": "give", "res": {"iron": 5, "crystal": 3, "gold": 120}}],
		"reward": {"essence": 12}, "weapon_reward": {"guardian": "frost_blade"}, "xp": 450,
		"done_text": "Você não treina mais comigo. Treina ao meu lado. / You no longer train under me. You train beside me."},
	# --- Arcanista ------------------------------------------------------------------
	"arc_staff": {"master": "master_arcanist", "level": 3, "title": "Madeira que escuta / Wood that listens",
		"story": "Um cajado bom escuta antes de falar. Vença gosmas, traga a geleia delas e busque com Tico o óleo de raiz-lunar. / A good staff listens before it speaks. Defeat slimes, bring their gel and collect moonroot oil from Tico.",
		"goals": [
			{"type": "kill", "kind": "slime", "count": 5, "text": "Desfaça gosmas perto do Pomar / Burst slimes near the Orchard"},
			{"type": "fetch", "from": "merchant", "who": "Tico", "item": "Óleo de raiz-lunar / Moonroot oil", "cost": {"gold": 25},
				"say": "Raiz-lunar, colhida de noite! São 25 de ouro, e não passe no cabelo. / Moonroot, picked at night! 25 gold, and keep it off your hair."},
			{"type": "give", "res": {"slime_gel": 3, "fiber": 6}, "hunt": "slime"}],
		"reward": {"essence": 4}, "weapon_reward": {"arcanist": "crook_staff"}, "xp": 125,
		"done_text": "Ele gostou de você. Volte no nível 5 para as provas dos elementos. / It likes you. Return at level 5 for the trials of the elements."},
	"arc_fire": {"master": "master_arcanist", "level": 5, "element": "fire", "title": "Prova do Fogo / Trial of Fire",
		"story": "O fogo respeita quem já se queimou. Cace raposas-escorpião nas encostas, traga os ferrões ainda quentes e carvão vivo da forja de Bruno. / Fire respects those who have been burned. Hunt scorpion foxes on the ridges, bring their hot stingers and live coal from Bruno's forge.",
		"goals": [
			{"type": "kill", "kind": "scorpion_fox", "count": 3, "text": "Cace raposas-escorpião perto da Caverna do Ferro / Hunt scorpion foxes near the Iron Cave"},
			{"type": "fetch", "from": "blacksmith", "who": "Bruno", "item": "Carvão vivo / Live coal", "cost": {"gold": 40},
				"say": "Carvão que não apaga? Tenho um. 40 de ouro e leve longe da minha palha. / Coal that never dies? I have one. 40 gold, and keep it away from my straw."},
			{"type": "give", "res": {"molten_stinger": 2}, "hunt": "scorpion_fox"}],
		"reward": {"essence": 6}, "xp": 240,
		"done_text": "O fogo respeita você. Para usá-lo, troque de elemento na fogueira inicial, pela janela de poderes (P). / Fire respects you. To wield it, swap elements at the starting campfire, in the powers window (P)."},
	"arc_thunder": {"master": "master_arcanist", "level": 5, "element": "thunder", "title": "Prova do Raio / Trial of Lightning",
		"story": "O raio procura metal e altura. Quebre lobos mecânicos, traga as engrenagens e suba até a Vigia para ouvir o céu. / Lightning seeks metal and height. Break mecawolves, bring their gears and climb to the Lookout to hear the sky.",
		"goals": [
			{"type": "kill", "kind": "mecawolf", "count": 3, "text": "Quebre lobos mecânicos nas encostas do leste / Break mecawolves on the eastern ridges"},
			{"type": "visit", "pos": Vector3(105, 0, -92), "radius": 12.0, "text": "Suba até a Vigia / Climb to the Lookout"},
			{"type": "give", "res": {"brass_gear": 2, "copper": 4}, "hunt": "mecawolf"}],
		"reward": {"essence": 6}, "xp": 240,
		"done_text": "O céu sabe o seu nome. Para usar o raio, troque de elemento na fogueira inicial, pela janela de poderes (P). / The sky knows your name. To wield lightning, swap elements at the starting campfire, in the powers window (P)."},
	"arc_ice": {"master": "master_arcanist", "level": 5, "element": "ice", "title": "Prova do Gelo / Trial of Ice",
		"story": "O gelo é paciência com dentes. Parta golens de cristal, vá até a Lagoa e busque com Tico um frasco que não quebra no frio. / Ice is patience with teeth. Shatter crystal golems, visit the Pond and get a frostproof flask from Tico.",
		"goals": [
			{"type": "kill", "kind": "crystal_golem", "count": 2, "text": "Parta golens de cristal perto da Caverna do Ferro / Shatter crystal golems near the Iron Cave"},
			{"type": "visit", "pos": Vector3(104, 0, 51), "radius": 16.0, "text": "Vá até a Lagoa / Reach the Pond"},
			{"type": "fetch", "from": "merchant", "who": "Tico", "item": "Frasco de vidro-frio / Frostglass flask", "cost": {"gold": 40},
				"say": "Vidro-frio legítimo! Quase. São 40 de ouro. / Genuine frostglass! Nearly. 40 gold."},
			{"type": "give", "res": {"crystal": 2}, "hunt": "crystal_golem"}],
		"reward": {"essence": 6}, "xp": 240,
		"done_text": "O frio respeita você. Para usá-lo, troque de elemento na fogueira inicial, pela janela de poderes (P). / The cold respects you. To wield it, swap elements at the starting campfire, in the powers window (P)."},
	"arc_two": {"master": "master_arcanist", "level": 8, "after_any": ["arc_fire", "arc_thunder", "arc_ice"], "title": "Duas vozes / Two voices",
		"story": "Passar na prova não basta, é preciso usar. Lute com um elemento que você já provou dominar e traga oferendas para o cajado que canta as duas vozes. / Passing a trial is not enough. Fight with an element you have proven yourself in and bring offerings for the staff that sings both voices.",
		"goals": [
			{"type": "kill", "kind": "", "style": "proven", "count": 12, "text": "Vença inimigos com o elemento de uma prova concluída / Defeat enemies with the element of a finished trial"},
			{"type": "give", "res": {"crystal": 4, "bone_dust": 4, "gold": 120}, "hunt": "skeleton_mage"}],
		"reward": {"essence": 12}, "weapon_reward": {"arcanist": "horn_staff"}, "xp": 390,
		"done_text": "Agora você não escolhe um elemento. Você conversa com eles. / You no longer choose an element. You converse with them."},
	# --- Patrulheiro ----------------------------------------------------------------
	"ranger_bow": {"master": "master_ranger", "level": 3, "title": "Corda e espinho / String and thorn",
		"story": "Pontaria eu não ensino, mas arma boa eu faço. Cace lobos, traga seda e tábuas, e pegue com Lia, no Pomar, a corda encerada. / I cannot teach aim, but I can make a fine weapon. Hunt wolves, bring silk and planks, and get waxed string from Lia at the Orchard.",
		"goals": [
			{"type": "kill", "kind": "wolf", "count": 5, "text": "Cace lobos a leste da vila / Hunt wolves east of the village"},
			{"type": "fetch", "from": "caravan_goods", "who": "Lia", "item": "Corda encerada / Waxed string", "cost": {"gold": 25},
				"say": "Corda encerada para o Davin? São 25 de ouro, preço de amiga. / Waxed string for Davin? 25 gold, a friend's price."},
			{"type": "give", "res": {"spider_silk": 2, "plank": 2}, "hunt": "spider"}],
		"reward": {"essence": 4}, "weapon_reward": {"ranger": "thorn_bow"}, "xp": 125,
		"done_text": "Esse arco morde. No nível 8 eu mostro algo que faz mais barulho. / That bow bites. At level 8 I will show you something louder."},
	"ranger_guns": {"master": "master_ranger", "level": 8, "style": "guns", "title": "Pólvora e gatilho / Powder and trigger",
		"story": "Uma arma em cada mão pede peças que não vendo. Tire engrenagens de lobos mecânicos, pegue a mola com Bruno e a pólvora com Tico, e confira a mira do alto da Vigia. / A weapon in each hand needs parts I do not sell. Take gears from mecawolves, get the spring from Bruno and powder from Tico, then check your aim from the Lookout.",
		"goals": [
			{"type": "kill", "kind": "mecawolf", "count": 3, "text": "Quebre lobos mecânicos nas encostas do leste / Break mecawolves on the eastern ridges"},
			{"type": "fetch", "from": "blacksmith", "who": "Bruno", "item": "Mola de gatilho / Trigger spring", "cost": {"gold": 60},
				"say": "Mola pequena, trabalho grande: 60 de ouro. / Small spring, big job: 60 gold."},
			{"type": "fetch", "from": "merchant", "who": "Tico", "item": "Pólvora seca / Dry powder", "cost": {"gold": 40},
				"say": "Pólvora seca, 40 de ouro. Não espirre perto. / Dry powder, 40 gold. Do not sneeze near it."},
			{"type": "visit", "pos": Vector3(105, 0, -92), "radius": 12.0, "text": "Teste a mira na Vigia / Test your aim at the Lookout"},
			{"type": "give", "res": {"brass_gear": 2, "leather": 2}, "hunt": "mecawolf"}],
		"reward": {"essence": 8}, "weapon_reward": {"ranger": "briar_handbow"}, "xp": 365,
		"done_text": "Equipe as minibestas pela mochila (I). Outras armas duplas você já pode forjar. / Equip the handbows from the backpack (I). You can now forge other sidearms."},
	"ranger_duel": {"master": "master_ranger", "level": 10, "after": "ranger_guns", "title": "Doze disparos / Twelve shots",
		"story": "Quero ver as armas voltarem quentes. Lute com o par na mão, passe pelo Brejo e traga o que falta para as garruchas douradas. / I want those weapons back warm. Fight with the pair in hand, cross the Marsh and bring what the gilded flintlocks still need.",
		"goals": [
			{"type": "kill", "kind": "", "style": "guns", "count": 12, "text": "Vença inimigos com as armas duplas / Defeat enemies with twin sidearms"},
			{"type": "visit", "pos": Vector3(-108, 0, 214), "radius": 16.0, "text": "Passe pelo Brejo / Cross the Marsh"},
			{"type": "give", "res": {"iron": 4, "crystal": 2, "gold": 120}}],
		"reward": {"essence": 12}, "weapon_reward": {"ranger": "gilded_pistol"}, "xp": 450,
		"done_text": "Douradas, como prometi. Tente não perder o cano. / Gilded, as promised. Try not to lose the barrel."},
	# --- Druida: subclasse Feras Primais (Gorila, Elefante, Grifo, Tubarão-Martelo) ---------
	"druid_primal": {"master": "master_druid", "class": "druid", "level": 8, "style": "primal", "title": "O Despertar Primal / The Primal Awakening",
		"story": "Antes do tigre e do urso, a mata respondia a feras marcadas por runas antigas: gorila, elefante, grifo e tubarão-martelo. Lute em forma animal, escute o Anel das Fadas e a Torre dos Cristais, e traga cristais e couro para despertar o caminho Primal. / Before the tiger and bear, the wild answered beasts marked with ancient runes: gorilla, elephant, griffin and hammerhead. Fight in beast form, listen at the Fairy Ring and Crystal Tower, and bring crystals and leather to awaken the Primal path.",
		"goals": [
			{"type": "kill", "kind": "", "style": "beast", "count": 8, "text": "Vença inimigos em qualquer forma animal / Defeat enemies in any beast form"},
			{"type": "visit", "pos": Vector3(-118, 0, -100), "radius": 14.0, "text": "Escute as runas no Anel das Fadas / Listen to the runes at the Fairy Ring"},
			{"type": "visit", "pos": Vector3(112, 0, -187), "radius": 16.0, "text": "Sinta o pulso na Torre dos Cristais / Feel the pulse at the Crystal Tower"},
			{"type": "give", "res": {"crystal": 3, "leather": 4, "gold": 80}, "hunt": "crystal_golem"}],
		"reward": {"essence": 8}, "xp": 365,
		"done_text": "As runas acordaram em você. Troque entre Bosque e Feras Primais na fogueira inicial, pela janela de poderes (P). / The runes have awakened within you. Swap between Grove and Primal Beasts at the starting campfire, in the powers window (P)."},
	"druid_primal_mastery": {"master": "beast_keeper", "class": "druid", "level": 10, "after": "druid_primal", "title": "Ecos das Feras Primais / Echoes of the Primal Beasts",
		"story": "Jurema acordou as runas, agora as feras querem ver peso. Lute como Gorila, Elefante, Grifo ou Tubarão-Martelo e traga oferendas dignas delas. / Jurema woke the runes; now the beasts want to feel your weight. Fight as Gorilla, Elephant, Griffin or Hammerhead and bring offerings worthy of them.",
		"goals": [
			{"type": "kill", "kind": "", "style": "primal_beast", "count": 12, "text": "Vença inimigos em formas das Feras Primais / Defeat enemies in Primal Beast forms"},
			{"type": "give", "res": {"crystal": 4, "hide": 8, "gold": 120}, "hunt": "boar"}],
		"reward": {"essence": 12}, "weapon_reward": {"druid": "frost_claws"}, "xp": 450,
		"done_text": "Até o urso recuou quando viu essas runas acesas. As feras primais são suas. / Even the bear stepped back when those runes lit up. The primal beasts are yours."},
	# --- Pedras de poder (stones.gd): uma à escolha e, depois, a outra ----------------------
	"guard_stone": {"master": "master_guardian", "level": 5, "stone": "pick", "title": "Uma pedra só / Only one stone",
		"story": "Força todo mundo quer. Jeito, poucos têm. Lute do seu modo, passe pelas Ruínas e traga cristais: eu acordo uma das duas pedras que guardo. Só uma. / Everyone wants strength. Few have a way of their own. Fight your way, visit the Ruins and bring crystals: I will wake one of my two stones. Only one.", "goals": [
			{"type": "kill", "kind": "", "count": 10, "text": "Vença inimigos do seu jeito / Defeat enemies your own way"},
			{"type": "visit", "pos": Vector3(28, 0, 107), "radius": 16.0, "text": "Vá até as Ruínas do Marco / Reach the Waystone Ruins"},
			{"type": "give", "res": {"crystal": 2}, "hunt": "crystal_golem"}], "reward": {"essence": 4}, "xp": 210,
		"done_text": "Uma pedra por vez: ela já está em uso. Para ver ou trocar, abra Poderes (P), na aba Pedras, junto de uma fogueira. / One stone at a time: it is already in use. To view or swap, open Powers (P), Stones tab, beside a campfire."},
	"guard_stone2": {"master": "master_guardian", "level": 8, "after": "guard_stone", "stone": "other", "title": "A pedra que faltou / The missing stone",
		"story": "A pedra que você deixou para trás fugiu de mim. Voltou para a Torre dos Cristais, onde nasceu. Vá buscar, e os golens não vão gostar. / The stone you left behind slipped away from me. It went back to the Crystal Tower, where it was born. Fetch it; the golems will mind.", "goals": [
			{"type": "visit", "pos": Vector3(112, 0, -187), "radius": 16.0, "text": "Suba até a Torre dos Cristais / Climb to the Crystal Tower"},
			{"type": "kill", "kind": "crystal_golem", "count": 2, "text": "Parta golens de cristal perto da torre / Shatter crystal golems near the tower"}], "reward": {"essence": 6}, "xp": 335,
		"done_text": "Agora você tem as duas, mas só usa uma. Troque de graça em qualquer fogueira, em Poderes (P), na aba Pedras. / You own both now, but wear only one. Swap for free at any campfire, in Powers (P), Stones tab."},
	"arc_stone": {"master": "master_arcanist", "level": 5, "stone": "pick", "title": "Uma pedra só / Only one stone",
		"story": "Você sabe o que lança. Mas sabe como lança? Lute, escute as Ruínas e traga cristais. Tenho duas pedras adormecidas, e só uma vai responder. / You know what you cast. Do you know how? Fight, listen to the Ruins and bring crystals. I keep two sleeping stones, and only one will answer.", "goals": [
			{"type": "kill", "kind": "", "count": 10, "text": "Vença inimigos do seu jeito / Defeat enemies your own way"},
			{"type": "visit", "pos": Vector3(28, 0, 107), "radius": 16.0, "text": "Vá até as Ruínas do Marco / Reach the Waystone Ruins"},
			{"type": "give", "res": {"crystal": 2}, "hunt": "crystal_golem"}], "reward": {"essence": 4}, "xp": 210,
		"done_text": "Uma pedra por vez: ela já está em uso. Para ver ou trocar, abra Poderes (P), na aba Pedras, junto de uma fogueira. / One stone at a time: it is already in use. To view or swap, open Powers (P), Stones tab, beside a campfire."},
	"arc_stone2": {"master": "master_arcanist", "level": 8, "after": "arc_stone", "stone": "other", "title": "A pedra que faltou / The missing stone",
		"story": "A outra pedra voltou sozinha para a Torre dos Cristais. Pedras têm saudade de casa, imagine. Suba até lá e convença os golens. / The other stone returned to the Crystal Tower by itself. Stones get homesick, imagine that. Climb there and convince the golems.", "goals": [
			{"type": "visit", "pos": Vector3(112, 0, -187), "radius": 16.0, "text": "Suba até a Torre dos Cristais / Climb to the Crystal Tower"},
			{"type": "kill", "kind": "crystal_golem", "count": 2, "text": "Parta golens de cristal perto da torre / Shatter crystal golems near the tower"}], "reward": {"essence": 6}, "xp": 335,
		"done_text": "Agora você tem as duas, mas só usa uma. Troque de graça em qualquer fogueira, em Poderes (P), na aba Pedras. / You own both now, but wear only one. Swap for free at any campfire, in Powers (P), Stones tab."},
	"ranger_stone": {"master": "master_ranger", "level": 5, "stone": "pick", "title": "Uma pedra só / Only one stone",
		"story": "Tem quem atire sem parar e tem quem espere o tiro certo. Lute, passe pelas Ruínas e traga cristais. Depois você me diz qual dos dois é. / Some never stop shooting; some wait for the right shot. Fight, visit the Ruins and bring crystals. Then tell me which one you are.", "goals": [
			{"type": "kill", "kind": "", "count": 10, "text": "Vença inimigos do seu jeito / Defeat enemies your own way"},
			{"type": "visit", "pos": Vector3(28, 0, 107), "radius": 16.0, "text": "Vá até as Ruínas do Marco / Reach the Waystone Ruins"},
			{"type": "give", "res": {"crystal": 2}, "hunt": "crystal_golem"}], "reward": {"essence": 4}, "xp": 210,
		"done_text": "Uma pedra por vez: ela já está em uso. Para ver ou trocar, abra Poderes (P), na aba Pedras, junto de uma fogueira. / One stone at a time: it is already in use. To view or swap, open Powers (P), Stones tab, beside a campfire."},
	"ranger_stone2": {"master": "master_ranger", "level": 8, "after": "ranger_stone", "stone": "other", "title": "A pedra que faltou / The missing stone",
		"story": "A pedra que sobrou sumiu da minha gaveta. Aposto na Torre dos Cristais: foi lá que achei. Cuidado com os golens, eles contam as pedras. / The leftover stone vanished from my drawer. My bet is the Crystal Tower, where I found it. Mind the golems, they count their stones.", "goals": [
			{"type": "visit", "pos": Vector3(112, 0, -187), "radius": 16.0, "text": "Suba até a Torre dos Cristais / Climb to the Crystal Tower"},
			{"type": "kill", "kind": "crystal_golem", "count": 2, "text": "Parta golens de cristal perto da torre / Shatter crystal golems near the tower"}], "reward": {"essence": 6}, "xp": 335,
		"done_text": "Agora você tem as duas, mas só usa uma. Troque de graça em qualquer fogueira, em Poderes (P), na aba Pedras. / You own both now, but wear only one. Swap for free at any campfire, in Powers (P), Stones tab."},
	"necro_staff": {"master": "master_arcanist", "class": "necromancer", "level": 3, "title": "O galho que sussurra / The whispering branch",
		"story": "Um galho do Pomar aprendeu a falar com os mortos. Traga gel para selar a madeira e ele será seu. / A branch from the Orchard learned to speak to the dead. Bring gel to seal the wood and it is yours.",
		"goals": [
			{"type": "kill", "kind": "slime", "count": 5, "text": "Vença gosmas perto do Pomar / Defeat slimes near the Orchard"},
			{"type": "give", "res": {"slime_gel": 3, "fiber": 6, "gold": 25}, "hunt": "slime"}],
		"reward": {"essence": 4}, "weapon_reward": {"necromancer": "crook_staff"}, "xp": 125,
		"done_text": "Ouviu seu nome? Então ele reconheceu a sua voz. / Did you hear your name? It recognized your voice."},
	"necro_horn": {"master": "master_arcanist", "class": "necromancer", "level": 8, "after": "necro_staff", "title": "O eco do chifre / Echo of the horn",
		"story": "Cada osso guarda uma voz. Com pó de osso e cristal, posso guardar um coro inteiro no seu cajado. / Each bone holds a voice. With bone dust and crystal I can bind an entire choir to your staff.",
		"goals": [
			{"type": "kill", "kind": "", "count": 12, "text": "Vença inimigos com sua legião / Defeat enemies alongside your legion"},
			{"type": "give", "res": {"crystal": 4, "bone_dust": 4, "gold": 120}, "hunt": "skeleton_mage"}],
		"reward": {"essence": 12}, "weapon_reward": {"necromancer": "horn_staff"}, "xp": 390,
		"done_text": "O chifre guarda as vozes. Você escolhe quem responde. / The horn holds the voices. You choose who answers."},
	"necro_stone": {"master": "master_arcanist", "class": "necromancer", "level": 5, "stone": "pick", "title": "Uma pedra só / Only one stone",
		"story": "Os mortos já escutam você. Mas uma pedra de poder decide o ritmo das suas maldições. Lute, passe pelas Ruínas e traga cristais. / The dead already listen to you. A power stone decides the rhythm of your curses. Fight, visit the Ruins and bring crystals.", "goals": [
			{"type": "kill", "kind": "", "count": 10, "text": "Vença inimigos do seu jeito / Defeat enemies your own way"},
			{"type": "visit", "pos": Vector3(28, 0, 107), "radius": 16.0, "text": "Vá até as Ruínas do Marco / Reach the Waystone Ruins"},
			{"type": "give", "res": {"crystal": 2}, "hunt": "crystal_golem"}], "reward": {"essence": 4}, "xp": 210,
		"done_text": "Uma pedra por vez: ela já está em uso. Para ver ou trocar, abra Poderes (P), na aba Pedras, junto de uma fogueira. / One stone at a time: it is already in use. To view or swap, open Powers (P), Stones tab, beside a campfire."},
	"necro_stone2": {"master": "master_arcanist", "class": "necromancer", "level": 8, "after": "necro_stone", "stone": "other", "title": "A pedra que faltou / The missing stone",
		"story": "A outra pedra voltou para a Torre dos Cristais. Suba até lá e convença os golens a soltá-la. / The other stone returned to the Crystal Tower. Climb there and convince the golems to let it go.", "goals": [
			{"type": "visit", "pos": Vector3(112, 0, -187), "radius": 16.0, "text": "Suba até a Torre dos Cristais / Climb to the Crystal Tower"},
			{"type": "kill", "kind": "crystal_golem", "count": 2, "text": "Parta golens de cristal perto da torre / Shatter crystal golems near the tower"}], "reward": {"essence": 6}, "xp": 335,
		"done_text": "Agora você tem as duas, mas só usa uma. Troque de graça em qualquer fogueira, em Poderes (P), na aba Pedras. / You own both now, but wear only one. Swap for free at any campfire, in Powers (P), Stones tab."},
	# --- Sets de classe: uma cadeia de duas missões por set ----------------------------------
	"set_alvorada": {"master": "master_guardian", "class": "guardian", "level": 10, "title": "O posto que ficou / The post that remained",
		"story": "Antes das muralhas, quem segurava a noite era a Sentinela da Alvorada. Sobrou um elmo no meu baú e o juramento. Segure o escudo onde eles seguraram. / Before the walls, the Dawn Sentinels held back the night. A helm in my chest and the oath are all that remain. Hold your shield where they held theirs.",
		"goals": [
			{"type": "visit", "pos": Vector3(-45, 0, 200), "radius": 14.0, "text": "Monte guarda na Ponte Sul / Stand guard at the South Bridge"},
			{"type": "kill", "kind": "goblin_dark", "style": "shield", "count": 4, "text": "Derrube goblins brutos com o escudo em punho / Bring down goblin brutes, shield in hand"},
			{"type": "give", "res": {"iron": 10, "crystal": 4, "gold": 200}}],
		"reward": {"essence": 8}, "gear_reward": ["alvorada_helm", "alvorada_gloves", "alvorada_boots"], "xp": 450,
		"done_text": "Elmo, manoplas e grevas. A couraça só cabe em quem volta. / Helm, gauntlets and greaves. The breastplate only fits those who return."},
	"set_alvorada2": {"master": "master_guardian", "class": "guardian", "level": 12, "after": "set_alvorada", "title": "Antes do sol / Before the sunrise",
		"story": "A couraça da Alvorada precisa de um núcleo que não apaga. Só a Sentinela do Marco tem um, e ela não empresta. / The Dawn breastplate needs a core that never dims. Only the Waystone Sentinel has one, and it does not lend.",
		"goals": [
			{"type": "visit", "pos": Vector3(28, 0, 107), "radius": 16.0, "text": "Volte às Ruínas do Marco / Return to the Waystone Ruins"},
			{"type": "kill", "kind": "skeleton_mage", "count": 4, "text": "Silencie magos esqueleto / Silence skeleton mages"},
			{"type": "give", "res": {"ancient_core": 1, "iron": 12, "gold": 300}}],
		"reward": {"essence": 12}, "gear_reward": ["alvorada_armor", "alvorada_legs"], "xp": 560,
		"done_text": "Pronto. Quando a noite vier, fique na frente. É para isso que ela brilha. / There. When night comes, stand in front. That is why it shines."},
	"set_ossario": {"master": "master_arcanist", "class": "necromancer", "level": 10, "title": "A guarda silenciosa / The silent guard",
		"story": "Os antigos guardas ainda vigiam a cripta. Silencie os magos que os prendem e traga o pó de seus ossos. / The old guards still watch the crypt. Silence the mages binding them and bring back their bone dust.",
		"goals": [
			{"type": "kill", "kind": "skeleton_mage", "count": 4, "text": "Silencie magos esqueleto / Silence skeleton mages"},
			{"type": "give", "res": {"bone_dust": 6, "crystal": 4, "gold": 200}, "hunt": "skeleton_mage"}],
		"gear_reward": ["ossario_helm", "ossario_gloves", "ossario_boots"], "reward": {"essence": 8}, "xp": 450,
		"done_text": "A guarda descansa. Vista o crânio, as braçadeiras e as botas. / The guards can rest. Wear the skull, bracers and boots."},
	"set_ossario2": {"master": "master_arcanist", "class": "necromancer", "level": 12, "after": "set_ossario", "title": "A última sentinela / The last sentinel",
		"story": "O lich guardou o juramento dos sentinelas na filactéria. Traga-a e terminarei a couraça. / The lich sealed the sentinels’ oath in its phylactery. Bring it to me and I will finish the cuirass.",
		"goals": [
			{"type": "give", "res": {"lich_phylactery": 1, "rift_shard": 2, "gold": 300}, "hunt": "cave_lich"}],
		"gear_reward": ["ossario_armor", "ossario_legs"], "reward": {"essence": 12}, "xp": 560,
		"done_text": "Agora o juramento protege você. / The oath now protects you."},
	"set_ceifador": {"master": "master_arcanist", "class": "necromancer", "level": 10, "title": "Fios de alma / Soul threads",
		"story": "A seda prende a luz das almas. Traga brasas e fios para que eu teça o Véu do Ceifador. / Silk catches the light of souls. Bring embers and thread so I can weave the Reaper’s Veil.",
		"goals": [
			{"type": "kill", "kind": "crystal_golem", "count": 4, "text": "Quebre golens de cristal / Shatter crystal golems"},
			{"type": "give", "res": {"soul_ember": 3, "spider_silk": 6, "gold": 200}, "hunt": "skeleton_mage"}],
		"gear_reward": ["ceifador_helm", "ceifador_gloves", "ceifador_boots"], "reward": {"essence": 8}, "xp": 450,
		"done_text": "A máscara permite olhar além do véu. / The mask lets you see beyond the veil."},
	"set_ceifador2": {"master": "master_arcanist", "class": "necromancer", "level": 12, "after": "set_ceifador", "title": "O último fio / The final thread",
		"story": "Falta uma fibra da rainha das cavernas para fechar a trama. / I need one strand from the cave queen to finish the weave.",
		"goals": [
			{"type": "give", "res": {"queen_chitin": 1, "spider_silk": 8, "gold": 300}, "hunt": "cave_queen"}],
		"gear_reward": ["ceifador_armor", "ceifador_legs"], "reward": {"essence": 12}, "xp": 560,
		"done_text": "O manto e a túnica completam o véu. / The mantle and robe complete the veil."},
	"set_fenix": {"master": "master_arcanist", "class": "arcanist", "level": 10, "title": "Cinza primeiro / Ashes first",
		"story": "Uma fênix não ensina a queimar. Ensina a voltar. Traga ferrões que ainda estejam quentes e eu costuro o começo. / A phoenix does not teach burning. It teaches returning. Bring stingers that are still hot and I will sew the beginning.",
		"goals": [
			{"type": "kill", "kind": "", "style": "fire", "count": 12, "text": "Vença inimigos com o Fogo / Defeat enemies with Fire"},
			{"type": "kill", "kind": "scorpion_fox", "count": 3, "text": "Vença raposas-escorpião / Defeat scorpion foxes"},
			{"type": "give", "res": {"molten_stinger": 3, "spider_silk": 5, "gold": 200}, "hunt": "scorpion_fox"}],
		"reward": {"essence": 8}, "gear_reward": ["fenix_helm", "fenix_gloves", "fenix_boots"], "xp": 450,
		"done_text": "Diadema, luvas e botas. Se esquentar demais, é normal. Se pegar fogo, me chame. / Circlet, gloves and boots. Warm is normal. If it catches fire, call me."},
	"set_fenix2": {"master": "master_arcanist", "class": "arcanist", "level": 12, "after": "set_fenix", "title": "O coração que arde / The burning heart",
		"story": "O casaco só acende com um coração de dragão. Sei o que estou pedindo. O dragão também vai saber. / The coat only lights with a dragon's heart. I know what I am asking. So will the dragon.",
		"goals": [
			{"type": "kill", "kind": "skeleton_mage", "style": "fire", "count": 4, "text": "Queime magos esqueleto com o Fogo / Burn skeleton mages with Fire"},
			{"type": "give", "res": {"dragon_heart": 1, "spider_silk": 8, "gold": 300}, "hunt": "red_dragon"}],
		"reward": {"essence": 12}, "gear_reward": ["fenix_armor", "fenix_legs"], "xp": 560,
		"done_text": "Olhe só. A capa se mexe mesmo sem vento. Ela gostou de você. / Look at that. The cape moves without wind. It likes you."},
	"set_astral": {"master": "star_reader", "class": "arcanist", "level": 10, "title": "Um céu de bolso / A pocket sky",
		"story": "Caiu uma estrela em cima dos golens e eles a comeram. Preciso dos pedaços para bordar um mapa que se veste. / A star fell on the golems and they ate it. I need the pieces to embroider a map you can wear.",
		"goals": [
			{"type": "visit", "pos": Vector3(112, 0, -187), "radius": 16.0, "text": "Olhe o céu do alto da Torre dos Cristais / Watch the sky from the top of the Crystal Tower"},
			{"type": "kill", "kind": "crystal_golem", "count": 4, "text": "Parta golens de cristal / Shatter crystal golems"},
			{"type": "give", "res": {"crystal": 8, "spider_silk": 5, "gold": 200}, "hunt": "crystal_golem"}],
		"reward": {"essence": 8}, "gear_reward": ["astral_helm", "astral_gloves", "astral_boots"], "xp": 450,
		"done_text": "Coroa, luvas e botas. A constelação da coroa é a sua, eu conferi duas vezes. / Crown, gloves and boots. The constellation on the crown is yours; I checked twice."},
	"set_astral2": {"master": "star_reader", "class": "arcanist", "level": 12, "after": "set_astral", "title": "A linha entre as fendas / The thread between rifts",
		"story": "O manto é feito com linha de fenda, e a agulha está com o Senhor das Ossadas. Ele nem costura, guarda só por maldade. / The mantle is sewn with rift thread, and the Bone Lord keeps the needle. He does not even sew; it is pure spite.",
		"goals": [
			{"type": "visit", "pos": Vector3(28, 0, 107), "radius": 16.0, "text": "Meça as estrelas nas Ruínas do Marco / Chart the stars at the Waystone Ruins"},
			{"type": "give", "res": {"rift_shard": 2, "lich_phylactery": 1, "gold": 300}}],
		"reward": {"essence": 12}, "gear_reward": ["astral_armor", "astral_legs"], "xp": 560,
		"done_text": "Agora o céu anda com você. Cuidado com as portas baixas. / Now the sky walks with you. Mind low doorways."},
	"set_falcao": {"master": "falconer", "class": "ranger", "level": 10, "title": "Pena de quem confia / A trusted feather",
		"story": "Falcão não segue quem corre. Segue quem espera. Suba, olhe longe e limpe o céu dos olhos alados, que eles roubam ninho. / A falcon does not follow those who run. It follows those who wait. Climb, look far and clear the winged eyes from the sky; they rob nests.",
		"goals": [
			{"type": "visit", "pos": Vector3(54, 0, -148), "radius": 12.0, "text": "Suba ao acampamento dos caçadores, ao norte / Climb to the hunters' camp up north"},
			{"type": "kill", "kind": "zoifly", "count": 5, "text": "Derrube olhos alados / Shoot down winged eyes"},
			{"type": "give", "res": {"bat_wing": 6, "leather": 6, "gold": 200}, "hunt": "zoifly"}],
		"reward": {"essence": 8}, "gear_reward": ["falcao_helm", "falcao_gloves", "falcao_boots"], "xp": 450,
		"done_text": "Capuz, luvas e botas. Ela deixou cair três penas em você. É quase um abraço. / Hood, gloves and boots. She dropped three feathers on you. That is almost a hug."},
	"set_falcao2": {"master": "falconer", "class": "ranger", "level": 12, "after": "set_falcao", "title": "Contra o vento / Against the wind",
		"story": "Falta o gibão, que precisa aguentar garra e queda. Couro de troll serve, se o troll concordar. / The jerkin must survive talons and falls. Troll hide will do, if the troll agrees.",
		"goals": [
			{"type": "kill", "kind": "mecawolf", "count": 4, "text": "Vença lobos mecânicos na encosta / Defeat mecha wolves on the slope"},
			{"type": "visit", "pos": Vector3(112, 0, 314), "radius": 18.0, "text": "Sinta o vento no Mirante dos Rochedos / Feel the wind at the Cliff Overlook"},
			{"type": "give", "res": {"troll_hide": 2, "leather": 8, "gold": 300}}],
		"reward": {"essence": 12}, "gear_reward": ["falcao_armor", "falcao_legs"], "xp": 560,
		"done_text": "Abra os braços. Viu a capa? Asa inteira. Só não pule ainda. / Spread your arms. See the cape? A full wing. Just do not jump yet."},
	"set_serpe": {"master": "tide_hunter", "class": "ranger", "level": 10, "title": "Escama na rede / A scale in the net",
		"story": "A serpe das marés troca de pele no brejo e os sapos sentam em cima. Traga as escamas antes que virem almofada. / The tide wyrm sheds in the marsh and the toads sit on the scales. Bring them before they become cushions.",
		"goals": [
			{"type": "visit", "pos": Vector3(-162, 0, 314), "radius": 18.0, "text": "Siga o rastro na Enseada do Naufrágio / Follow the trail at Shipwreck Cove"},
			{"type": "kill", "kind": "marsh_toad", "count": 5, "text": "Espante sapos-espinho / Drive off thorn toads"},
			{"type": "give", "res": {"bog_hide": 6, "obsidian_scale": 3, "gold": 200}, "hunt": "marsh_toad"}],
		"reward": {"essence": 8}, "gear_reward": ["serpe_helm", "serpe_gloves", "serpe_boots"], "xp": 450,
		"done_text": "Elmo, luvas e botas. Molhou, seca sozinho. Eu testei bastante. / Helm, gloves and boots. If they get wet, they dry by themselves. I tested a lot."},
	"set_serpe2": {"master": "tide_hunter", "class": "ranger", "level": 12, "after": "set_serpe", "title": "Maré de casca grossa / Thick-shelled tide",
		"story": "A couraça pede quitina da Rainha do Brejo. Ela tem de sobra e não divide com ninguém. / The cuirass needs chitin from the Marsh Queen. She has plenty and shares with no one.",
		"goals": [
			{"type": "kill", "kind": "spider", "count": 5, "text": "Limpe as aranhas do caminho / Clear the spiders along the way"},
			{"type": "give", "res": {"queen_chitin": 1, "bog_hide": 8, "gold": 300}}],
		"reward": {"essence": 12}, "gear_reward": ["serpe_armor", "serpe_legs"], "xp": 560,
		"done_text": "Serviu como se a serpe fosse sua prima. Nade com ela e me conte. / It fits as if the wyrm were your cousin. Swim in it and tell me."},
	"set_raizes": {"master": "master_druid", "class": "druid", "level": 10, "title": "O que a mata pede / What the forest asks",
		"story": "A mata quer te vestir, mas antes quer te conhecer. Leve o que ela já largou no chão. Galho arrancado ela não perdoa. / The forest wants to dress you, but first it wants to know you. Bring what it has already let fall. It does not forgive torn branches.",
		"goals": [
			{"type": "visit", "pos": Vector3(-118, 0, -100), "radius": 12.0, "text": "Visite o Anel das Fadas, a noroeste / Visit the Fairy Ring to the northwest"},
			{"type": "kill", "kind": "spider", "count": 5, "text": "Tire aranhas das árvores / Clear spiders from the trees"},
			{"type": "give", "res": {"wood": 20, "fiber": 15, "gold": 200}}],
		"reward": {"essence": 8}, "gear_reward": ["raizes_helm", "raizes_gloves", "raizes_boots"], "xp": 450,
		"done_text": "Galhada, braçadeiras e botas. Se brotar uma folha, não puxe. / Antlers, bracers and boots. If a leaf sprouts, do not pull it."},
	"set_raizes2": {"master": "master_druid", "class": "druid", "level": 12, "after": "set_raizes", "title": "Raiz funda / Deep roots",
		"story": "O brejo está doente e a Rainha engorda com isso. Traga a quitina dela: a mata sabe fazer remédio de veneno. / The marsh is sick and the Queen grows fat on it. Bring her chitin: the forest can make medicine from poison.",
		"goals": [
			{"type": "visit", "pos": Vector3(-113, 0, 214), "radius": 20.0, "text": "Escute o Brejo Sul / Listen to the South Marsh"},
			{"type": "kill", "kind": "goblin_dark", "count": 3, "text": "Espante goblins brutos que derrubam árvores / Drive off goblin brutes felling trees"},
			{"type": "give", "res": {"queen_chitin": 1, "wood": 20, "gold": 300}}],
		"reward": {"essence": 12}, "gear_reward": ["raizes_armor", "raizes_legs"], "xp": 560,
		"done_text": "Pronto, agora você tem raiz. Isso não te prende. Só não deixa cair. / There, now you have roots. They do not hold you back. They only keep you standing."},
	"set_lunar": {"master": "moon_keeper", "class": "druid", "level": 10, "title": "Chapéu de orvalho / Hat of dew",
		"story": "A lua deixou cair um chapéu e os cogumelos cresceram dentro. Para fazer outro, preciso de mais cogumelos e um pouco de brasa de alma. / The moon dropped a hat and mushrooms grew inside. To make another I need more mushrooms and a little soul ember.",
		"goals": [
			{"type": "visit", "pos": Vector3(-165, 0, -197), "radius": 14.0, "text": "Vá até a ilhota no Bosque das Brumas / Reach the islet in the Mistwood"},
			{"type": "kill", "kind": "skeleton_mage", "count": 3, "text": "Apague magos esqueleto / Snuff out skeleton mages"},
			{"type": "give", "res": {"mushroom": 10, "soul_ember": 3, "gold": 200}, "hunt": "skeleton_mage"}],
		"reward": {"essence": 8}, "gear_reward": ["lunar_helm", "lunar_gloves", "lunar_boots"], "xp": 450,
		"done_text": "Chapéu, braçadeiras e botas. Eles brilham quando você mente. Brincadeira. Quase. / Hat, bracers and boots. They glow when you lie. Just kidding. Mostly."},
	"set_lunar2": {"master": "moon_keeper", "class": "druid", "level": 12, "after": "set_lunar", "title": "O manto que a noite dobrou / The mantle night folded",
		"story": "Falta o manto. As gosmas engoliram os botões e um goblin bruto usa o fecho de colar. Que falta de gosto. / Only the mantle is left. Slimes swallowed the buttons and a goblin brute wears the clasp as a necklace. Such poor taste.",
		"goals": [
			{"type": "kill", "kind": "slime", "count": 6, "text": "Recupere os botões das gosmas / Recover the buttons from slimes"},
			{"type": "give", "res": {"brute_totem": 1, "mushroom": 12, "gold": 300}, "hunt": "goblin_dark"}],
		"reward": {"essence": 12}, "gear_reward": ["lunar_armor", "lunar_legs"], "xp": 560,
		"done_text": "Ficou lindo. Os cogumelos aplaudiram, você só não ouviu. / Lovely. The mushrooms applauded; you just could not hear it."},
	"set_urso": {"master": "beast_keeper", "class": "druid", "level": 10, "title": "Força que espera / Strength that waits",
		"story": "O Urso-Ancião só empresta a cabeça a quem luta como ele: devagar, de frente e sem raiva. Vire urso e mostre. / The Elder Bear lends his head only to those who fight like him: slow, head-on and without anger. Become the bear and show him.",
		"goals": [
			{"type": "kill", "kind": "", "style": "bear", "count": 10, "text": "Vença inimigos na forma de Urso / Defeat enemies in Bear form"},
			{"type": "give", "res": {"hide": 12, "leather": 5, "gold": 200}, "hunt": "boar"}],
		"reward": {"essence": 8}, "gear_reward": ["urso_helm", "urso_gloves", "urso_boots"], "xp": 450,
		"done_text": "Capuz, patas e botas. Ele disse que você ronca. Vindo dele, é elogio. / Hood, paws and boots. He says you snore. From him, that is praise."},
	"set_urso2": {"master": "beast_keeper", "class": "druid", "level": 12, "after": "set_urso", "title": "Inverno por dentro / Winter within",
		"story": "Agora a pele inteira. O Ancião quer ver você aguentar pedra: golem não se vence com pressa. / Now the whole hide. The Elder wants to see you withstand stone: golems are not beaten in haste.",
		"goals": [
			{"type": "kill", "kind": "crystal_golem", "style": "bear", "count": 4, "text": "Vença golens de cristal na forma de Urso / Defeat crystal golems in Bear form"},
			{"type": "give", "res": {"troll_hide": 3, "hide": 14, "gold": 300}}],
		"reward": {"essence": 12}, "gear_reward": ["urso_armor", "urso_legs"], "xp": 560,
		"done_text": "Pesa, não é? É o peso de quem não sai do lugar. / Heavy, right? That is the weight of standing your ground."},
	"set_tigre": {"master": "beast_keeper", "class": "druid", "level": 10, "title": "Passo sem folha / A step without leaves",
		"story": "O Tigre da Clareira ri de quem faz barulho. Cace na pele dele e traga presas de prova. / The Glade Tiger laughs at noisy feet. Hunt in his skin and bring fangs as proof.",
		"goals": [
			{"type": "kill", "kind": "", "style": "tiger", "count": 12, "text": "Vença inimigos na forma de Tigre / Defeat enemies in Tiger form"},
			{"type": "give", "res": {"goblin_fang": 8, "hide": 8, "gold": 200}, "hunt": "goblin"}],
		"reward": {"essence": 8}, "gear_reward": ["tigre_helm", "tigre_gloves", "tigre_boots"], "xp": 450,
		"done_text": "Tiara, garras e botas. As orelhas mexem sozinhas. Finja que é você. / Circlet, claws and boots. The ears move by themselves. Pretend it is you."},
	"set_tigre2": {"master": "beast_keeper", "class": "druid", "level": 12, "after": "set_tigre", "title": "Listras de verdade / True stripes",
		"story": "Falta o respeito dos outros tigres, e ele se pede de igual para igual. / What is missing is the respect of the other tigers, and you must ask as an equal.",
		"goals": [
			{"type": "kill", "kind": "tiger", "style": "tiger", "count": 2, "text": "Enfrente tigres na forma de Tigre / Face tigers in Tiger form"},
			{"type": "give", "res": {"alpha_fang": 2, "hide": 12, "gold": 300}, "hunt": "wolf"}],
		"reward": {"essence": 12}, "gear_reward": ["tigre_armor", "tigre_legs"], "xp": 560,
		"done_text": "Listra não se pinta, se conquista. As suas ficaram ótimas. / Stripes are earned, not painted. Yours turned out great."},
	"set_aguia": {"master": "falconer", "class": "druid", "level": 10, "title": "Vista de cima / The view from above",
		"story": "A águia do cume não gosta de mim, mas perguntou de você. Leve asas velhas de olho alado: ela forra o ninho com elas. / The summit eagle does not like me, but she asked about you. Bring old winged-eye wings: she lines her nest with them.",
		"goals": [
			{"type": "visit", "pos": Vector3(30, 0, -178), "radius": 16.0, "text": "Suba a estrada norte até a Passagem Gélida / Climb the north road toward the Icy Pass"},
			{"type": "kill", "kind": "zoifly", "count": 5, "text": "Limpe o céu dos olhos alados / Clear the winged eyes from the sky"},
			{"type": "give", "res": {"bat_wing": 8, "leather": 5, "gold": 200}, "hunt": "zoifly"}],
		"reward": {"essence": 8}, "gear_reward": ["aguia_helm", "aguia_gloves", "aguia_boots"], "xp": 450,
		"done_text": "Cocar, braçadeiras e garras. Ela escolheu cada pena. Reclamando, mas escolheu. / Headdress, bracers and talons. She chose every feather. Complaining, but she chose."},
	"set_aguia2": {"master": "falconer", "class": "druid", "level": 12, "after": "set_aguia", "title": "Voo inteiro / Full flight",
		"story": "Ela quer ver você caçar do alto. Vire águia, voe e volte com as asas inteiras. / She wants to see you hunt from above. Become the eagle, fly and return with whole wings.",
		"goals": [
			{"type": "kill", "kind": "", "style": "eagle", "count": 8, "text": "Vença inimigos na forma de Águia / Defeat enemies in Eagle form"},
			{"type": "visit", "pos": Vector3(104, 0, 314), "radius": 18.0, "text": "Pouse no Mirante dos Rochedos / Land at the Cliff Overlook"},
			{"type": "give", "res": {"eyeball_lens": 2, "bat_wing": 8, "gold": 300}, "hunt": "zoifly"}],
		"reward": {"essence": 12}, "gear_reward": ["aguia_armor", "aguia_legs"], "xp": 560,
		"done_text": "Ela te deu as penas do peito. A mim ela só deu bicada. / She gave you her breast feathers. All I ever got was a peck."},
	"set_golfinho": {"master": "tide_hunter", "class": "druid", "level": 10, "title": "Quem canta na enseada / Who sings in the cove",
		"story": "Os golfinhos cantam o seu nome desde ontem. Eles erram a letra, mas a intenção é boa. Nade até a ilha e escute. / The dolphins have been singing your name since yesterday. They get the words wrong, but they mean well. Swim to the island and listen.",
		"goals": [
			{"type": "visit", "pos": Vector3(78, 0, 394), "radius": 26.0, "text": "Nade até a Ilha dos Náufragos / Swim to Castaway Island"},
			{"type": "kill", "kind": "marsh_toad", "count": 4, "text": "Tire sapos-espinho da água / Clear thorn toads from the water"},
			{"type": "give", "res": {"bog_hide": 6, "crystal": 4, "gold": 200}, "hunt": "marsh_toad"}],
		"reward": {"essence": 8}, "gear_reward": ["golfinho_helm", "golfinho_gloves", "golfinho_boots"], "xp": 450,
		"done_text": "Capuz, nadadeiras e botas. Sorria: o capuz sorri por você, mas ajuda. / Hood, fins and boots. Smile: the hood smiles for you, but it helps."},
	"set_golfinho2": {"master": "tide_hunter", "class": "druid", "level": 12, "after": "set_golfinho", "title": "Maré que leva e traz / The tide that takes and returns",
		"story": "Para o manto, dê a volta na costa como eles fazem: enseada, mirante e casa. / For the mantle, circle the coast as they do: cove, overlook and home.",
		"goals": [
			{"type": "visit", "pos": Vector3(-162, 0, 314), "radius": 18.0, "text": "Vá à Enseada do Naufrágio / Reach Shipwreck Cove"},
			{"type": "visit", "pos": Vector3(104, 0, 314), "radius": 18.0, "text": "Vá ao Mirante dos Rochedos / Reach the Cliff Overlook"},
			{"type": "give", "res": {"marsh_amber": 1, "bog_hide": 8, "gold": 300}, "hunt": "marsh_toad"}],
		"reward": {"essence": 12}, "gear_reward": ["golfinho_armor", "golfinho_legs"], "xp": 560,
		"done_text": "A espuma da barra é de verdade. Não pergunte como. / The foam on the hem is real. Do not ask how."},
	# --- Coleções de armas: Maré no porto, Jade com os mestres, Fênix e Eclipse na neve ---------
	"arma_mare_guard": {"master": "tide_hunter", "class": "guardian", "level": 10, "title": "O mar corta de volta / The sea cuts back",
		"story": "Achei uma lâmina presa no coral, e o coral não quis soltar. Limpe os sapos, traga cristal e couro do brejo, que eu refaço o fio. / I found a blade caught in coral, and the coral would not let go. Clear the toads, bring crystal and bog hide, and I will remake the edge.",
		"goals": [
			{"type": "visit", "pos": Vector3(112, 0, 314), "radius": 18.0, "text": "Leia a maré no Mirante dos Rochedos / Read the tide at the Cliff Overlook"},
			{"type": "kill", "kind": "marsh_toad", "count": 5, "text": "Tire sapos-espinho de cima dos corais / Clear thorn toads off the coral"},
			{"type": "give", "res": {"crystal": 5, "bog_hide": 5, "gold": 240}, "hunt": "marsh_toad"}],
		"reward": {"essence": 8}, "weapon_reward": {"guardian": "tide_blade"}, "xp": 300,
		"done_text": "Lâmina da Ressaca. Ela puxa antes de bater, igual à onda. / The Undertow Blade. It pulls before it strikes, like a wave."},
	"arma_mare_arc": {"master": "tide_hunter", "class": "arcanist", "level": 10, "title": "Pérola do tamanho de um punho / A pearl the size of a fist",
		"story": "A ostra era do tamanho de um barril e mordia. A pérola eu tenho. Falta o cajado, e nisso você me ajuda. / The oyster was the size of a barrel, and it bit. I have the pearl. The staff is missing, and that is where you help.",
		"goals": [
			{"type": "visit", "pos": Vector3(112, 0, 314), "radius": 18.0, "text": "Leia a maré no Mirante dos Rochedos / Read the tide at the Cliff Overlook"},
			{"type": "kill", "kind": "marsh_toad", "count": 5, "text": "Tire sapos-espinho de cima dos corais / Clear thorn toads off the coral"},
			{"type": "give", "res": {"crystal": 5, "bog_hide": 5, "gold": 240}, "hunt": "marsh_toad"}],
		"reward": {"essence": 8}, "weapon_reward": {"arcanist": "tide_staff", "necromancer": "tide_staff"}, "xp": 300,
		"done_text": "Cajado da Pérola. Se ouvir o mar dentro dele, é normal. Se ele responder, me avise. / The Pearl Staff. Hearing the sea in it is normal. If it answers, tell me."},
	"arma_mare_ranger": {"master": "tide_hunter", "class": "ranger", "level": 10, "title": "Coral que verga / Coral that bends",
		"story": "Todo mundo diz que coral quebra. Quebra na mão de quem tem pressa. Traga o que eu peço e eu mostro como ele verga. / Everyone says coral breaks. It breaks for those in a hurry. Bring what I ask and I will show you how it bends.",
		"goals": [
			{"type": "visit", "pos": Vector3(112, 0, 314), "radius": 18.0, "text": "Leia a maré no Mirante dos Rochedos / Read the tide at the Cliff Overlook"},
			{"type": "kill", "kind": "marsh_toad", "count": 5, "text": "Tire sapos-espinho de cima dos corais / Clear thorn toads off the coral"},
			{"type": "give", "res": {"crystal": 5, "bog_hide": 5, "gold": 240}, "hunt": "marsh_toad"}],
		"reward": {"essence": 8}, "weapon_reward": {"ranger": "tide_bow"}, "xp": 300,
		"done_text": "Arco de Coral. Não deixe secar no sol, ele fica de mau humor. / The Coral Bow. Do not let it dry in the sun; it sulks."},
	"arma_jade_guard": {"master": "master_guardian", "class": "guardian", "level": 11, "title": "A flor que corta / The flower that cuts",
		"story": "Riram da minha primeira espada porque tinha uma flor no cabo. Riram uma vez só. Traga jade dos golens e eu faço a sua. / They laughed at my first sword because it had a flower on the hilt. They laughed once. Bring jade from the golems and I will make yours.",
		"goals": [
			{"type": "visit", "pos": Vector3(-118, 0, -100), "radius": 12.0, "text": "Colha o orvalho no Anel das Fadas / Gather the dew at the Fairy Ring"},
			{"type": "kill", "kind": "crystal_golem", "count": 4, "text": "Parta golens de cristal até achar jade / Shatter crystal golems until you find jade"},
			{"type": "give", "res": {"marsh_amber": 1, "crystal": 6, "gold": 280}, "hunt": "crystal_golem"}],
		"reward": {"essence": 10}, "weapon_reward": {"guardian": "jade_blade"}, "xp": 340,
		"done_text": "Espada da Magnólia. Se alguém rir, deixe. Vai ser a última distração dele. / The Magnolia Sword. If anyone laughs, let them. It will be their last distraction."},
	"arma_jade_arc": {"master": "master_arcanist", "class": "arcanist", "level": 11, "title": "Uma gota que não cai / A drop that never falls",
		"story": "Há uma gota de orvalho no Anel das Fadas que não cai há cem anos. Quero saber por quê. Você vai querer usar. / There is a dewdrop at the Fairy Ring that has not fallen in a hundred years. I want to know why. You will want to wield it.",
		"goals": [
			{"type": "visit", "pos": Vector3(-118, 0, -100), "radius": 12.0, "text": "Colha o orvalho no Anel das Fadas / Gather the dew at the Fairy Ring"},
			{"type": "kill", "kind": "crystal_golem", "count": 4, "text": "Parta golens de cristal até achar jade / Shatter crystal golems until you find jade"},
			{"type": "give", "res": {"marsh_amber": 1, "crystal": 6, "gold": 280}, "hunt": "crystal_golem"}],
		"reward": {"essence": 10}, "weapon_reward": {"arcanist": "jade_staff", "necromancer": "jade_staff"}, "xp": 340,
		"done_text": "Cajado do Orvalho. A gota escolheu ficar com você. Eu tentei, ela me molhou. / The Dewdrop Staff. The drop chose you. I tried; it got me wet."},
	"arma_jade_ranger": {"master": "master_ranger", "class": "ranger", "level": 11, "title": "Arco que cresce / A growing bow",
		"story": "Eu trabalho com metal, mas esse arco brotou na minha bancada. Traga jade antes que ele crie raiz no chão. / I work with metal, but this bow sprouted on my bench. Bring jade before it takes root in the floor.",
		"goals": [
			{"type": "visit", "pos": Vector3(-118, 0, -100), "radius": 12.0, "text": "Colha o orvalho no Anel das Fadas / Gather the dew at the Fairy Ring"},
			{"type": "kill", "kind": "crystal_golem", "count": 4, "text": "Parta golens de cristal até achar jade / Shatter crystal golems until you find jade"},
			{"type": "give", "res": {"marsh_amber": 1, "crystal": 6, "gold": 280}, "hunt": "crystal_golem"}],
		"reward": {"essence": 10}, "weapon_reward": {"ranger": "jade_bow"}, "xp": 340,
		"done_text": "Arco das Trepadeiras. Pode regar uma vez por semana. Estou falando sério. / The Vine Bow. Water it once a week. I am serious."},
	"arma_fenix_guard": {"master": "snow_armorer", "class": "guardian", "level": 13, "title": "Fogo para quem tem frio / Fire for the cold",
		"story": "Aqui o aço racha de frio. Só um metal aguenta: o que já pegou fogo e voltou. Traga ferrões ainda quentes e abra caminho até a forja. / Steel cracks in this cold. Only one metal lasts: the kind that burned and came back. Bring stingers still hot and clear the way to the forge.",
		"goals": [
			{"type": "kill", "kind": "frost_elemental", "count": 3, "text": "Apague elementais de gelo / Put out ice elementals"},
			{"type": "kill", "kind": "frost_bear", "count": 2, "text": "Afaste ursos polares da trilha / Drive polar bears off the trail"},
			{"type": "give", "res": {"molten_stinger": 4, "iron": 8, "gold": 380}, "hunt": "scorpion_fox"}],
		"reward": {"essence": 12}, "weapon_reward": {"guardian": "phoenix_blade"}, "xp": 400,
		"done_text": "Sabre da Fênix. É a única lâmina daqui que derrete a própria bainha. / The Phoenix Saber. The only blade around here that melts its own sheath."},
	"arma_fenix_arc": {"master": "snow_armorer", "class": "arcanist", "level": 13, "title": "A brasa que volta / The returning ember",
		"story": "Três vezes apaguei esta brasa na neve, e três vezes ela acendeu. Ela quer um cajado, e eu quero parar de queimar a mão. / Three times I put this ember out in the snow, and three times it lit again. It wants a staff, and I want to stop burning my hand.",
		"goals": [
			{"type": "kill", "kind": "frost_elemental", "count": 3, "text": "Apague elementais de gelo / Put out ice elementals"},
			{"type": "kill", "kind": "frost_bear", "count": 2, "text": "Afaste ursos polares da trilha / Drive polar bears off the trail"},
			{"type": "give", "res": {"molten_stinger": 4, "iron": 8, "gold": 380}, "hunt": "scorpion_fox"}],
		"reward": {"essence": 12}, "weapon_reward": {"arcanist": "phoenix_staff", "necromancer": "phoenix_staff"}, "xp": 400,
		"done_text": "Cajado do Renascimento. Se ele apagar, conte até três. / The Rebirth Staff. If it goes out, count to three."},
	"arma_fenix_ranger": {"master": "snow_armorer", "class": "ranger", "level": 13, "title": "Duas asas e uma corda / Two wings and a string",
		"story": "Uma ave de fogo cruzou o céu e deixou cair duas penas. A neve em volta sumiu. Ajude e eu junto as duas em um arco. / A bird of fire crossed the sky and dropped two feathers. The snow around them vanished. Help me and I will join them into a bow.",
		"goals": [
			{"type": "kill", "kind": "frost_elemental", "count": 3, "text": "Apague elementais de gelo / Put out ice elementals"},
			{"type": "kill", "kind": "frost_bear", "count": 2, "text": "Afaste ursos polares da trilha / Drive polar bears off the trail"},
			{"type": "give", "res": {"molten_stinger": 4, "iron": 8, "gold": 380}, "hunt": "scorpion_fox"}],
		"reward": {"essence": 12}, "weapon_reward": {"ranger": "phoenix_bow"}, "xp": 400,
		"done_text": "Arco das Asas de Fogo. Atire de longe, ou vai precisar de sobrancelha nova. / The Firewing Bow. Shoot from afar, or you will need new eyebrows."},
	"arma_eclipse_guard": {"master": "snow_armorer", "class": "guardian", "level": 15, "after": "arma_fenix_guard", "title": "O dia que virou noite / The day that turned to night",
		"story": "Quando a sombra cobre a aurora, o aço muda de cor. Dura o tempo de uma martelada. Vá ao Santuário e traga o que caiu das fendas. / When the shadow covers the aurora, steel changes color. It lasts one hammer blow. Go to the Sanctuary and bring what fell from the rifts.",
		"goals": [
			{"type": "visit", "pos": Vector3(-58, 0, -964), "radius": 14.0, "text": "Espere a sombra no Santuário da Aurora / Await the shadow at the Aurora Sanctuary"},
			{"type": "kill", "kind": "frost_owl", "count": 4, "text": "Derrube corujas das neves / Bring down snowy owls"},
			{"type": "kill", "kind": "frost_yeti", "count": 1, "text": "Vença o Yeti nos Picos de Gelo / Defeat the Yeti at the Ice Peaks"},
			{"type": "give", "res": {"rift_shard": 2, "living_ice": 4, "gold": 480}, "hunt": "frost_elemental"}],
		"reward": {"essence": 14}, "weapon_reward": {"guardian": "eclipse_blade"}, "xp": 450,
		"done_text": "Espada do Eclipse. Forjei no escuro, então desculpe se estiver bonita demais. / The Eclipse Sword. I forged it in the dark, so forgive me if it is too pretty."},
	"arma_eclipse_arc": {"master": "snow_armorer", "class": "arcanist", "level": 15, "after": "arma_fenix_arc", "title": "Coisas que giram / Things that spin",
		"story": "Deixei três cristais na bancada e de manhã eles estavam rodando um em volta do outro. Preciso de um cajado para segurar isso. E de você. / I left three crystals on the bench, and by morning they were circling each other. I need a staff to hold that. And you.",
		"goals": [
			{"type": "visit", "pos": Vector3(-58, 0, -964), "radius": 14.0, "text": "Espere a sombra no Santuário da Aurora / Await the shadow at the Aurora Sanctuary"},
			{"type": "kill", "kind": "frost_owl", "count": 4, "text": "Derrube corujas das neves / Bring down snowy owls"},
			{"type": "kill", "kind": "frost_yeti", "count": 1, "text": "Vença o Yeti nos Picos de Gelo / Defeat the Yeti at the Ice Peaks"},
			{"type": "give", "res": {"rift_shard": 2, "living_ice": 4, "gold": 480}, "hunt": "frost_elemental"}],
		"reward": {"essence": 14}, "weapon_reward": {"arcanist": "eclipse_staff", "necromancer": "eclipse_staff"}, "xp": 450,
		"done_text": "Cajado das Órbitas. Não olhe por muito tempo, o Bramo olhou e caiu do banco. / The Orbital Staff. Do not stare too long; Bramo did and fell off the bench."},
	"arma_eclipse_ranger": {"master": "snow_armorer", "class": "ranger", "level": 15, "after": "arma_fenix_ranger", "title": "Pontaria de estrela / Starry aim",
		"story": "Estrela cadente não erra: ela só não avisa onde vai cair. Quero um arco com essa confiança. / A falling star never misses; it just does not say where it will land. I want a bow with that confidence.",
		"goals": [
			{"type": "visit", "pos": Vector3(-58, 0, -964), "radius": 14.0, "text": "Espere a sombra no Santuário da Aurora / Await the shadow at the Aurora Sanctuary"},
			{"type": "kill", "kind": "frost_owl", "count": 4, "text": "Derrube corujas das neves / Bring down snowy owls"},
			{"type": "kill", "kind": "frost_yeti", "count": 1, "text": "Vença o Yeti nos Picos de Gelo / Defeat the Yeti at the Ice Peaks"},
			{"type": "give", "res": {"rift_shard": 2, "living_ice": 4, "gold": 480}, "hunt": "frost_elemental"}],
		"reward": {"essence": 14}, "weapon_reward": {"ranger": "eclipse_bow"}, "xp": 450,
		"done_text": "Arco Estelar. Faça um pedido antes de soltar a corda. / The Star Bow. Make a wish before you release."},
	"arma_garras_druid": {"master": "snow_armorer", "class": "druid", "level": 13, "title": "Unha de dragão / Dragon nails",
		"story": "Arma de Druida eu nunca fiz, mas garra de dragão eu já arranquei do telhado. Me ajude com as feras e eu ajusto o par na sua mão. / I have never made a Druid's weapon, but I have pulled dragon claws out of a roof. Help me with the beasts and I will fit the pair to your hands.",
		"goals": [
			{"type": "kill", "kind": "frost_sabertooth", "count": 2, "text": "Vença tigres dente de sabre / Defeat sabertooth tigers"},
			{"type": "kill", "kind": "frost_bear", "count": 2, "text": "Afaste ursos polares da trilha / Drive polar bears off the trail"},
			{"type": "give", "res": {"molten_stinger": 3, "iron": 8, "gold": 380}, "hunt": "scorpion_fox"}],
		"reward": {"essence": 12}, "weapon_reward": {"druid": "dragon_claws"}, "xp": 400,
		"done_text": "Garras do Dragão. Cuidado ao coçar o nariz. / The Dragon Claws. Careful when scratching your nose."},
}


# --- Registro do personagem ---------------------------------------------------------

## Registro limpo. "veteran" = personagem já salvo: os estilos que ele usava continuam dele.
static func clean(class_id: String, raw: Variant, style: String, bars: Variant, veteran: bool) -> Dictionary:
	var out := {"styles": [], "quests": {}}
	var valid: Array = GameData.CLASS_STYLES.get(class_id, [])
	var known: Array = []
	if class_id == "arcanist":
		known.append_array(valid)     # elementos são livres: só custam essência na fogueira
	elif not valid.is_empty():
		known.append(valid[0])
	if veteran:
		known.append(style)
	if veteran and bars is Dictionary:
		known.append_array((bars as Dictionary).keys())
	if raw is Dictionary:
		if raw.get("styles") is Array:
			known.append_array(raw["styles"])
		if raw.get("quests") is Dictionary:
			for id: Variant in raw["quests"]:
				var saved: Variant = raw["quests"][id]
				if not saved is Dictionary or not QUESTS.has(str(id)) or not for_class(str(id), class_id):
					continue
				var goals: Array = QUESTS[str(id)]["goals"]
				var counts := {}
				if saved.get("n") is Dictionary:
					for i in goals.size():
						var got: Variant = saved["n"].get(str(i), 0)
						if (got is int or got is float) and int(got) > 0:
							counts[str(i)] = mini(int(got), int(goals[i].get("count", 1)))
				out["quests"][str(id)] = {"stage": 3 if int(saved.get("stage", 1)) == 3 else 1, "n": counts}
	for entry: Variant in known:
		if valid.has(entry) and not out["styles"].has(entry):
			out["styles"].append(entry)
	return out


static func record(director: Node, peer: int) -> Dictionary:
	return (director.get("progress") as Dictionary).get(peer, {}).get("mastery", {})


static func class_of(id: String) -> String:
	return str(QUESTS[id].get("class", MASTERS[QUESTS[id]["master"]]["class"]))


## Algumas missões de armas atendem mais de uma classe. As provas de elemento
## continuam exclusivas do Arcanista, mesmo quando dão um cajado.
static func for_class(id: String, class_id: String) -> bool:
	return class_of(id) == class_id or QUESTS[id].get("weapon_reward", {}).has(class_id)


## Se esta pessoa tem alguma missão para a classe (decide entre as falas "greeting" e "other").
static func serves(master: String, class_id: String) -> bool:
	return quests_of(master).any(func(id: String) -> bool: return for_class(id, class_id))


static func has_style(director: Node, peer: int, style: String) -> bool:
	return (record(director, peer).get("styles", []) as Array).has(style)


## "" quando já sabe; senão, com quem aprender.
static func style_problem(director: Node, peer: int, style: String) -> String:
	if has_style(director, peer, style):
		return ""
	for id: String in QUESTS:
		if QUESTS[id].get("style", "") == style:
			var master: Dictionary = MASTERS[QUESTS[id]["master"]]
			return "Aprenda com %s, %s da vila / Learn it from %s, %s" % [_short(master["name"], 0), master["place"], _short(master["name"], 1), master["place_en"]]
	return ""


## Só o nome do mestre, sem o título depois da vírgula. side: 0 = português, 1 = inglês.
static func _short(bilingual: String, side: int) -> String:
	return bilingual.get_slice(" / ", side).get_slice(",", 0)


# --- Situação das missões -------------------------------------------------------------

static func _state(director: Node, peer: int, id: String) -> Dictionary:
	return (record(director, peer).get("quests", {}) as Dictionary).get(id, {})


static func _finished(director: Node, peer: int, id: String) -> bool:
	return int(_state(director, peer, id).get("stage", 0)) == 3


## A missão existe para este personagem (classe certa, a anterior feita, estilo ainda não sabido).
static func offered(director: Node, peer: int, id: String) -> bool:
	if not for_class(id, str(director.call("player_class", peer))):
		return false
	if not _state(director, peer, id).is_empty():
		return true
	var q: Dictionary = QUESTS[id]
	if q.has("style") and has_style(director, peer, q["style"]):
		return false
	if q.has("after") and not _finished(director, peer, q["after"]):
		# quem já sabia o estilo antes de existir a missão não fica preso a ela
		return has_style(director, peer, QUESTS[q["after"]].get("style", ""))
	if q.has("after_any"):
		return (q["after_any"] as Array).any(func(other: String) -> bool: return _finished(director, peer, other))
	return true


## -1 não existe para ele, 0 pode aceitar, 1 em andamento, 2 pronta para entregar, 3 concluída.
static func stage(director: Node, peer: int, id: String) -> int:
	if not offered(director, peer, id):
		return -1
	var at := int(_state(director, peer, id).get("stage", 0))
	if at != 1:
		return at
	for i in (QUESTS[id]["goals"] as Array).size():
		var p := goal_progress(director, peer, id, i)
		if int(p[0]) < int(p[1]):
			return 1
	return 2


## Por que ainda não dá para aceitar; "" quando dá.
static func accept_problem(director: Node, peer: int, id: String) -> String:
	var need := int(QUESTS[id]["level"])
	return "" if int(director.call("level_of", peer)) >= need else "Volte no nível %d / Return at level %d" % [need, need]


## [feito, preciso] de um objetivo.
static func goal_progress(director: Node, peer: int, id: String, index: int) -> Array:
	var goal: Dictionary = QUESTS[id]["goals"][index]
	match goal["type"]:
		"give":
			var have := 0
			var total := 0
			for res: String in goal["res"]:
				total += int(goal["res"][res])
				have += mini(int(director.get("stash").get(res, 0)), int(goal["res"][res]))
			return [have, total]
		"craft":
			return [int(bool(director.call("owns_gear", peer, goal["item"]))), 1]
	var need := int(goal.get("count", 1))
	return [mini(int((_state(director, peer, id).get("n", {}) as Dictionary).get(str(index), 0)), need), need]


## Uma linha por objetivo: [texto nas duas línguas, feito, preciso].
static func goal_lines(director: Node, peer: int, id: String) -> Array:
	var out: Array = []
	var goals: Array = QUESTS[id]["goals"]
	for i in goals.size():
		var goal: Dictionary = goals[i]
		var p := goal_progress(director, peer, id, i)
		match goal["type"]:
			"give":
				for res: String in goal["res"]:
					var need := int(goal["res"][res])
					var label := str(GameData.RESOURCES[res]["name"]).split(" / ")
					out.append(["Leve %s / Bring %s" % [label[0].to_lower(), label[-1].to_lower()], mini(int(director.get("stash").get(res, 0)), need), need])
			"fetch":
				var item := str(goal["item"]).split(" / ")
				out.append(["Pegue com %s: %s / Get from %s: %s" % [goal["who"], item[0].to_lower(), goal["who"], item[-1].to_lower()], p[0], p[1]])
			_:
				out.append([goal["text"], p[0], p[1]])
	return out


## Encomendas que esta pessoa tem para o jogador agora: [[missão, índice do objetivo]].
static func parcels(director: Node, peer: int, source: String) -> Array:
	var out: Array = []
	for id: String in QUESTS:
		if stage(director, peer, id) != 1:
			continue
		var goals: Array = QUESTS[id]["goals"]
		for i in goals.size():
			if goals[i]["type"] == "fetch" and goals[i]["from"] == source and int(goal_progress(director, peer, id, i)[0]) == 0:
				out.append([id, i])
	return out


static func quests_of(master: String) -> Array:
	return QUESTS.keys().filter(func(id: String) -> bool: return QUESTS[id]["master"] == master)


## "ready", "new", "active" ou "" para o sinal sobre a cabeça do mestre.
static func marker(director: Node, peer: int, master: String) -> String:
	var best := ""
	for id: String in quests_of(master):
		match stage(director, peer, id):
			2:
				return "ready"
			0:
				if accept_problem(director, peer, id).is_empty():
					best = "new"
			1:
				if best.is_empty():
					best = "active"
	return best


# --- Só no anfitrião --------------------------------------------------------------------

static func _add(director: Node, peer: int, id: String, index: int) -> void:
	var counts: Dictionary = _state(director, peer, id)["n"]
	counts[str(index)] = int(counts.get(str(index), 0)) + 1
	director.set("_dirty", true)
	if stage(director, peer, id) == 2:
		var master := str(MASTERS[QUESTS[id]["master"]]["name"])
		director.rpc_id(peer, "_rpc_event", "victory", "Objetivos cumpridos. Volte e fale com %s. / Objectives done. Return to %s." % [_short(master, 0), _short(master, 1)])


static func accept(director: Node, peer: int, id: String) -> void:
	if stage(director, peer, id) != 0 or not accept_problem(director, peer, id).is_empty():
		return
	record(director, peer)["quests"][id] = {"stage": 1, "n": {}}
	var title := str(QUESTS[id]["title"]).split(" / ")
	director.rpc_id(peer, "_rpc_event", "warning", "Nova missão: %s / New quest: %s" % [title[0], title[-1]])
	director.set("_dirty", true)


static func abandon(director: Node, peer: int, id: String) -> void:
	if stage(director, peer, id) in [1, 2]:
		record(director, peer)["quests"].erase(id)
		director.set("_dirty", true)


static func fetch(director: Node, peer: int, id: String, source: String) -> void:
	for parcel: Array in parcels(director, peer, source):
		if parcel[0] != id:
			continue
		var goal: Dictionary = QUESTS[id]["goals"][parcel[1]]
		if not director.call("can_afford", goal["cost"]):
			return
		director.call("_pay", goal["cost"])
		var label := str(goal["item"]).split(" / ")
		director.rpc_id(peer, "_rpc_event", "trade", "Você recebeu: %s / Received: %s" % [label[0], label[-1]])
		_add(director, peer, id, parcel[1])
		return


static func on_kill(director: Node, kind: String, at: Vector3, only: Array = []) -> void:
	for peer: int in (only if Online.serving else (director.get("progress") as Dictionary).keys()):
		if Online.serving:
			director.set("_actor", peer)
		var player: Node3D = director.call("player_for_peer", peer)
		if player == null or (at.is_finite() and player.global_position.distance_to(at) > KILL_SHARE):
			continue
		for id: String in record(director, peer).get("quests", {}).keys():
			if stage(director, peer, id) != 1:
				continue
			var goals: Array = QUESTS[id]["goals"]
			for i in goals.size():
				var goal: Dictionary = goals[i]
				if goal["type"] != "kill" or not _kind_fits(goal["kind"], kind) or not _style_fits(director, peer, goal.get("style", "")):
					continue
				var p := goal_progress(director, peer, id, i)
				if int(p[0]) < int(p[1]):
					_add(director, peer, id, i)
	if Online.serving:
		director.set("_actor", 0)


static func _kind_fits(wanted: String, kind: String) -> bool:
	return wanted.is_empty() or wanted == kind or (wanted == "goblin" and kind == "goblin_dark")


## "proven" = o elemento de qualquer prova de Nerissa já concluída ("element" da missão).
static func _style_fits(director: Node, peer: int, wanted: String) -> bool:
	if wanted.is_empty():
		return true
	var now := str(director.call("style_of", peer))
	if wanted == "beast":
		return GameData.DruidData.is_form(now)
	if wanted == "primal_beast":
		return GameData.DruidData.is_primal_form(now)
	if wanted != "proven":
		return now == wanted
	for id: String in QUESTS:
		if QUESTS[id].get("element", "") == now and _finished(director, peer, id):
			return true
	return false


static func check_visits(director: Node) -> void:
	for peer: int in (director.get("progress") as Dictionary).keys():
		if Online.serving:
			director.set("_actor", peer)
		var player: Node3D = director.call("player_for_peer", peer)
		if player == null or not player.call("is_alive"):
			continue
		for id: String in record(director, peer).get("quests", {}).keys():
			var goals: Array = QUESTS[id]["goals"]
			for i in goals.size():
				if goals[i]["type"] != "visit" or stage(director, peer, id) != 1 or int(goal_progress(director, peer, id, i)[0]) > 0:
					continue
				var pos: Vector3 = goals[i]["pos"]
				if Vector2(player.global_position.x - pos.x, player.global_position.z - pos.z).length() <= float(goals[i]["radius"]):
					var text := str(goals[i]["text"]).split(" / ")
					director.rpc_id(peer, "_rpc_event", "built", "Feito: %s / Done: %s" % [text[0], text[-1]])
					_add(director, peer, id, i)
	if Online.serving:
		director.set("_actor", 0)


## `pick`: a pedra escolhida, nas missões "stone": "pick"; sem uma escolha válida, nada é entregue.
static func deliver(director: Node, peer: int, id: String, at: Vector3, pick := "") -> void:
	if stage(director, peer, id) != 2:
		return
	var q: Dictionary = QUESTS[id]
	var stone := ""
	if q.has("stone"):
		var owned: Array = director.call("stones_of", peer)
		stone = pick if q["stone"] == "pick" else Stones.missing(owned)
		if q["stone"] == "pick" and (not Stones.STONES.has(stone) or owned.has(stone)):
			return
	for goal: Dictionary in q["goals"]:
		if goal["type"] == "give":
			director.call("_pay", goal["res"])
	record(director, peer)["quests"][id] = {"stage": 3, "n": {}}
	var title := str(q["title"]).split(" / ")
	director.rpc_id(peer, "_rpc_event", "victory", "Missão concluída: %s / Quest complete: %s" % [title[0], title[-1]])
	if q.has("style"):
		director.call("learn_style", peer, q["style"])
		var style := str(GameData.STYLE_INFO[q["style"]]["name"]).split(" / ")
		director.rpc_id(peer, "_rpc_event", "levelup", "Estilo aprendido: %s! / Style learned: %s!" % [style[0], style[-1]])
	director.get("quests").call("pay_reward", q["reward"], director, at, 2.0)
	if not stone.is_empty() and director.call("give_stone", peer, stone):
		var called := str(Stones.STONES[stone]["name"]).split(" / ")
		director.rpc_id(peer, "_rpc_event", "levelup", "Você recebeu: %s! / Received: %s!" % [called[0], called[-1]])
	var item := str(q.get("weapon_reward", {}).get(director.call("player_class", peer), ""))
	if not item.is_empty():
		director.call("take_weapon", peer, item, at + Vector3(0, 2.4, 0))
	if q.has("gear_reward"):
		_give_pieces(director, peer, q["gear_reward"], at)
	director.call("grant_xp", int(q["xp"]))
	director.set("_dirty", true)
	if director.get("autosave"):
		director.call("save_character", peer)


## Peças de set com um aviso só; as repetidas viram ouro, como as armas.
static func _give_pieces(director: Node, peer: int, items: Array, at: Vector3) -> void:
	var fresh: Array = []
	for item: String in items:
		if director.call("owns_gear", peer, item):
			director.call("add_resource", "gold", GameData.WEAPON_REPEAT_GOLD * int(GameData.RECIPES[item].get("tier", 1)), at)
		else:
			director.call("award_gear", peer, item)
			fresh.append(item)
	if fresh.is_empty():
		return
	var called := str(GameData.SETS[GameData.RECIPES[fresh[0]]["set"]]["name"]).split(" / ")
	director.rpc_id(peer, "_rpc_event", "levelup", "Set %s: %d peças na mochila (I)! / %s set: %d pieces in your backpack (I)!" % [called[0], fresh.size(), called[-1], fresh.size()])


# --- Mapa ---------------------------------------------------------------------------------

## Para onde ir agora: a missão acompanhada ou, sem ela, a primeira em andamento. INF = nada.
static func target(director: Node, peer: int, tree: SceneTree) -> Vector3:
	var ids: Array = [str((director.get("progress") as Dictionary).get(peer, {}).get("tracked_quest", ""))]
	ids.append_array(record(director, peer).get("quests", {}).keys())
	for id: String in ids:
		if QUESTS.has(id):
			var at := place(director, peer, tree, id)
			if at.is_finite():
				return at
	return Vector3.INF


## Próximo lugar de uma missão específica.
static func place(director: Node, peer: int, tree: SceneTree, id: String) -> Vector3:
	match stage(director, peer, id):
		2:
			return _contact(tree, QUESTS[id]["master"])
		1:
			var goals: Array = QUESTS[id]["goals"]
			for i in goals.size():
				var p := goal_progress(director, peer, id, i)
				if int(p[0]) >= int(p[1]):
					continue
				var at := _goal_place(director, peer, goals[i], tree)
				if at.is_finite():
					return at
	return Vector3.INF


static func _goal_place(director: Node, peer: int, goal: Dictionary, tree: SceneTree) -> Vector3:
	match goal["type"]:
		"visit":
			return goal["pos"]
		"fetch":
			return _contact(tree, goal["from"])
		"craft":
			return _contact(tree, "blacksmith")
	var kind := str(goal.get("hunt", goal.get("kind", "")))
	var player: Node3D = director.call("player_for_peer", peer)
	if kind.is_empty() or player == null:
		return Vector3.INF
	var night := str(director.get("phase")) == "night"
	var best := Vector3.INF
	for spot: Dictionary in GameData.WILD_ENCOUNTERS:
		if spot["kind"] == kind and (night or not spot["at_night"]):
			if not best.is_finite() or player.global_position.distance_to(spot["pos"]) < player.global_position.distance_to(best):
				best = spot["pos"]
	return best


static func _contact(tree: SceneTree, contact: String) -> Vector3:
	var hidden := Vector3.INF     # o rei tem dois corpos (pátio de dia, trono à noite): vale o que se vê
	for node: Node in tree.get_nodes_in_group("journal_contacts"):
		if contact in [str(node.get_meta("contact", "")), str(node.get_meta("post", "-"))]:
			if (node as Node3D).visible:
				return (node as Node3D).global_position
			hidden = (node as Node3D).global_position
	return hidden
