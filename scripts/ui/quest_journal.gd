extends Control
## A mesma ficha serve para o diário e para a conversa junto ao NPC.
const Online := preload("res://scripts/multiplayer/online_state.gd")
const Q = preload("res://scripts/game/quests.gd")
const M = preload("res://scripts/game/masteries.gd")
const Stones = preload("res://scripts/game/stones.gd")
const Places = preload("res://scripts/game/quest_places.gd")
const Rumors = preload("res://scripts/game/rumors.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ThemeKit = preload("res://scripts/ui/ui_theme.gd")
const WoodlandArt = preload("res://scripts/ui/woodland_art.gd")
const Campaign = preload("res://scripts/game/campaign.gd")
const Data = preload("res://scripts/game/game_data.gd")
const REGIONS := {"watch_supplies": "Posto da Vigia", "ridge_scout": "Encosta Norte", "caravan_goods": "Pomar", "harbor_pier": "Porto da Foz", "harbor_nets": "Porto da Foz"}
const TABS := ["Ativas / Active", "Descobertas / Available", "Concluídas / Completed"]
var active := false
var _director: Node
var _q: Node
var _player: Node3D
var _target: Node3D
var _hidden_labels: Array[Label3D] = []   # nome e "!" do morador saem do retrato
var _source := ""
var _tab := 0
var _selected := ""
var _scene_at := {}    # "missão:etapa" -> fala atual da conversa
var _scene_reply := {} # resposta à escolha que está na tela
var _rumor := {}       # o que está sendo contado agora
var _heard: Array = []  # rumores recentes, para não repetir
var _window: PanelContainer
var _title: Label
var _tabs: HBoxContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _scroll: ScrollContainer
var _time := 0.0
var _signature := 0
var tracker := ""
## Missão seguida: {id, title, step, pos, stage}. Quadro da tela, minimapa e mapa M
## desenham esta mesma; `others` são as demais ativas, no mesmo formato.
var followed := {}
var others: Array[Dictionary] = []
# O diário usa a janela do meio; a conversa usa a faixa de baixo, com o rosto
# do NPC. _list e _detail apontam para a que estiver aberta.
var _dim: ColorRect
var _center: CenterContainer
var _journal_boxes: Array = []
var _talk_boxes: Array = []
var _bar: PanelContainer
var _name: Label
var _face: SubViewport
var _face_cam: Camera3D
var _face_at := Vector3.INF
var _auto := false        # abre já na missão nova ou pronta
var _typed := ""
var _typing: Label
var _opened := 0

func _ready() -> void:
	add_to_group("journal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	var dim := ColorRect.new()
	_dim = dim
	dim.color = Color(0.035, 0.026, 0.02, 0.56)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_center = center
	var win := Kit.window("Diário de missões", "L  ·  Esc")
	_window = win.root
	_title = win.title
	center.add_child(_window)
	var head := _title.get_parent() as HBoxContainer
	var banner := TextureRect.new()
	banner.texture = WoodlandArt.QUEST_BANNER
	banner.custom_minimum_size = Vector2(20, 30)
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(banner)
	head.move_child(banner, 0)
	var close_btn := Kit.button("Fechar / Close", "secondary")
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	var body: VBoxContainer = win.body
	_tabs = Kit.tabs(TABS, 0)
	body.add_child(_tabs)
	for i in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).pressed.connect(_switch.bind(i))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	for i in 2:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(284 if i == 0 else 420, 340)
		row.add_child(scroll)
		var pad := MarginContainer.new()
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad.add_theme_constant_override("margin_right", 10)
		scroll.add_child(pad)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 9)
		pad.add_child(box)
		if i == 0:
			_list = box
		else:
			_detail = box
			_scroll = scroll
	_journal_boxes = [_list, _detail, _scroll]
	_build_talk()
	resized.connect(_fit)
	_fit()


## Faixa de conversa: retrato ao vivo, fala no meio e respostas à direita.
func _build_talk() -> void:
	_bar = Kit.hud_frame(ThemeKit.SPACE_M)
	var plate := ThemeKit.SURFACE
	var style := (_bar.get_theme_stylebox("panel") as StyleBox).duplicate()
	if style is StyleBoxFlat:
		(style as StyleBoxFlat).bg_color = plate
		_bar.add_theme_stylebox_override("panel", style)
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_bar.add_child(row)
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.custom_minimum_size = Vector2(214, 270)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(frame)
	_face = SubViewport.new()
	_face.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_face.msaa_3d = Viewport.MSAA_2X
	_face.handle_input_locally = false
	frame.add_child(_face)
	_face_cam = Camera3D.new()
	_face_cam.fov = 30
	_face_cam.near = 0.1
	_face_cam.far = 220
	_face.add_child(_face_cam)
	_face_cam.current = true
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	row.add_child(column)
	_name = Kit.label("", 22, ThemeKit.ACCENT, true)
	column.add_child(_name)
	column.add_child(Kit.Rule.new())
	var boxes: Array = []
	for i in 2:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 7)
		scroll.add_child(box)
		boxes.append(box)
		if i == 0:
			column.add_child(scroll)
		else:
			scroll.custom_minimum_size.x = 290
			row.add_child(scroll)
	_talk_boxes = [boxes[1], boxes[0], boxes[0].get_parent()]
	_bar.hide()


