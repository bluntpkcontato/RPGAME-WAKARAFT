extends RefCounted
## Histórias de Azhar: nove missões dadas pelos moradores e a trilha da moça de capuz. Só dados.
## Mesmos campos de SnowStory.QUESTS; "finds" segue FarQuests (as duas daqui entram na lista de lá).
## Quem oferece é o morador com "contact" igual a "giver" (scripts/world/desert_folk.gd).
## A história para antes do rapto: quem levou Aurora, e como, fica para o capítulo do Mundo Sombrio.

const ZARA := "Zara, guia da caravana / Zara, Caravan Guide"
const SAMIR := "Samir, garimpeiro / Samir, Prospector"
const LAYLA := "Layla, cameleira / Layla, Camel Keeper"
const AMINA := "Amina, aguadeira / Amina, Water Carrier"
const YUSUF := "Yusuf, contador de histórias / Yusuf, Storyteller"
const DALIA := "Dalia, tapeceira / Dalia, Rug Weaver"
const TARIK := "Tarik, aprendiz / Tarik, Apprentice"

## Nome do nó do morador -> contato no diário.
const CONTACTS := {
	"Zara": "azhar_zara", "Samir": "azhar_samir", "Layla": "azhar_layla", "Amina": "azhar_amina",
	"Yusuf": "azhar_yusuf", "Dalia": "azhar_dalia", "Tarik": "azhar_tarik",
}

