extends RefCounted
## Capítulo II, Terras Nevadas: missões e conversas do Rei Baltar (docs/LORE_ATOS_1_A_40.md).
## Só dados e a regra de quem oferece o quê; o avanço fica em quests.gd (side_quest_stage) e a
## ordem do capítulo em campaign.gd. Três missões do capítulo já existiam: snow_hunter, snow_yeti e snow_chief.
##
## "giver" oferece; "taker" recebe, quando é outra pessoa (missão de conversa: pronta assim que aceita).
## "after": missões que precisam estar entregues. "advice": nível sugerido, não trava ninguém. "level": nível que trava o aceite.
## "slay" + "count": quantos derrotar. "reads": texto do mundo (FarQuests.LORE) que também precisa ser lido.

const BALTAR := "snow_baltar"
const BALTAR_NAME := "Rei Baltar / King Baltar"

const QUESTS := {
	"snow_fire": {
		"npc": "Torvak, Chefe da Galhada / Torvak, Antler Chief", "region": "Terras Nevadas", "giver": "snow_chief",
		"taker": "snow_elder", "taker_name": "Ulmar, Leitor de Auroras / Ulmar, Aurora Reader", "advice": 10,
		"title": "Gente do Fogo / People of the Fire",
		"story": "Faz tempo que ninguém cruza a passagem. Quer dizer, ninguém não. Teve uma moça de capuz. Comeu por três e não disse o nome. Conte a Ulmar que você chegou; ele anda vendo coisa no céu. / Nobody has crossed the pass in ages. Well, almost nobody. There was a hooded girl. She ate for three and never gave her name. Tell Ulmar you are here; he has been seeing things in the sky.",
		"need": {}, "reward": {"gold": 60}, "gear_reward": [], "xp": 220,
		"done_text": "Verde é visita. Ontem ficou verde. Achei que fosse a moça voltando, mas era você. Sem ofensa. / Green means guests. Yesterday it went green. I thought it was the girl coming back, but it was you. No offense."
	},
	"snow_patrol": {
		"npc": "Ivaro Rastro-Branco / Ivaro Whitetrack", "region": "Forte Caído", "giver": "snow_hunter", "after": ["snow_hunter"], "advice": 12,
		"title": "A Ronda que Não Acaba / The Endless Watch",
		"story": "Aquela pegada de bota fina sai do Forte Caído. No porão a guarda ainda marcha, congelada. Ninguém contou a ela que acabou. Desça lá e derrube o Comandante. / Those fine boot prints come from the Fallen Keep. In the cellar the guard still marches, frozen. Nobody told them it was over. Go down and defeat the Commander.",
		"slay": "frost_commander", "goal": "Derrote o Comandante Congelado no Forte Caído / Defeat the Frozen Commander in the Fallen Keep",
		"reward": {"gold": 140, "essence": 6}, "gear_reward": [], "xp": 380,
		"done_text": "Majestade? Então o rei não estava lá embaixo com eles. Rei que some deixa rastro. Bota de salto, por exemplo, rumo à cabana do Moko. Só vai. Não volta. / Majesty? So the king was not down there with them. A king who vanishes leaves tracks. Heeled boots, say, toward Moko's cabin. They go. They never come back."
	},
	"snow_wall": {
		"npc": "Ulmar, Leitor de Auroras / Ulmar, Aurora Reader", "region": "Altar do Inverno", "giver": "snow_elder", "after": ["snow_patrol", "snow_yeti"], "advice": 14,
		"title": "A Frase Raspada / The Scraped Words",
		"story": "No Altar do Inverno tem uma pedra com a mesma letra das ruínas da sua terra. Aqui a frase continua. Ou continuava. Vença o guardião e leia para mim; meus olhos só servem para o céu. / At the Winter Altar there is a stone in the same hand as the ruins of your land. Here the sentence goes on. Or used to. Beat the warden and read it for me; my eyes are only good for the sky.",
		"slay": "cave_warden", "reads": "winter_altar_words", "goal": "Derrote o Guardião do Altar e leia a pedra ao lado da entrada / Defeat the Altar Warden and read the stone by the entrance",
		"reward": {"gold": 160, "essence": 8, "crystal": 3}, "gear_reward": [], "xp": 460,
		"done_text": "Só se raspa uma frase por dois motivos: vergonha ou medo. Pelo tremido do risco, foram os dois. / There are only two reasons to scrape words away: shame or fear. Judging by the shaky hand, it was both."
	},
	"snow_red": {
		"npc": "Ulmar, Leitor de Auroras / Ulmar, Aurora Reader", "region": "Santuário da Aurora", "giver": "snow_elder", "after": ["snow_wall"], "advice": 16,
		"title": "Vermelho é Aviso / Red Means Warning",
		"story": "Lembra do que eu disse? Verde é visita, vermelho é aviso. Olhe para cima. A guarda do forte saiu do porão e ronda o Santuário da Aurora à noite. Gente cai e fica. Eco cai e volta. / Remember what I said? Green means guests, red means warning. Look up. The keep's guard has left the cellar and prowls the Aurora Sanctuary at night. People fall and stay down. Echoes fall and come back.",
		"slay": "echo_guard", "count": 4, "goal": "À noite, vença a guarda-eco perto do Santuário da Aurora / At night, defeat the echo guard near the Aurora Sanctuary",
		"reward": {"gold": 180, "essence": 10}, "gear_reward": [], "xp": 560,
		"done_text": "Eles não procuravam você. Procuravam alguém escondido. Fale com Hulda, no santuário: ela vê a neve inteira lá de cima. / They were not looking for you. They were looking for someone in hiding. Talk to Hulda at the sanctuary: she sees all the snow from up there."
	},
	"snow_crown": {
		"npc": "Hulda Olho-de-Âmbar / Hulda Ambereye", "region": "Picos de Gelo", "giver": "snow_owl", "after": ["snow_red"], "advice": 18,
		"title": "A Coroa do Pico / The Crown on the Peak",
		"story": "Uma coisa dourada brilha no covil do Yeti, e Yeti não usa ouro. Alguém subiu até lá só para jogar uma coroa fora. Traga. Quem joga coroa fora quer ser achado sem ela. / Something golden shines in the Yeti's den, and yetis do not wear gold. Someone climbed all that way to throw a crown away. Bring it. Whoever throws a crown away wants to be found without it.",
		"slay": "frost_yeti", "goal": "Derrote o Yeti nos Picos de Gelo e pegue a coroa / Defeat the Yeti at the Ice Peaks and take the crown",
		"reward": {"gold": 220, "essence": 10}, "gear_reward": [], "xp": 660,
		"done_text": "Por dentro, riscado à unha: não olhe para o espelho. Guarde com você. Voei sobre a neve inteira, e só uma chaminé solta fumaça para dois. / Inside, scratched by a fingernail: do not look at the mirror. Keep it with you. I flew over all the snow, and only one chimney smokes for two."
	},
	"snow_king": {
		"npc": "Moko, o Manso / Moko the Gentle", "region": "Cabana Soterrada", "giver": "snow_yeti", "after": ["snow_crown", "snow_chief"],
		"taker": BALTAR, "taker_name": BALTAR_NAME, "advice": 20,
		"title": "O Rei da Casa Afundada / The King of the Sunken House",
		"story": "A porta está aberta. Moko cansou de segurar. Vai lá falar com ele. Leva a coroa. / The door is open. Moko got tired of holding it. Go talk to him. Take the crown.",
		"need": {}, "reward": {"gold": 250, "essence": 12}, "gear_reward": [], "xp": 820,
		"done_text": "Agora só falta a menina. Ache Aurora antes dele. / Now only the girl is left. Find Aurora before he does."
	},
	"snow_boat": {
		"npc": BALTAR_NAME, "region": "Porto da Foz", "giver": BALTAR, "after": ["snow_king"],
		"taker": "harbor_pier", "taker_name": "Caio, mestre do porto / Caio, harbor master", "advice": 20,
		"title": "Um Barco para o Deserto / A Boat to the Desert",
		"story": "Leve meu anel ao mestre do porto, no Ermo. Ele me deve uma travessia e meia. A meia é uma longa história. / Take my ring to the harbor master, back in the Wilds. He owes me a crossing and a half. The half is a long story.",
		"need": {}, "reward": {"gold": 200}, "gear_reward": [], "xp": 420,
		"done_text": "Rei Baltar está vivo? Então a moça falou a verdade. Levei ela até onde o mar deixou. O resto ela fez olhando para um espelho. Quando o navio estiver pronto para o deserto, você é o primeiro da lista. / King Baltar is alive? Then the girl told the truth. I took her as far as the sea allowed. She did the rest looking into a mirror. When the ship is ready for the desert, you are first on the list."
	},
	# As relíquias dos reis antigos: três armaduras lendárias, só depois do capítulo. "level" aqui trava de verdade.
	"relic_grove": {
		"npc": BALTAR_NAME, "region": "Floresta do Ermo", "giver": BALTAR, "after": ["snow_boat"], "level": 22,
		"title": "A Coroa que Brotou / The Crown that Sprouted",
		"story": "Antes dos castelos, três reis dividiam isto aqui. O da mata deixou uma coroa que ainda brota na primavera. As pedras apagaram. Traga geodos e brasas, e ela acende. / Before the castles, three kings shared this land. The forest king left a crown that still sprouts in spring. Its stones went out. Bring geodes and embers, and it will light again.",
		"need": {"runic_geode": 4, "soul_ember": 10},
		"reward": {"gold": 300, "essence": 14}, "gear_reward": ["jade_lendario_helm", "jade_lendario_gloves", "jade_lendario_boots"], "xp": 900,
		"done_text": "Coroa, manoplas e botas. Se nascer folha, não arranque. Eu arranquei. Ele se ofende. / Crown, gauntlets and boots. If a leaf grows, do not pluck it. I did. It takes offense."
	},
	"relic_grove_heart": {
		"npc": BALTAR_NAME, "region": "Baixada do Sul", "giver": BALTAR, "after": ["relic_grove"], "level": 23,
		"title": "O Peito da Floresta / The Heart of the Forest",
		"story": "O resto da armadura só obedece a quem já defendeu a mata do fogo mais de uma vez. O Dragão Vermelho sempre volta ao covil. Volte você também. / The rest of the armor only obeys someone who has defended the forest from fire more than once. The Red Dragon always returns to its lair. So should you.",
		"slay": "red_dragon", "count": 3, "goal": "Derrote o Dragão Vermelho três vezes ao todo / Defeat the Red Dragon three times in total",
		"reward": {"gold": 400, "essence": 18}, "gear_reward": ["jade_lendario_armor", "jade_lendario_legs"], "xp": 1100,
		"done_text": "Agora está inteira. O rei da mata usava isso para jantar. Imagine a cadeira. / Now it is whole. The forest king wore this to dinner. Imagine the chair."
	},
	"relic_tide": {
		"npc": BALTAR_NAME, "region": "Brejo Sul", "giver": BALTAR, "after": ["relic_grove_heart"], "level": 25,
		"title": "O Elmo que Veio na Rede / The Helm in the Net",
		"story": "O segundo rei governava o que fica debaixo da água. Caio pescou o elmo dele e usou de balde por dez anos. Preciso de fragmentos da fenda para a joia e couro do brejo para as tiras. / The second king ruled what lies under the water. Caio fished up his helm and used it as a bucket for ten years. I need rift shards for the jewel and bog hide for the straps.",
		"need": {"rift_shard": 5, "bog_hide": 10},
		"reward": {"gold": 400, "essence": 18}, "gear_reward": ["mare_lendaria_helm", "mare_lendaria_gloves", "mare_lendaria_boots"], "xp": 1200,
		"done_text": "Elmo, manoplas e botas. O cheiro de peixe sai. Dizem. / Helm, gauntlets and boots. The fish smell goes away. So they say."
	},
	"relic_tide_heart": {
		"npc": BALTAR_NAME, "region": "Picos de Gelo", "giver": BALTAR, "after": ["relic_tide"], "level": 26,
		"title": "Água que Não Congela / Water that Never Freezes",
		"story": "O peitoral das profundezas foi levado para os Picos, e o Yeti gosta de coisa que brilha. Já conhece o caminho. / The breastplate of the deep was taken up to the Peaks, and the Yeti likes shiny things. You know the way.",
		"slay": "frost_yeti", "count": 3, "goal": "Derrote o Yeti três vezes ao todo / Defeat the Yeti three times in total",
		"reward": {"gold": 500, "essence": 22}, "gear_reward": ["mare_lendaria_armor", "mare_lendaria_legs"], "xp": 1400,
		"done_text": "Encoste o ouvido no peitoral. É o mar. Ou a minha barriga. / Put your ear to the breastplate. That is the sea. Or my stomach."
	},
	"relic_sun": {
		"npc": BALTAR_NAME, "region": "Baixada do Sul", "giver": BALTAR, "after": ["relic_tide_heart"], "level": 28,
		"title": "O Sol que Apagou / The Sun that Went Out",
		"story": "Do terceiro rei eu não gosto de falar. A coroa dele come luz. Para acordar isso é preciso coração de dragão, mais de um. Tem certeza? / I do not like to speak of the third king. His crown eats light. Waking it takes dragon hearts, more than one. Are you sure?",
		"need": {"dragon_heart": 3, "dragon_fang": 6},
		"reward": {"gold": 500, "essence": 22}, "gear_reward": ["onix_lendario_helm", "onix_lendario_gloves", "onix_lendario_boots"], "xp": 1600,
		"done_text": "Coroa, manoplas e botas. Se ela falar com você, não responda. / Crown, gauntlets and boots. If it speaks to you, do not answer."
	},
	"relic_sun_heart": {
		"npc": BALTAR_NAME, "region": "Terras Nevadas", "giver": BALTAR, "after": ["relic_sun"], "level": 30,
		"title": "O Soberano do Sol Negro / The Sovereign of the Black Sun",
		"story": "Falta o peitoral. Ele só se abre para quem ouviu o Dragão de Gelo rugir e ficou de pé. Quatro vezes. Eu contei. / Only the breastplate is left. It opens only for someone who heard the Ice Dragon roar and stayed standing. Four times. I counted.",
		"slay": "frost_dragon", "count": 4, "goal": "Derrote o Dragão de Gelo quatro vezes ao todo / Defeat the Ice Dragon four times in total",
		"reward": {"gold": 700, "essence": 30}, "gear_reward": ["onix_lendario_armor", "onix_lendario_legs"], "xp": 2000,
		"done_text": "Três reis, três armaduras, e quem veste é você. Eu fico com a coroa velha. Esquenta a orelha. / Three kings, three armors, and you are the one wearing them. I will keep my old crown. It warms my ears."
	},
}