func _use_talk(talking: bool) -> void:
	var boxes := _talk_boxes if talking else _journal_boxes
	_list = boxes[0]
	_detail = boxes[1]
	_scroll = boxes[2]
	_dim.visible = not talking
	_center.visible = not talking
	_bar.visible = talking
	_face.render_target_update_mode = SubViewport.UPDATE_ALWAYS if talking else SubViewport.UPDATE_DISABLED
	_face_at = Vector3.INF
	_typed = ""
	_typing = null
	_opened = Time.get_ticks_msec()


## Enquadra o rosto pelo lado em que o jogador está: é para lá que o NPC olha.
func _frame_face(delta: float) -> void:
	if not is_instance_valid(_target) or not is_instance_valid(_player):
		return
	var head := _target.global_position + Vector3(0, float(_target.get_meta("face_height", 1.62)), 0)
	for sk: Skeleton3D in _target.find_children("*", "Skeleton3D", true, false):
		for bone: String in ["head", "Head", "mixamorig_Head", "mixamorig:Head"]:
			var at := sk.find_bone(bone)
			if at >= 0:
				head = sk.global_transform * sk.get_bone_global_pose(at).origin + Vector3(0, 0.10, 0)
				break
	_face_at = head if _face_at == Vector3.INF else _face_at.lerp(head, 1.0 - exp(-delta * 6.0))
	var ahead := _player.global_position - _target.global_position
	ahead.y = 0.0
	ahead = ahead.normalized().rotated(Vector3.UP, 0.38) if ahead.length() > 0.1 else Vector3.BACK
	# Placa, carta, túmulo: de mais longe e de cima, por sobre o mato.
	var reading := _source == "reading"
	_face_cam.global_position = _face_at + ahead * (2.1 if reading else 1.75) + Vector3(0, 2.3 if reading else 0.06, 0)
	_face_cam.look_at(_face_at - Vector3(0, 0.05, 0))


func _show_labels() -> void:
	for label in _hidden_labels:
		if is_instance_valid(label):
			label.visible = true
	_hidden_labels.clear()


## 1 a 9 escolhem uma resposta; E ou Enter confirmam o botão principal.
func _input(event: InputEvent) -> void:
	if not active or _source.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key >= KEY_1 and key <= KEY_9:
		var at := key - KEY_1
		if at < _list.get_child_count() and _list.get_child(at) is Button and not (_list.get_child(at) as Button).disabled:
			(_list.get_child(at) as Button).pressed.emit()
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or KeyBinds.hit(event, "interact"):
		if Time.get_ticks_msec() - _opened < 350:
			pass
		elif is_instance_valid(_typing) and _typing.visible_ratio < 1.0:
			_typing.visible_ratio = 1.0   # primeiro mostra a fala inteira
		elif _detail.get_child_count() > 0 and _detail.get_child(-1) is Button:
			(_detail.get_child(-1) as Button).pressed.emit()
	else:
		return
	if get_viewport() != null:
		get_viewport().set_input_as_handled()


## Fala que vai aparecendo; a mesma fala redesenhada não recomeça.
func _speak(value: String) -> void:
	var shown := 1.0 if _typed == value else 0.0
	if _typed == value and is_instance_valid(_typing):
		shown = _typing.visible_ratio
	_text(value)
	_typing = _detail.get_child(-1)
	_typing.add_theme_font_size_override("font_size", 18)
	_typing.visible_ratio = shown
	_typed = value


func _number_options() -> void:
	for i in mini(_list.get_child_count(), 9):
		var btn := _list.get_child(i) as Button
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var digit := Kit.label(str(i + 1), ThemeKit.FONT_SMALL, ThemeKit.TEXT_DIM)
		digit.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		digit.offset_left = -24
		digit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		digit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(digit)


func _fit() -> void:
	_bar.custom_minimum_size = Vector2(clampf(size.x - 60, 420, 1080), 306)
	_bar.size = _bar.custom_minimum_size
	_bar.position = Vector2((size.x - _bar.size.x) * 0.5, size.y - _bar.size.y - 18)
	var w := clampf(size.x - 90, 420, 810)
	for i in 2:
		var panel := (_journal_boxes[i] as Control).get_parent().get_parent() as ScrollContainer
		panel.custom_minimum_size = Vector2(w * (0.39 if i == 0 else 0.61), clampf(size.y - 245, 140, 425))

func _button(box: Control, caption: String, callback: Callable, primary := false) -> Button:
	var btn := Kit.button(caption, "primary" if primary else "secondary")
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_text = true
	btn.tooltip_text = caption
	btn.pressed.connect(callback)
	box.add_child(btn)
	return btn

func _text(value: String, color := ThemeKit.TEXT, large := false) -> void:
	var label := Kit.label(value, 20 if large else ThemeKit.FONT_BODY, color, large)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(label)

func _clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func _begin(player: Node3D) -> bool:
	if player == null or not player.is_multiplayer_authority() or player.get("downed") or active:
		return false
	_director = get_tree().get_first_node_in_group("director")
	if _director == null or not _director.call("is_running"):
		return false
	_q = _director.get("quests")
	_player = player
	_player.set("building", true)
	active = true
	show()
	_selected = ""
	_rumor = {}
	_scene_at.clear()
	_scene_reply.clear()
	_signature = 0
	return true

func open_for(player: Node3D) -> void:
	if _begin(player):
		_source = ""
		_use_talk(false)
		_tab = 0
		_refresh()

func talk(player: Node3D, target: Node3D, info: Dictionary) -> void:
	if not _begin(player):
		return
	_show_labels()
	_target = target
	if is_instance_valid(target):
		for label: Label3D in target.find_children("*", "Label3D", true, false):
			if label.visible:
				label.visible = false
				_hidden_labels.append(label)
	_source = str(target.get_meta("contact", info.kind))
	if _source == "keeper":      # Ivo não tem conversa: abre logo o baú
		_request("meet", "")
		_service("chest_menu")
		return
	target.set_meta("talking_to", player)
	_auto = true
	_use_talk(true)
	if target.has_meta("contact"):
		_request("meet", "")
	_refresh()

