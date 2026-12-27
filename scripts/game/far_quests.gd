extends RefCounted
## Histórias dos seis lugares novos: missões com coisas para achar ("finds") e textos
## soltos pelo mundo (LORE: placas, túmulos, cartas). Só dados; quem guarda o avanço é
## quests.gd, quem desenha cada objeto é far_find.gd e quem põe tudo no mundo é far_people.gd.
##
## Cada achado: at (x, z), up = altura acima do chão (ou "y" absoluto, em tablado),
## model, do = verbo do aviso, name, found = aviso curto, read = texto que abre para ler.
## "ordered": um de cada vez, na ordem; senão, em qualquer ordem.

## A que distância uma coisa procurada se mostra: o "?" em cima dela e a marca nos mapas.
const REVEAL := 12.0
const DesertStory = preload("res://scripts/game/desert_story.gd")


## O jogador desta tela está perto o bastante para enxergar o "?" de `node`?
static func close_by(node: Node3D) -> bool:
	for player: Node in node.get_tree().get_nodes_in_group("players"):
		if player is Node3D and player.is_multiplayer_authority():
			var gap := (player as Node3D).global_position - node.global_position
			return Vector2(gap.x, gap.z).length() <= REVEAL
	return false


const MIST_CANDLES := {
	"npc": "Irmã Benta, guardiã das velas / Sister Benta, candle keeper", "region": "Bosque das Brumas",
	"title": "Três luzes na bruma / Three lights in the mist",
	"story": "Cada lanterna do bosque guia alguém que se perdeu. Três se apagaram e já ouço passos rodando em círculos. Acenda a do leste, perto das lajes, a do outro lado da ponte e a da ilhota do altar. / Every lantern here guides someone who got lost. Three went out, and I hear footsteps walking in circles. Light the one by the eastern slabs, the one across the bridge and the one on the altar islet.",
	"search_target": "finds", "goal": "Lanternas acesas / Lanterns lit",
	"finds": [
		{"at": Vector2(-148.4, -175.4), "model": "lantern", "do": "Acender / Light", "name": "Lanterna do leste / East lantern", "hint": "Uma perto das lajes, a leste / One by the slabs, to the east", "found": "A chama pega de primeira. / The flame catches at once."},
		{"at": Vector2(-185.0, -184.0), "model": "lantern", "do": "Acender / Light", "name": "Lanterna da outra margem / Far bank lantern", "hint": "Uma do outro lado da ponte / One across the bridge", "found": "Os passos no escuro pararam para olhar. / The footsteps in the dark stopped to look."},
		{"at": Vector2(-163.8, -196.0), "model": "lantern", "do": "Acender / Light", "name": "Lanterna do altar / Altar lantern", "hint": "Uma na ilhota do altar / One on the altar islet", "found": "Alguém sussurrou obrigado. / Someone whispered thank you."},
	],
	"reward": {"gold": 130, "essence": 10}, "gear_reward": [], "xp": 195,
	"done_text": "Agora eles sabem o caminho de casa. Você também, se um dia precisar. / Now they know the way home. So will you, if you ever need it."
}
const TOWER_DIARY := {
	"npc": "Ivo, estudioso dos cristais / Ivo, crystal scholar", "region": "Torre dos Cristais",
	"title": "O diário de Selene / Selene's diary",
	"story": "Minha mestra Selene morou nesta torre e sumiu deixando três páginas. A primeira voou até o pé da arcada, do lado oeste do caminho. Siga o que ela escreveu e me traga as três. / My teacher Selene lived in this tower and vanished, leaving three pages. The first blew to the foot of the arcade, west of the path. Follow what she wrote and bring me all three.",
	"search_target": "finds", "ordered": true,
	"finds": [
		{"at": Vector2(101.6, -151.0), "model": "letter", "do": "Ler / Read", "name": "Primeira página / First page", "hint": "Procure ao pé da arcada, a oeste do caminho / Look at the foot of the arcade, west of the path", "found": "Página 1 de 3 / Page 1 of 3",
			"read": "Os cristais não crescem: eles escutam. Hoje um repetiu o meu nome com a voz do meu pai. Escondi a próxima página junto do cristal a leste da torre, o que nunca se apaga. — Selene / The crystals do not grow: they listen. Today one said my name in my father's voice. I hid the next page by the crystal east of the tower, the one that never dims. — Selene"},
		{"at": Vector2(124.8, -177.2), "model": "letter", "do": "Ler / Read", "name": "Segunda página / Second page", "hint": "Procure junto do cristal a leste da torre / Look by the crystal east of the tower", "found": "Página 2 de 3 / Page 2 of 3",
			"read": "Derrubei metade da torre para o som sair. Funcionou: agora eles cantam baixinho e ninguém mais sonha com quem já foi. Deixei o resto no salão, ao pé do estrado. — Selene / I tore down half the tower to let the sound out. It worked: now they hum softly and nobody dreams of the departed. The rest is in the hall, at the foot of the dais. — Selene"},
		{"at": Vector2(115.9, -185.6), "up": 0.18, "model": "book", "do": "Ler / Read", "name": "Última página / Last page", "hint": "Procure no salão da torre, ao pé do estrado / Look in the tower hall, by the dais", "found": "Página 3 de 3. Volte ao Ivo. / Page 3 of 3. Return to Ivo.",
			"read": "Ivo, se é você quem lê: não fugi. Fui para o norte aprender a música inteira. Cuide da torre e pare de dormir em cima dos livros. — Selene / Ivo, if you are reading this: I did not run away. I went north to learn the whole song. Look after the tower and stop sleeping on the books. — Selene"},
	],
	"reward": {"gold": 150, "essence": 8, "crystal": 3}, "gear_reward": [], "xp": 225,
	"done_text": "Ela está viva... e ainda reclama de mim. É a Selene mesmo. Obrigado! / She is alive... and still scolding me. That is Selene all right. Thank you!"
}
const ABBEY_NAME := {
	"npc": "Frei Anselmo / Brother Anselmo", "region": "Abadia das Fitas",
	"title": "O nome que faltava / The missing name",
	"story": "Todo ano ponho uma flor no túmulo de Dalva, que teceu as fitas da abadia. A chuva comeu os nomes e meus olhos já não ajudam. Leia a placa dela na nave: ali diz como reconhecer a pedra certa. / Every year I leave a flower on the grave of Dalva, who wove the abbey's ribbons. Rain ate the names and my eyes no longer help. Read her plaque in the nave: it tells how to know the right stone.",
	"search_target": "finds", "ordered": true,
	"finds": [
		{"at": Vector2(-198.4, 101.0), "model": "plaque", "do": "Ler / Read", "name": "Placa de Dalva / Dalva's plaque", "hint": "Leia a placa na nave da abadia, no alto da escada / Read the plaque in the nave, up the stairs", "found": "Uma pista sobre o túmulo / A clue about the grave",
			"read": "Dalva, tecelã. Pediu para descansar fora destas paredes, a oeste do pátio, onde pousa a ave dourada. / Dalva, weaver. She asked to rest outside these walls, west of the courtyard, where the golden bird lands."},
		{"at": Vector2(-209.4, 123.4), "yaw": 0.9, "model": "tomb_bird", "do": "Deixar uma flor / Leave a flower", "name": "Túmulo da ave dourada / Grave of the golden bird", "hint": "Ache o túmulo da ave dourada, a oeste do pátio / Find the grave with the golden bird, west of the courtyard", "found": "É ela. Conte ao Frei Anselmo. / It is her. Tell Brother Anselmo."},
	],
	"reward": {"gold": 120, "essence": 9}, "gear_reward": [], "xp": 180,
	"done_text": "Dalva... Então era a pedra da avezinha. Este ano ela não ficou sem flor. / Dalva... So it was the one with the little bird. This year she got her flower."
}
const MILL_GRAIN := {
	"npc": "Bento, moleiro / Bento, miller", "region": "Moinho dos Ventos",
	"title": "O trigo fujão / Runaway wheat",
	"story": "A carroça soltou o fundo e espalhei carga pela aldeia toda. Falta um saco atrás do celeiro, um barril na beira da lagoa e um caixote na estrada que vai para a abadia. Sem eles não tem pão. / The cart lost its floor and I scattered cargo everywhere. I am missing a sack behind the barn, a barrel by the pond and a crate on the road to the abbey. Without them there is no bread.",
	"search_target": "finds", "goal": "Carga recuperada / Cargo recovered",
	"finds": [
		{"at": Vector2(-203.8, 226.4), "model": "sack", "do": "Pegar / Take", "name": "Saco de trigo / Sack of wheat", "hint": "Um saco atrás do celeiro / A sack behind the barn", "found": "Um saco de trigo, meio roído. / A sack of wheat, slightly nibbled."},
		{"at": Vector2(-186.6, 216.8), "model": "barrel", "do": "Pegar / Take", "name": "Barril de farinha / Barrel of flour", "hint": "Um barril na beira da lagoa / A barrel by the pond", "found": "Farinha seca, por sorte. / Dry flour, luckily."},
		{"at": Vector2(-168.0, 188.0), "model": "crate", "do": "Pegar / Take", "name": "Caixote de fermento / Crate of yeast", "hint": "Um caixote na estrada da abadia, ao norte / A crate on the abbey road, to the north", "found": "O caixote cresceu? / Did the crate grow?"},
	],
	"reward": {"gold": 110, "essence": 6}, "gear_reward": [], "xp": 140,
	"done_text": "Olha o cheiro! Amanhã tem pão, e o primeiro é seu. / Smell that! There will be bread tomorrow, and the first loaf is yours."
}
const MILL_RIBBON := {
	"npc": "Alba, tecelã / Alba, weaver", "region": "Moinho dos Ventos",
	"title": "Fitas para a avó / Ribbons for grandmother",
	"story": "Minha avó Dalva teceu as fitas da abadia, ao norte daqui. Duas o vento levou. Terminei as novas: amarre uma no arco solto a leste do pátio e outra na coluna baixa perto da escadaria. / My grandmother Dalva wove the ribbons of the abbey north of here. The wind took two. I finished new ones: tie one to the lone arch east of the courtyard and one to the short column by the stairs.",
	"search_target": "finds", "goal": "Fitas amarradas / Ribbons tied",
	"finds": [
		{"at": Vector2(-173.6, 119.6), "yaw": 0.35, "model": "ribbon", "do": "Amarrar a fita / Tie the ribbon", "name": "Arco solto / Lone arch", "hint": "Um arco solto a leste do pátio da abadia / A lone arch east of the abbey courtyard", "found": "A fita azul pega o vento. / The blue ribbon catches the wind."},
		{"at": Vector2(-182.6, 122.8), "yaw": 0.6, "model": "ribbon", "do": "Amarrar a fita / Tie the ribbon", "name": "Coluna baixa / Short column", "hint": "Uma coluna baixa perto da escadaria da abadia / A short column by the abbey stairs", "found": "Um passarinho veio conferir o nó. / A little bird came to check the knot."},
	],
	"reward": {"gold": 125, "essence": 7}, "gear_reward": [], "xp": 160,
	"done_text": "Vi daqui, da porta! Duas pontinhas azuis no alto da mata. Ela ia gostar. / I saw them from my door! Two little blue tips above the trees. She would have liked that."
}
const MILL_BOTTLE := {
	"npc": "Zeca, canoeiro / Zeca, boatman", "region": "Moinho dos Ventos",
	"title": "Garrafa sem remetente / Bottle with no sender",
	"story": "Tem uma garrafa batendo na ponta do meu cais faz três dias. Eu não sei ler e não vou fingir que sei. Pegue, leia e faça o que ela pedir. Depois me conte. / A bottle has been knocking at the end of my dock for three days. I cannot read and will not pretend. Take it, read it and do what it asks. Then tell me.",
	"search_target": "finds", "ordered": true,
	"finds": [
		{"at": Vector2(-175.4, 221.9), "y": 0.57, "model": "bottle", "do": "Abrir / Open", "name": "Garrafa lacrada / Sealed bottle", "hint": "Pegue a garrafa na ponta do cais / Take the bottle at the end of the dock", "found": "Uma mensagem dentro! / A message inside!",
			"read": "A quem achar: sou o capitão Honório, do Boa Hora. Enterrei minha tripulação na ilha ao sul do porto e não tive coragem de pôr a última cruz. Se puder, deixe uma pedra no túmulo grande e diga que o barco chegou. / To whoever finds this: I am Captain Honório of the Boa Hora. I buried my crew on the isle south of the harbor and lacked the courage to finish. If you can, leave a stone on the large grave and say the ship made it."},
		{"at": Vector2(71.4, 401.0), "yaw": 0.6, "model": "tomb_sea", "do": "Deixar uma pedra / Leave a stone", "name": "Túmulo da tripulação / Crew's grave", "hint": "Nade do porto até a Ilha dos Náufragos e ache o túmulo / Swim from the harbor to Castaway Isle and find the grave", "found": "O barco chegou. Conte ao Zeca. / The ship made it. Tell Zeca."},
	],
	"reward": {"gold": 190, "essence": 12}, "gear_reward": [], "xp": 265,
	"done_text": "Honório... Meu avô remava com ele. Obrigado por ler por mim. / Honório... My grandfather rowed with him. Thank you for reading it for me."
}
const HILLS_PARTS := {
	"npc": "Pipa, balonista / Pipa, balloonist", "region": "Colinas do Bule",
	"title": "O bule não desce / The teapot won't come down",
	"story": "Bati numa gaivota e choveu peça na colina. Preciso da válvula, que caiu entre as árvores douradas a noroeste, da bússola, perto do mastro da colina a oeste, e do manômetro, que rolou para nordeste. / I hit a gull and it rained parts. I need the valve, which fell among the golden trees to the northwest, the compass, near the mast on the west hill, and the gauge, which rolled off to the northeast.",
	"search_target": "finds", "goal": "Peças do bule / Teapot parts",
	"finds": [
		{"at": Vector2(88.8, 192.4), "model": "valve", "do": "Pegar / Take", "name": "Válvula de apito / Whistle valve", "hint": "A válvula, entre as árvores douradas a noroeste / The valve, among the golden trees to the northwest", "found": "Ainda apita. / It still whistles."},
		{"at": Vector2(99.0, 201.2), "model": "compass", "do": "Pegar / Take", "name": "Bússola / Compass", "hint": "A bússola, perto do mastro da colina a oeste / The compass, near the mast on the west hill", "found": "Aponta para o bule, não para o norte. / It points to the teapot, not north."},
		{"at": Vector2(131.6, 202.4), "model": "gauge", "do": "Pegar / Take", "name": "Manômetro / Pressure gauge", "hint": "O manômetro, colina abaixo a nordeste / The gauge, downhill to the northeast", "found": "O ponteiro parou em chá. / The needle stopped at tea."},
	],
	"reward": {"gold": 140, "essence": 8, "iron": 3}, "gear_reward": [], "xp": 190,
	"done_text": "Tudo no lugar! Se ouvir um apito no céu, sou eu, ou é o chá pronto. / Everything fits! If you hear a whistle in the sky, it is me, or the tea is ready."
}
const ISLAND_SIGNAL := {
	"npc": "Téo, náufrago / Téo, castaway", "region": "Ilha dos Náufragos",
	"title": "Fumaça no horizonte / Smoke on the horizon",
	"story": "Naufraguei há tanto tempo que já dei nome às gaivotas. Se o porto vir fumaça, manda barco. Meu diário ficou junto do bote encalhado, e nele anotei onde guardei a pederneira. / I have been stranded so long I named the gulls. If the harbor sees smoke, it will send a boat. My log is by the beached rowboat, and it says where I stowed the flint.",
	"search_target": "finds", "ordered": true,
	"finds": [
		{"at": Vector2(66.8, 394.4), "model": "book", "do": "Ler / Read", "name": "Diário de bordo / Ship's log", "hint": "Procure junto do bote encalhado, a oeste / Look by the beached rowboat, to the west", "found": "O diário diz onde está a pederneira / The log says where the flint is",
			"read": "Dia 41. Escondi a pederneira num cesto ao norte, perto da vara de pescar, para as gaivotas não levarem. A fogueira está armada ali do lado. Dia 42. As gaivotas levaram o cesto. Dia 43. Devolveram. / Day 41. I hid the flint in a basket to the north, by the fishing rod, so the gulls would not take it. The bonfire is stacked nearby. Day 42. The gulls took the basket. Day 43. They brought it back."},
		{"at": Vector2(79.0, 383.2), "model": "basket", "do": "Procurar / Search", "name": "Cesto da pederneira / Flint basket", "hint": "Procure o cesto ao norte, perto da vara de pescar / Search the basket to the north, by the fishing rod", "found": "A pederneira! Agora, a fogueira. / The flint! Now, the bonfire."},
		{"at": Vector2(73.6, 380.8), "model": "bonfire", "do": "Acender / Light", "name": "Fogueira de sinal / Signal fire", "hint": "Acenda a fogueira de sinal na ponta norte / Light the signal fire on the north tip", "found": "A fumaça sobe. Fale com o Téo! / Smoke rises. Talk to Téo!"},
	],
	"reward": {"gold": 170, "essence": 11}, "gear_reward": [], "xp": 240,
	"done_text": "O porto acenou de volta! Agora que posso ir embora, acho que vou ficar mais um pouco. / The harbor waved back! Now that I can leave, I think I will stay a while longer."
}