const QUESTS := {
	"desert_wagon": {
		"npc": ZARA, "region": "Deserto de Azhar", "giver": "azhar_zara", "after": [], "advice": 16,
		"title": "A Roda e o Ferrão / The Wheel and the Stinger",
		"story": "Um escorpião atravessou a roda da minha carroça, e desde então nenhuma caravana sai. Limpe a trilha. E olhe para o chão: eles vêm por baixo. / A scorpion drove its stinger through my wagon wheel, and no caravan has left since. Clear the trail. And watch the ground: they come from below.",
		"slay": "dune_scorpion", "count": 6, "goal": "Derrote seis escorpiões das dunas ao todo / Defeat six dune scorpions in total",
		"reward": {"gold": 170, "essence": 8}, "gear_reward": [], "xp": 560,
		"done_text": "A roda já gira. A última passageira que levei usava capuz e pagou adiantado. Dalia vendeu um tapete a ela. / The wheel turns again. My last passenger wore a hood and paid in advance. Dalia sold her a rug."
	},
	"desert_vultures": {
		"npc": LAYLA, "region": "Deserto de Azhar", "giver": "azhar_layla", "after": [], "advice": 16,
		"title": "O Chapéu do Trovão / Thunder's Hat",
		"story": "Um abutre roubou o chapéu do meu camelo. Ria, pode rir. Trovão não anda sem ele, e a caravana não anda sem Trovão. / A vulture stole my camel's hat. Laugh, go ahead. Thunder will not walk without it, and the caravan will not walk without Thunder.",
		"slay": "bone_vulture", "count": 5, "goal": "Derrote cinco abutres de osso ao todo / Defeat five bone vultures in total",
		"reward": {"gold": 160, "essence": 8}, "gear_reward": [], "xp": 540,
		"done_text": "Está furado e cheira a ninho. Ele adorou. / It has a hole and smells like a nest. He loves it."
	},
	"desert_well": {
		"npc": AMINA, "region": "Aldeia de Tamar", "giver": "azhar_amina", "after": [], "advice": 16,
		"title": "Água para Tamar / Water for Tamar",
		"story": "O poço de Tamar está desmoronando, e o oásis fica longe para quem é velho. Madeira de acácia, arenito e fibra de babosa: tudo isso o deserto dá, se a gente pedir com um machado. / Tamar's well is crumbling, and the oasis is far for old legs. Acacia wood, sandstone and aloe fiber: the desert gives all of it, if you ask with an axe.",
		"need": {"wood": 20, "stone": 20, "fiber": 10},
		"reward": {"gold": 190, "essence": 8}, "gear_reward": [], "xp": 560,
		"done_text": "Ouviu? Isso é balde batendo na água. Som mais bonito do deserto. / Hear that? That is a bucket hitting water. The finest sound in the desert."
	},
	"desert_hood": {
		"npc": DALIA, "region": "Acampamento Abandonado", "giver": "azhar_dalia", "after": ["desert_wagon"], "advice": 17,
		"title": "A Moça de Capuz / The Hooded Girl",
		"story": "Vendi um tapete a uma moça de capuz. Ela perguntou por um rei que ninguém aqui diz o nome, e montou barraca a sudeste do Portão do Sol. Faz dias que não vejo fumaça lá. Veja se ela está bem. / I sold a rug to a hooded girl. She asked about a king nobody here names, and pitched a tent southeast of the Sun Gate. I have seen no smoke there for days. See if she is all right.",
		"search_target": "finds", "goal": "Coisas da moça / The girl's things",
		"finds": [
			{"at": Vector2(-660.6, 124.6), "yaw": 0.3, "model": "backpack", "do": "Examinar / Examine", "name": "Mochila da moça / The girl's backpack", "hint": "Na frente da barraca / In front of the tent", "found": "Corda, um mapa do porto e meio pão. / Rope, a harbor map and half a loaf.",
				"read": "Bordado na alça: RORA. Embaixo, desfeitas com cuidado, duas letras a mais: A e U. / Stitched on the strap: RORA. Before it, carefully unpicked, two more letters: A and U."},
			{"at": Vector2(-657.0, 128.6), "yaw": 0.4, "model": "letter", "do": "Ler / Read", "name": "Bilhete na caixa vazia / Note in the empty box", "hint": "Perto da caixa aberta / By the open box", "found": "A caixa guardava um espelho de mão. / The box once held a hand mirror.",
				"read": "Se eu demorar, não me siga. O espelho sabe o caminho, e agora ele também sabe o meu. / If I take long, do not follow me. The mirror knows the way, and now he knows mine too."},
			{"at": Vector2(-653.6, 126.6), "yaw": -0.5, "model": "book", "do": "Ler / Read", "name": "Caderno de viagem / Travel notebook", "hint": "Do outro lado da fogueira apagada / Across the dead campfire", "found": "Alguém estudou as estátuas de Azhar. / Someone studied the statues of Azhar.",
				"read": "Doze reis na avenida, onze nomes. Baltar não quis me contar do décimo segundo. Vou perguntar às pedras: elas não mentem para me proteger. / Twelve kings on the avenue, eleven names. Baltar would not tell me about the twelfth. I will ask the stones: they do not lie to protect me."},
		],
		"reward": {"gold": 190, "essence": 10}, "gear_reward": [], "xp": 700,
		"done_text": "Rora. Então é esse o nome. Yusuf conhece as pedras de que ela fala. / Rora. So that is the name. Yusuf knows the stones she wrote about."
	},
	"desert_face": {
		"npc": YUSUF, "region": "Deserto de Azhar", "giver": "azhar_yusuf", "after": ["desert_hood"], "advice": 18,
		"title": "O Rei sem Rosto / The King without a Face",
		"story": "Uma história em três pedaços, e nenhum está inteiro. Comece na Avenida dos Reis, ao norte. Passe pelo Cemitério de Navios, a noroeste. Termine diante do Colosso Caído, a leste. Leia em ordem, ou ela mente. / One story in three pieces, none of them whole. Start at the Avenue of Kings, to the north. Go by the Ship Graveyard, to the northwest. End before the Fallen Colossus, to the east. Read in order, or it lies.",
		"search_target": "finds", "ordered": true,
		"finds": [
			{"at": Vector2(-752.0, -118.4), "yaw": 0.1, "model": "plaque", "do": "Ler / Read", "name": "Pedra dos doze reis / Stone of the twelve kings", "hint": "Leia a pedra da Avenida dos Reis, ao norte / Read the stone at the Avenue of Kings, to the north", "found": "Onze nomes e um buraco. / Eleven names and a hole.",
				"read": "Onze reis reinaram e descansaram. O décimo segundo perguntou por que descansar. O nome dele foi arrancado da pedra. / Eleven kings ruled and rested. The twelfth asked why rest at all. His name was torn from the stone."},
			{"at": Vector2(-849.0, -83.6), "yaw": 0.6, "model": "book", "do": "Ler / Read", "name": "Diário do último navio / Log of the last ship", "hint": "Ache o diário no Cemitério de Navios, a noroeste / Find the log at the Ship Graveyard, to the northwest", "found": "O mar foi embora numa noite só. / The sea left in a single night.",
				"read": "O rei Malrik mandou a morte se calar. O mar ouviu primeiro: recuou numa noite, e ficamos em pé na areia com as velas cheias. Em terra ninguém nos respondeu. / King Malrik ordered death to be silent. The sea heard first: it withdrew in one night, and we stood on sand with full sails. On land nobody answered us."},
			{"at": Vector2(-598.0, 3.0), "yaw": 0.0, "model": "plaque", "do": "Ler / Read", "name": "Base do Colosso / Base of the Colossus", "hint": "Leia a base do Colosso Caído, a leste / Read the base of the Fallen Colossus, to the east", "found": "Alguém passou o dedo na poeira há pouco. / Someone ran a finger through the dust not long ago.",
				"read": "“Nenhum eco se perderá. Todos serão meus.” Na poeira, letra apressada: ELE NÃO MORREU. ESTÁ ESPERANDO. R. / “No echo shall be lost. All shall be mine.” In the dust, in a hurried hand: HE DID NOT DIE. HE IS WAITING. R."},
		],
		"reward": {"gold": 230, "essence": 12}, "gear_reward": [], "xp": 860,
		"done_text": "Malrik. Fazia muito tempo que eu não dizia esse nome alto. Repare: o fogo baixou. / Malrik. I had not said that name aloud in a long time. Look: the fire went low."
	},
	"desert_court": {
		"npc": YUSUF, "region": "Sepulcros", "giver": "azhar_yusuf", "after": ["desert_face"], "advice": 19,
		"title": "A Corte que Não Descansa / The Court that Will Not Rest",
		"story": "Quem anda enfaixado entre os sepulcros já foi gente de lá. São os ecos da corte de Malrik, ainda esperando ordem. Dê descanso a dez deles. É gentileza, não briga. Eles é que não sabem disso. / Those who walk in bandages among the tombs were once people. They are the echoes of Malrik's court, still waiting for orders. Give rest to ten of them. It is kindness, not a fight. They just do not know it.",
		"slay": "sun_mummy", "count": 10, "goal": "Dê descanso a dez múmias do sol ao todo / Give rest to ten sun mummies in total",
		"reward": {"gold": 250, "essence": 13}, "gear_reward": [], "xp": 920,
		"done_text": "A última agradeceu. Eu ouvi daqui, e olhe que ouço mal. / The last one said thank you. I heard it from here, and my hearing is poor."
	},
	"desert_glass": {
		"npc": SAMIR, "region": "Campo de Vidro", "giver": "azhar_samir", "after": [], "advice": 18,
		"title": "Colheita de Vidro / Glass Harvest",
		"story": "No nordeste um raio cozinhou a areia e nasceu um campo de vidro. Tem cristal ali, e basilisco também. Os bichos gostam de se ver no reflexo. Tire quatro do caminho e me traga notícia. / To the northeast lightning baked the sand into a field of glass. There is crystal there, and basilisks too. They like their own reflection. Move four of them out of the way and bring me news.",
		"slay": "glass_basilisk", "count": 4, "goal": "Derrote quatro basiliscos de vidro ao todo / Defeat four glass basilisks in total",
		"reward": {"gold": 220, "crystal": 6, "essence": 10}, "gear_reward": [], "xp": 760,
		"done_text": "Raio não cai em céu limpo. Naquela noite o céu estava limpo. Só estou dizendo. / Lightning does not fall from a clear sky. The sky was clear that night. I am only saying."
	},
	"desert_worm": {
		"npc": TARIK, "region": "Poço do Devorador", "giver": "azhar_tarik", "after": ["desert_wagon"], "advice": 22,
		"title": "Aquilo que Mexe na Areia / The Thing that Moves the Sand",
		"story": "O Devorador engoliu a caravana do meu pai. O pai saiu, a caravana não. Zara diz que ele se vence com quatro pessoas. Sozinho dá, mas aí a história precisa ser muito boa. Fique longe quando a areia tremer. / The Devourer swallowed my father's caravan. Father got out, the caravan did not. Zara says it takes four people to beat it. Alone it can be done, but then the story had better be great. Stay away when the sand shakes.",
		"slay": "dune_devourer", "count": 1, "goal": "Derrote o Devorador das Areias, de preferência em grupo / Defeat the Sand Devourer, preferably in a group",
		"reward": {"gold": 420, "essence": 20, "crystal": 6}, "gear_reward": [], "xp": 1300,
		"done_text": "Você venceu! E tinha uma chaleira dentro? A chaleira do pai! Ainda está quente! / You won! And there was a kettle inside? Father's kettle! It is still warm!"
	},
	"desert_mirror": {
		"npc": ZARA, "region": "Deserto de Azhar", "giver": "azhar_zara", "after": ["desert_face", "desert_court"], "advice": 21,
		"title": "Reflexo Emprestado / Borrowed Reflection",
		"story": "Os djinns da miragem andam com cacos de luz no peito, e num deles vi um capuz passar. Não era reflexo meu. Eles rondam onde a trilha não vai. Traga o que sobrar de cinco deles. / The mirage djinns carry shards of light in their chests, and in one I saw a hood go by. It was not my reflection. They wander where no trail goes. Bring me what is left of five of them.",
		"slay": "mirage_djinn", "count": 5, "goal": "Derrote cinco djinns da miragem ao todo / Defeat five mirage djinns in total",
		"reward": {"gold": 380, "essence": 18, "crystal": 4}, "gear_reward": [], "xp": 1250,
		"done_text": "Ela está viva, e está perto. Quando o caminho se abrir, conte com a caravana inteira. Até com Trovão. / She is alive, and she is near. When the way opens, count on the whole caravan. Even Thunder."
	},
}