func close() -> void:
	if not active:
		return
	active = false
	hide()
	_face.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if is_instance_valid(_player):
		_player.set("building", false)
	if is_instance_valid(_target):
		_target.remove_meta("talking_to")
	_show_labels()
	_target = null
	_source = ""

func _request(action: String, id: String) -> void:
	_q.rpc_id(1, "request_journal", action, id, _source)
	_signature = 0

func _service(group: String) -> void:
	var npc := _target
	close()
	match group:
		"forge": get_tree().call_group("craft_menu", "open_for", _player, "forge", ["forge", "workbench", "materials"])
		"alchemy": get_tree().call_group("craft_menu", "open_for", _player, "alchemy", ["alchemy"])
		"elf_shop_menu": get_tree().call_group(group, "open_for", _player, npc)
		_: get_tree().call_group(group, "open_for", _player)

func _process(delta: float) -> void:
	if active and (not is_instance_valid(_player) or not is_visible_in_tree() or _player.get("downed") or not _director.call("is_running") or (not _source.is_empty() and (not is_instance_valid(_target) or _target.global_position.distance_to(_player.global_position) > 4.0))):
		close()
	if active and not _source.is_empty():
		_frame_face(delta)
		if is_instance_valid(_typing) and _typing.visible_ratio < 1.0:
			_typing.visible_ratio = minf(1.0, _typing.visible_ratio + delta * 55.0 / maxf(_typing.text.length(), 1.0))
	_time -= delta
	if _time > 0:
		return
	_time = 0.25
	tracker = ""
	followed = {}
	others = []
	if not is_visible_in_tree() and not get_parent().visible:
		return
	_director = get_tree().get_first_node_in_group("director")
	if _director == null or not _director.call("is_running"):
		return
	_q = _director.get("quests")
	_update_followed()
	if active:
		var sig := hash([_q.snapshot(), _director.get("stash"), _director.get("day"), _director.get("phase"), _director.get("progress").get(multiplayer.get_unique_id()), _director.call("evaluate_objectives"), _director.get("territories").call("rescued_count")])
		if sig != _signature:
			_signature = sig
			_refresh()

func _tracked() -> String:
	return str(_director.get("progress").get(multiplayer.get_unique_id(), {}).get("tracked_quest", ""))

func _pt(value: String) -> String:
	return value.get_slice(" / ", 0)


func _update_followed() -> void:
	followed = {}
	others = []
	var peer := multiplayer.get_unique_id()
	if not _director.get("progress").has(peer):
		return
	var piece := _forge_goal()
	if not piece.is_empty() and _director.call("owns_gear", peer, piece):
		_q.rpc_id(1, "request_journal", "forge", "")   # já forjada: sai do diário
	var ids := _active()
	for i in ids.size():
		var stage := _stage(ids[i])
		var info := {"id": ids[i], "title": _pt(_entry(ids[i]).title), "step": _step(ids[i]), "stage": stage,
				"pos": Places.shown(_director, peer, ids[i], stage, get_tree())}
		info["seek"] = not (info.pos as Vector3).is_finite() and Places.seek(_director, peer, ids[i], stage) > 0.0
		if info.seek and i == 0:
			var hint := _gather_hint(ids[i])
			if not hint.is_empty():
				info.step += "\n" + hint
		elif i == 0 and stage == 1 and Q.FarQuests.QUESTS.has(ids[i]):
			info.step = _near_step(ids[i], info.pos, info.step)
		if i == 0:
			followed = info
			tracker = "%s · %s" % [info.title, info.step]
		else:
			others.append(info)


## Em ordem livre, a pista na tela é a da coisa que apareceu, não a primeira da lista.
func _near_step(id: String, at: Vector3, step: String) -> String:
	var q: Dictionary = Q.FarQuests.QUESTS[id]
	if not q.get("ordered", false):
		for find: Dictionary in q["finds"]:
			if (find["at"] as Vector2).distance_to(Vector2(at.x, at.z)) < 0.5:
				return "%s\n%s" % [_q.far_goal(id), _pt(str(find["hint"]))]
	return step


## "Ferro: na Caverna do Ferro, a leste" enquanto falta catar esse material.
func _gather_hint(id: String) -> String:
	var res := Places.gathering(_director, multiplayer.get_unique_id(), id)
	return "%s: %s" % [Kit.resource_name(res), Places.WHERE[res]] if Places.WHERE.has(res) else ""


func _forge_goal() -> String:
	return str(_director.get("progress").get(multiplayer.get_unique_id(), {}).get("forge_goal", ""))


func _known(id: String) -> bool:
	return id == Places.FORGE + _forge_goal() if id.begins_with(Places.FORGE) else _q.known(id, _director)


func _stage(id: String) -> int:
	if id == "main":
		return 1
	if id.begins_with(Places.FORGE):
		var recipe: Dictionary = Data.RECIPES[id.trim_prefix(Places.FORGE)]
		var open: bool = str(_director.call("set_lock", str(recipe.get("set", "")))).is_empty()
		return 2 if open and _director.call("can_afford", recipe["cost"]) else 1
	return _q.stage_of(id, _director)