## Conversas em várias falas, antes do botão de aceitar ou entregar. {"who", "text"} é uma fala;
## "choices" é uma pergunta do jogador: [o que ele diz, a resposta].
const SCENES := {
	"snow_yeti": {
		"offer": [
			{"who": "Moko, o Manso / Moko the Gentle", "text": "Moko precisa de carne e cogumelo. Para duas tigelas. Uma! Moko disse uma. / Moko needs meat and mushrooms. For two bowls. One! Moko said one."},
			{"who": "Voz atrás da porta / Voice behind the door", "text": "Atchim! / Achoo!"},
			{"who": "Moko, o Manso / Moko the Gentle", "text": "Foi a casa. Casa resfriada. / That was the house. House has a cold."},
		],
		"deliver": [
			{"who": "Voz atrás da porta / Voice behind the door", "text": "Diga que falta sal. / Tell them it needs salt."},
			{"who": "Moko, o Manso / Moko the Gentle", "text": "Amigo do Moko disse: deixa o dragão dormir. Moko não tem amigo. Esquece. / Moko's friend said: let the dragon sleep. Moko has no friend. Forget it."},
		],
	},
	"snow_king": {
		"offer": [
			{"who": "Moko, o Manso / Moko the Gentle", "text": "Moko mentiu. Moko tem amigo. Desculpa. / Moko lied. Moko has a friend. Sorry."},
		],
		"deliver": [
			{"who": BALTAR_NAME, "text": "Baltar, senhor do Forte Caído. Do que sobrou. Antes de mais nada: a sopa daqui não tem sal. / Baltar, lord of the Fallen Keep. Of what is left. First things first: the soup here has no salt."},
			{"who": BALTAR_NAME, "text": "Eu joguei essa coroa de um penhasco por um motivo. / I threw that crown off a cliff for a reason."},
			{"who": BALTAR_NAME, "text": "Ouvi o rugido parar. Você derrubou o segundo. / I heard the roar stop. You brought down the second one."},
			{"choices": [
				["Segundo o quê? / Second what?", "Tranca. Os dragões não guardavam tesouro nenhum. Guardavam uma porta. / Lock. The dragons were not guarding any treasure. They were guarding a door."],
				["Ele ia atacar a vila. / It was about to attack the village.", "Ia. E você fez certo pelos motivos certos. É assim que ele trabalha. / It was. And you did right for the right reasons. That is how he works."],
				["Por que não me avisou? / Why did you not warn me?", "Mandei o Moko avisar. Reconheço que foi um erro de estratégia. / I sent Moko to warn you. I admit it was a strategic mistake."],
			]},
			{"who": BALTAR_NAME, "text": "A frase que raspei no altar termina assim: um de nós não parou. O nome dele é Malrik. Foi rei quando isto tudo era um reino só, e não aceitou que ia acabar. / The words I scraped off the altar end like this: one of us did not stop. His name is Malrik. He was king when all this was one realm, and he would not accept that it would end."},
			{"who": BALTAR_NAME, "text": "Ele está preso num lugar igual a este, do avesso. Quem cai aqui ecoa lá. Ele quer todos os ecos para si. Já levou a minha guarda. / He is trapped in a place just like this one, inside out. Whoever falls here echoes there. He wants every echo for himself. He already took my guard."},
			{"who": BALTAR_NAME, "text": "Falta uma tranca, e a chave é um espelho de mão. Eu o dei à filha do Aldemar. Achei que ninguém procuraria no quarto de uma criança. / One lock is left, and the key is a hand mirror. I gave it to Aldemar's daughter. I thought nobody would look in a child's bedroom."},
			{"who": BALTAR_NAME, "text": "Ela veio aqui, de capuz, com cem perguntas. Eu disse que voltasse para casa. Foi a coisa mais covarde que já fiz, e olhe que me escondi atrás de um yeti. / She came here, hooded, with a hundred questions. I told her to go home. It was the most cowardly thing I ever did, and I hid behind a yeti."},
		],
	},
}

