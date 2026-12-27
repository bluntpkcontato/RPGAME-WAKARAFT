extends RefCounted
## Materiais de efeito nascem e morrem a cada golpe. Quando o último de um tipo some, o Godot joga
## fora o shader dele, e o próximo golpe compila tudo de novo (uns 10 ms por flecha). Aqui ficam
## guardados os últimos de cada lugar do código, só para o shader continuar pronto: cada efeito
## segue com o seu próprio material e pode mudar a cor dele à vontade.

const HELD := 6
static var _held := {}      # lugar -> [próxima posição, materiais]


static func standard(site: StringName) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	_hold(site, m)
	return m


static func particles(site: StringName) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	_hold(site, m)
	return m


static func _hold(site: StringName, m: Material) -> void:
	var row: Array = _held.get_or_add(site, [0, []])
	var kept: Array = row[1]
	if kept.size() < HELD:
		kept.append(m)
		return
	kept[int(row[0])] = m
	row[0] = (int(row[0]) + 1) % HELD