## Tudo que está em andamento: a seguida primeiro, depois as prontas, depois o resto.
func _active() -> Array[String]:
	var ready: Array[String] = []
	var doing: Array[String] = []
	if not Places.open_objective(_director).is_empty():
		doing.append("main")
	for id: String in ["captain", "mage0", "mage1", "mage2", "mage3"] + M.QUESTS.keys() + Q.SIDE_QUESTS.keys() + Q.CONTRACTS.keys() + ([Places.FORGE + _forge_goal()] if not _forge_goal().is_empty() else []):
		var stage := _stage(id)
		if stage == 2:
			ready.append(id)
		elif stage == 1 or (id == "echo" and stage == 0 and _known(id)):   # a pista já dá para seguir
			doing.append(id)
	var first := _tracked()
	if first in ["", "main"] or not _known(first) or _stage(first) == 3:
		first = "main" if doing.has("main") else ""
	var all: Array[String] = ready + doing
	if not first.is_empty():
		all.erase(first)
		all.push_front(first)
	return all


## Tecla de troca: segue a próxima missão ativa, na ordem do diário.
func follow_next() -> void:
	var ids := _active()
	if ids.size() < 2:
		return
	ids.sort()   # ordem fixa, para o giro passar por todas
	var now := str(followed.get("id", ""))
	_follow(ids[(ids.find(now) + 1) % ids.size()])


func _follow(id: String) -> void:
	_q.rpc_id(1, "request_journal", "track", id, "")
	_signature = 0
	_time = 0.0


## O que fazer agora, em uma linha.
func _step(id: String) -> String:
	if id == "main":
		return _main_step()
	var card := _entry(id)
	if card.stage == 0 and id != "echo":
		if not _q.level_problem(id, _director).is_empty():
			return "Chegue ao nível %d e fale com %s" % [card.level, card.npc]
		return "Aceite no mural da praça" if Q.CONTRACTS.has(id) else "Fale com %s" % card.npc
	return str(card.get("next", str(card.goal).get_slice("\n", 0)))


func _main_step() -> String:
	var ruins: Node3D = _director.get("waystone")
	var here := _pt(str(ruins.call("objective_for", _player_here())))
	var goal := Places.open_objective(_director)
	if not here.is_empty() and goal.get("type", "") == "waystone":
		return here
	var inner := Places.behind(_director, goal)
	if not inner.is_empty() and _q.stage_of(inner, _director) in [1, 2]:
		return _step(inner)
	var text := _pt(str(goal.get("text", "")))
	var count := str(goal.get("progress", ""))
	return text + ("  " + count if not count.is_empty() and goal["type"] != "survive" else "")


func _player_here() -> Vector3:
	var who: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id())
	return who.global_position if who != null else Vector3.INF


## "140 m", "aqui", "procure" (alvo ainda escondido) ou vazio quando não há lugar certo.
func distance_text(info: Dictionary) -> String:
	if info.get("seek", false):
		return "procure"
	var who: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id()) if _director != null else null
	var pos: Vector3 = info.get("pos", Vector3.INF)
	if who == null or not pos.is_finite():
		return ""
	var at := Places.standing(who)
	var gap := Vector2(pos.x - at.x, pos.z - at.z).length()
	return "aqui" if gap < 6.0 else "%d m" % roundi(gap)