## Conversa antes do cartão, igual à da neve (SnowStory.SCENES).
const SCENES := {
	"desert_hood": {"deliver": [
		{"who": DALIA, "text": "Rora. Bonito nome. Curto demais para quem segura a xícara daquele jeito. / Rora. A pretty name. Too short for someone who holds a teacup like that."},
		{"who": DALIA, "text": "Ela não regateou. Só gente de palácio não regateia. / She did not haggle. Only palace people never haggle.", "choices": [
			["Ela é a princesa Aurora. / She is Princess Aurora.", "Então apague isso que você disse. Aqui a areia repete tudo. / Then unsay it. Around here the sand repeats everything."],
			["É só uma viajante. / She is just a traveler.", "Claro. E eu sou só uma tapeceira. / Of course. And I am only a weaver."]]},
	]},
	"desert_face": {"deliver": [
		{"who": YUSUF, "text": "Um rei mandou a morte se calar, e ela obedeceu. Do jeito dela: calou tudo em volta. / A king ordered death to be silent, and it obeyed. In its own way: it silenced everything around."},
		{"who": YUSUF, "text": "O povo raspou o rosto dele. Quem não tem rosto não é lembrado. Era para funcionar. / The people scraped off his face. Who has no face is not remembered. It was supposed to work."},
	]},
	"desert_mirror": {"deliver": [
		{"who": ZARA, "text": "Junte os cacos. Assim. Agora não respire em cima. / Put the shards together. Like so. Now do not breathe on them."},
		{"who": "No caco / In the shard", "text": "Uma moça de capuz atravessa um lugar sem sol. Ela para, olha para você e põe um dedo nos lábios. O caco escurece. / A hooded girl crosses a place with no sun. She stops, looks at you and puts a finger to her lips. The shard goes dark."},
	]},
}

