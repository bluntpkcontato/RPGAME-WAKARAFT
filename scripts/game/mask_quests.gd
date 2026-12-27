extends RefCounted
## As cinco armaduras com máscara (tools/alfaiate/cinco.py): conteúdo do nível 16 ao 20, entre os sets
## de classe (10) e as relíquias do Rei Baltar (22). Qualquer classe veste. Cada uma tem dono, lugar e
## motivo; a primeira missão dá elmo, luvas e botas, a segunda dá peitoral e calça.
## Mesmos campos de SnowStory.QUESTS; o avanço fica em quests.gd (side_quest_stage).

const APOTHECARY := "apothecary"
const BEATRIZ := "Beatriz, boticária / Apothecary Beatriz"
const IVARO := "Ivaro Rastro-Branco / Ivaro Whitetrack"
const ULMAR := "Ulmar, Leitor de Auroras / Ulmar, Aurora Reader"
const CAIO := "Caio, mestre do porto / Caio, harbor master"
const BRUNO := "Bruno, o Ferreiro / Bruno the Smith"

const QUESTS := {
	"mask_doctor": {
		"npc": BEATRIZ, "region": "Vila", "giver": APOTHECARY, "after": ["king_dragon"], "level": 16,
		"title": "O Bico do Doutor / The Doctor's Beak",
		"story": "Meu mestre entrava no brejo de máscara e cartola. Voltava sempre. A máscara ficou comigo, mas parou de filtrar. Traga engrenagens dos lobos mecânicos e glândulas de veneno, que eu faço o antídoto do filtro. / My master walked into the marsh in a mask and a top hat. He always came back. I kept the mask, but it no longer filters. Bring gears from the mecawolves and venom glands, and I will brew the filter's antidote.",
		"need": {"brass_gear": 10, "venom_gland": 5},
		"reward": {"gold": 180, "essence": 9}, "gear_reward": ["medico_cobre_helm", "medico_cobre_gloves", "medico_cobre_boots"], "xp": 520,
		"done_text": "Respire fundo. Cheirou a hortelã? Ótimo. Se cheirar a amêndoa, saia correndo. / Breathe in. Does it smell of mint? Good. If it smells of almonds, run."
	},
	"mask_doctor_coat": {
		"npc": BEATRIZ, "region": "Vila", "giver": APOTHECARY, "after": ["mask_doctor"], "level": 16,
		"title": "O Casaco com Caldeira / The Coat with a Boiler",
		"story": "O casaco carrega dois tanques nas costas, e quem os construiu foi o mesmo relojoeiro que perdeu o controle dos lobos mecânicos. Acabe com a matilha dele e o casaco é seu. / The coat carries two tanks on its back, built by the same clockmaker who lost control of the mecawolves. Put his pack to rest and the coat is yours.",
		"slay": "mecawolf", "count": 12, "goal": "Derrote doze lobos mecânicos ao todo / Defeat twelve mecawolves in total",
		"reward": {"gold": 220, "essence": 10}, "gear_reward": ["medico_cobre_armor", "medico_cobre_legs"], "xp": 600,
		"done_text": "Serviu direitinho. Não abra o frasco verde. Nem o outro verde. / A perfect fit. Do not open the green flask. Nor the other green one."
	},
	"mask_wolf": {
		"npc": IVARO, "region": "Terras Nevadas", "giver": "snow_hunter", "after": ["snow_patrol"], "level": 17,
		"title": "Andar com a Alcateia / Walking with the Pack",
		"story": "Minha avó caçava com os lobos, não contra eles. Usava a cara de um, de aço, para eles não estranharem. Para refazer o forro preciso de peles e de duas presas de alfa. / My grandmother hunted with the wolves, not against them. She wore the face of one, in steel, so they would not mind her. To redo the lining I need hides and two alpha fangs.",
		"need": {"hide": 20, "alpha_fang": 2},
		"reward": {"gold": 190, "essence": 9}, "gear_reward": ["lobo_boreal_helm", "lobo_boreal_gloves", "lobo_boreal_boots"], "xp": 560,
		"done_text": "Se um lobo uivar para você, responda baixo. É educação. / If a wolf howls at you, answer softly. It is good manners."
	},
	"mask_wolf_mane": {
		"npc": IVARO, "region": "Terras Nevadas", "giver": "snow_hunter", "after": ["mask_wolf"], "level": 17,
		"title": "O Manto da Avó / Grandmother's Mantle",
		"story": "O manto só passa para quem defende a alcateia. Os dentes-de-sabre estão levando os filhotes. Mostre a eles que a neve tem dono. / The mantle only goes to someone who defends the pack. The sabertooths are taking the pups. Show them the snow has an owner.",
		"slay": "frost_sabertooth", "count": 6, "goal": "Derrote seis tigres dente de sabre ao todo / Defeat six sabertooth tigers in total",
		"reward": {"gold": 240, "essence": 11}, "gear_reward": ["lobo_boreal_armor", "lobo_boreal_legs"], "xp": 640,
		"done_text": "Ficou melhor em você do que em mim. Em mim parecia um urso triste. / It looks better on you than on me. On me it looked like a sad bear."
	},
	"mask_oracle": {
		"npc": ULMAR, "region": "Terras Nevadas", "giver": "snow_elder", "after": ["snow_crown"], "level": 18,
		"title": "O Chapéu das Estrelas / The Hat of Stars",
		"story": "Antes de mim, quem lia a aurora era uma mulher de violeta. Ela bordava no chapéu cada estrela que via cair. Faltam cristais para as estrelas e seda para o bordado. / Before me, a woman in violet read the aurora. She stitched onto her hat every star she saw fall. It needs crystals for the stars and silk for the thread.",
		"need": {"crystal": 10, "spider_silk": 12},
		"reward": {"gold": 210, "essence": 10}, "gear_reward": ["oraculo_violeta_helm", "oraculo_violeta_gloves", "oraculo_violeta_boots"], "xp": 620,
		"done_text": "Ela previu que o chapéu serviria em alguém. Não disse que ia ser torto. / She foresaw the hat would fit someone. She did not say it would be crooked."
	},
	"mask_oracle_robe": {
		"npc": ULMAR, "region": "Santuário da Aurora", "giver": "snow_elder", "after": ["mask_oracle"], "level": 18,
		"title": "Vozes na Aurora / Voices in the Aurora",
		"story": "O manto dela ficou no Santuário, e a guarda-eco não deixa ninguém chegar perto. Vá à noite. Quando eles calarem, a aurora fala. / Her robe was left at the Sanctuary, and the echo guard lets no one near. Go at night. When they fall silent, the aurora speaks.",
		"slay": "echo_guard", "count": 10, "goal": "À noite, vença dez guardas-eco ao todo perto do Santuário da Aurora / At night, defeat ten echo guards in total near the Aurora Sanctuary",
		"reward": {"gold": 260, "essence": 12}, "gear_reward": ["oraculo_violeta_armor", "oraculo_violeta_legs"], "xp": 700,
		"done_text": "O céu ficou violeta agora há pouco. Ela gostou de você. / The sky just turned violet. She likes you."
	},
	"mask_oni": {
		"npc": CAIO, "region": "Porto da Foz", "giver": "harbor_pier", "after": ["harbor_pier", "king_dragon"], "level": 19,
		"title": "A Caixa do Outro Lado do Mar / The Crate from Across the Sea",
		"story": "Um navio de longe deixou uma caixa e nunca voltou. Dentro tem um demônio vermelho. Calma, é uma máscara. O sal comeu as placas e os cordões; traga couro e ferro que eu remonto. / A ship from far away left a crate and never came back. There is a red demon inside. Easy, it is a mask. Salt ate the plates and the cords; bring leather and iron and I will put it back together.",
		"need": {"leather": 8, "iron": 14},
		"reward": {"gold": 230, "essence": 11}, "gear_reward": ["oni_rubro_helm", "oni_rubro_gloves", "oni_rubro_boots"], "xp": 680,
		"done_text": "As gaivotas fugiram quando provei. Fiquei ofendido e aliviado. / The gulls fled when I tried it on. I was offended and relieved."
	},
	"mask_oni_plates": {
		"npc": CAIO, "region": "Porto da Foz", "giver": "harbor_pier", "after": ["mask_oni"], "level": 19,
		"title": "O Peitoral Roubado / The Stolen Breastplate",
		"story": "A caixa tinha mais peças. Os saqueadores encapuzados levaram o peitoral e as lâminas da saia, e estão vendendo uma por uma. Convença o bando a devolver. / The crate held more pieces. The hooded raiders took the breastplate and the skirt plates, and are selling them one by one. Convince the gang to give them back.",
		"slay": "hood_raider", "count": 15, "goal": "Derrote quinze saqueadores encapuzados ao todo / Defeat fifteen hooded raiders in total",
		"reward": {"gold": 280, "essence": 13}, "gear_reward": ["oni_rubro_armor", "oni_rubro_legs"], "xp": 760,
		"done_text": "Completa. Se o dono voltar, eu digo que o demônio saiu andando. Não é mentira. / Complete. If the owner returns, I will say the demon walked off. That is not a lie."
	},
	"mask_colossus": {
		"npc": BRUNO, "region": "Vila", "giver": "blacksmith", "after": ["stripes", "king_dragon"], "level": 20,
		"title": "Forja que Não Apaga / The Forge that Never Dies",
		"story": "Pedra que segura fogo por dentro. Meu pai morreu dizendo que dava para vestir. Traga ferrões incandescentes e escamas de obsidiana, e a gente descobre se ele era gênio ou teimoso. / Stone that holds fire inside. My father died saying you could wear it. Bring molten stingers and obsidian scales, and we will find out if he was a genius or just stubborn.",
		"need": {"molten_stinger": 12, "obsidian_scale": 5},
		"reward": {"gold": 250, "essence": 12}, "gear_reward": ["colosso_magma_helm", "colosso_magma_gloves", "colosso_magma_boots"], "xp": 740,
		"done_text": "Não queimou. Quer dizer, queimou a bancada. Você está bem, e é isso que importa. / It did not burn you. Well, it burned the bench. You are fine, and that is what matters."
	},
	"mask_colossus_heart": {
		"npc": BRUNO, "region": "Baixada do Sul", "giver": "blacksmith", "after": ["mask_colossus"], "level": 20,
		"title": "O Coração da Pedra / The Heart of the Stone",
		"story": "O peitoral está pronto e está frio. Falta o fogo do meio, e fogo desses só sai de dragão. O Vermelho voltou ao covil. Derrube-o de novo e traga a brasa no peitoral. / The breastplate is done, and it is cold. It lacks the fire in the middle, and that fire only comes from a dragon. The Red one is back in its lair. Bring it down again and carry the ember home in the breastplate.",
		"slay": "red_dragon", "count": 2, "goal": "Derrote o Dragão Vermelho duas vezes ao todo / Defeat the Red Dragon twice in total",
		"reward": {"gold": 320, "essence": 15}, "gear_reward": ["colosso_magma_armor", "colosso_magma_legs"], "xp": 840,
		"done_text": "Acendeu. Meu pai era gênio. E teimoso. Não chegue perto do feno. / It lit. My father was a genius. And stubborn. Stay away from the hay."
	},
}


## Missões que esta pessoa oferece ou espera receber agora.
static func contact_ids(source: String, stages: Dictionary) -> Array:
	return QUESTS.keys().filter(func(id: String) -> bool: return QUESTS[id]["giver"] == source and (int(stages.get(id, 0)) > 0 or open(id, stages)))


static func open(id: String, stages: Dictionary) -> bool:
	return (QUESTS[id]["after"] as Array).all(func(before: String) -> bool: return int(stages.get(before, 0)) >= 3)


## O que a exclamação de quem entrega deve mostrar: "ready", "new" ou "" (nada, ou ainda sem nível).
## Vale também para os moradores de Azhar (desert_story.gd).
static func mark(source: String, director: Node) -> String:
	var quests: Node = director.get("quests")
	var found := ""
	var stages: Dictionary = quests.get("side_quest_stage")
	for id: String in contact_ids(source, stages) + preload("res://scripts/game/desert_story.gd").contact_ids(source, stages):
		var state := str(quests.call("side_quest_marker_state", id, director))
		if state == "ready":
			return state
		if state == "new" and str(quests.call("level_problem", id, director)).is_empty():
			found = state
	return found