func _entry(id: String) -> Dictionary:
	var card := {}
	var stage := _stage(id)
	var npc := "Mestre Aldren"
	var region := "Vila do Ermo"
	var goal := ""
	if id == "main" or id.begins_with("past_"):
		var campaign: Node = _director.get("campaign")
		var mission: Dictionary = campaign.call("current_mission") if _director.get("expedition") else {}
		if id != "main":
			mission = Campaign.MISSIONS[id.get_slice("_", 1)][id.get_slice("_", 2).to_int()]
		card = mission.duplicate()
		card.title = mission.get("title", Data.day_plan(_director.get("day")).title)
		card.story = mission.get("intro", "Proteja a fogueira e prepare o grupo para o anoitecer. / Protect the hearth and prepare for nightfall.")
		npc = "Campanha / Campaign"
		region = "Ermo"
		stage = 1 if id == "main" else 3
		if stage == 1:
			for obj in _director.call("evaluate_objectives"):
				if not obj.done:
					goal += "%s %s\n" % [_pt(obj.text), obj.progress]
			if goal.is_empty():
				goal = "Objetivos cumpridos / Objectives complete"
	elif id.begins_with(Places.FORGE):
		var item := id.trim_prefix(Places.FORGE)
		var recipe: Dictionary = Data.RECIPES[item]
		card = {"title": "Forjar: " + _pt(str(recipe.name)), "story": "Peça encomendada ao ferreiro. Junte os materiais e volte à forja.", "need": recipe.cost}
		npc = "Bruno, o Ferreiro"
		var smith: Dictionary = Data.REGIONAL_SMITHS.get(str(recipe.get("station", "")), {})
		if not smith.is_empty():
			npc = _pt(smith.name)
			region = str(smith.region)
			card.story = "Peça encomendada a %s. Junte os materiais e volte à forja dele, %s." % [npc.get_slice(",", 0), _pt(smith.place)]
		goal = _pt(str(_director.call("set_lock", str(recipe.get("set", ""))))).get_slice(": ", 1)
	elif id == "captain":
		card = {"title": "Jaulas do Covil / Warren cages", "story": "Abra as jaulas do Acampamento Goblin e do Covil. / Open the cages in the Goblin Camp and Warren.", "reward": Q.CAPTAIN_REWARD, "gear_reward": Q.CAPTAIN_GEAR, "xp": Q.CAPTAIN_XP}
		npc = "Capitão Tarlon"
		var terr: Node = _director.get("territories")
		goal = "Liberte os aldeões das jaulas · %d/%d" % [terr.call("rescued_count"), terr.call("rescue_total")]
	elif M.QUESTS.has(id):
		card = M.QUESTS[id].duplicate()
		npc = _pt(M.MASTERS[card.master].name).get_slice(",", 0)
		var lines: Array[String] = []
		for line: Array in M.goal_lines(_director, multiplayer.get_unique_id(), id):
			var done: bool = line[1] >= line[2]
			lines.append(("✓ " if done else "• ") + _pt(line[0]) + (" %d/%d" % [line[1], line[2]] if line[2] > 1 or not done else ""))
			if not done and not card.has("next"):
				card.next = "%s %d/%d" % [_pt(line[0]), line[1], line[2]]
		goal = "\n".join(lines)
	elif id.begins_with("mage"):
		card = Q.MAGE_QUESTS[id.trim_prefix("mage").to_int()].duplicate()
	elif Q.CONTRACTS.has(id):
		card = Q.CONTRACTS[id].duplicate()
		card.xp = _q.contract_xp(id)
		npc = "Mural da praça"
		card.story = "Contrato do conselho. Entregue no mural da vila. / Council contract. Claim at the village board."
		var p: Array = _q.progress(id, _director)
		match card.type:
			"hunt": goal = "Derrote %s · %d/%d" % [_pt(str(Data.ENEMIES[card.kind].name)).to_lower(), p[0], p[1]]
			"territory": goal = "Conquiste: " + str(_director.get("territories").CAMPS[card.territory].name)
			_: goal = ""
	else:
		card = Q.SIDE_QUESTS[id].duplicate()
		npc = _pt(card.npc)
		region = REGIONS.get(id, str(card.get("region", region)))
		if card.has("finds"):
			goal = _q.far_goal(id)
			var hints: Array[String] = _q.far_hints(id)
			if stage == 1 and not hints.is_empty():
				card.next = "%s\n%s" % [goal, hints[0]]
				goal += "\n• " + "\n• ".join(hints)
		elif card.has("slay"):
			goal = _pt(card.goal)
			var beaten: Array = _q.side_quest_progress(id, _director)
			if int(beaten[1]) > 1:
				goal += " · %d/%d" % beaten
		elif id == "first_mount":
			goal = str((_director.get("pets") as Node).call("quest_goal"))
			region = "Pomar e Bosque"
		elif id == "echo":
			goal = _pt(_q.clue())
			region = "Estrada do mensageiro"
		elif id == "stripes":
			goal = "Tigre 0/1 · Sul do Pomar"
		elif id == "axle" and not _q.tanned:
			goal = "Curtir couro na bancada 0/1"
		elif id == "ridge_scout":
			goal = "Chave 0/1 · Barraca caída ao norte da ponte, a oeste do rio"
		elif id == "caravan_goods":
			goal = "Carga 0/1 · Carroça quebrada a sudoeste da Lagoa"
	if card.has("need"):
		var parts: Array[String] = []
		for res: String in card.need:
			parts.append("%s %d/%d" % [Kit.resource_name(res), mini(_director.get("stash").get(res, 0), card.need[res]), card.need[res]])
		goal = (goal + "\n" if not goal.is_empty() else "") + " · ".join(parts)
		if id.begins_with(Places.FORGE):
			card.next = goal.replace("\n", " · ")
	if stage == 1 and id != "main" and not id.begins_with("past_"):
		var where := _gather_hint(id)
		if not where.is_empty():
			if not card.has("next"):
				card.next = goal.get_slice("\n", 0)
			goal += "\n" + where
	if stage == 2:
		goal = "Entregue no mural da praça" if Q.CONTRACTS.has(id) else "Volte ao ferreiro para forjar" if id.begins_with(Places.FORGE) else ("Fale com %s" % _pt(card.taker_name) if card.has("taker_name") else "Volte e fale com %s" % npc)
		card.next = goal
	if stage == 3:
		goal = "Concluída / Completed"
	card.goal = goal
	card.stage = stage
	card.npc = npc
	card.region = region
	return card

func _ids() -> Array:
	if _tab == 0:
		return _active()
	var result := []
	for id: String in ["captain", "mage0", "mage1", "mage2", "mage3"] + M.QUESTS.keys() + Q.SIDE_QUESTS.keys() + Q.CONTRACTS.keys():
		if _q.known(id, _director) and _q.stage_of(id, _director) == (3 if _tab == 2 else 0) and not (_tab == 1 and (id == "echo" or id == _tracked())):
			result.append(id)
	if _tab == 2 and _director.get("expedition"):
		var campaign: Node = _director.get("campaign")
		for past: Array in campaign.call("finished"):
			result.append("past_%s_%d" % past)
	return result

func _switch(index: int) -> void:
	_tab = index
	_selected = ""
	_refresh()

## Sorteia outro rumor; se ele fala de uma missão ainda não aceita, o anfitrião anota a pista.
func _hear_rumor() -> void:
	_rumor = Rumors.pick(_director, multiplayer.get_unique_id(), _source, _heard)
	if not str(_rumor.get("pet", "")).is_empty():
		(_director.get("pets") as Node).rpc_id(1, "request_learn", _rumor["pet"])
	_select("rumor")
	var about := str(_rumor.get("quest", ""))
	if not about.is_empty() and _stage(about) == 0:
		_request("rumor", about)

