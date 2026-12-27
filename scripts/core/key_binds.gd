extends Node
## Autoload "KeyBinds": as teclas que o jogador escolheu (Configurações > Controles).
## Cada ação tem duas vagas, de teclado ou de botão do mouse. O controle (gamepad) não muda.
## Guarda só o que saiu do padrão, em user://teclas.cfg.

signal changed

const PATH := "user://teclas.cfg"
const PairTranslation = preload("res://scripts/core/pair_translation.gd")
## Botões do mouse são números negativos, para caber na mesma lista das teclas.
const LEFT := -MOUSE_BUTTON_LEFT
const RIGHT := -MOUSE_BUTTON_RIGHT
const MIDDLE := -MOUSE_BUTTON_MIDDLE
const MOUSE := [LEFT, RIGHT, MIDDLE, -MOUSE_BUTTON_XBUTTON1, -MOUSE_BUTTON_XBUTTON2]
## Esc sai de qualquer tela e Enter abre a conversa: não mudam. F11 é a tela cheia.
const RESERVED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_F11]
## [grupo, [[ação, nome, tecla, segunda tecla], ...]]
const GROUPS := [
	["Poderes / Powers", [
		["attack", "Ataque / Attack", LEFT, KEY_J],
		["guard", "Escudo ou segundo ataque / Shield or second attack", RIGHT, 0],
		["power_1", "Poder 1 / Power 1", KEY_1, 0],
		["power_2", "Poder 2 / Power 2", KEY_2, 0],
		["power_3", "Poder 3 / Power 3", KEY_3, 0],
		["power_4", "Poder 4 / Power 4", KEY_4, 0],
		["power_5", "Poder 5 / Power 5", KEY_5, 0],
		["special", "Especial / Special", KEY_Q, KEY_K],
		["technique", "Técnica / Technique", KEY_T, 0],
		["swap_style", "Alternar elemento, arma ou feras / Swap element, weapon or beasts", KEY_H, 0],
		["cycle_target", "Trocar alvo / Next target", KEY_TAB, KEY_X],
		["clear_target", "Soltar alvo / Clear target", KEY_C, 0],
	]],
	["Poções / Potions", [
		["potion", "Poção de vida / Health potion", KEY_R, 0],
		["mana_potion", "Poção de mana / Mana potion", KEY_F, 0],
		["aid", "Curativo / Bandage", KEY_Z, 0],
	]],
	["Movimento / Movement", [
		["move_forward", "Para cima / Up", KEY_W, KEY_UP],
		["move_back", "Para baixo / Down", KEY_S, KEY_DOWN],
		["move_left", "Para a esquerda / Left", KEY_A, KEY_LEFT],
		["move_right", "Para a direita / Right", KEY_D, KEY_RIGHT],
		["jump", "Pular e voar mais alto / Jump and fly up", KEY_SPACE, 0],
		["dodge", "Esquivar e galopar / Dodge and gallop", KEY_SHIFT, 0],
		["walk", "Andar devagar e descer / Walk and fly down", KEY_CTRL, 0],
		["mount", "Montar / Ride", KEY_G, 0],
	]],
	["Mundo e amigos / World and friends", [
		["interact", "Interagir / Interact", KEY_E, 0],
		["loot", "Escolher itens da sacolinha / Pick from loot bag", KEY_V, 0],
		["campfire", "Acender fogueira / Light campfire", KEY_B, 0],
		["emote", "Danças e emojis / Dances and emojis", KEY_O, 0],
		["chat", "Conversa / Chat", KEY_U, 0],
		["party", "Grupo / Party", KEY_Y, 0],
	]],
	["Telas / Screens", [
		["inventory", "Mochila / Backpack", KEY_I, 0],
		["map", "Mapa / Map", KEY_M, 0],
		["talents", "Poderes e atributos / Powers and attributes", KEY_P, 0],
		["journal", "Diário de missões / Quest journal", KEY_L, 0],
		["next_quest", "Seguir a próxima missão / Track next quest", KEY_N, 0],
	]],
]

var binds := {}          # ação -> [tecla, segunda tecla]; 0 = vazia
var defaults := {}
var titles := {}
var _letters := RegEx.new()      # letras de tecla dentro dos textos do jogo
var _owner_of := {}      # "P" -> "talents", pelo padrão


func _enter_tree() -> void:
	for group: Array in GROUPS:
		for row: Array in group[1]:
			defaults[row[0]] = [row[2], row[3]]
			titles[row[0]] = row[1]
			for code: int in [row[2], row[3]]:
				if code > 0 and not str(row[0]).begins_with("move_"):
					_owner_of[OS.get_keycode_string(code)] = row[0]
	binds = defaults.duplicate(true)
	# "(P)", "L diário", "Aperte G", "Beber · R", "V ou Esc fecha", "Q: estourar as marcas"
	var k := "([A-Z]|Ctrl)"
	_letters.compile("(?<=\\()%s(?=\\))|(?<=[Aa]perte |[Pp]ress |[Ss]egure |[Hh]old |com |with )%s\\b|(?<=· )%s(?=$|\\n| ou Esc| or Esc| monta\\b| rides\\b| antídoto)|(?<=^)%s(?=:| ou Esc| or Esc| diário| journal)" % [k, k, k, k])
	_load()
	_apply()


