extends RefCounted
## Aparência do personagem criado pelo jogador (criador de personagem 3D).
##
## Estrutura: cada CATEGORIA tem opções independentes. Uma opção pode ligar uma peça do
## modelo (objeto "<categoria>__<id>" em SK_Hero_Modular.glb), mexer em shape keys
## (blend shapes) ou só escolher uma cor. Tudo vira um Dictionary simples, salvo em
## profile["appearance"] e reaplicado no jogo por created_hero_visual.gd.
##
## Para acrescentar uma opção: gerar a peça em tools/blender/build_hero_parts.py e
## registrá-la aqui. Nenhum outro arquivo precisa mudar.

const SAVE_PATH := "user://hero_appearance.cfg"

## Ordem das abas do criador e o que cada uma mostra.
## Sem raça: por enquanto o jogador cria o personagem e escolhe só a classe.
## Só entram aqui opções que o modelo atual (cabeça esculpida) realmente tem; novas
## variações (narizes, olhos, cortes, barbas) voltam depois, já na qualidade da cabeça nova.
const TABS := [
	{"id": "rosto", "label": "Rosto", "fields": ["face_shape", "skin", "look", "eyes", "eye_color", "nose", "nose_size", "ears"]},
	{"id": "cabelo", "label": "Cabelo", "fields": ["hair", "hair_color"]},
	{"id": "corpo", "label": "Corpo", "fields": ["body_type", "bust", "hips", "height", "weight", "muscle"]},
	{"id": "roupa", "label": "Roupa", "fields": ["helm", "top", "top_color", "gloves", "bottom", "bottom_color", "feet"]},
	{"id": "ajustes", "label": "Ajustes finos", "fields": ["jaw_width", "chin_length", "cheeks_full", "brow_ridge", "face_width"]},
]

## Classes oferecidas no criador (o perfil guarda o id; a raça fica fixa em "human").
const CLASSES := [
	["guardian", "Guardião"], ["arcanist", "Arcanista"], ["ranger", "Patrulheiro"],
	["druid", "Druida"], ["necromancer", "Necromante"],
]

const LABELS := {
	"face_shape": "Formato do rosto", "ears": "Orelhas", "skin": "Tom de pele",
	"look": "Olhar", "eyes": "Pupila", "eye_color": "Cor dos olhos", "brows": "Sobrancelhas",
	"nose": "Nariz", "nose_size": "Tamanho do nariz", "bust": "Busto", "hips": "Quadril", "mouth": "Boca",
	"hair": "Cabelo", "hair_color": "Cor do cabelo", "beard": "Barba", "mustache": "Bigode",
	"body_type": "Tipo de corpo", "height": "Altura", "weight": "Peso", "muscle": "Músculos",
	"top": "Parte de cima", "top_color": "Cor de cima", "bottom": "Parte de baixo",
	"bottom_color": "Cor de baixo", "feet": "Calçado", "helm": "Elmo", "gloves": "Luvas",
	"jaw_width": "Mandíbula", "chin_length": "Queixo", "cheeks_full": "Bochechas",
	"brow_ridge": "Testa", "eye_height": "Altura dos olhos", "face_width": "Largura do rosto",
}

