extends RefCounted
## Rumores ditos em qualquer conversa ("Rumores" no diário). São sorteados entre
## os que fazem sentido agora: cada um olha o estado de uma missão, da campanha
## ou de uma caverna. Rumor sobre missão não aceita anota a pista no diário.
##
## Campos: "quest" + "at" (0 oferta, 1 em andamento, 2 pronta, 3 concluída),
## "mission" (missão atual da campanha), "cave" + "at" (held/cleared/looted) ou
## "pet" (bichinho que a pessoa ainda não tem) ou nada (conversa de taverna). Textos em "Português / English".

const Places = preload("res://scripts/game/quest_places.gd")
## Rumores recentes que não voltam enquanto houver outro.
const MEMORY := 8

const POOL := [
	# --- Histórias secundárias
	{"quest": "axle", "at": [0], "text": "A carroça da caravana anda torta. O Bruno resmunga que precisa de couro bom. / The caravan wagon runs crooked. Bruno grumbles that he needs good leather."},
	{"quest": "axle", "at": [1], "text": "Couro bom se curte na bancada, com duas peles. Lobo é o que não falta. / Good leather is tanned at the workbench from two hides. There is no shortage of wolves."},
	{"quest": "axle", "at": [3], "text": "A carroça parou de ranger. O Bruno até sorriu. Quase. / The wagon stopped creaking. Bruno even smiled. Almost."},
	{"quest": "stripes", "at": [0], "text": "A caravana não sai porque tem bicho listrado na estrada do sul. O Bruno sabe mais. / The caravan stays put because something striped prowls the south road. Bruno knows more."},
	{"quest": "stripes", "at": [1], "text": "Viram listras nas matas ao sul do Pomar e na Baixada. Não era toalha. / Stripes were seen in the woods south of the Orchard and in the Lowlands. It was not a tablecloth."},
	{"quest": "echo", "at": [0, 1, 2], "clue": true},
	{"quest": "echo", "at": [3], "text": "O selo do mensageiro está com o Aldren. Ele finge que não chorou lendo. / Aldren has the courier's seal. He pretends he did not cry reading it."},
	{"quest": "watch_supplies", "at": [0], "text": "No Posto da Vigia, o Rovan anda contando biscoito. / At the Watch Post, Rovan has been counting biscuits."},
	{"quest": "watch_supplies", "at": [1], "text": "Goblin de acampamento carrega fardo que não é dele. / Camp goblins carry bundles that are not theirs."},
	{"quest": "caravan_goods", "at": [0], "text": "A Lia está no Pomar com cara de quem perdeu a carga. Porque perdeu. / Lia is at the Orchard looking like someone who lost a load. Because she did."},
	{"quest": "caravan_goods", "at": [1], "text": "Tem uma roda caída a sudoeste da lagoa. Olhe do lado dela. / There is a fallen wheel southwest of the pond. Look beside it."},
	{"quest": "caravan_goods", "at": [2], "text": "Achou a carga? A Lia já perguntou três vezes. / Found the cargo? Lia has asked three times."},
	{"quest": "harbor_pier", "at": [0], "text": "O píer range tanto que as gaivotas reclamam. O Caio precisa de ajuda. / The pier creaks so much the gulls complain. Caio needs help."},
	{"quest": "harbor_pier", "at": [1], "text": "Tábua sai da bancada, ferro sai da Caverna do Ferro. O píer agradece. / Planks come from the workbench, iron from the Iron Cave. The pier will thank you."},
	{"quest": "harbor_nets", "at": [0], "text": "Uma coisa grande rasgou as redes da Iara. Ela jura que era maior que o barco. / Something big tore Iara's nets. She swears it was bigger than the boat."},
	{"quest": "harbor_nets", "at": [1], "text": "Seda de aranha remenda rede melhor que barbante. Quem diz é a Iara. / Spider silk mends a net better than twine. So says Iara."},
	{"quest": "ridge_scout", "at": [0], "text": "A Batedora Sigrid anda revirando os bolsos. Perdeu algo e não quer admitir. / Scout Sigrid keeps turning out her pockets. She lost something and will not admit it."},
	{"quest": "ridge_scout", "at": [1], "text": "Tem uma barraca caída ao norte da ponte, do lado oeste do rio. Chave pequena se esconde bem. / There is a fallen tent north of the bridge, west of the river. A small key hides well."},

	# --- Capitão e Mestre Aldren
	{"quest": "captain", "at": [0], "text": "Goblins levaram gente para as jaulas. O Capitão Tarlon procura braços fortes. / Goblins dragged people into cages. Captain Tarlon wants strong arms."},
	{"quest": "captain", "at": [1], "text": "Jaula de goblin só abre depois que os carcereiros caem. / A goblin cage only opens once the jailers are down."},
	{"quest": "captain", "at": [3], "text": "Os aldeões voltaram. Um deles disse que os goblins só queriam um cozinheiro. / The villagers are back. One says the goblins only wanted a cook."},
	{"quest": "mage0", "at": [0], "text": "O Mestre Aldren está dando tapa no astrolábio. Isso nunca é bom. / Master Aldren is slapping his astrolabe. That is never good."},
	{"quest": "mage0", "at": [1], "text": "Gosma tem no Pomar. Orelha de goblin, onde tiver goblin. / Slimes are in the Orchard. Goblin ears are wherever goblins are."},
	{"quest": "mage1", "at": [0], "text": "Tem um olho com asas espiando a vila. O Aldren quer fazer uma lente com isso. / A winged eye is peeping at the village. Aldren wants to make a lens out of it."},
	{"quest": "mage1", "at": [1], "text": "Olho alado gosta da beira da lagoa e do norte da clareira. / Winged eyes like the pond shore and the north of the clearing."},
	{"quest": "mage2", "at": [0], "text": "Dizem que tem esqueleto fazendo feitiço sem licença nas Ruínas. / They say skeletons are casting spells without a permit at the Ruins."},
	{"quest": "mage2", "at": [1], "text": "Mago esqueleto gosta das Ruínas, ao sul. De noite aparece mais. / Skeleton mages like the Ruins to the south. More show up at night."},
	{"quest": "mage3", "at": [0], "text": "O Aldren quer erguer um selo na praça. Falta só meia oficina. / Aldren wants to raise a seal over the square. He is only missing half a workshop."},
	{"quest": "mage3", "at": [1], "text": "Lobo de lata tem engrenagem boa. Procure na encosta a nordeste. / Tin wolves carry fine gears. Look on the northeast ridge."},

	# --- Bichinhos: lugar, hora e isca; ouvir anota na mochila (pets.gd)
	{"quest": "first_mount", "at": [0], "text": "Sumiram frutas da barraca do Tico, e o ladrão deixou pegada que brilha. / Fruit vanished from Tico's stall, and the thief left glowing tracks."},
	{"quest": "first_mount", "at": [1], "text": "Bicho arisco não gosta de correria. Chegue andando de mansinho, com Ctrl. / Shy creatures hate running. Walk up softly, with Ctrl."},
	{"pet": "umbralisk", "text": "Tem um lobo de sombra rondando a cachoeira e o caminho do Brejo, só à noite. Quatro nacos de carne e ele para de rosnar. / A shadow wolf prowls the waterfall and the Marsh road, only at night. Four cuts of meat and it stops growling."},
	{"pet": "vulpixor", "text": "Raposa vermelha de tantas caudas que perdi a conta! Passa pelas Ruínas à tarde, atrás de ferrão incandescente. Come dois, sem soprar. / A red fox with more tails than I could count! It passes the Ruins in the afternoon, after molten stingers. Eats two, without blowing on them."},
	{"pet": "aeralon", "text": "De manhã uma águia azul pousa na encosta da Vigia. Caça olho alado: junte quatro membranas de asa e ela deixa você subir. Subir mesmo. / In the morning a blue eagle lands on the Watch slope. It hunts winged eyes: gather four bat-wing membranes and it will let you up. Way up."},
	{"pet": "terragorn", "text": "A pedra grande perto da Caverna do Ferro mudou de lugar de manhã. Dizem que ela come cristal, quatro de cada vez. / The big rock by the Iron Cave moved this morning. They say it eats crystal, four at a time."},
	{"pet": "aquorim", "text": "À tarde sai uma tartaruga da Lagoa do tamanho de uma mesa. Três peixes crus e ela leva você até o outro lado. / In the afternoon a table-sized turtle leaves the Pond. Three raw fish and it will carry you across."},
	{"pet": "lumira", "text": "Coelha dourada, orelha maior que eu. À tarde ela brinca na Clareira Antiga e atrás do Pomar, e não resiste a dois favos de mel. / A golden hare with ears taller than me. In the afternoon she plays by the Ancient Clearing and behind the Orchard, and cannot resist two honeycombs."},
	{"pet": "floragon", "text": "Um cervo com galhos floridos passeia de manhã na beira do Bosque. Quem deixa quatro cogumelos no chão ganha companhia. / A deer with blooming antlers walks the edge of the Grove in the morning. Leave four mushrooms and you gain company."},
	{"pet": "voltzir", "text": "Nas noites da Baixada e da Vigia tem bicho amarelo soltando faísca. Um condensador de energia, desses de lobo de lata, e ele vem no colo. / On Lowland and Watch nights a yellow beast throws sparks. One energy condenser, the tin-wolf kind, and it comes right up to you."},

	# --- Mural de contratos
	{"quest": "wolf_hunt", "at": [0], "text": "O mural está pagando por lobo. / The board is paying for wolves."},
	{"quest": "slime_purge", "at": [0], "text": "Tem tanta gosma no Pomar que a fruta anda grudando. O mural paga. / So many slimes in the Orchard that the fruit is sticky. The board pays."},
	{"quest": "goblin_bounty", "at": [0], "text": "Sumiu meia calça do varal. O mural já botou preço nos goblins. / Half a pair of trousers vanished from the line. The board put a bounty on goblins."},
	{"quest": "spider_purge", "at": [0], "text": "Acordei com teia no nariz. O mural paga por aranha. / I woke with a web on my nose. The board pays for spiders."},
	{"quest": "marsh_hunt", "at": [0], "text": "Os sapos do brejo coaxam a noite toda. Tem gente pagando pelo silêncio. / The marsh toads croak all night. Someone is paying for silence."},
	{"quest": "wraith_watch", "at": [0], "text": "Tem vulto rondando as Ruínas de noite, e o mural quer isso resolvido. / Shapes haunt the Ruins at night, and the board wants it sorted."},
	{"quest": "clear_goblin_camp", "at": [0], "text": "O Acampamento Goblin é o mais fraquinho. Bom para estrear, e o mural paga. / The Goblin Camp is the weakest. A good first raid, and the board pays."},
	{"quest": "clear_goblin_warren", "at": [0], "text": "O Covil Goblin é o primo crescido do acampamento. Leve amigos. / The Goblin Warren is the camp's big cousin. Bring friends."},
	{"quest": "clear_spider_nest", "at": [0], "text": "O Ninho das Aranhas está grande demais. Falaram em tocar fogo. / The Spider Nest has grown too big. There is talk of burning it."},
	{"quest": "clear_bone_keep", "at": [0], "text": "No Forte das Ossadas até a mobília é de osso. Não é lugar para novato. / In the Bone Keep even the chairs are bone. No place for a rookie."},

	# --- Mestres de classe
	{"quest": "guard_cleaver", "at": [0], "text": "A Mestra Ysolda, ao lado do quartel, está testando quem segura uma lâmina direito. / Ysolda, by the barracks, is testing who can hold a blade properly."},
	{"quest": "guard_dual", "at": [0], "text": "Dizem que a Ysolda ensina a largar o escudo e pegar outra espada. / They say Ysolda teaches you to drop the shield and pick up a second sword."},
	{"quest": "arc_staff", "at": [0], "text": "A Nerissa, na praça, diz que cajado bom escuta. O dela não para quieto. / Nerissa, in the square, says a good staff listens. Hers will not sit still."},
	{"quest": "ranger_bow", "at": [0], "text": "O Mestre Davin, perto da feira, quer alguém para estrear um arco. / Davin, by the market, wants someone to break in a new bow."},
	{"quest": "ranger_guns", "at": [0], "text": "Ouvi estouro perto da feira. É o Davin inventando moda com pólvora. / I heard a bang by the market. Davin is getting ideas with powder."},

	# --- Campanha
	{"mission": "tools", "text": "Arma boa tem três origens: a forja, o baú e a mão de quem não queria entregar. / Good weapons come from three places: the forge, a chest, and a hand that did not want to let go."},
	{"mission": "waystone_echoes", "text": "Ao sul tem pedras que brilham e um golem que não gosta de visita. / To the south there are glowing stones and a golem that dislikes visitors."},
	{"mission": "village_voices", "text": "O Aldren adora inscrição velha. Se você achou uma, ele já está esperando. / Aldren loves old inscriptions. If you found one, he is already waiting."},
	{"mission": "forge_fire", "text": "O Bruno jura que o Troll Minerador está usando o martelo dele. / Bruno swears the Miner Troll is using his hammer."},
	{"mission": "warren_cages", "text": "O Capitão anda repetindo nomes baixinho. É a lista de quem ainda não voltou. / The Captain keeps murmuring names. It is the list of those not back yet."},
	{"mission": "marsh_den", "text": "No Brejo do sul tem uma toca coberta de teia verde. Dizem que a Rainha de lá não deixa ninguém passar. / In the southern Marsh there is a den draped in green web. They say its Queen lets no one pass."},
	{"mission": "bone_crypt", "text": "Quem quer encarar o dragão costuma testar a sorte primeiro na Cripta das Ossadas. Poucos voltam inteiros. / Those who aim for the dragon test their luck in the Bone Crypt first. Few come back whole."},
	{"quest": "king_dragon", "at": [0], "text": "O Rei Aldemar procura alguém para o dragão. Só recebe quem já chegou ao nível 10; os outros ganham um aceno. / King Aldemar wants someone for the dragon. He only sees those who reached level 10; the rest get a wave."},
	{"mission": "red_dragon", "text": "O selo da Passagem Gélida, no extremo norte, arde com o mesmo fogo do Dragão da Baixada. Derrube o dragão e o caminho para a neve se abre. / The seal at the Frost Pass in the far north burns with the Lowlands Dragon's fire. Slay the dragon and the road to the snow opens."},
	{"text": "Entre a cachoeira e a torre, bem no pé da cordilheira norte, existe um portão de pedra coberto de geada. / Between the waterfall and the tower, right at the foot of the northern range, stands a frost-covered stone gate."},

	# --- Cavernas
	{"cave": "ferro", "at": ["held"], "text": "Na Caverna do Ferro o selo só abre pisando nas lajes na ordem. E o troll não devolve nada. / In the Iron Cave the seal opens only if you step on the slabs in order. And the troll returns nothing."},
	{"cave": "brejo", "at": ["held"], "text": "Na Toca do Brejo a água é verde e não é de enfeite. A Rainha não aceita visita. / In the Marsh Den the water is green and not for show. The Queen takes no visitors."},
	{"cave": "cripta", "at": ["held"], "text": "O Senhor das Ossadas ainda manda os outros se curvarem. Leve curativo. / The Bone Lord still tells people to bow. Bring bandages."},
	{"cave": "forte", "at": ["held"], "text": "No porão do Forte Caído a guarda ainda faz a ronda. Congelada, mas faz. / In the cellar of the Fallen Keep the guard still walks its rounds. Frozen, but it does."},
	{"cave": "forte", "at": ["cleared"], "text": "O Comandante Congelado foi dispensado do serviço. O baú do Forte Caído ficou sem vigia. / The Frozen Commander has been relieved of duty. The Fallen Keep chest has no guard."},
	{"cave": "altar", "at": ["held"], "text": "Atrás dos Picos de Gelo tem uma porta com uma caveira em cima. Lá dentro a ponte cruza um abismo que brilha. / Behind the Ice Peaks there is a door with a skull above it. Inside, the bridge crosses an abyss that glows."},
	{"cave": "ferro", "at": ["cleared"], "text": "O troll caiu e o baú da Caverna do Ferro está lá, dando sopa. / The troll is down and the Iron Cave chest is just sitting there."},
	{"cave": "brejo", "at": ["cleared"], "text": "A Rainha caiu e ninguém abriu o baú da Toca do Brejo ainda. / The Queen is down and nobody has opened the Marsh Den chest yet."},
	{"cave": "altar", "at": ["cleared"], "text": "O Guardião do Altar virou gelo picado, e o baú do Altar do Inverno ficou lá. / The Altar Warden is crushed ice now, and the Winter Altar chest is still there."},
	{"cave": "cripta", "at": ["cleared"], "text": "O Senhor das Ossadas caiu. O baú dele não vai se abrir sozinho. / The Bone Lord is down. His chest will not open itself."},

	# --- Azhar: a caravana, a moça de capuz e o rei sem rosto
	{"quest": "desert_wagon", "at": [0], "text": "A caravana de Azhar não anda: um escorpião furou a roda da Zara. A roda era de carvalho. / The Azhar caravan is stuck: a scorpion pierced Zara's wheel. The wheel was oak."},
	{"quest": "desert_vultures", "at": [0], "text": "Tem um abutre de chapéu em Azhar. O dono do chapéu é um camelo, e está ofendido. / There is a vulture wearing a hat in Azhar. The hat belongs to a camel, and he is offended."},
	{"quest": "desert_well", "at": [0], "text": "Em Tamar o poço está caindo. Amina paga em ouro e em água, e lá a água vale mais. / The well in Tamar is falling apart. Amina pays in gold and in water, and over there water is worth more."},
	{"quest": "desert_hood", "at": [0], "text": "Dalia vendeu um tapete a uma moça de capuz que não regateou. Em Azhar isso é quase crime. / Dalia sold a rug to a hooded girl who did not haggle. In Azhar that is nearly a crime."},
	{"quest": "desert_hood", "at": [1], "text": "Tem uma barraca azul sozinha a sudeste do Portão do Sol. Ninguém volta para dormir nela. / A lonely blue tent stands southeast of the Sun Gate. Nobody comes back to sleep in it."},
	{"quest": "desert_face", "at": [0], "text": "No leste do deserto há uma cabeça de pedra maior que uma casa. Rasparam o rosto dela. Yusuf sabe de quem era. / In the eastern desert lies a stone head bigger than a house. Its face was scraped off. Yusuf knows whose it was."},
	{"quest": "desert_face", "at": [1], "text": "Doze estátuas na avenida, onze nomes. Quem conta sempre conta de novo. / Twelve statues on the avenue, eleven names. Whoever counts always counts again."},
	{"quest": "desert_face", "at": [3], "text": "Depois que você leu aquelas pedras, os cães de Azhar latem para o norte toda noite. / Since you read those stones, the dogs of Azhar bark north every night."},
	{"quest": "desert_court", "at": [0], "text": "As múmias não perseguem ninguém: elas procuram. Yusuf diz que é uma ordem velha que ninguém cancelou. / The mummies do not chase anyone: they search. Yusuf says it is an old order nobody cancelled."},
	{"quest": "desert_glass", "at": [0], "text": "Samir viu um raio subir da areia. Subir, sim. No lugar nasceu vidro. / Samir saw lightning rise from the sand. Rise, yes. Glass grew on the spot."},
	{"quest": "desert_worm", "at": [0,1], "text": "O Devorador das Areias já engoliu uma caravana inteira. Leve amigos: ele tem fome para todos. / The Sand Devourer once swallowed a whole caravan. Bring friends: it has appetite for everyone."},
	{"quest": "desert_worm", "at": [0,1], "text": "Dizem que alguém venceu o Devorador sozinho. Dizem também que essa pessoa não para de falar disso. / They say someone beat the Devourer alone. They also say that person will not stop talking about it."},
	{"quest": "desert_worm", "at": [3], "text": "O Poço ficou quieto três dias. No quarto, a areia tremeu de novo. / The Pit stayed quiet for three days. On the fourth, the sand shook again."},
	{"quest": "desert_mirror", "at": [0], "text": "Um djinn carregava um caco de espelho no peito. No caco passou uma moça. O djinn estava sozinho. / A djinn carried a shard of mirror in its chest. A girl walked by in the shard. The djinn was alone."},
	{"quest": "desert_mirror", "at": [3], "text": "Quem segurou o caco da Zara diz que ele fica frio quando alguém fala o nome do rei. / Those who held Zara's shard say it turns cold when someone speaks the king's name."},
	{"text": "Quem sai da cidade de torres azuis e olha para trás só vê areia. Ela se esconde de novo, e não tem pressa de voltar. / Whoever leaves the city of blue towers and looks back sees only sand. It hides again, and is in no hurry to return."},
	{"text": "Um elfo vendeu flechas a um pescador da neve e a um cameleiro de Azhar no mesmo dia. Ou são três elfos, ou ele anda muito depressa. / An elf sold arrows to a snow fisher and to an Azhar camel driver on the same day. Either there are three elves, or he walks very fast."},
	{"text": "No deserto dá para comer: figo no cacto, cogumelo na sombra da pedra. Só não confunda com o escorpião. / You can eat in the desert: figs on the cactus, mushrooms in the shade of rocks. Just do not mistake a scorpion for one."},
	{"text": "Na neve tem frutinha que cresce debaixo do gelo. Doce que só ela. Os ursos também sabem. / In the snow there are berries that grow under the ice. Sweet as can be. The bears know it too."},

	# --- Dragão, castelo e conversa fiada
	{"text": "O dragão dorme na Baixada, lá no sul. De um olho só. / The dragon sleeps in the Lowlands, far south. With one eye open."},
	{"text": "Quem viu diz que o dragão não só cospe fogo: ele sobe e cai em cima. / Those who saw it say the dragon does not just breathe fire: it rises and drops on you."},
	{"text": "O Rei Aldemar disse que não tem medo do dragão. Disse de trás do trono. / King Aldemar said he is not afraid of the dragon. He said it from behind the throne."},
	{"text": "O quarto da princesa anda arrumado demais. Estudando, diz o rei. / The princess's room is suspiciously tidy. Studying, says the king."},
	{"text": "Uma moça de capuz comprou mapa, corda e três pães no porto. Pagou com moeda do tesouro real. / A hooded girl bought a map, a rope and three loaves at the harbor. She paid with royal treasury coin."},
	{"text": "Sumiu um espelho de mão do castelo. E uma espada do arsenal. / A hand mirror vanished from the castle. So did a sword from the armory."},
	{"text": "O Caramelo latiu para o dragão e voltou abanando o rabo. Ninguém acredita, menos o Caramelo. / Caramelo barked at the dragon and came back wagging. Nobody believes it except Caramelo."},
	{"text": "Armadura brilhando demais chama o Troll das Fendas. / Armor that shines too much draws the Rift Troll."},
	{"text": "Dizem que tem um rei escondido na neve. Deve ser por causa dos impostos. / They say a king is hiding in the snow. Must be the taxes."},
	{"text": "O Rei Aldemar guarda um tabuleiro de xadrez com a partida pela metade. Ninguém pode tocar. / King Aldemar keeps a chessboard with a half-finished game. Nobody may touch it."},
	{"mission": "snow_fire", "text": "Com o selo partido, dá para cruzar o arco do norte. Dizem que mora gente lá, em volta de um fogo que nunca apaga. / With the seal broken you can cross the northern arch. They say people live there, around a fire that never dies."},
	{"mission": "snow_boat", "text": "O Caio olha para o sul todo fim de tarde. Diz que a tempestade do deserto sumiu de um dia para o outro. / Caio looks south every evening. He says the desert storm vanished overnight."},
	# --- Lugares novos
	{"quest": "mist_candles", "at": [0], "text": "Tem gente andando em círculos no bosque a noroeste. Dizem que as luzes se apagaram. / People are walking in circles in the northwest woods. They say the lights went out."},
	{"quest": "tower_diary", "at": [0], "text": "Uma estudiosa derrubou a própria torre, lá no nordeste. O aluno ainda procura as páginas dela. / A scholar tore down her own tower, up northeast. Her pupil is still looking for the pages."},
	{"quest": "abbey_name", "at": [0], "text": "O frei da abadia, a oeste, não lembra qual é o túmulo certo. E tem vergonha de contar. / The brother at the abbey, to the west, forgot which grave is the right one. He is ashamed to say so."},
	{"quest": "mill_grain", "at": [0], "text": "Falta pão no Moinho dos Ventos. O trigo do Bento fugiu da carroça. / There is no bread at Windmill Hamlet. Bento's wheat fled the cart."},
	{"quest": "mill_ribbon", "at": [0], "text": "A Alba, do moinho, terminou duas fitas azuis e não tem quem as leve à abadia. / Alba, at the mill, finished two blue ribbons and has nobody to carry them to the abbey."},
	{"quest": "mill_bottle", "at": [0], "text": "O canoeiro do moinho achou uma garrafa com carta. Faz três dias que finge que não viu. / The boatman at the mill found a bottle with a letter. He has pretended not to see it for three days."},
	{"quest": "hills_parts", "at": [0], "text": "Tem um bule voando a sudeste. Não, eu não bebi. / There is a teapot flying to the southeast. No, I have not been drinking."},
	{"quest": "island_signal", "at": [0], "text": "Da ponta do píer se vê alguém acenando na ilha. Ou é uma palmeira com saudade. / From the end of the pier you can see someone waving on the isle. Or a lonely palm tree."},
	# --- A cidade que não está no mapa (desert_mirage.gd). Pista, nunca endereço.
	{"text": "Um marinheiro jurou que viu torres azuis no deserto. Voltou com o amigo e só tinha areia. O amigo ainda ri dele. / A sailor swore he saw blue towers in the desert. He came back with a friend and there was only sand. The friend still laughs."},
	{"text": "Tem um pedaço de Azhar onde o ar treme mesmo sem calor. Quem segue trilha nunca passa por lá. / There is a part of Azhar where the air trembles even without heat. Those who follow trails never cross it."},
	{"text": "Dizem que certa lâmpada concede três desejos. Dizem também para ler o contrato. / They say a certain lamp grants three wishes. They also say to read the contract."},
	{"text": "O peixe morde mais na ponta do píer. Quem garante é o Seu Beto. / Fish bite better at the end of the pier. Seu Beto vouches for it."},
]