# --- Consulta --------------------------------------------------------------------------

## A ação foi apertada agora neste evento? (sem repetição de tecla segurada)
func hit(event: InputEvent, action: String) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventKey and event.physical_keycode == 0:      # tecla mandada por programa, sem posição física
		return int(event.keycode) != 0 and int(event.keycode) in binds[action]
	return event.is_action_pressed(action)


## Nome curto da tecla em uso, para a barra e as dicas.
func label(action: String) -> String:
	for code: int in binds.get(action, []):
		if code != 0:
			return key_name(code)
	return "–"


static func key_name(code: int) -> String:
	if code == 0:
		return "–"
	match code:
		LEFT: return "Esq."
		RIGHT: return "Dir."
		MIDDLE: return "Meio"
		KEY_SPACE: return "Espaço"
		KEY_UP: return "↑"
		KEY_DOWN: return "↓"
		KEY_LEFT: return "←"
		KEY_RIGHT: return "→"
	if code < 0:
		return "M%d" % (4 if code == -MOUSE_BUTTON_XBUTTON1 else 5)
	# a mesma posição tem outra letra em outros teclados (AZERTY, por exemplo)
	var shown := code
	if DisplayServer.get_name() != "headless":
		shown = DisplayServer.keyboard_get_label_from_physical(code as Key)
	return OS.get_keycode_string(shown if shown != 0 else code)


## Alguma ação usa esta tecla ou botão?
func uses(code: int) -> bool:
	return binds.values().any(func(pair: Array) -> bool: return code in pair)


func is_default() -> bool:
	return binds == defaults


## Troca as letras que o texto cita ("Mochila (I)") pelas que o jogador usa.
func fix_text(text: String) -> String:
	var found := _letters.search_all(text)
	for i in range(found.size() - 1, -1, -1):
		var letter := found[i].get_string()
		var action := str(_owner_of.get(letter, ""))
		if action.is_empty() or OS.find_keycode_from_string(letter) in binds[action]:
			continue
		text = text.substr(0, found[i].get_start()) + label(action) + text.substr(found[i].get_end())
	return text


# --- Troca -----------------------------------------------------------------------------

## Tecla ou botão do evento, ou 0 quando não serve.
static func code_of(event: InputEvent) -> int:
	if event is InputEventKey:
		var code := int(event.physical_keycode if event.physical_keycode != 0 else event.keycode)
		return 0 if code in RESERVED else code
	if event is InputEventMouseButton and -int(event.button_index) in MOUSE:
		return -int(event.button_index)
	return 0


## Põe a tecla na vaga. Se outra ação usava essa tecla, ela fica com a que saiu daqui.
## Devolve a ação que cedeu a tecla ("" = nenhuma).
func assign(action: String, slot: int, code: int) -> String:
	var old: int = binds[action][slot]
	if old == code:
		return ""
	var gave := ""
	for other: String in binds:
		for i in 2:
			if code != 0 and binds[other][i] == code and not (other == action and i == slot):
				binds[other][i] = old
				if other != action:
					gave = other
	binds[action][slot] = code
	_commit()
	return gave


func reset() -> void:
	binds = defaults.duplicate(true)
	_commit()


func _commit() -> void:
	_apply()
	_save()
	changed.emit()


func _apply() -> void:
	for action: String in binds:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		else:
			Input.action_release(action)
		for event in InputMap.action_get_events(action):
			if event is InputEventKey or event is InputEventMouseButton:
				InputMap.action_erase_event(action, event)
		for code: int in binds[action]:
			if code > 0:
				var key := InputEventKey.new()
				key.device = -1
				key.physical_keycode = code as Key
				InputMap.action_add_event(action, key)
			elif code < 0:
				var button := InputEventMouseButton.new()
				button.device = -1
				button.button_index = -code as MouseButton
				InputMap.action_add_event(action, button)
	PairTranslation.fix = Callable() if is_default() else fix_text
	# avisa os textos que já estão na tela
	if is_inside_tree():
		get_tree().root.propagate_notification(NOTIFICATION_TRANSLATION_CHANGED)


func _load() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for action: String in defaults:
		var saved: Variant = file.get_value("teclas", action, [])
		if saved is Array and saved.size() == 2:
			for i in 2:
				var code := int(saved[i])
				binds[action][i] = code if (code > 0 and not code in RESERVED) or code in MOUSE else 0
	# ação que ainda não existia quando ele salvou pode querer uma tecla que ele já usa
	var used := {}
	for own in [true, false]:
		for action: String in binds:
			if file.has_section_key("teclas", action) != own:
				continue
			for i in 2:
				var code: int = binds[action][i]
				if code != 0 and used.has(code):
					binds[action][i] = 0
				used[code] = true


func _save() -> void:
	var file := ConfigFile.new()
	for action: String in binds:
		if binds[action] != defaults[action]:
			file.set_value("teclas", action, binds[action])
	file.save(PATH)
