extends Node3D
## Os moradores ficam fora da cena estática para usar os mesmos serviços e falas do Ermo.
const Map = preload("res://scripts/world/desert_map.gd")
const Vendor = preload("res://scripts/world/desert_vendor.gd")
const Resident = preload("res://scripts/world/desert_resident.gd")
const Life = preload("res://scripts/world/desert_life.gd")
const Nav = preload("res://scripts/world/desert_nav.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
const Flame = preload("res://scripts/world/desert_fire.gd")
const Camel = preload("res://scripts/world/desert_camel.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Build = preload("res://scripts/core/world_build.gd")
const Story = preload("res://scripts/game/desert_story.gd")
const QuestMark = preload("res://scripts/world/quest_mark.gd")

## nome, título, roupa, cor, corpo, altura, pano, barra, véu, fala
const PEOPLE := [
	["Zara","Zara, guia da caravana / Zara, Caravan Guide","merchant","bc4a32",{"skin":"morena","body_type":"feminino","hair":"medio","hair_color":"preto","feet":"botas"},1.,"a32940","fbad32",true,
		"Perdi a carroça na trilha a sudeste. O escorpião atravessou a roda com o ferrão! Pra ir à pirâmide, siga as bandeiras pelo oásis. E se vir torres onde o mapa só mostra areia, não me pergunte: eu também vi, e também ninguém acreditou. / I lost my wagon on the southeast trail. A scorpion drove its stinger right through the wheel! To reach the pyramid, follow the flags past the oasis. And if you see towers where the map shows only sand, do not ask me: I saw them too, and nobody believed me either."],
	["Samir","Samir, garimpeiro / Samir, Prospector","smith","246382",{"skin":"bronzeada","hair_color":"grisalho","feet":"botas"},1.04,"213667","e3ce9f",false,
		"O cobre fica a noroeste, junto às pedras verdes. Vou cedo e volto antes do sol rachar. Se a areia tremer perto da pirâmide, saia do círculo. / Copper lies northwest, by the green stones. I go early and return before the sun splits rocks. If the sand shakes near the pyramid, leave the circle."],
	["Layla","Layla, cameleira / Layla, Camel Keeper","merchant","9054a4",{"skin":"escura","body_type":"feminino","hair_color":"preto","feet":"botas"},.98,"efa741","70235c",true,
		"Duas marcas largas? Siga meus camelos até a carroça. Três riscos finos? Escorpião. Se o vento mudar de cor, abaixe perto de um camelo. Só tem um canto onde eles empacam, ao sul dos Arcos: cheiram água de uma fonte que não existe. / Two wide prints? Follow my camels to the wagon. Three thin cuts? Scorpion. If the wind changes color, crouch beside a camel. There is only one corner where they balk, south of the Arches: they smell water from a fountain that is not there."],
	["Amina","Amina, aguadeira / Amina, Water Carrier","merchant","2c8f86",{"skin":"castanha","body_type":"feminino","hair_color":"preto","feet":"botas"},.96,"f2e2bd","1b7f84",true,
		"Encho o jarro no oásis e trago pra praça. Todo dia. O oásis nunca pergunta por quê. / I fill the jar at the oasis and bring it to the square. Every day. The oasis never asks why."],
	["Yusuf","Yusuf, contador de histórias / Yusuf, Storyteller","merchant","6e5a86",{"skin":"morena","hair_color":"branco","beard":"longa","feet":"botas"},.95,"efe6d2","6e5a86",false,
		"Debaixo da pirâmide dorme uma corte inteira. Esperam um rei que não aceitou ir embora. A cidade dele, Zahra, tentou o mesmo truque: não morreu, só deixou de estar. Venha à fogueira de noite, que eu conto o resto. / A whole court sleeps under the pyramid. They wait for a king who refused to leave. His city, Zahra, tried the same trick: it did not die, it only stopped being there. Come to the fire at night and I will tell the rest."],
	["Dalia","Dalia, tapeceira / Dalia, Rug Weaver","merchant","c9782c",{"skin":"bronzeada","body_type":"feminino","hair_color":"castanho","feet":"botas"},1.,"c2443a","ffdb93",false,
		"Cada tapete leva quarenta dias. Este levou quarenta e um: teve tempestade. / Each rug takes forty days. This one took forty-one: there was a storm."],
	["Faruk","Faruk, do chá / Faruk, the Tea Man","smith","8a4b2d",{"skin":"escura","hair_color":"preto","feet":"botas"},1.02,"3f6b4a","f5bc44",false,
		"De manhã eu varro a areia. À tarde ela volta. Somos colegas de trabalho. / I sweep the sand in the morning. It returns in the afternoon. We are coworkers."],
	["Tarik","Tarik, aprendiz / Tarik, Apprentice","merchant","3f79a8",{"skin":"morena","hair_color":"preto","feet":"botas"},.72,"e2b13c","246382",false,
		"Um dia vou ver o Devorador de perto! Não conta pra Amina. / One day I will see the Devourer up close! Do not tell Amina."],
]

func _ready() -> void:
	Build.begin(self)
	add_child(Storm.new())
	var nav := Nav.new()
	add_child(nav)
	_fireside()
	var vendor := Vendor.new()
	vendor.name = "Npc_merchant"
	vendor.role = "merchant"
	vendor.nav = nav
	vendor.position = Map.world(Vector2(-55,9.32))
	vendor.display_name = "Nadir, Poções / Nadir, Potions"
	vendor.rest_yaw = PI
	vendor.outfit = ["merchant",Color("097477"),{"skin":"castanha","hair_color":"preto","feet":"botas"}]
	add_child(vendor)
	_dress(vendor,"14a29a","ffdd93",false)
	for p: Array in PEOPLE:
		await Build.breathe()
		var one := Resident.new()
		one.name = p[0]
		one.who = p[0]
		one.nav = nav
		one.display_name = p[1]
		one.uniform = [p[2],Color(p[3])]
		one.appearance = p[4]
		one.scale = Vector3.ONE*float(p[5])
		one.story = p[9]
		one.stops = [Map.world(Life.DAYS[p[0]].home)]
		if Story.CONTACTS.has(p[0]):
			one.set_meta("contact",Story.CONTACTS[p[0]])
			one.add_to_group("journal_contacts")
			one.add_child(QuestMark.new())
		add_child(one)
		_dress(one,p[6],p[7],p[8])

## A roda da fogueira: todo mundo acaba aqui quando o sol baixa.
func _fireside() -> void:
	var art := Art.new()
	var mid := Map.world(Life.FIRE)
	for i in 9:
		var a := TAU*i/9.
		art.gem(mid+Vector3(cos(a)*.72,.07,sin(a)*.72),Vector3(.2,.17,.2),"8d5136" if i%2 else "b0714a",6)
	for i in 4:
		var d := Vector3.RIGHT.rotated(Vector3.UP,i*PI/4+.3)
		art.rod(mid+d*.52+Vector3.UP*.06,mid-d*.3+Vector3.UP*.34,.075,.06,"4a241c",6)
	for i in 7:
		var at := Life.seat(i)
		var p := Map.world(at)
		var dye: String = ["c2443a","1b7f84","6e5a86","c9782c","246382","a32940","097477"][i]
		art.rod(p+Vector3.UP*-.05,p+Vector3.UP*.30,.34,.36,dye,10)
		art.rod(p+Vector3.UP*.30,p+Vector3.UP*.37,.37,.30,"ffdb93",10)
	art.finish(self,"Roda")
	add_child(Flame.new())

	if DisplayServer.get_name()!="headless":
		for spec: Array in [
			[Vector2(19,53), Vector2(2.56,4.78),2.17,"af2f35","10566d",true],
			[Vector2(13,62), Vector2(3.36,2.44),.81,"126783","d45b25",true],
			[Vector2(-31,29), Vector2(4.11,2.81),3.35,"326c60","7f2237",false],
			[Vector2(-42,30), Vector2(4.62,3.53),1.32,"522d79","da8d2e",true],
			[Vector2(11,75), Vector2(2.95,3.9),.01,"197f76","9e2836",true]]:
			await Build.breathe()
			var camel := Camel.new()
			camel.center = spec[0]
			camel.circuit = spec[1]
			camel.offset = spec[2]
			camel.cloth = spec[3]
			camel.border = spec[4]
			camel.saddle = spec[5]
			camel.name = "Camel%d"%get_child_count()
			add_child(camel)
	Build.done(self)

func _dress(npc: Node3D,cloth: String,trim: String,veil: bool) -> void:
	var found := npc.find_children("*","Skeleton3D",true,false)
	if found.is_empty():
		return
	var sk := found[0] as Skeleton3D
	if sk.find_bone("head")<0:
		return
	for hair in sk.get_parent().find_children("hair__*","MeshInstance3D",true,false):
		hair.hide()
	var wrap := BoneAttachment3D.new()
	wrap.bone_name = "head"
	sk.add_child(wrap)
	var art := Art.new()
	for j in 5:
		var tilt := .108*sin(j*2.16)
		var r := .202+.019*sin(j*.91)+(.036 if npc.name=="Npc_merchant" else 0.)
		var rot := Basis(Vector3.FORWARD,tilt)
		art.taper(Vector3(0,.205+j*.031,0),Vector2(r,r*1.1),Vector2(r+.003,r*1.11),.06,trim if j==2 else cloth,12,.0,rot)
	art.gem(Vector3(0,.353,0),Vector3(.194,.091,.21),cloth,12)
	for s: float in [-1,1]:
		var at := Vector3(s*.176,.191,.043)
		art.rod(at,at+Vector3(s*.05,-.29,.07),.072,.053,cloth)
		art.gem(at+Vector3(s*.05,-.29,.07),Vector3(.042,.063,.038),trim)
	art.rod(Vector3(0,-.083,0),Vector3(0,-.011,0),.256,.192,cloth,12)
	art.rod(Vector3(0,-.092,0),Vector3(0,-.066,0),.247,.245,trim,12)
	if veil:
		art.rod(Vector3(0,-.035,0),Vector3(0,.053,0),.215,.189,cloth,12)
		for s: float in [-1,1]:
			for j in 3:
				art.gem(Vector3(s*(.092+.049*j),.016-.029*j,.192-.027*j),Vector3(.023,.046,.016),"ffcb47",6)
	if npc.name=="Npc_merchant":
		for j in 3:
			art.gem(Vector3(0,.371+j*.041,0),Vector3(.219-.029*j,.084,.244-.031*j),trim if j==0 else cloth,12)
		art.rod(Vector3(.09,.37,0),Vector3(.276,.708,-.04),.069,.005,"d83a49",5)
		art.rod(Vector3(.096,.37,.06),Vector3(.204,.631,.068),.054,.005,"f3c356",5)
	if npc.name=="Samir":
		for side: float in [-1,1]:
			art.rod(Vector3(side*.134,.039,.074),Vector3(side*.045,-.126,.149),.068,.047,"635257",6)
			art.rod(Vector3(side*.121,.054,.106),Vector3(side*.053,-.107,.174),.046,.032,"e3d3ab",6)
	for s: float in [-1,1]:
		art.gem(Vector3(0,.257,s*.243),Vector3(.048,.062,.024),"ffc748",6)
		art.gem(Vector3(0,.256,s*.267),Vector3(.024,.031,.011),"148886",6)
	art.finish(wrap,"Linho")