const QUESTS := {
	"mist_candles": MIST_CANDLES, "tower_diary": TOWER_DIARY, "abbey_name": ABBEY_NAME, "mill_grain": MILL_GRAIN,
	"mill_ribbon": MILL_RIBBON, "mill_bottle": MILL_BOTTLE, "hills_parts": HILLS_PARTS, "island_signal": ISLAND_SIGNAL,
	"desert_hood": DesertStory.QUESTS["desert_hood"], "desert_face": DesertStory.QUESTS["desert_face"],
}

## Quem dá cada missão: [x, z, para onde olha, roupa, cor, aparência] ou modelo pronto.
const PEOPLE := {
	"mist_candles": {"lines": ["Não apague nada, por favor. / Please do not snuff anything.", "A bruma escuta. Fale baixo. / The mist listens. Speak softly."], "at": Vector2(-147.2, -162.8), "yaw": -0.6, "outfit": ["mage", Color("#5d5470"), {"skin": "morena", "body_type": "feminino", "hair_color": "grisalho", "feet": "botas"}]},
	"tower_diary": {"lines": ["Shh. O azul está quase falando. / Shh. The blue one is about to speak.", "Eu não estava dormindo. Estava lendo de perto. / I was not asleep. I was reading up close."], "at": Vector2(108.0, -159.4), "yaw": 0.6, "outfit": ["mage", Color("#2f6f8c"), {"skin": "clara", "hair_color": "castanho", "feet": "botas"}]},
	"abbey_name": {"lines": ["Cuidado com o degrau. Todos eles. / Mind the step. All of them.", "Os passarinhos ouvem a missa inteira. / The little birds sit through the whole service."], "at": Vector2(-195.2, 121.6), "yaw": 0.7, "outfit": ["merchant", Color("#7a5a3a"), {"skin": "oliva", "hair_color": "grisalho", "feet": "sapatos"}]},
	"mill_grain": {"lines": ["Vento bom hoje. Falta o trigo. / Good wind today. Just no wheat.", "Quem deixou a porta do moinho aberta? / Who left the mill door open?"], "at": Vector2(-195.8, 198.6), "yaw": 0.6, "outfit": ["fisher", Color("#b9a06a"), {"skin": "clara", "hair_color": "grisalho", "feet": "botas"}]},
	"mill_ribbon": {"lines": ["Azul não desbota se for bem amarrado. / Blue will not fade if tied well.", "Pise longe do novelo! / Keep off the yarn!"], "at": Vector2(-199.8, 206.4), "yaw": 1.4, "outfit": ["merchant", Color("#3f6fae"), {"skin": "morena", "body_type": "feminino", "hair_color": "castanho", "feet": "botas"}]},
	"mill_bottle": {"lines": ["Tem barulho no meu cais. Toc, toc. / Something knocks at my dock. Tap, tap.", "A água da lagoa está boa hoje. / The pond is lovely today."], "at": Vector2(-179.4, 210.4), "yaw": 0.5, "outfit": ["sailor", Color("#7a8a3f"), {"skin": "negra", "hair_color": "preto", "feet": "botas"}]},
	"hills_parts": {"lines": ["Ele não está caindo. Está pousando devagar. / It is not falling. It is landing slowly.", "Alguém viu uma peça redonda? Outra redonda? / Seen a round part? Another round part?"], "at": Vector2(121.4, 216.4), "yaw": 0.4, "outfit": ["sailor", Color("#c2542f"), {"skin": "pessego", "body_type": "feminino", "hair_color": "ruivo", "feet": "botas"}]},
	"island_signal": {"lines": ["Gaivota Clotilde, desça daí! / Clotilde the gull, get down!", "Um navio! Não. Uma nuvem. / A ship! No. A cloud."], "at": Vector2(81.4, 399.4), "yaw": 0.5, "outfit": ["fisher", Color("#8a9a94"), {"skin": "bronzeada", "hair_color": "loiro", "feet": "sapatos"}]},
}