func _show_rumor() -> void:
	if _rumor.is_empty():
		_rumor = Rumors.pick(_director, multiplayer.get_unique_id(), _source, _heard)
	_speak(_pt(str(_rumor.get("text", "Nada de novo por aqui. / Nothing new around here."))))
	if not str(_rumor.get("pet", "")).is_empty():
		_text("Anotado na mochila (I) · Bichinhos / Noted in your bag (I) · Creatures", ThemeKit.ACCENT)
	var about := str(_rumor.get("quest", ""))
	if not about.is_empty() and _known(about) and _stage(about) != 3:
		_text(("Anotado no diário · " if _stage(about) == 0 else "Sobre a missão · ") + _pt(str(_entry(about).title)), ThemeKit.ACCENT)
		if Places.shown(_director, multiplayer.get_unique_id(), about, _stage(about), get_tree()).is_finite():
			_button(_detail, "Ver no mapa / Show on map", _show_on_map.bind(about))
	_button(_detail, "Outro rumor  (E) / Another rumor  (E)", _hear_rumor, true)

func _select(id: String) -> void:
	_auto = false
	_selected = id
	_scroll.scroll_vertical = 0
	_refresh()

func _refresh() -> void:
	for box in [_list, _detail]:
		_clear(box)
	if not _source.is_empty():
		_dialogue()
		return
	_title.text = "Diário de missões / Journal"
	Kit.select_tab(_tabs, _tab)
	var ids := _ids()
	if not ids.has(_selected):
		_selected = _tracked() if ids.has(_tracked()) else ("" if ids.is_empty() else ids[0])
	var section := ""
	for id: String in ids:
		var heading := _heading(id, ids)
		if heading != section:
			section = heading
			_list.add_child(Kit.eyebrow(heading, ThemeKit.OK if heading == "Prontas para entregar" else ThemeKit.WARN if heading == "Seguindo agora" else ThemeKit.TEXT_MUTED))
		_row(id)
	if _selected.is_empty():
		_text("Converse com moradores, consulte o mural e investigue vestígios pelo Ermo. / Meet locals, read the board and investigate traces.")
		return
	var card := _entry(_selected)
	_show_card(card)
	if card.stage != 3:
		var pinned: bool = _active()[0] == _selected
		if not pinned:
			_button(_detail, "Seguir esta missão", _follow.bind(_selected), true)
		if Places.shown(_director, multiplayer.get_unique_id(), _selected, _stage(_selected), get_tree()).is_finite():
			_button(_detail, "Ver no mapa", _show_on_map.bind(_selected), pinned)
		if _selected.begins_with(Places.FORGE):
			_button(_detail, "Desistir da peça", _request.bind("forge", ""))
		elif (multiplayer.is_server() or Online.mmo) and (_q.accepted.has(_selected) or int(_q.side_quest_stage.get(_selected, 0)) == 1 and _selected != "echo"):
			_button(_detail, "Abandonar para o grupo / Abandon for party", _confirm_abandon)
		elif M.QUESTS.has(_selected) and card.stage > 0:
			_button(_detail, "Abandonar / Abandon", _confirm_abandon)

func _heading(id: String, ids: Array) -> String:
	if _tab == 0:
		if id == ids[0]:
			return "Seguindo agora"
		return "Prontas para entregar" if _stage(id) == 2 else "Outras ativas"
	if _tab == 1:
		return "Mural da praça" if Q.CONTRACTS.has(id) else "Fale para aceitar"
	return "Já cumpridas"


## Linha do diário: título e, embaixo, o próximo passo. Nas ativas, clicar já segue.
func _row(id: String) -> void:
	var entry := _entry(id)
	var btn := _button(_list, "", _pick.bind(id), id == _selected)
	btn.name = "Row_" + id.validate_node_name()
	btn.tooltip_text = _pt(entry.title)
	btn.custom_minimum_size.y = 34 if _tab == 2 else 54
	var lines := VBoxContainer.new()
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	lines.offset_left = 12
	lines.offset_right = -12
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(lines)
	var texts := [[_pt(entry.title), ThemeKit.TEXT]]
	if _tab != 2:
		texts.append([_step(id).replace("\n", " · "), ThemeKit.OK if entry.stage == 2 else ThemeKit.TEXT_DIM])
	for text: Array in texts:
		var label := Kit.label(text[0], ThemeKit.FONT_SMALL, text[1])
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(label)


func _pick(id: String) -> void:
	if _tab == 0:
		_follow(id)
	_select(id)


func _show_on_map(id: String) -> void:
	var at: Vector3 = Places.shown(_director, multiplayer.get_unique_id(), id, _stage(id), get_tree())
	var who := _player
	var map := get_tree().current_scene.find_child("WorldMap", true, false)
	close()
	if map != null:
		map.call("open_for", who, _director, at)


func _confirm_abandon() -> void:
	_clear(_detail)
	_text("Abandonar esta missão? O que você já fez nela se perde. / Abandon this quest? Its progress is lost." if M.QUESTS.has(_selected) else "Cancelar esta missão para todo o grupo? / Cancel for the whole party?")
	_button(_detail, "Confirmar / Confirm", _request.bind("abandon", _selected))
	_button(_detail, "Voltar / Back", _refresh)