## Escolhas fechadas: id -> {label, part?, keys?}
const CHOICES := {
	"face_shape": {
		"oval": {"label": "Oval", "keys": {}},
		"quadrado": {"label": "Quadrado", "keys": {"jaw_width": 0.9, "chin_length": 0.2, "face_width": 0.3}},
		"fino": {"label": "Fino", "keys": {"face_width": 0.0, "chin_pointed": 0.6, "face_long": 0.5}},
		"redondo": {"label": "Redondo", "keys": {"cheeks_full": 1.0, "face_width": 0.5}},
		"triangular": {"label": "Triangular", "keys": {"chin_pointed": 1.0, "cheeks_full": 0.3}},
		"longo": {"label": "Longo", "keys": {"face_long": 1.0, "jaw_width": 0.4}},
	},
	# olhares desenhados (tools/make_olhares.py -> assets/characters/hero/olhares/T_Olhar_NN.png)
	"look": {
		"padrao": {"label": "Padrão"},
		"decidido": {"label": "Decidido", "look": 1},
		"carrancudo": {"label": "Carrancudo", "look": 2},
		"atento": {"label": "Atento", "look": 3},
		"sereno": {"label": "Sereno", "look": 4},
		"firme": {"label": "Firme", "look": 5},
		"cicatriz": {"label": "Cicatriz", "look": 6},
		"arregalado": {"label": "Arregalado", "look": 7},
		"lagrima": {"label": "Lágrima", "look": 8},
	},
	# narizes e orelhas: formas de scripts/player/body_sculpt.gd
	"nose": {
		"normal": {"label": "Reto", "keys": {}},
		"arrebitado": {"label": "Arrebitado", "keys": {"nose_arrebitado": 1.0}},
		"aquilino": {"label": "Aquilino", "keys": {"nose_aquilino": 1.0}},
		"batata": {"label": "Batata", "keys": {"nose_batata": 1.0}},
		"pontudo": {"label": "Pontudo", "keys": {"nose_pontudo": 1.0}},
		"narigao": {"label": "Narigão", "keys": {"nose_narigao": 1.0}},
	},
	"ears": {
		"normal": {"label": "Humana", "keys": {}},
		"pequena": {"label": "Pequena", "keys": {"ear_pequena": 1.0}},
		"abano": {"label": "De abano", "keys": {"ear_grande": 1.0}},
		"pontuda": {"label": "Pontuda", "keys": {"ear_elfa": 1.0}},
		"elfica": {"label": "Élfica longa", "keys": {"ear_elfa_longa": 1.0}},
		"goblin": {"label": "Goblin", "keys": {"ear_caida": 1.0}},
	},
	"eyes": {
		"normal": {"label": "Redonda", "part": "eye__padrao"},
		"fenda": {"label": "Fenda", "part": "eye__fenda"},
	},
	"hair": {
		# malhas de tools/blender/build_fitted_hair.py (a ordem aqui é a do criador)
		"careca": {"label": "Careca", "part": ""},
		"raspado": {"label": "Raspado", "part": "hair__raspado"},
		"curto": {"label": "Curto", "part": "hair__curto"},
		"topete": {"label": "Topete", "part": "hair__undercut_topete"},
		"atras": {"label": "Para trás", "part": "hair__atras"},
		"espetado": {"label": "Arrepiado", "part": "hair__espetado"},
		"heroi": {"label": "Juba", "part": "hair__heroi"},
		"moicano": {"label": "Moicano", "part": "hair__moicano"},
		"cortina": {"label": "Cortina", "part": "hair__cortina"},
		"lateral": {"label": "Franja lateral", "part": "hair__lateral"},
		"chanel": {"label": "Chanel", "part": "hair__chanel"},
		"medio": {"label": "Médio", "part": "hair__medio_ombro"},
		"longo": {"label": "Longo", "part": "hair__longo"},
		"ondulado": {"label": "Ondulado", "part": "hair__ondulado"},
		"coque": {"label": "Coque", "part": "hair__coque"},
		"rabo": {"label": "Rabo de cavalo", "part": "hair__rabo"},
		"samurai": {"label": "Samurai", "part": "hair__samurai"},
		"marias": {"label": "Maria-chiquinha", "part": "hair__marias"},
		"tranca": {"label": "Trança", "part": "hair__tranca"},
		"black": {"label": "Black power", "part": "hair__black"},
		"cachos": {"label": "Cachos", "part": "hair__cachos"},
		"dreads": {"label": "Dreads", "part": "hair__dreads"},
		"nago": {"label": "Trança nagô", "part": "hair__nago"},
	},
	# barba volta quando houver uma feita para a cabeça nova
	"beard": {
		"nenhuma": {"label": "Nenhuma", "part": ""},
	},
	"body_type": {
		"neutro": {"label": "Neutro", "keys": {}},
		"masculino": {"label": "Masculino", "keys": {"body_masculine": 1.0}},
		"feminino": {"label": "Feminino", "keys": {"fem_frame": 1.0}},
	},
	# carmesim, sombrio, safira e real usam o molde uns dos outros ("part"): assim a cor pintada
	# na folha de referência combina com o nome do set.
	"top": {
		# "extra": peça de outfits/<id>.glb; "_pele" é o peito que fica à mostra
		# roupa inicial: tools/alfaiate/iniciais.py (os ids antigos valem para quem já tem personagem)
		"camisa": {"label": "Camisa com suspensórios", "part": "top__suspensorio", "hides": [3, 5]},
		"colete": {"label": "Colete de couro", "part": "top__colete_couro", "hides": [3, 5]},
		"tunica": {"label": "Túnica com capuz", "part": "top__tunica_capuz", "hides": [3, 5]},
		"casaco": {"label": "Casaco de viajante", "part": "top__casaco_longo", "hides": [3, 5]},
		"gibao": {"label": "Gibão acolchoado", "part": "top__gibao_acolchoado", "hides": [3, 5]},
		"nenhuma": {"label": "Sem camisa", "part": ""},
		# armadura: peitoral com ombreiras (tools/blender/hunyuan/fit_chest.py)
		"dragao": {"label": "Peitoral de dragão", "part": "top__dragao", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"dragao_espiritual": {"label": "Peitoral do dragão espiritual", "part": "top__dragao_espiritual", "hides": [3, 5], "suit": []},
		"ferro": {"label": "Peitoral de ferro", "part": "top__ferro", "hides": [3, 5], "suit": []},
		"cavaleiro": {"label": "Peitoral de ferro azulado", "part": "top__cavaleiro", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"couro": {"label": "Peitoral de couro", "part": "top__couro", "hides": [3, 5], "suit": []},   # tools/make_armor_set.py
		"sombrio": {"label": "Peitoral sombrio", "part": "top__safira", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"carmesim": {"label": "Peitoral carmesim", "part": "top__sombrio", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"safira": {"label": "Peitoral de safira", "part": "top__real", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"musgo": {"label": "Peitoral de musgo", "part": "top__musgo", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"violeta": {"label": "Peitoral violeta", "part": "top__violeta", "hides": [3, 5], "suit": []},
		"ossario": {"label": "Couraça do Ossário", "part": "top__violeta", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"pelagem": {"label": "Peitoral de pelagem", "part": "top__pelagem", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"real": {"label": "Peitoral real", "part": "top__carmesim", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"noturno": {"label": "Peitoral noturno", "part": "top__noturno", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"andarilho": {"label": "Peitoral de andarilho", "part": "top__andarilho", "hides": [3, 5], "suit": []},   # tools/alfaiate/armaduras.py
		"mago": {"label": "Peitoral de mago", "part": "top__mago", "hides": [], "suit": [2, 3, 5]},   # tools/make_armor_set.py
		"feiticeiro": {"label": "Casaco de feiticeiro", "part": "top__feiticeiro", "hides": [3, 5], "suit": []},   # tools/alfaiate/sets.py
		"patrulheiro": {"label": "Manto de patrulheiro", "part": "top__patrulheiro", "hair_inside": true, "hides": [3, 5], "suit": []},   # tools/alfaiate/sets.py
		"arcano": {"label": "Manto arcano", "part": "top__arcano", "hides": [3, 5], "suit": []},   # tools/alfaiate/sets.py
		"cacador": {"label": "Colete de caçador", "part": "top__cacador", "hides": [3], "suit": []},   # tools/alfaiate/sets.py
		"alvorada": {"label": "Peitoral da alvorada", "part": "top__alvorada", "hides": [3, 5], "suit": []},   # tools/alfaiate/classes.py
		"astral": {"label": "Peitoral astral", "part": "top__astral", "hides": [3, 5], "suit": []},
		"ceifador": {"label": "Manto do Ceifador", "part": "top__astral", "hides": [3, 5], "suit": []},   # tools/alfaiate/classes.py
		"falcao": {"label": "Peitoral de falcão", "part": "top__falcao", "hair_inside": true, "hides": [3, 5], "suit": []},   # tools/alfaiate/classes.py
		"raizes": {"label": "Peitoral das raízes", "part": "top__raizes", "hides": [3, 5], "suit": []},   # tools/alfaiate/classes.py
		"urso": {"label": "Peitoral do urso", "part": "top__urso", "hides": [3, 5], "suit": []},   # tools/alfaiate/bichos.py
		"tigre": {"label": "Peitoral do tigre", "part": "top__tigre", "hides": [3, 5], "suit": []},   # tools/alfaiate/bichos.py
		"aguia": {"label": "Peitoral da águia", "part": "top__aguia", "hides": [3, 5], "suit": []},   # tools/alfaiate/bichos.py
		"golfinho": {"label": "Peitoral do golfinho", "part": "top__golfinho", "hides": [3, 5], "suit": []},   # tools/alfaiate/bichos.py
		"fenix": {"label": "Peitoral da fênix", "part": "top__fenix", "hides": [3, 5], "suit": []},   # tools/alfaiate/classes.py
		"serpe": {"label": "Peitoral da serpe", "part": "top__serpe", "hair_inside": true, "hides": [3, 5], "suit": []},   # tools/alfaiate/classes.py
		"lunar": {"label": "Peitoral do bosque lunar", "part": "top__lunar", "hides": [3, 5], "suit": []},   # tools/alfaiate/classes.py
		"jade_lendario": {"label": "Peitoral do bosque eterno", "part": "top__jade_lendario", "hides": [3, 5], "suit": []},   # tools/alfaiate/lendarias.py
		"onix_lendario": {"label": "Peitoral do sol negro", "part": "top__onix_lendario", "hides": [3, 5], "suit": []},   # tools/alfaiate/lendarias.py
		"mare_lendaria": {"label": "Peitoral das profundezas", "part": "top__mare_lendaria", "hides": [3, 5], "suit": []},   # tools/alfaiate/lendarias.py
		"oni_rubro": {"label": "Peitoral do oni rubro", "part": "top__oni_rubro", "hides": [3, 5], "suit": []},   # tools/alfaiate/cinco.py
		"lobo_boreal": {"label": "Peitoral do lobo boreal", "part": "top__lobo_boreal", "hides": [3, 5], "suit": []},   # tools/alfaiate/cinco.py
		"medico_cobre": {"label": "Peitoral de cobre", "part": "top__medico_cobre", "hides": [3, 5], "suit": []},   # tools/alfaiate/cinco.py
		"oraculo_violeta": {"label": "Peitoral do oráculo", "part": "top__oraculo_violeta", "hides": [3, 5], "suit": []},   # tools/alfaiate/cinco.py
		"colosso_magma": {"label": "Peitoral do colosso", "part": "top__colosso_magma", "hides": [3, 5], "suit": []},   # tools/alfaiate/cinco.py
		"jarl_gelo": {"label": "Peitoral do jarl do gelo", "part": "top__jarl_gelo", "hides": [3, 5], "suit": []},   # tools/alfaiate/regionais.py
		"escafandro": {"label": "Peitoral do escafandrista", "part": "top__escafandro", "hides": [3, 5], "suit": []},   # tools/alfaiate/regionais.py
	},
	"bottom": {
		"calca": {"label": "Calça de viagem", "part": "bottom__viagem", "hides": [4, 8, 9]},
		"calca_cintas": {"label": "Calça com cintas", "part": "bottom__cintas", "hides": [4, 8, 9]},
		"bermuda": {"label": "Calção", "part": "bottom__curta", "hides": [4]},
		"nenhuma": {"label": "Nenhuma", "part": ""},
		# armadura (tools/blender/hunyuan/fit_armor_pants.py)
		"dragao": {"label": "Calça de dragão", "part": "bottom__dragao", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"dragao_espiritual": {"label": "Calça do dragão espiritual", "part": "bottom__dragao_espiritual", "hides": [4, 8], "suit": []},
		"ferro": {"label": "Calça de ferro", "part": "bottom__ferro", "hides": [4, 8], "suit": []},
		"cavaleiro": {"label": "Calça de ferro azulado", "part": "bottom__cavaleiro", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"couro": {"label": "Calça de couro", "part": "bottom__couro", "hides": [4, 8, 9], "suit": []},   # tools/make_armor_set.py
		"sombrio": {"label": "Calça sombrio", "part": "bottom__safira", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"carmesim": {"label": "Calça carmesim", "part": "bottom__sombrio", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"safira": {"label": "Calça de safira", "part": "bottom__real", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"musgo": {"label": "Calça de musgo", "part": "bottom__musgo", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"violeta": {"label": "Calça violeta", "part": "bottom__violeta", "hides": [4, 8], "suit": []},
		"ossario": {"label": "Grevas do Ossário", "part": "bottom__violeta", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"pelagem": {"label": "Calça de pelagem", "part": "bottom__pelagem", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"real": {"label": "Calça real", "part": "bottom__carmesim", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"noturno": {"label": "Calça noturno", "part": "bottom__noturno", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"andarilho": {"label": "Calça de andarilho", "part": "bottom__andarilho", "hides": [4, 8], "suit": []},   # tools/alfaiate/armaduras.py
		"mago": {"label": "Calça de mago", "part": "bottom__mago", "hides": [4, 8, 9], "suit": [4, 8, 9]},   # tools/make_armor_set.py
		"feiticeiro": {"label": "Túnica longa de feiticeiro", "part": "bottom__feiticeiro", "hides": [4, 8], "suit": []},   # tools/alfaiate/sets.py
		"patrulheiro": {"label": "Calça de patrulheiro", "part": "bottom__patrulheiro", "hides": [4, 8], "suit": []},   # tools/alfaiate/sets.py
		"arcano": {"label": "Túnica arcana", "part": "bottom__arcano", "hides": [4, 8], "suit": []},   # tools/alfaiate/sets.py
		"cacador": {"label": "Calça de caçador", "part": "bottom__cacador", "hides": [4, 8], "suit": []},   # tools/alfaiate/sets.py
		"alvorada": {"label": "Calça da alvorada", "part": "bottom__alvorada", "hides": [4, 8], "suit": []},   # tools/alfaiate/classes.py
		"astral": {"label": "Calça astral", "part": "bottom__astral", "hides": [4, 8], "suit": []},
		"ceifador": {"label": "Túnica do Ceifador", "part": "bottom__astral", "hides": [4, 8], "suit": []},   # tools/alfaiate/classes.py
		"falcao": {"label": "Calça de falcão", "part": "bottom__falcao", "hides": [4, 8], "suit": []},   # tools/alfaiate/classes.py
		"raizes": {"label": "Calça das raízes", "part": "bottom__raizes", "hides": [4, 8], "suit": []},   # tools/alfaiate/classes.py
		"urso": {"label": "Calça do urso", "part": "bottom__urso", "hides": [4, 8], "suit": []},   # tools/alfaiate/bichos.py
		"tigre": {"label": "Calça do tigre", "part": "bottom__tigre", "hides": [4, 8], "suit": []},   # tools/alfaiate/bichos.py
		"aguia": {"label": "Calça da águia", "part": "bottom__aguia", "hides": [4, 8], "suit": []},   # tools/alfaiate/bichos.py
		"golfinho": {"label": "Calça do golfinho", "part": "bottom__golfinho", "hides": [4, 8], "suit": []},   # tools/alfaiate/bichos.py
		"fenix": {"label": "Calça da fênix", "part": "bottom__fenix", "hides": [4, 8], "suit": []},   # tools/alfaiate/classes.py
		"serpe": {"label": "Calça da serpe", "part": "bottom__serpe", "hides": [4, 8], "suit": []},   # tools/alfaiate/classes.py
		"lunar": {"label": "Calça do bosque lunar", "part": "bottom__lunar", "hides": [4, 8], "suit": []},   # tools/alfaiate/classes.py
		"jade_lendario": {"label": "Calça do bosque eterno", "part": "bottom__jade_lendario", "hides": [4, 8], "suit": []},   # tools/alfaiate/lendarias.py
		"onix_lendario": {"label": "Calça do sol negro", "part": "bottom__onix_lendario", "hides": [4, 8], "suit": []},   # tools/alfaiate/lendarias.py
		"mare_lendaria": {"label": "Calça das profundezas", "part": "bottom__mare_lendaria", "hides": [4, 8], "suit": []},   # tools/alfaiate/lendarias.py
		"oni_rubro": {"label": "Calça do oni rubro", "part": "bottom__oni_rubro", "hides": [4, 8], "suit": []},   # tools/alfaiate/cinco.py
		"lobo_boreal": {"label": "Calça do lobo boreal", "part": "bottom__lobo_boreal", "hides": [4, 8], "suit": []},   # tools/alfaiate/cinco.py
		"medico_cobre": {"label": "Calça de cobre", "part": "bottom__medico_cobre", "hides": [4, 8], "suit": []},   # tools/alfaiate/cinco.py
		"oraculo_violeta": {"label": "Calça do oráculo", "part": "bottom__oraculo_violeta", "hides": [4, 8], "suit": []},   # tools/alfaiate/cinco.py
		"colosso_magma": {"label": "Calça do colosso", "part": "bottom__colosso_magma", "hides": [4, 8], "suit": []},   # tools/alfaiate/cinco.py
		"jarl_gelo": {"label": "Calça do jarl do gelo", "part": "bottom__jarl_gelo", "hides": [4, 8], "suit": []},   # tools/alfaiate/regionais.py
		"escafandro": {"label": "Calça do escafandrista", "part": "bottom__escafandro", "hides": [4, 8], "suit": []},   # tools/alfaiate/regionais.py
	},
	# luvas: braçadeira + manopla (tools/blender/hunyuan/fit_armor_limb.py ... luva)
	"gloves": {
		"nenhuma": {"label": "Nenhuma", "part": ""},
		"tiras": {"label": "Braçadeiras de couro", "part": "gloves__tiras", "hides": []},   # tools/alfaiate/iniciais.py
		"dragao": {"label": "Luvas de dragão", "part": "gloves__dragao", "hides": [], "suit": [], "hand_color": "#372624", "grip_color": "#372624"},   # tools/alfaiate/armaduras.py
		"dragao_espiritual": {"label": "Luvas do dragão espiritual", "part": "gloves__dragao_espiritual", "hides": [], "suit": [], "hand_color": "#26302f", "grip_color": "#26302f"},
		"ferro": {"label": "Luvas de ferro", "part": "gloves__ferro", "hides": [], "suit": [], "hand_color": "#302d2b", "grip_color": "#302d2b"},
		"cavaleiro": {"label": "Luvas de ferro azulado", "part": "gloves__cavaleiro", "hides": [], "suit": [], "hand_color": "#2c2f36", "grip_color": "#2c2f36"},   # tools/alfaiate/armaduras.py
		"sombrio": {"label": "Braçadeiras sombrio", "part": "gloves__safira", "hides": [], "suit": [], "hand_color": "#2e2a2b", "grip_color": "#2e2a2b"},   # tools/alfaiate/armaduras.py
		"carmesim": {"label": "Braçadeiras carmesim", "part": "gloves__sombrio", "hides": [], "suit": [], "hand_color": "#2d2325", "grip_color": "#2d2325"},   # tools/alfaiate/armaduras.py
		"safira": {"label": "Braçadeiras de safira", "part": "gloves__real", "hides": [], "suit": [], "hand_color": "#2a2e3c", "grip_color": "#2a2e3c"},   # tools/alfaiate/armaduras.py
		"musgo": {"label": "Braçadeiras de musgo", "part": "gloves__musgo", "hides": [], "suit": [], "hand_color": "#352b20", "grip_color": "#352b20"},   # tools/alfaiate/armaduras.py
		"violeta": {"label": "Braçadeiras violeta", "part": "gloves__violeta", "hides": [], "suit": [], "hand_color": "#2d252f", "grip_color": "#2d252f"},
		"ossario": {"label": "Braçadeiras do Ossário", "part": "gloves__violeta", "hides": [], "suit": [], "hand_color": "#2d252f", "grip_color": "#2d252f"},   # tools/alfaiate/armaduras.py
		"pelagem": {"label": "Braçadeiras de pelagem", "part": "gloves__pelagem", "hides": [], "suit": [], "hand_color": "#3f2f27", "grip_color": "#3f2f27"},   # tools/alfaiate/armaduras.py
		"real": {"label": "Braçadeiras real", "part": "gloves__carmesim", "hides": [], "suit": [], "hand_color": "#4a382b", "grip_color": "#4a382b"},   # tools/alfaiate/armaduras.py
		"noturno": {"label": "Braçadeiras noturno", "part": "gloves__noturno", "hides": [], "suit": [], "hand_color": "#2a2425", "grip_color": "#2a2425"},   # tools/alfaiate/armaduras.py
		"andarilho": {"label": "Braçadeiras de andarilho", "part": "gloves__andarilho", "hides": [], "suit": [], "hand_color": "#50402f", "grip_color": "#50402f"},   # tools/alfaiate/armaduras.py
		"couro": {"label": "Braçadeiras de couro", "part": "gloves__couro", "hides": [6], "suit": [], "hand_color": "#4a2e20", "grip_color": "#4a2e20"},   # tools/make_armor_set.py
		"mago": {"label": "Luvas de mago", "part": "gloves__mago", "hides": [6, 7], "suit": [6, 7], "grip_color": "#8f949b"},   # tools/make_armor_set.py
		"alvorada": {"label": "Luvas da alvorada", "part": "gloves__alvorada", "hides": [], "suit": [], "hand_color": "#2b3150", "grip_color": "#2b3150"},   # tools/alfaiate/classes.py
		"astral": {"label": "Luvas astral", "part": "gloves__astral", "hides": [], "suit": [], "hand_color": "#2a2547", "grip_color": "#2a2547"},
		"ceifador": {"label": "Luvas do Ceifador", "part": "gloves__astral", "hides": [], "suit": [], "hand_color": "#2a2547", "grip_color": "#2a2547"},   # tools/alfaiate/classes.py
		"falcao": {"label": "Luvas de falcão", "part": "gloves__falcao", "hides": [], "suit": [], "hand_color": "#4a3222", "grip_color": "#4a3222"},   # tools/alfaiate/classes.py
		"raizes": {"label": "Luvas das raízes", "part": "gloves__raizes", "hides": [], "suit": [], "hand_color": "#4b3a26", "grip_color": "#4b3a26"},   # tools/alfaiate/classes.py
		"urso": {"label": "Luvas do urso", "part": "gloves__urso", "hides": [], "suit": [], "hand_color": "#3a2a1c", "grip_color": "#3a2a1c"},   # tools/alfaiate/bichos.py
		"tigre": {"label": "Luvas do tigre", "part": "gloves__tigre", "hides": [], "suit": [], "hand_color": "#2c2320", "grip_color": "#2c2320"},   # tools/alfaiate/bichos.py
		"aguia": {"label": "Luvas da águia", "part": "gloves__aguia", "hides": [], "suit": [], "hand_color": "#4a3626", "grip_color": "#4a3626"},   # tools/alfaiate/bichos.py
		"golfinho": {"label": "Luvas do golfinho", "part": "gloves__golfinho", "hides": [], "suit": [], "hand_color": "#3d6a94", "grip_color": "#3d6a94"},   # tools/alfaiate/bichos.py
		"fenix": {"label": "Luvas da fênix", "part": "gloves__fenix", "hides": [], "suit": [], "hand_color": "#6b1a20", "grip_color": "#6b1a20"},   # tools/alfaiate/classes.py
		"serpe": {"label": "Luvas da serpe", "part": "gloves__serpe", "hides": [], "suit": [], "hand_color": "#1f2a3c", "grip_color": "#1f2a3c"},   # tools/alfaiate/classes.py
		"lunar": {"label": "Luvas do bosque lunar", "part": "gloves__lunar", "hides": [], "suit": [], "hand_color": "#40303a", "grip_color": "#40303a"},   # tools/alfaiate/classes.py
		"jade_lendario": {"label": "Luvas do bosque eterno", "part": "gloves__jade_lendario", "hides": [], "suit": [], "hand_color": "#10302c", "grip_color": "#10302c"},   # tools/alfaiate/lendarias.py
		"onix_lendario": {"label": "Luvas do sol negro", "part": "gloves__onix_lendario", "hides": [], "suit": [], "hand_color": "#14122a", "grip_color": "#14122a"},   # tools/alfaiate/lendarias.py
		"mare_lendaria": {"label": "Luvas das profundezas", "part": "gloves__mare_lendaria", "hides": [], "suit": [], "hand_color": "#0f1a35", "grip_color": "#0f1a35"},   # tools/alfaiate/lendarias.py
		"oni_rubro": {"label": "Luvas do oni rubro", "part": "gloves__oni_rubro", "hides": [], "suit": [], "hand_color": "#1c1416", "grip_color": "#1c1416"},   # tools/alfaiate/cinco.py
		"lobo_boreal": {"label": "Luvas do lobo boreal", "part": "gloves__lobo_boreal", "hides": [], "suit": [], "hand_color": "#1a2740", "grip_color": "#1a2740"},   # tools/alfaiate/cinco.py
		"medico_cobre": {"label": "Luvas de cobre", "part": "gloves__medico_cobre", "hides": [], "suit": [], "hand_color": "#2c1d18", "grip_color": "#2c1d18"},   # tools/alfaiate/cinco.py
		"oraculo_violeta": {"label": "Luvas do oráculo", "part": "gloves__oraculo_violeta", "hides": [], "suit": [], "hand_color": "#1d1440", "grip_color": "#1d1440"},   # tools/alfaiate/cinco.py
		"colosso_magma": {"label": "Luvas do colosso", "part": "gloves__colosso_magma", "hides": [], "suit": [], "hand_color": "#191416", "grip_color": "#191416"},   # tools/alfaiate/cinco.py
		"jarl_gelo": {"label": "Luvas do jarl do gelo", "part": "gloves__jarl_gelo", "hides": [], "suit": [], "hand_color": "#3a2618", "grip_color": "#3a2618"},   # tools/alfaiate/regionais.py
		"escafandro": {"label": "Luvas do escafandrista", "part": "gloves__escafandro", "hides": [], "suit": [], "hand_color": "#23505c", "grip_color": "#23505c"},   # tools/alfaiate/regionais.py
	},
	# elmo: peça rígida de outfits/helm__<id>.glb (tools/blender/hunyuan/fit_helm.py);
	# "covers_head" esconde cabelo e rosto desenhado, "hides" [1] esconde a cabeça
	"helm": {
		"nenhum": {"label": "Nenhum", "part": ""},
		"dragao": {"label": "Elmo de dragão", "part": "helm__dragao", "hides": [], "hides_hair": true, "suit": [2]},   # mesmo modelo de dragao_espiritual, outra cor
		"dragao_espiritual": {"label": "Elmo do dragão espiritual", "part": "helm__dragao_espiritual", "hides": [], "hides_hair": true, "suit": [2]},
		"ferro": {"label": "Elmo de ferro", "part": "helm__ferro", "hides": [], "hides_hair": true, "suit": [2]},
		"cavaleiro": {"label": "Elmo de ferro azulado", "part": "helm__cavaleiro", "hides": [], "hides_hair": true, "suit": [2]},   # mesmo modelo de ferro, outra cor
		"carmesim": {"label": "Máscara demoníaca carmesim", "part": "helm__elmo_carmesim", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"real": {"label": "Elmo real", "part": "helm__elmo_real", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"sombrio": {"label": "Elmo de chifres sombrio", "part": "helm__elmo_sombrio", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"musgo": {"label": "Capuz do brejo", "part": "helm__elmo_musgo", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"violeta": {"label": "Caveira da cripta", "part": "helm__elmo_violeta", "hides": [1], "covers_head": true, "suit": [2]},
		"ossario": {"label": "Crânio do Ossário", "part": "helm__elmo_violeta", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"pelagem": {"label": "Crânio de fera", "part": "helm__elmo_pelagem", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"safira": {"label": "Elmo alado de safira", "part": "helm__elmo_safira", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"noturno": {"label": "Capuz noturno", "part": "helm__elmo_noturno", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"andarilho": {"label": "Turbante de andarilho", "part": "helm__elmo_andarilho", "hides": [1], "covers_head": true, "suit": [2]},   # tools/pintar_armaduras/elmos.py
		"mago": {"label": "Elmo de mago", "part": "helm__mago", "hides": [1], "covers_head": true, "suit": [1, 2]},   # tools/make_armor_set.py
		"feiticeiro": {"label": "Chapéu de feiticeiro", "part": "helm__feiticeiro", "hides": [], "suit": [], "hides_hair": false, "hat_line": 1.738},   # tools/alfaiate/sets.py
		"patrulheiro": {"label": "Capuz de patrulheiro", "part": "helm__patrulheiro", "hides": [], "suit": [], "hides_hair": true},   # tools/alfaiate/sets.py
		"arcano": {"label": "Diadema arcano", "part": "helm__arcano", "hair_ring": [1.740, 1.775, 0.123, 0.152], "hides": [], "suit": [], "hides_hair": false},   # tools/alfaiate/sets.py
		"cacador": {"label": "Chapéu de caçador", "part": "helm__cacador", "hides": [], "suit": [], "hides_hair": false, "hat_line": 1.742, "hat_drop": 0.0},   # tools/alfaiate/sets.py
		"alvorada": {"label": "Elmo da alvorada", "part": "helm__alvorada", "hides": [], "suit": [2], "hides_hair": true},   # tools/alfaiate/classes.py
		"astral": {"label": "Coroa astral", "part": "helm__astral", "hair_ring": [1.740, 1.775, 0.123, 0.152], "hides": [], "suit": [], "hides_hair": false},   # tools/alfaiate/classes.py
		"falcao": {"label": "Capuz de falcão", "part": "helm__falcao", "hides": [], "suit": [], "hides_hair": true},   # tools/alfaiate/classes.py
		"raizes": {"label": "Galhada das raízes", "part": "helm__raizes", "hair_ring": [1.740, 1.775, 0.123, 0.152], "hides": [], "suit": [], "hides_hair": false},   # tools/alfaiate/classes.py
		"urso": {"label": "Capuz do urso", "part": "helm__urso", "hides": [], "suit": [], "hides_hair": false, "hat_line": 1.752},   # tools/alfaiate/bichos.py
		"tigre": {"label": "Tiara do tigre", "part": "helm__tigre", "hair_ring": [1.740, 1.775, 0.123, 0.152], "hides": [], "suit": [], "hides_hair": false},   # tools/alfaiate/bichos.py
		"aguia": {"label": "Cocar da águia", "part": "helm__aguia", "hair_ring": [1.740, 1.775, 0.123, 0.152], "hides": [], "suit": [], "hides_hair": false},   # tools/alfaiate/bichos.py
		"golfinho": {"label": "Touca do golfinho", "part": "helm__golfinho", "hides": [], "suit": [], "hides_hair": false, "hat_line": 1.752},   # tools/alfaiate/bichos.py
		"fenix": {"label": "Tiara da fênix", "part": "helm__fenix", "hides": [], "suit": [], "hides_hair": false, "hair_ring": [1.740, 1.775, 0.123, 0.152]},   # tools/alfaiate/classes.py
		"serpe": {"label": "Diadema da serpe", "part": "helm__serpe", "hides": [], "suit": [], "hides_hair": false, "hair_ring": [1.740, 1.775, 0.123, 0.152]},   # tools/alfaiate/classes.py
		"lunar": {"label": "Chapéu do bosque lunar", "part": "helm__lunar", "hides": [], "suit": [], "hides_hair": false, "hat_line": 1.744},   # tools/alfaiate/classes.py
		"jade_lendario": {"label": "Elmo do bosque eterno", "part": "helm__jade_lendario", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/lendarias.py
		"onix_lendario": {"label": "Elmo do sol negro", "part": "helm__onix_lendario", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/lendarias.py
		"mare_lendaria": {"label": "Elmo das profundezas", "part": "helm__mare_lendaria", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/lendarias.py
		"oni_rubro": {"label": "Elmo do oni rubro", "part": "helm__oni_rubro", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/cinco.py
		"lobo_boreal": {"label": "Elmo do lobo boreal", "part": "helm__lobo_boreal", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/cinco.py
		"medico_cobre": {"label": "Elmo de cobre", "part": "helm__medico_cobre", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/cinco.py
		"oraculo_violeta": {"label": "Elmo do oráculo", "part": "helm__oraculo_violeta", "hides": [1], "covers_head": true, "suit": [2]},
		"ceifador": {"label": "Máscara do Ceifador", "part": "helm__oraculo_violeta", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/cinco.py
		"colosso_magma": {"label": "Elmo do colosso", "part": "helm__colosso_magma", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/cinco.py
		"jarl_gelo": {"label": "Elmo do jarl do gelo", "part": "helm__jarl_gelo", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/regionais.py
		"escafandro": {"label": "Elmo do escafandrista", "part": "helm__escafandro", "hides": [1], "covers_head": true, "suit": [2]},   # tools/alfaiate/regionais.py
	},
	"feet": {
		# roupa inicial: tools/alfaiate/iniciais.py
		"botas": {"label": "Botas de cadarço", "part": "feet__cadarco", "hides": [10]},
		"botas_fivela": {"label": "Botas de fivela", "part": "feet__fivela", "hides": [10]},
		"sapatos": {"label": "Sapatos de amarrar", "part": "feet__sapato", "hides": [10]},
		"descalco": {"label": "Descalço", "part": ""},
		"dragao": {"label": "Botas de dragão", "part": "feet__dragao", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"dragao_espiritual": {"label": "Botas do dragão espiritual", "part": "feet__dragao_espiritual", "hides": [9, 10], "suit": []},
		"ferro": {"label": "Botas de ferro", "part": "feet__ferro", "hides": [9, 10], "suit": []},
		"cavaleiro": {"label": "Botas de ferro azulado", "part": "feet__cavaleiro", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"couro": {"label": "Botas de couro", "part": "feet__couro", "hides": [10], "suit": []},   # tools/make_armor_set.py
		"sombrio": {"label": "Botas sombrio", "part": "feet__safira", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"carmesim": {"label": "Botas carmesim", "part": "feet__sombrio", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"safira": {"label": "Botas de safira", "part": "feet__real", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"musgo": {"label": "Botas de musgo", "part": "feet__musgo", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"violeta": {"label": "Botas violeta", "part": "feet__violeta", "hides": [9, 10], "suit": []},
		"ossario": {"label": "Botas do Ossário", "part": "feet__violeta", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"pelagem": {"label": "Botas de pelagem", "part": "feet__pelagem", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"real": {"label": "Botas real", "part": "feet__carmesim", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"noturno": {"label": "Botas noturno", "part": "feet__noturno", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"andarilho": {"label": "Botas de andarilho", "part": "feet__andarilho", "hides": [9, 10], "suit": []},   # tools/alfaiate/armaduras.py
		"mago": {"label": "Botas de mago", "part": "feet__mago", "hides": [10], "suit": [9, 10]},   # tools/make_armor_set.py
		"feiticeiro": {"label": "Botas de feiticeiro", "part": "feet__feiticeiro", "hides": [9, 10], "suit": []},   # tools/alfaiate/sets.py
		"patrulheiro": {"label": "Botas de patrulheiro", "part": "feet__patrulheiro", "hides": [9, 10], "suit": []},   # tools/alfaiate/sets.py
		"arcano": {"label": "Botas arcanas", "part": "feet__arcano", "hides": [9, 10], "suit": []},   # tools/alfaiate/sets.py
		"cacador": {"label": "Botas de caçador", "part": "feet__cacador", "hides": [9, 10], "suit": []},   # tools/alfaiate/sets.py
		"alvorada": {"label": "Botas da alvorada", "part": "feet__alvorada", "hides": [9, 10], "suit": []},   # tools/alfaiate/classes.py
		"astral": {"label": "Botas astral", "part": "feet__astral", "hides": [9, 10], "suit": []},
		"ceifador": {"label": "Botas do Ceifador", "part": "feet__astral", "hides": [9, 10], "suit": []},   # tools/alfaiate/classes.py
		"falcao": {"label": "Botas de falcão", "part": "feet__falcao", "hides": [9, 10], "suit": []},   # tools/alfaiate/classes.py
		"raizes": {"label": "Botas das raízes", "part": "feet__raizes", "hides": [9, 10], "suit": []},   # tools/alfaiate/classes.py
		"urso": {"label": "Botas do urso", "part": "feet__urso", "hides": [9, 10], "suit": []},   # tools/alfaiate/bichos.py
		"tigre": {"label": "Botas do tigre", "part": "feet__tigre", "hides": [9, 10], "suit": []},   # tools/alfaiate/bichos.py
		"aguia": {"label": "Botas da águia", "part": "feet__aguia", "hides": [9, 10], "suit": []},   # tools/alfaiate/bichos.py
		"golfinho": {"label": "Botas do golfinho", "part": "feet__golfinho", "hides": [9, 10], "suit": []},   # tools/alfaiate/bichos.py
		"fenix": {"label": "Botas da fênix", "part": "feet__fenix", "hides": [9, 10], "suit": []},   # tools/alfaiate/classes.py
		"serpe": {"label": "Botas da serpe", "part": "feet__serpe", "hides": [9, 10], "suit": []},   # tools/alfaiate/classes.py
		"lunar": {"label": "Botas do bosque lunar", "part": "feet__lunar", "hides": [9, 10], "suit": []},   # tools/alfaiate/classes.py
		"jade_lendario": {"label": "Botas do bosque eterno", "part": "feet__jade_lendario", "hides": [9, 10], "suit": []},   # tools/alfaiate/lendarias.py
		"onix_lendario": {"label": "Botas do sol negro", "part": "feet__onix_lendario", "hides": [9, 10], "suit": []},   # tools/alfaiate/lendarias.py
		"mare_lendaria": {"label": "Botas das profundezas", "part": "feet__mare_lendaria", "hides": [9, 10], "suit": []},   # tools/alfaiate/lendarias.py
		"oni_rubro": {"label": "Botas do oni rubro", "part": "feet__oni_rubro", "hides": [9, 10], "suit": []},   # tools/alfaiate/cinco.py
		"lobo_boreal": {"label": "Botas do lobo boreal", "part": "feet__lobo_boreal", "hides": [9, 10], "suit": []},   # tools/alfaiate/cinco.py
		"medico_cobre": {"label": "Botas de cobre", "part": "feet__medico_cobre", "hides": [9, 10], "suit": []},   # tools/alfaiate/cinco.py
		"oraculo_violeta": {"label": "Botas do oráculo", "part": "feet__oraculo_violeta", "hides": [9, 10], "suit": []},   # tools/alfaiate/cinco.py
		"colosso_magma": {"label": "Botas do colosso", "part": "feet__colosso_magma", "hides": [9, 10], "suit": []},   # tools/alfaiate/cinco.py
		"jarl_gelo": {"label": "Botas do jarl do gelo", "part": "feet__jarl_gelo", "hides": [9, 10], "suit": []},   # tools/alfaiate/regionais.py
		"escafandro": {"label": "Botas do escafandrista", "part": "feet__escafandro", "hides": [9, 10], "suit": []},   # tools/alfaiate/regionais.py
	},
}

## Paletas (id -> [rótulo, cor])
const COLORS := {
	"skin": [
		["porcelana", "Porcelana", "#f6d7c3"], ["clara", "Clara", "#efc4a3"],
		["pessego", "Pêssego", "#e3a882"], ["oliva", "Oliva", "#c99a6c"],
		["bronzeada", "Bronzeada", "#b67e56"], ["morena", "Morena", "#965f3d"],
		["castanha", "Castanha", "#7a4a2f"], ["escura", "Escura", "#5b3524"],
	],
	"hair_color": [
		["preto", "Preto", "#241a17"], ["castanho_escuro", "Castanho escuro", "#3b261d"],
		["castanho", "Castanho", "#5a3a2a"], ["ruivo", "Ruivo", "#9a4a25"],
		["loiro", "Loiro", "#c9a15e"], ["platinado", "Platinado", "#e2d6bd"],
		["grisalho", "Grisalho", "#8d8a86"], ["azul", "Azul", "#2f4f86"],
		["verde", "Verde", "#3f6e4a"], ["vinho", "Vinho", "#6b2635"],
		["preto_azulado", "Preto azulado", "#1b2233"], ["mel", "Mel", "#8a5a2c"],
		["acobreado", "Acobreado", "#b8602f"], ["branco", "Branco", "#eeebe6"],
		["vermelho", "Vermelho", "#a5262a"], ["rosa", "Rosa", "#c9738f"],
		["roxo", "Roxo", "#5b3f86"], ["turquesa", "Turquesa", "#2f8a8c"],
	],
	"eye_color": [
		["castanho", "Castanho", "#6a4129"], ["escuro", "Quase preto", "#2e1e17"],
		["mel", "Mel", "#a8702d"], ["verde", "Verde", "#4c7a45"],
		["azul", "Azul", "#3f6f9c"], ["cinza", "Cinza", "#6f7a80"],
		["ambar", "Âmbar", "#c08a22"], ["violeta", "Violeta", "#6c4b96"],
	],
	"top_color": [
		["pinho", "Verde pinho", "#3f6f5c"], ["ardosia", "Ardósia", "#4b6178"],
		["brasa", "Brasa", "#93432f"], ["ocre", "Ocre", "#b08a3e"],
		["linho", "Linho", "#cbbd9c"], ["ameixa", "Ameixa", "#6a4566"],
		["carvao", "Carvão", "#3a3a3d"], ["anil", "Anil", "#34477f"],
		["couro", "Couro", "#70452c"], ["musgo", "Musgo", "#5a6040"], ["creme", "Creme", "#dccdaa"], ["vinho", "Vinho", "#6b2a30"],
	],
	"bottom_color": [
		["terra", "Terra", "#5d4a3a"], ["castanho", "Castanho", "#4a3527"], ["carvao", "Carvão", "#2f2d2e"],
		["oliva", "Oliva", "#555a3a"], ["areia", "Areia", "#a38f6c"],
		["anil", "Anil", "#2e3a5c"], ["couro", "Couro", "#6b4a32"],
	],
}

## Controles deslizantes: id -> [mín, máx, padrão]
const SLIDERS := {
	"height": [0.92, 1.08, 1.0],
	"weight": [-1.0, 1.0, 0.0],
	"muscle": [0.0, 1.0, 0.2],
	"bust": [0.0, 1.0, 0.4], "hips": [0.0, 1.0, 0.4],   # só no corpo feminino
	"nose_size": [-1.0, 1.0, 0.0],
	"jaw_width": [0.0, 1.0, 0.0], "chin_length": [0.0, 1.0, 0.0],
	"cheeks_full": [0.0, 1.0, 0.0], "brow_ridge": [0.0, 1.0, 0.0],
	"eye_height": [0.0, 1.0, 0.0], "face_width": [0.0, 1.0, 0.0],
}

const DEFAULTS := {
	"face_shape": "oval", "skin": "clara", "look": "padrao", "eyes": "normal", "eye_color": "castanho",
	"nose": "normal", "ears": "normal",
	"hair": "topete", "hair_color": "castanho_escuro", "beard": "nenhuma",
	"body_type": "masculino",
	# colete de couro sobre camisa clara, calça areia, botas de cadarço (tools/alfaiate/iniciais.py)
	"top": "colete", "top_color": "couro", "bottom": "calca", "bottom_color": "areia", "feet": "botas", "helm": "nenhum", "gloves": "tiras",
}


## Roupa com que o personagem começava até 27/12/2026 (sem camisa, de bermuda).
const OLD_START := {"top": "nenhuma", "top_color": "brasa", "bottom": "bermuda", "bottom_color": "castanho", "feet": "botas"}

## Campos que só fazem sentido no corpo feminino (o criador os esconde nos outros).
const FEMININE_FIELDS := ["bust", "hips"]


static func is_feminine(app: Dictionary) -> bool:
	return str(app.get("body_type", "")) == "feminino"


static func kind(field: String) -> String:
	if CHOICES.has(field):
		return "choice"
	if COLORS.has(field):
		return "color"
	if SLIDERS.has(field):
		return "slider"
	return ""


## Opções de um campo como [[id, rótulo], ...] na ordem de exibição.
static func options(field: String) -> Array:
	var out := []
	if CHOICES.has(field):
		for id: String in CHOICES[field]:
			out.append([id, CHOICES[field][id]["label"]])
	elif COLORS.has(field):
		for row: Array in COLORS[field]:
			out.append([row[0], row[1]])
	return out


## Armadura (opção com "suit") vem de equipamento, nunca da escolha de aparência.
static func without_armor(app: Dictionary) -> Dictionary:
	var out := app.duplicate()
	for field: String in CHOICES:
		if CHOICES[field].get(out.get(field, ""), {}).has("suit"):
			out[field] = DEFAULTS[field]
	return out


## O que o criador de personagem oferece: tudo menos armadura.
static func creator_options(field: String) -> Array:
	return options(field).filter(func(o: Array) -> bool:
		return not CHOICES.get(field, {}).get(o[0], {}).has("suit"))


static func color(field: String, id: String) -> Color:
	for row: Array in COLORS.get(field, []):
		if row[0] == id:
			return Color(row[2])
	return Color(COLORS[field][0][2])


static func defaults() -> Dictionary:
	var out := DEFAULTS.duplicate()
	for id: String in SLIDERS:
		out[id] = SLIDERS[id][2]
	return out


static func normalize(raw: Variant) -> Dictionary:
	var out := defaults()
	if not raw is Dictionary:
		return out
	var src: Dictionary = raw
	if OLD_START.keys().all(func(k: String) -> bool: return src.get(k) == OLD_START[k]):
		src = src.duplicate()   # quem ficou com a roupa padrão antiga passa para a nova
		for field: String in OLD_START:
			src[field] = DEFAULTS[field]
		src["gloves"] = DEFAULTS["gloves"]
	for field: String in out:
		if not src.has(field):
			continue
		var v: Variant = src[field]
		match kind(field):
			"choice":
				if v is String and CHOICES[field].has(v):
					out[field] = v
			"color":
				if v is String and options(field).any(func(o: Array) -> bool: return o[0] == v):
					out[field] = v
			"slider":
				if v is float or v is int:
					out[field] = clampf(float(v), SLIDERS[field][0], SLIDERS[field][1])
	return out


static func randomized(rng: RandomNumberGenerator = null) -> Dictionary:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var out := defaults()
	for field: String in out:
		match kind(field):
			"choice", "color":
				var opts := options(field)
				out[field] = opts[r.randi() % opts.size()][0]
			"slider":
				if field in ["height", "weight", "muscle", "bust", "hips", "nose_size"]:
					out[field] = snappedf(r.randf_range(SLIDERS[field][0], SLIDERS[field][1]) * 0.7 + SLIDERS[field][2] * 0.3, 0.01)
				else:
					out[field] = snappedf(r.randf_range(0.0, 0.6), 0.01) if r.randf() < 0.5 else 0.0
	# armadura (opção com "suit") vem de equipamento, não do sorteio de aparência
	for field: String in CHOICES:
		if CHOICES[field].get(out[field], {}).has("suit"):
			out[field] = DEFAULTS[field]
	return out


## Regiões do corpo que ficam com a roupa de baixo da armadura (sem pele à mostra entre as
## peças), na mesma codificação de hidden_regions.
static func suit_regions(app: Dictionary) -> int:
	var mask := 0
	for field: String in CHOICES:
		for r: int in CHOICES[field].get(app.get(field, ""), {}).get("suit", []):
			mask |= 1 << r
	return mask


## O elmo escolhido cobre a cabeça inteira (some cabelo e rosto desenhado).
static func covers_head(app: Dictionary) -> bool:
	return bool(CHOICES["helm"].get(app.get("helm", ""), {}).get("covers_head", false))


## O capuz esconde o cabelo mas deixa o rosto à mostra.
static func hides_hair(app: Dictionary) -> bool:
	return covers_head(app) or bool(CHOICES["helm"].get(app.get("helm", ""), {}).get("hides_hair", false))


## Quanto a aba desce por metro de distância da cabeça.
static func hat_drop(app: Dictionary) -> float:
	return float(CHOICES["helm"].get(app.get("helm", ""), {}).get("hat_drop", 0.6))


## Roupa com aljava nas costas: o cabelo comprido fica por dentro do manto.
static func hair_inside(app: Dictionary) -> bool:
	return CHOICES["top"].get(app.get("top", ""), {}).get("hair_inside", false)


## Altura da aba do chapéu (m, pose de repouso): o cabelo acima dela some. 0 = sem chapéu.
static func hat_line(app: Dictionary) -> float:
	return float(CHOICES["helm"].get(app.get("helm", ""), {}).get("hat_line", 0.0))


## Peças do modelo que ficam visíveis para esta aparência.
static func parts(app: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for field: String in CHOICES:
		var opt: Dictionary = CHOICES[field].get(app.get(field, ""), {})
		var p: String = opt.get("part", "")
		if not p.is_empty():
			out.append(p)
	if is_feminine(app) and str(CHOICES["top"].get(app.get("top", ""), {}).get("part", "")).is_empty():
		out.append("top__faixa")   # sem parte de cima, a personagem feminina usa a faixa
	return out


## Valores de blend shape (nome -> valor) desta aparência.
static func blend_shapes(app: Dictionary) -> Dictionary:
	var out := {}
	for field: String in CHOICES:
		var opt: Dictionary = CHOICES[field].get(app.get(field, ""), {})
		for k: String in opt.get("keys", {}):
			out[k] = maxf(float(out.get(k, 0.0)), float(opt["keys"][k]))
	for field: String in ["jaw_width", "chin_length", "cheeks_full", "brow_ridge", "eye_height", "face_width"]:
		out[field] = clampf(float(out.get(field, 0.0)) + float(app.get(field, 0.0)), 0.0, 1.0)
	var w := float(app.get("weight", 0.0))
	out["body_thin"] = maxf(0.0, -w)
	out["body_heavy"] = maxf(0.0, w)
	out["body_muscular"] = float(app.get("muscle", 0.0))
	# Estilo do jogo (RPG estilizado), por cima das escolhas: cabeça maior (~7 cabeças),
	# ombros largos, tronco e membros cheios. Vale para todo herói criado.
	for k: String in STYLE_BASE:
		out[k] = clampf(float(out.get(k, 0.0)) + STYLE_BASE[k], 0.0, 2.0)
	var nose := float(app.get("nose_size", 0.0))
	out["nose_big"] = maxf(0.0, nose)
	out["nose_small"] = maxf(0.0, -nose)
	if is_feminine(app):
		out["fem_bust"] = float(app.get("bust", 0.4))
		out["fem_hips"] = float(app.get("hips", 0.4))
		out["shoulders_wide"] = 0.0
		out["body_muscular"] = float(out["body_muscular"]) * 0.35
	# debaixo de elmo ou capuz a orelha volta ao normal, senão atravessa a peça
	if hides_hair(app):
		for k: String in out:
			if k.begins_with("ear_"):
				out[k] = 0.0
	return out


## Base de proporção do estilo (somada às shape keys da aparência).
const STYLE_BASE := {
	# (a cabeça maior vem do osso head em created_hero_visual.gd: escala rígida,
	#  cabelo e barba continuam encaixados)
	# a anatomia (peito, abdômen, V, braços, pernas) agora é esculpida na malha
	# (tools/blender/hero_body.py); aqui só um reforço leve de ombro e volume
	"shoulders_wide": 0.8,
	"body_muscular": 0.1,
}


## Regiões do corpo escondidas pela roupa (bits do uniform hidden_regions).
static func hidden_regions(app: Dictionary) -> int:
	var mask := 0
	for field: String in ["top", "bottom", "feet", "helm", "gloves"]:
		var opt: Dictionary = CHOICES[field].get(app.get(field, ""), {})
		for r: int in opt.get("hides", []):
			mask |= 1 << r
	return mask


static func save(app: Dictionary, char_name: String, class_id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("hero", "appearance", normalize(app))
	cfg.set_value("hero", "name", char_name)
	cfg.set_value("hero", "class", class_id)
	cfg.set_value("hero", "starter_clothes", 2)
	cfg.save(SAVE_PATH)


static func load_saved() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return {}
	var app := normalize(cfg.get_value("hero", "appearance", {}))
	# salvo de antes das roupas novas: o criador tirava a camisa sozinho; abre com a inicial
	if int(cfg.get_value("hero", "starter_clothes", 1)) < 2 and app["top"] == "nenhuma":
		for field: String in OLD_START.keys() + ["gloves"]:
			app[field] = DEFAULTS[field]
	return {
		"appearance": app,
		"name": str(cfg.get_value("hero", "name", "")),
		"class": str(cfg.get_value("hero", "class", "")),
	}