## O que se ouve ou se acha quando o chefe cai: só enquanto a missão dele não foi entregue.
const LAST_WORDS := {
	"frost_commander": ["snow_patrol", "Comandante Congelado", "“Majestade... o portão... está seguro?”"],
	"frost_yeti": ["snow_crown", "Uma coroa no covil", "Amassada, de ouro. Por dentro, riscado à unha: “não olhe para o espelho”."],
}

const BALTAR_LINES := [
	"Rei sem castelo ainda é rei. Rei sem meia é só um homem com frio. / A king without a castle is still a king. A king without socks is just a cold man.",
	"Moko ronca. Eu não disse isso. / Moko snores. You did not hear it from me.",
	"Meu comandante perguntou se o portão estava seguro? Vou descer lá e responder. Um dia. Em breve. / My commander asked if the gate was safe? I will go down and answer. One day. Soon.",
	"Se encontrar o Aldemar, diga que eu avisei. Não. Diga que sinto falta do xadrez. / If you see Aldemar, tell him I warned him. No. Tell him I miss the chess.",
	"Ainda uso a coroa? Uso. Esquenta a orelha. / Do I still wear the crown? I do. It keeps my ears warm.",
]

## No mundo ele fica ao lado da porta do Moko; quem põe é scripts/world/snow_folk.gd.
const BALTAR_PERSON := {"model": "", "name": BALTAR_NAME, "at": Vector2(98.6, 15.4), "yaw": -2.36, "lines": BALTAR_LINES}


## Missões do capítulo que `source` pode oferecer ou receber agora.
static func contact_ids(source: String, stages: Dictionary) -> Array:
	var out := []
	for id: String in QUESTS:
		var q: Dictionary = QUESTS[id]
		var stage := int(stages.get(id, 0))
		var who := str(q["giver"]) if stage == 0 else str(q.get("taker", q["giver"]))
		if who == source and (stage > 0 or open(id, stages)):
			out.append(id)
	return out


static func open(id: String, stages: Dictionary) -> bool:
	return (QUESTS[id].get("after", []) as Array).all(func(before: String) -> bool: return int(stages.get(before, 0)) >= 3)