func _show_card(card: Dictionary) -> void:
	_text(_pt(card.title), ThemeKit.ACCENT, true)
	var told := _pt(card.get("done_text", card.story) if card.stage == 3 else card.story)
	if _source.is_empty():
		_text("%s · %s" % [card.npc, card.region], ThemeKit.TEXT_DIM)
		_text(told)
	else:
		_speak(told)
	_detail.add_child(Kit.Rule.new())
	_text(card.goal, ThemeKit.OK if card.stage >= 2 else ThemeKit.WARN)
	if card.has("advice") and card.stage < 2:
		_text("Nível sugerido · %d" % card.advice, ThemeKit.TEXT_DIM)
	var rewards: Array[String] = []
	if card.has("xp"):
		rewards.append("%d XP" % card.xp)
	for res: String in card.get("reward", {}):
		rewards.append("%d %s" % [card.reward[res], Kit.resource_name(res)])
	for item: String in card.get("gear_reward", []):
		rewards.append(_pt(Data.RECIPES.get(item, {}).get("name", item)))
	if card.has("weapon_reward"):
		var arm := str(card.weapon_reward.get(str(_director.call("player_class", multiplayer.get_unique_id())), ""))
		if not arm.is_empty():
			rewards.append(_pt(Data.RECIPES[arm].name))
	if card.has("stone"):
		rewards.push_front("uma Pedra de Poder à sua escolha" if card.stone == "pick" else "a Pedra de Poder que falta")
	if card.has("style"):
		rewards.push_front("Estilo " + _pt(Data.STYLE_INFO[card.style].name))
	if card.has("mount"):
		rewards.push_front("Montaria · %s" % str(card.mount).capitalize())
	if not rewards.is_empty():
		_text("Recompensa · " + ", ".join(rewards), ThemeKit.TEXT_DIM)