## Todos os rumores que cabem agora para quem conversa com `source`, com peso.
static func eligible(director: Node, peer: int, source: String) -> Array:
	var quests: Node = director.get("quests")
	var mission := str(director.get("campaign").call("current_mission").get("id", "")) if director.get("expedition") else ""
	var out := []
	for i in POOL.size():
		var rumor: Dictionary = POOL[i]
		var about := str(rumor.get("quest", ""))
		var weight := 1.0
		if rumor.has("mission"):
			if str(rumor["mission"]) != mission:
				continue
			weight = 3.0
		elif rumor.has("pet"):
			var pets: Node = director.get("pets")
			if rumor["pet"] in pets.call("owned", peer):
				continue
			weight = 1.0 if rumor["pet"] in pets.call("clues", peer) else 2.0
		elif rumor.has("cave"):
			if not str(director.get("caves").call("status", rumor["cave"])) in rumor["at"]:
				continue
			weight = 2.0
		elif not about.is_empty():
			var stage := int(quests.call("stage_of", about, director, peer))
			if not stage in rumor["at"]:
				continue
			# Ninguém fofoca da própria missão em terceira pessoa (a pista da carta vale em qualquer boca).
			if not rumor.has("clue") and Places.giver(about) == source:
				continue
			# Só o ato atual do Aldren; as listras pedem a confiança da caravana.
			if about.begins_with("mage") and stage < 3 and int(quests.get("mage_stage")) / 2 != about.trim_prefix("mage").to_int():
				continue
			if about == "stripes" and stage == 0 and int(quests.call("reputation")) < 1:
				continue
			weight = [3.0, 4.0, 4.0, 1.0][stage]
		var text := str(quests.call("clue")) if rumor.has("clue") else str(rumor["text"])
		out.append({"key": i, "quest": about, "pet": str(rumor.get("pet", "")), "text": text, "weight": weight})
	return out


## Sorteia um rumor, fugindo dos já ouvidos; `heard` é atualizado.
static func pick(director: Node, peer: int, source: String, heard: Array) -> Dictionary:
	var all := eligible(director, peer, source)
	if all.is_empty():
		return {}
	var fresh := all.filter(func(r: Dictionary) -> bool: return not r["key"] in heard)
	if fresh.is_empty():
		var last: int = heard.back()
		heard.clear()
		fresh = all.filter(func(r: Dictionary) -> bool: return r["key"] != last or all.size() == 1)
	var total := 0.0
	for rumor: Dictionary in fresh:
		total += rumor["weight"]
	var roll := randf() * total
	var chosen: Dictionary = fresh.back()
	for rumor: Dictionary in fresh:
		roll -= rumor["weight"]
		if roll <= 0.0:
			chosen = rumor
			break
	heard.append(chosen["key"])
	while heard.size() > MEMORY:
		heard.pop_front()
	return chosen