## Coisas para ler que não pedem missão. A primeira leitura vale um pouco de experiência.
const LORE := {
	"desert_tamar": DesertStory.LORE_TAMAR, "desert_arches": DesertStory.LORE_ARCHES, "desert_glass": DesertStory.LORE_GLASS, "desert_pit": DesertStory.LORE_PIT,
	"mist_sign": {"at": Vector2(-155.6, -156.4), "yaw": 0.5, "model": "sign", "name": "Placa do bosque / Forest sign", "read": "Bosque das Brumas. Siga as pedras de seis lados. Se as pedras acabarem, pare e volte. / Mistwood. Follow the six-sided stones. If the stones end, stop and turn back."},
	"mist_pack": {"at": Vector2(-186.8, -190.4), "yaw": 0.8, "model": "backpack", "name": "Mochila esquecida / Forgotten backpack", "read": "Um bilhete no bolso: Fui só até a próxima luz. Volto já. A tinta é de muitos invernos atrás. / A note in the pocket: Just going to the next light. Back soon. The ink is many winters old."},
	"tower_stone": {"at": Vector2(118.4, -165.4), "yaw": 0.4, "model": "plaque", "name": "Pedra dos pedreiros / Masons' stone", "read": "Erguida por doze pedreiros e uma mestra teimosa. Derrubada pela mesma mestra. Não fomos pagos pela segunda parte. / Raised by twelve masons and one stubborn mistress. Torn down by the same mistress. We were not paid for the second part."},
	"tower_crate": {"at": Vector2(98.4, -168.6), "yaw": 0.3, "model": "crate_note", "name": "Caixote de encomenda / Delivery crate", "read": "Para: Ivo. Conteúdo: vinte velas, tinta e meia dúzia de tampões de ouvido. / To: Ivo. Contents: twenty candles, ink and half a dozen earplugs."},
	"abbey_tomb_1": {"at": Vector2(-206.2, 120.0), "yaw": 0.7, "model": "tomb", "name": "Túmulo do sineiro / Bell ringer's grave", "read": "Aqui dorme o sineiro. Por favor, não toque nenhum sino. / Here sleeps the bell ringer. Please ring no bells."},
	"abbey_tomb_2": {"at": Vector2(-209.6, 119.4), "yaw": 0.8, "model": "tomb", "name": "Túmulo sem nome / Nameless grave", "read": "A chuva levou o nome. Sobrou só uma linha: chegou tarde, mas chegou. / Rain took the name. Only one line is left: arrived late, but arrived."},
	"abbey_tomb_3": {"at": Vector2(-206.0, 124.0), "yaw": 0.6, "model": "tomb", "name": "Túmulo da cozinheira / Cook's grave", "read": "Irmã Quitéria. A receita da sopa foi com ela. Procuramos em toda parte. / Sister Quitéria. The soup recipe went with her. We looked everywhere."},
	"mill_sign": {"at": Vector2(-181.8, 203.6), "yaw": 0.8, "model": "sign", "name": "Placa da praça / Square sign", "read": "Norte: Abadia das Fitas. Leste: a ponte e o Brejo. Sul: a lagoa. Oeste: a casa da Alba, bata antes de entrar. / North: Ribbon Abbey. East: the bridge and the Marsh. South: the pond. West: Alba's house, knock first."},
	"mill_letter": {"at": Vector2(-184.6, 196.4), "yaw": 0.2, "model": "letter", "name": "Carta não entregue / Undelivered letter", "read": "Querida Padaria: seu galo canta às quatro. Meu sono acaba às quatro. Vamos conversar. Assinado, a Estalagem. / Dear Bakery: your rooster crows at four. My sleep ends at four. Let us talk. Signed, the Inn."},
	"hills_sign": {"at": Vector2(93.8, 184.4), "yaw": 0.6, "model": "sign", "name": "Placa da colina / Hill sign", "read": "Relva recém-aparada. Pode pisar, mas acompanhe a espiral. / Freshly mown grass. You may walk on it, but follow the spiral."},
	"hills_plaque": {"at": Vector2(109.6, 231.0), "yaw": 0.7, "model": "plaque", "name": "Placa do mirante / Terrace plaque", "read": "Daqui se vê o primeiro voo do Bule. Durou onze segundos e derrubou um varal. / From here you could see the Teapot's first flight. It lasted eleven seconds and took down a clothesline."},
	"island_barrel": {"at": Vector2(83.6, 403.6), "yaw": 0.4, "model": "barrel_note", "name": "Barril à deriva / Drifting barrel", "read": "Marca a fogo na tampa: Boa Hora. Dentro, só sal, areia e um caranguejo ofendido. / Branded on the lid: Boa Hora. Inside, only salt, sand and one offended crab."},
	"island_sign": {"at": Vector2(77.8, 404.4), "yaw": 0.5, "model": "sign", "name": "Placa de tábua / Driftwood sign", "read": "Bem-vindo à ilha do Téo. População: 1. A palavra um está riscada e reescrita com gaivotas. / Welcome to Téo's isle. Population: 1. The number is crossed out and rewritten to include gulls."},
	"north_pass_stone": {"at": Vector2(22.4, -189.2), "yaw": 0.35, "model": "plaque", "name": "Marco da Passagem Gélida / Frost Pass marker", "read": "Além deste arco começam as Terras Nevadas. Os antigos selaram a passagem com fogo quando o Dragão Vermelho desceu para a Baixada. Só a queda dele rompe o selo. / Beyond this arch lie the Snowlands. The ancients sealed the pass with fire when the Red Dragon claimed the Lowlands. Only its fall breaks the seal."},
	"coast_wreck_log": {"at": Vector2(-157.5, 309.5), "yaw": 0.45, "model": "book", "name": "Diário do Galeão / Galleon logbook", "read": "O casco do Albatroz abriu nos baixios da costa oeste antes do amanhecer. Salvamos os mapas e montamos abrigo na areia, mas a maré levou o leme. Quem achar o baú sob a popa pode ficar com as essências. / The Albatroz split on the western shoals before dawn. We saved the charts and built a lean-to in the sand, though the tide took the rudder. Whoever finds the chest by the stern may keep the essence."},
	"coast_wreck_sign": {"at": Vector2(-151.0, 297.5), "yaw": 0.2, "model": "sign", "name": "Placa da Enseada / Cove sign", "read": "Enseada do Naufrágio. Oeste: rochedos de pesca e restos do Albatroz. Leste: trilha da praia para o Acampamento das Marés. / Shipwreck Cove. West: fishing rocks and the wreck of the Albatroz. East: beach trail to Tide Camp."},
	"coast_camp_bottle": {"at": Vector2(-101.0, 310.5), "yaw": 0.6, "model": "bottle", "name": "Garrafa das Marés / Tide bottle", "read": "Nota dobrada em papel salgado: Se a fogueira do acampamento apagar, olhe para o mirante dos rochedos a leste — o braseiro deles nunca dorme. / Note folded on salted paper: If the beach camp fire dies out, look toward the sea-stack overlook to the east — their brazier never sleeps."},
	"coast_overlook_plaque": {"at": Vector2(107.8, 317.8), "yaw": 0.25, "model": "plaque", "name": "Marco dos Rochedos / Sea-Stack marker", "read": "Deste promontório os vigias guiavam os barcos pela névoa salgada. Com a luneta em dia claro, ainda se enxerga fumaça na Ilha dos Náufragos ao sul. / From this headland watchers guided ships through salt mist. On a clear day the spyglass still spots smoke rising from Castaway Isle to the south."},
	"coast_overlook_crate": {"at": Vector2(96.0, 311.5), "yaw": -0.4, "model": "crate_note", "name": "Caixa de Cartas Náuticas / Nautical chart crate", "read": "Lista de suprimentos do mirante: óleo de baleia para o braseiro, corda nova para o deck e três pares de botas secas. Só sobrou o cheiro de maresia. / Overlook supply list: whale oil for the brazier, fresh rope for the deck, and three pairs of dry boots. Only sea salt remains."},
	"earth_tower_plaque": {"at": Vector2(-95.0, -155.5), "yaw": 0.3, "model": "plaque", "name": "Pedra da Antiga Vigia / Old Watch stone", "read": "Torre Norte da Fronteira. Quando a bruma subiu do bosque a oeste, a guarda recuou para o castelo e deixou apenas as pedras de vigília. / Northern Frontier Watchtower. When mist crept out of the western woods, the garrison fell back to the castle and left only the watch stones."},
	"earth_courtyard_plaque": {"at": Vector2(-112.0, 143.0), "yaw": 0.15, "model": "plaque", "name": "Inscrição do Pátio Antigo / Old Courtyard inscription", "read": "Antes da Abadia das Fitas, viajantes paravam nesta fonte entre o Pomar e o Brejo. As raízes tomaram as lajes, mas a água ainda canta sob as pedras. / Before Ribbon Abbey, travelers rested at this basin between the Orchard and the Marsh. Roots claimed the paving, yet water still hums beneath the stone."},
	"earth_waystation_sign": {"at": Vector2(114.5, 148.0), "yaw": -0.4, "model": "sign", "name": "Marco da Estrada Leste / East Road milestone", "read": "Pouso dos Viajantes. Norte: Lagoa das Junças. Sul: Colinas do Bule e a descida para os Rochedos da costa. / Travelers' Rest. North: Sedge Pond. South: Teapot Hills and the road down to the coastal sea-stacks."},
	"quarry_collapse_log": {"at": Vector2(36.2, -29.8), "yaw": 0.35, "model": "book", "name": "Livro de Ponto da Pedreira / Quarry shift log", "read": "Último turno na Pedreira Velha: o teto estalou quando rompemos o veio azul. Um vagonete tombou nos trilhos e as aranhas saíram da fenda. Bruno mandou evacuar tudo e selar a boca — quem precisar de ferro agora siga a estrada para a Caverna do Ferro a leste. / Final shift at the Old Quarry: the ceiling cracked when we struck the blue vein. A cart overturned on the tracks and spiders poured out. Bruno ordered everyone out — anyone needing iron now should follow the road east to the Iron Cave."},
	"quarry_warning_sign": {"at": Vector2(41.5, -26.8), "yaw": -0.25, "model": "sign", "name": "Aviso da Mina Desabada / Collapsed Mine warning", "read": "PERIGO — Galeria principal desabada. Trilhos destruídos e rochas instáveis. A nova mina de ferro fica seguindo a estrada para leste. / DANGER — Main gallery collapsed. Broken rails and unstable rock. The new iron mine lies further east along the road."},
	"ridge_miners_ledger": {"at": Vector2(36.8, -95.2), "yaw": 0.4, "model": "book", "name": "Caderno do Capataz / Foreman's ledger", "read": "Três casas de pedra, a fundição e o viaduto de minério vieram abaixo na mesma noite. O tremor desceu do norte junto com uma luz azulada na cratera. Os mineiros mais teimosos ainda tentaram salvar o cofre do refeitório antes de recuar para a Vila do Ermo. / Three stone houses, the foundry and the ore chute came down in a single night. The quake rolled down from the north with a pale blue glare from the crater. The stubbornest miners still tried to save the mess-hall strongbox before falling back to Ermo Village."},
	"ridge_crater_plaque": {"at": Vector2(24.5, -135.5), "yaw": 0.25, "model": "plaque", "name": "Marco da Fenda Cinza / Grey Rift marker", "read": "Aqui a serra rachou quando o selo da Passagem Gélida foi erguido. Os cristais brotaram da pedra partida e a vila dos mineiros nunca mais foi reconstruída. / Here the ridge split when the Frost Pass seal was raised. Crystals burst through the fractured slate and the miners' village was never rebuilt."},
	"winter_altar_words": {"at": Vector2(28.6, -983.4), "yaw": 0.5, "model": "plaque", "name": "Pedra do Altar do Inverno / Winter Altar stone", "read": "“…quisemos calar a morte, e a terra se partiu. Um de nós — — —” O fim foi raspado há pouco tempo. Quem raspou esqueceu uma luva de veludo. / “…we tried to silence death, and the earth split open. One of us — — —” The ending was scraped off not long ago. Whoever did it left a velvet glove behind."},
	"village_church_stone": {"at": Vector2(-213.2, 29.0), "yaw": 0.3, "model": "plaque", "name": "Marco da Igreja do Ermo / Ermo Church plaque", "read": "Erguida em pedra cinza e ardósia pelos primeiros colonos da Vila do Ermo. O sino anuncia o amanhecer sobre o vale, e quem reza diante do altar recupera o fôlego antes de partir para o Ermo. / Raised in grey stone and slate by the first settlers of Ermo Village. Its bell greets each dawn across the valley, and those who pray before the altar recover their strength before setting out into the wilds."},
}