## Duas pedras lado a lado. Ficam dentro de uma caixa para o E não escolher por engano.
func _stone_choice(id: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_detail.add_child(row)
	for stone: String in Stones.ORDER:
		var info: Dictionary = Stones.STONES[stone]
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(box)
		var pick := _button(box, _pt(info.short), _request.bind("deliver:" + stone, id), true)
		pick.name = "Pick_" + stone
		for line: Array in [[info.gain, ThemeKit.OK], [info.cost, ThemeKit.WARN]]:
			var text := Kit.label(_pt(line[0]), ThemeKit.FONT_SMALL, line[1])
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(text)


## Conversa em várias falas (SnowStory.SCENES) antes do cartão da missão. Devolve false quando
## não há conversa ou ela já terminou.
func _play_scene(id: String, stage: int) -> bool:
	var scenes: Dictionary = Q.SnowStory.SCENES if Q.SnowStory.SCENES.has(id) else Q.DesertStory.SCENES
	var beats: Array = scenes.get(id, {}).get({0: "offer", 2: "deliver"}.get(stage, ""), [])
	var key := "%s:%d" % [id, stage]
	var at := int(_scene_at.get(key, 0))
	if at >= beats.size():
		return false
	var beat: Dictionary = beats[at]
	_clear(_list)
	if beat.has("choices") and not _scene_reply.has(key):
		_speak("O que você diz?")
		for choice: Array in beat.choices:
			_button(_list, _pt(choice[0]), func() -> void:
				_scene_reply[key] = choice[1]
				_refresh())
		_number_options()
		return true
	if beat.has("who"):
		_name.text = _pt(beat.who)
	_speak(_pt(str(_scene_reply.get(key, "")) if beat.has("choices") else beat.text))
	_button(_list, "Até logo / Goodbye", close)
	_number_options()
	_button(_detail, "Continuar  (E) / Continue  (E)", func() -> void:
		_scene_at[key] = at + 1
		_scene_reply.erase(key)
		_refresh(), true)
	return true


func _dialogue() -> void:
	if _source == "reading":   # placa, túmulo, carta: só o texto
		_name.text = _pt(str(_target.get("display_name")))
		_speak(_pt(str(_target.get_meta("story", ""))))
		_button(_list, "Fechar / Close", close)
		_number_options()
		return
	var titles := {"mage": "Mestre Aldren", "captain": "Capitão Tarlon", "blacksmith": "Bruno, o Ferreiro", "merchant": "Tico, o Mascate"}
	_name.text = titles.get(_source, _pt(str(_target.get("display_name"))))
	var greeting := {
		"local_blacksmith": "A forja está acesa. O que vamos trabalhar hoje? / The forge is hot. What are we working on today?",
		"local_merchant": "Precisa de poções para a viagem? / Need potions for the road?",
		"blacksmith": "A estrada cobra seu preço. Posso refazer o fio de uma arma ou ensinar você a trabalhar o couro. / Roads take a toll. I can mend a blade or teach leatherwork.",
		"mage": "As Fendas devolvem vozes de quem partiu. Às vezes uma voz se prende a um objeto. / Rifts echo the departed. A voice can cling to an object.",
		"merchant": "As poções são frescas. Lia trouxe as ervas antes do sol nascer. / Fresh potions. Lia brought herbs before dawn.",
		"king": Q.SIDE_QUESTS.king_dragon.done_text if _q.stage_of("king_dragon", _director) == 3 else "Bem-vindo ao meu salão, viajante. Os rasgos não passam destas muralhas enquanto eu viver. Quando chegar ao nível 10, terei uma missão à sua altura. / Welcome to my hall, traveler. The rifts will not pass these walls while I live. At level 10 I will have a task worthy of you.",
		"captain": "A patrulha segura o portão. Preciso de gente nas estradas. / We hold the gate. I need people on the roads.",
		"elf_shop": "Trago mercadorias de além do rio. / I carry goods from across the river."
	}
	var post := str(_target.get_meta("post", ""))
	if post == "smith_snow":
		greeting[_source] = "Aqui o ferro racha de frio, então eu tempero no gelo vivo. Traga pele e presa do Yeti que eu faço de você um Jarl. / Iron cracks in this cold, so I temper it in living ice. Bring Yeti hide and tusk and I'll make you a Jarl."
	elif post == "smith_harbor":
		greeting[_source] = "Maresia come qualquer aço. Eu trabalho o latão dos lobos mecânicos, e aceito peixe como parte do pagamento. / Salt air eats steel. I work the brass from mecha wolves, and I take fish as part of the pay."
	if M.MASTERS.has(_source):
		var mine: bool = M.serves(_source, str(_director.call("player_class", multiplayer.get_unique_id())))
		greeting[_source] = M.MASTERS[_source]["greeting" if mine else "other"]
	var parcels := {}      # botão da encomenda -> objetivo
	for parcel: Array in M.parcels(_director, multiplayer.get_unique_id(), _source):
		parcels["fetch:%s" % parcel[0]] = M.QUESTS[parcel[0]].goals[parcel[1]]
	if _auto and _selected.is_empty() and not parcels.is_empty():
		_selected = parcels.keys()[0]
	_button(_list, "Conversar / Talk", _select.bind(""))
	_button(_list, "Rumores / Rumors", _hear_rumor)
	match _source:
		"blacksmith", "local_blacksmith":
			_button(_list, "Forjar armaduras / Forge armor", _service.bind("smith_menu"))
			_button(_list, "Forjar / Forge", _service.bind("forge"))
			_button(_list, "Aprimorar / Upgrade", _service.bind("upgrade_menu"))
			var worn := str(_director.get("progress").get(multiplayer.get_unique_id(), {}).get("worn_weapon", ""))
			if not worn.is_empty():
				var btn := _button(_list, "Reparar · 5 ouro / Repair", _request.bind("repair", ""))
				btn.tooltip_text = _pt(Data.RECIPES.get(worn, {}).get("name", worn))
				btn.disabled = not _director.call("can_afford", {"gold": 5})
		"mage": _button(_list, "Encantamentos / Enchant", _service.bind("upgrade_menu"))
		"merchant", "local_merchant": _button(_list, "Poções / Potions", _service.bind("alchemy"))
		"elf_shop": _button(_list, "Negociar / Trade", _service.bind("elf_shop_menu"))
	var ids: Array = _q.contact_ids(_source)
	if _auto:
		for wanted: int in [2, 0]:
			for id: String in ids:
				if _selected.is_empty() and _q.stage_of(id, _director) == wanted and (wanted == 2 or not titles.has(_source) and _q.level_problem(id, _director).is_empty()):
					_selected = id
	for id: String in ids:
		var entry := _entry(id)
		if entry.stage != 3:
			var prefix := "✓ " if entry.stage == 2 else ("! " if entry.stage == 0 else "• ")
			_button(_list, prefix + ("Investigar selo / Examine seal" if id == "echo" and entry.stage == 2 else _pt(entry.title)), _select.bind(id), _selected == id)
	for key: String in parcels:
		_button(_list, "! " + _pt(parcels[key].item), _select.bind(key), _selected == key)
	_button(_list, "Até logo / Goodbye", close)
	_number_options()
	if _selected == "rumor":
		_show_rumor()
	elif parcels.has(_selected):
		var parcel: Dictionary = parcels[_selected]
		_text(_pt(parcel.item), ThemeKit.ACCENT, true)
		_speak(_pt(parcel.say))
		var price := int(parcel.cost.gold)
		var purse := int(_director.get("stash").get("gold", 0))
		_text("Seu ouro · %d / Your gold · %d" % [purse, purse], ThemeKit.OK if purse >= price else ThemeKit.WARN)
		if purse >= price:
			_button(_detail, "Pegar por %d de ouro  (E) / Take for %d gold  (E)" % [price, price], _request.bind("fetch", _selected.trim_prefix("fetch:")), true)
	elif ids.has(_selected) and _play_scene(_selected, _stage(_selected)):
		pass
	elif ids.has(_selected):
		var card := _entry(_selected)
		var choosing: bool = card.stage == 2 and card.get("stone", "") == "pick"
		if choosing:     # fala curta: as duas pedras precisam caber inteiras na caixa
			_text(_pt(card.title), ThemeKit.ACCENT, true)
			_speak("Você fez por merecer. Qual das duas eu acordo? A outra fica para depois.")
		else:
			_show_card(card)
		var wait := M.accept_problem(_director, multiplayer.get_unique_id(), _selected) if M.QUESTS.has(_selected) else str(_q.level_problem(_selected, _director))
		if card.stage == 0 and not wait.is_empty():
			_text(wait, ThemeKit.WARN)
		elif card.stage == 0:
			_button(_detail, "Aceitar missão  (E) / Accept quest  (E)", _request.bind("accept", _selected), true)
		elif choosing:
			_stone_choice(_selected)
		elif card.stage == 2:
			_button(_detail, "Entregar  (E) / Turn in  (E)", _request.bind("deliver", _selected), true)
		elif card.stage == 1:
			_button(_detail, "Acompanhar / Track", _request.bind("track", _selected))
	else:
		_speak(_pt(greeting.get(_source, _target.get_meta("story", "As estradas mudam quando anoitece. / The roads change at night."))))
		if _source == "blacksmith":
			_text("Confiança da caravana / Caravan trust · %d/2" % _q.reputation(), ThemeKit.ACCENT)
		if not ids.is_empty() and _q.stage_of(ids[-1], _director) != 3:
			_text("Escolha uma história para consultar os objetivos. / Select a story to review its goals.", ThemeKit.TEXT_DIM)
