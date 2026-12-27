extends RefCounted
## O dia de cada morador de Azhar. Hora de 0 a 24; o último trecho vale até o primeiro do dia seguinte.
## [hora, o que faz, lugares, para onde olha]. Com vários lugares ele vai de um a outro.
const Storm = preload("res://scripts/world/desert_storm.gd")
const FIRE := Vector2(-61.4,22.4)
const FIRE_R := 2.3

static func seat(i: int) -> Vector2:
	return FIRE+Vector2.from_angle(TAU*i/7.+.9)*FIRE_R

const FOUNTAIN := Vector2(-59,16)
const DAYS := {
	"Zara": {"home":Vector2(-70,16.2),"slots":[
		[5.8,"track",[Vector2(-40,23),Vector2(-34,27),Vector2(-45,22)],Vector2(-30,27)],
		[9.5,"talk",[Vector2(-52.5,17.4)],Vector2(-53.6,18.6)],
		[12.,"look",[Vector2(-50.5,13.5),Vector2(-46,21)],Vector2(-30,24)],
		[17.4,"kindle",[FIRE+Vector2(1.4,0)],FIRE],
		[18.6,"sit0",[],FIRE],[22.5,"sleep",[],FIRE]]},
	"Samir": {"home":Vector2(-65,26),"slots":[
		[5.4,"mine",[Vector2(-70,-42),Vector2(-73,-41)],Vector2(-76,-45)],
		[11.,"rest",[Vector2(-65.6,13.6)],FOUNTAIN],
		[13.,"work",[Vector2(-70,20.4),Vector2(-71.6,21.2)],Vector2(-72.8,22.6)],
		[18.,"sit1",[],FIRE],[22.,"sleep",[],FIRE]]},
	"Layla": {"home":Vector2(8.2,73.4),"outside":true,"slots":[
		[5.8,"brush",[Vector2(8.2,73.4),Vector2(7.6,76.6)],Vector2(11,75)],
		[10.5,"carry",[Vector2(20.8,57.5),Vector2(6.5,71)],Vector2(25,53)],
		[14.,"brush",[Vector2(7.6,76.6),Vector2(5.4,70.8)],Vector2(11,75)],
		[18.,"rest",[Vector2(6.4,74.5)],Vector2(3,83)]]},
	"Amina": {"home":Vector2(-66.4,11.1),"slots":[
		[5.6,"water",[Vector2(-41.6,17.8),Vector2(-66.5,12.2)],Vector2(-28,13)],
		[11.5,"talk",[Vector2(-54,18.9)],Vector2(-52.5,17.4)],
		[13.2,"water",[Vector2(-41.6,17.8),Vector2(-62.4,17.2)],Vector2(-28,13)],
		[18.3,"sit2",[],FIRE],[21.8,"sleep",[],FIRE]]},
	"Yusuf": {"home":Vector2(-70,16.2),"slots":[
		[6.8,"rest",[Vector2(-61.9,13.5)],Vector2(-60,20)],
		[12.6,"look",[Vector2(-47.2,17.5)],Vector2(-28,13)],
		[17.6,"sit3",[],FIRE],[23.,"sleep",[],FIRE]]},
	"Dalia": {"home":Vector2(-58,8.2),"slots":[
		[6.,"sell",[Vector2(-63,8.9),Vector2(-61.7,8.9)],Vector2(-63,14)],
		[12.2,"talk",[Vector2(-56.2,12.9)],Vector2(-55,9.3)],
		[13.6,"sell",[Vector2(-63,8.9),Vector2(-64.2,8.9)],Vector2(-63,14)],
		[18.8,"sit4",[],FIRE],[21.4,"sleep",[],FIRE]]},
	"Faruk": {"home":Vector2(-44.6,27),"slots":[
		[5.5,"sweep",[Vector2(-64.6,14.6),Vector2(-57,12.9),Vector2(-55.4,18.6),Vector2(-61.8,19.4)],FOUNTAIN],
		[11.8,"sell",[Vector2(-67,16.9)],Vector2(-67,22)],
		[15.2,"sweep",[Vector2(-51.5,20.2),Vector2(-51.7,24.2),Vector2(-57.4,24.5)],Vector2(-55,22)],
		[19.2,"sleep",[],FIRE]]},
	"Tarik": {"home":Vector2(-65,26),"slots":[
		[6.6,"play",[Vector2(-62.4,16),Vector2(-59,12.6),Vector2(-55.6,16),Vector2(-59,19.4)],FOUNTAIN],
		[12.,"rest",[Vector2(-60.8,19.2)],FIRE],
		[13.,"play",[Vector2(-49.5,21),Vector2(-46,16.4),Vector2(-52.6,12.8),Vector2(-55.8,19)],FOUNTAIN],
		[18.4,"sit5",[],FIRE],[20.6,"sleep",[],FIRE]]},
}

## O que se ouve de quem está por perto. O nome da tarefa vem sem o número do banco.
const SAYS := {
	"track": ["Rastro fresco. Três riscos: escorpião.","O vento apaga tudo. Tem que ler cedo."],
	"mine": ["Mais uma pancada e sai.","Cobre bom canta quando bate."],
	"work": ["Isto vira panela até a noite.","Quem mexeu no meu martelo?"],
	"brush": ["Quieto, Trovão. Falta o outro lado.","Este cospe. Não diga que não avisei."],
	"water": ["Dois jarros e meio. O meio eu derramei.","A água do poço hoje está gelada."],
	"sweep": ["Varrer areia no deserto. Que profissão.","Limpei ali agora mesmo!"],
	"sell": ["Tapete que não voa, mas é honesto!","Pode olhar. Pisar, só de meia."],
	"talk": ["Dizem que uma moça de capuz passou aqui.","E o preço da tâmara, hein?","Torres azuis, eu vi! Voltei com testemunha e só tinha areia.","Depois dos Arcos, pro sul, não tem trilha. Por que será?"],
	"play": ["Eu vi a cidade de vidro! Vi sim! Aí pisquei.","Peguei você!","Sou o Devorador! Grrr!"],
	"rest": ["Sombra é riqueza.","Só mais um minutinho."],
	"look": ["Aquilo lá no sudeste... não, sumiu.","O céu está quieto demais.","Lá longe a areia se mexeu. Viu?"],
	"sit": ["Conta de novo a do rei que não quis acabar.","Minha avó nasceu em Zahra. Vai procurar Zahra no mapa, vai.","Lâmpada boa não treme. Era o que o velho dizia.","Fogo pequeno, conversa grande.","De noite as múmias andam. De dia também, mas à noite dá mais medo."],
	"storm": ["Pra dentro! Todo mundo pra dentro!","Fecha a porta!","Lá vem ela!"],
}

static func hour(director: Node) -> float:
	return fposmod(float(director.call("cycle")),1.)*24.

static func slot(who: String,h: float) -> Array:
	var list: Array = DAYS[who].slots
	var found: Array = list[-1]
	for s: Array in list:
		if h>=float(s[0]):
			found = s
	return found