## Textos soltos do deserto; entram em FarQuests.LORE.
const LORE_TAMAR := {"at": Vector2(-834.6, 72.4), "yaw": 0.5, "model": "sign", "name": "Placa do poço de Tamar / Tamar well sign", "read": "Um balde por pessoa. Dois por camelo. Três por sogra em visita. / One bucket per person. Two per camel. Three per visiting mother-in-law."}
const LORE_ARCHES := {"at": Vector2(-665.4, 28.4), "yaw": 0.4, "model": "plaque", "name": "Pedra dos exilados / Stone of the exiled", "read": "Saímos de Zahra na véspera. Voltamos três dias depois e não havia muralha, nem rua, nem cinza. Só areia lisa. Há quem a veja. Ela não espera ninguém. / We left Zahra the day before. Three days later we returned and there was no wall, no street, no ash. Only smooth sand. Some still see it. It waits for no one."}
const LORE_GLASS := {"at": Vector2(-603.6, -101.6), "yaw": 0.3, "model": "plaque", "name": "Marco do Campo de Vidro / Glass Field marker", "read": "O raio subiu. Quem estava aqui jura: não desceu do céu, subiu da areia, na mesma hora em que Zahra se calou. / The lightning rose. Those who were here swear it: it did not fall from the sky, it rose from the sand, at the very hour Zahra fell silent."}
const LORE_PIT := {"at": Vector2(-704.6, -31.6), "yaw": 0.5, "model": "sign", "name": "Aviso do Poço / Pit warning", "read": "DEVORADOR. Não entre só. Se entrou só, corra em volta, nunca em linha reta. Se venceu só, ninguém vai acreditar. Traga testemunha. / DEVOURER. Do not enter alone. If you did, run around it, never in a straight line. If you won alone, nobody will believe you. Bring a witness."}


## Missões que este morador oferece ou espera receber agora.
static func contact_ids(source: String, stages: Dictionary) -> Array:
	return QUESTS.keys().filter(func(id: String) -> bool: return QUESTS[id]["giver"] == source and (int(stages.get(id, 0)) > 0 or open(id, stages)))


static func open(id: String, stages: Dictionary) -> bool:
	return (QUESTS[id]["after"] as Array).all(func(before: String) -> bool: return int(stages.get(before, 0)) >= 3)
