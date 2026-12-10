extends Control
## Free build mode, local to each player. B (gamepad Back) opens it: a bar shows
## what can be raised and its cost, and a translucent projection follows the
## cursor (or stands in front of the adventurer on keyboard/gamepad). It turns
## red with the reason when the spot is blocked or the stash is short.
##   Click / J / X  build      R / RB / middle click / Shift+wheel  rotate 45° (Shift+R back)      1-9, wheel, Tab, LB  choose
##   B, Esc, right click  leave
## The host validates and pays (GameDirector.request_place); nothing is drawn on
## the map outside this mode.

const GameData = preload("res://scripts/game/game_data.gd")
const Models = preload("res://scripts/world/structure_models.gd")
const BuildSite = preload("res://scripts/world/build_site.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")
const ItemIcons = preload("res://scripts/ui/item_icons.gd")

const GRID := 0.5
const ROTATE_STEP := 45.0
const FRONT_DISTANCE := 2.6
const MOUSE_IDLE := 2.0
const WALL_SNAP := 0.9
const OK_COLOR := Color(0.45, 1.0, 0.6, 0.38)
const BAD_COLOR := Color(1.0, 0.35, 0.3, 0.38)

var active := false
var selected := 0
var yaw := 45.0 # palisades start parallel to the screen
var place_position := Vector3.ZERO
var problem := ""

var _director: Node
var _player: Node3D
var _ghost: Node3D
var _ghost_kind := ""
var _ghost_mat: StandardMaterial3D
var _footprint: MeshInstance3D
var _rings: Node3D
var _rings_sig := ""
var _mouse_time := -100.0
var _cooldown := 0.0
var _cards: Array[PanelContainer] = []
var _card_costs: Array[VBoxContainer] = []
var _chips: HBoxContainer
var _stash_sig := ""
var _status: Label


func _ready() -> void:
	add_to_group("build_mode")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar()
	visible = false


func _build_bar() -> void:
	# Right-aligned so it clears the player frame; the ability bar hides meanwhile.
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -880
	offset_right = -12
	offset_top = -14
	offset_bottom = -14
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var win: Dictionary = Kit.window("Construção", "")
	var panel: PanelContainer = win["root"]
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var box: VBoxContainer = win["body"]
	var header := (win["title"] as Label).get_parent() as HBoxContainer
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", UiTheme.SPACE_M)
	_chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_chips)
	var row := GridContainer.new()
	row.columns = 5
	row.add_theme_constant_override("h_separation", UiTheme.SPACE_S - 2)
	row.add_theme_constant_override("v_separation", UiTheme.SPACE_S - 2)
	box.add_child(row)
	for i in GameData.BUILD_ORDER.size():
		var kind: String = GameData.BUILD_ORDER[i]
		var data: Dictionary = GameData.BUILDABLES[kind]
		var card := Kit.card("normal", Vector2(128, 0))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var with_icon := HBoxContainer.new()
		with_icon.add_theme_constant_override("separation", 6)
		card.add_child(with_icon)
		var picture := TextureRect.new()
		picture.texture = ItemIcons.texture_for(kind)
		picture.custom_minimum_size = Vector2(40, 40)
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = ItemIcons.filter_for(kind)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		with_icon.add_child(picture)
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 2)
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		with_icon.add_child(inner)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 5)
		inner.add_child(top)
		top.add_child(Kit.label("%d" % (i + 1) if i < 9 else "↻", UiTheme.FONT_CAPTION + 1, UiTheme.GOLD))
		var title := Kit.label(str(data["name"]).split(" / ")[0], UiTheme.FONT_SMALL, UiTheme.TEXT, true)
		title.clip_text = true
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		var cost := VBoxContainer.new()
		inner.add_child(cost)
		var info := Kit.label(str(data["info"]).split(" / ")[0], UiTheme.FONT_CAPTION, UiTheme.TEXT_MUTED)
		info.clip_text = true
		inner.add_child(info)
		row.add_child(card)
		_cards.append(card)
		_card_costs.append(cost)
	_status = Kit.label("", UiTheme.FONT_SMALL)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)


func _text(value: String, size: int, color := UiTheme.TEXT, title := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if title:
		label.add_theme_font_override("font", UiTheme.title_font())
	return label


# --- Input ----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_time = Time.get_ticks_msec() / 1000.0
	if not _can_build():
		return
	if event.is_action_pressed("build_mode"):
		set_active(not active)
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		set_active(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("build_rotate"):
		yaw = fposmod(yaw + (-ROTATE_STEP if Input.is_key_pressed(KEY_SHIFT) else ROTATE_STEP), 360.0)
	elif event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_MIDDLE \
			or (event.shift_pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN])):
		# Middle click or Shift + wheel turns the piece; plain wheel still picks.
		var step := -ROTATE_STEP if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else ROTATE_STEP
		yaw = fposmod(yaw + step, 360.0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("build_next"):
		select((selected + 1) % GameData.BUILD_ORDER.size())
	elif event.is_action_pressed("build_prev"):
		select((selected - 1 + GameData.BUILD_ORDER.size()) % GameData.BUILD_ORDER.size())
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		select(event.keycode - KEY_1)
	elif event.is_action_pressed("attack"):
		confirm()
		get_viewport().set_input_as_handled()


func select(index: int) -> void:
	selected = clampi(index, 0, GameData.BUILD_ORDER.size() - 1)


func set_active(value: bool) -> void:
	active = value and _can_build()
	_stash_sig = ""
	visible = active
	if _player != null:
		_player.set("building", active)
	if not active:
		_clear_rings()
	if not active and _ghost != null:
		_ghost.queue_free()
		_ghost = null
		_ghost_kind = ""


func selected_kind() -> String:
	return GameData.BUILD_ORDER[selected]


## Asks the host to raise the selected structure at the projection. Returns
## false (and keeps the mode open) when the spot or the stash says no.
func confirm() -> bool:
	if not active or _cooldown > 0.0:
		return false
	_update_placement()
	var data: Dictionary = GameData.BUILDABLES[selected_kind()]
	if not problem.is_empty() or not bool(_director.call("can_afford", data["cost"])):
		return false
	_cooldown = 0.3
	_director.rpc_id(1, "request_place", selected_kind(), place_position, yaw)
	if _player.has_method("play_build_swing"):
		_player.call("play_build_swing")
	return true


# --- Frame ----------------------------------------------------------------------

func _can_build() -> bool:
	if _director == null:
		_director = get_tree().get_first_node_in_group("director")
	_player = _local_player()
	return _director != null and bool(_director.call("is_running")) and _player != null and not bool(_player.get("downed")) and not bool(_player.get("inventory_open"))


func _local_player() -> Node3D:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			return player as Node3D
	return null


func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if active and not _can_build():
		set_active(false)
	if not active:
		return
	_update_placement()
	_update_ghost()
	_update_bar()


func _update_placement() -> void:
	var kind := selected_kind()
	var target := _front_point()
	var mouse: Variant = _mouse_point()
	if mouse != null:
		target = mouse
	target.x = snappedf(target.x, GRID)
	target.z = snappedf(target.z, GRID)
	target.y = WorldTerrain.height_at(target.x, target.z)
	if kind == "wall":
		target = _snap_wall(target)
		target.y = WorldTerrain.height_at(target.x, target.z)
	place_position = target
	problem = str(_director.call("placement_problem", kind, place_position, yaw, _player.global_position))


func _front_point() -> Vector3:
	var facing := -(_player.get("visual_root") as Node3D).global_basis.z
	facing.y = 0.0
	var distance := 4.2 if selected_kind() == "ramp" else FRONT_DISTANCE
	return _player.global_position + facing.normalized() * distance


## Ground point under the cursor, only while the mouse is in use and in reach.
func _mouse_point() -> Variant:
	if Time.get_ticks_msec() / 1000.0 - _mouse_time > MOUSE_IDLE or DisplayServer.get_name() == "headless":
		return null
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	var point: Vector3
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 140.0, 1)
	if _player != null:
		query.exclude = [_player.get_rid()]
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		point = hit["position"]
	else:
		if absf(dir.y) < 0.001:
			return null
		point = from + dir * ((_player.global_position.y - from.y) / dir.y)
	var offset := point - _player.global_position
	offset.y = 0.0
	if offset.length() > GameData.BUILD_REACH - 0.3:
		point = _player.global_position + offset.normalized() * (GameData.BUILD_REACH - 0.3)
	point.y = WorldTerrain.height_at(point.x, point.z)
	return point


## Palisades click onto the free end of a nearby palisade.
func _snap_wall(target: Vector3) -> Vector3:
	var half := float(GameData.BUILDABLES["wall"]["length"]) * 0.5
	var axis := Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3.RIGHT
	var mine := [target - axis * half, target + axis * half]
	var best := WALL_SNAP
	var shift := Vector3.ZERO
	for site: Node in get_tree().get_nodes_in_group("camp_structures"):
		if site.get("data").get("kind") != "wall":
			continue
		for end: Vector3 in site.call("segment"):
			for m: Vector3 in mine:
				var d := Vector2(end.x - m.x, end.z - m.z).length()
				if d < best:
					best = d
					shift = Vector3(end.x - m.x, 0.0, end.z - m.z)
	return target + shift


func _update_ghost() -> void:
	var kind := selected_kind()
	if _ghost == null or _ghost_kind != kind:
		if _ghost != null:
			_ghost.queue_free()
		_ghost = Node3D.new()
		_ghost.name = "BuildGhost"
		get_tree().current_scene.add_child(_ghost)
		_ghost_kind = kind
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		Models.build(kind, _ghost, GameData.BUILDABLES[kind], true)
		_apply_ghost(_ghost)
		_footprint = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		var footprint: Vector2 = GameData.BUILDABLES[kind]["footprint"]
		plane.size = footprint + Vector2(0.2, 0.2)
		_footprint.mesh = plane
		_footprint.position.y = 0.04
		_footprint.material_override = _ghost_mat
		_footprint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ghost.add_child(_footprint)
	var affordable := bool(_director.call("can_afford", GameData.BUILDABLES[kind]["cost"]))
	_ghost_mat.albedo_color = OK_COLOR if problem.is_empty() and affordable else BAD_COLOR
	_ghost.global_position = place_position
	_ghost.rotation_degrees.y = yaw
	_update_rings(int(GameData.BUILDABLES[kind].get("tier", 0)))


## Golden rings on the ground around the stations that allow the selected
## building (STATION_RADIUS), only while it needs one.
func _update_rings(tier: int) -> void:
	var spots: Array[Vector3] = []
	if tier > 0:
		spots.assign(_director.call("stations_for_tier", tier))
	var sig := str(spots)
	if sig == _rings_sig and is_instance_valid(_rings):
		return
	_rings_sig = sig
	_clear_rings()
	if spots.is_empty():
		return
	_rings = Node3D.new()
	_rings.name = "StationRings"
	get_tree().current_scene.add_child(_rings)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(UiTheme.GOLD, 0.7)
	mat.no_depth_test = true
	var torus := TorusMesh.new()
	torus.inner_radius = GameData.STATION_RADIUS - 0.35
	torus.outer_radius = GameData.STATION_RADIUS
	torus.rings = 96
	torus.ring_segments = 4
	for spot in spots:
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.scale = Vector3(1, 0.25, 1)
		_rings.add_child(ring)
		ring.global_position = WorldTerrain.snap(spot, 0.05)


func _clear_rings() -> void:
	if is_instance_valid(_rings):
		_rings.queue_free()
	_rings = null
	_rings_sig = ""


func _apply_ghost(node: Node) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).material_override = _ghost_mat
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if child is Light3D:
			(child as Light3D).visible = false
		if child is CollisionObject3D:
			(child as CollisionObject3D).collision_layer = 0
		_apply_ghost(child)
	# Shelters build their meshes in _ready; catch late children too.
	if not node.child_entered_tree.is_connected(_on_ghost_child):
		node.child_entered_tree.connect(_on_ghost_child)


func _on_ghost_child(child: Node) -> void:
	if _ghost_mat != null and child is GeometryInstance3D:
		(child as GeometryInstance3D).material_override = _ghost_mat
	if child is Light3D:
		(child as Light3D).visible = false
	_apply_ghost.call_deferred(child)


func _update_bar() -> void:
	var stash: Dictionary = _director.get("stash")
	var cap := int(_director.call("stash_cap"))
	var sig := str(stash) + str(cap)
	if sig != _stash_sig:
		_stash_sig = sig
		for child in _chips.get_children():
			child.queue_free()
		for res: String in ["wood", "stone", "plank", "block", "essence"]:
			_chips.add_child(Kit.resource_chip(res, int(stash.get(res, 0)), -1 if res == "essence" else cap))
		for i in _cards.size():
			var cost_box: VBoxContainer = _card_costs[i]
			for child in cost_box.get_children():
				child.queue_free()
			cost_box.add_child(Kit.cost_line(GameData.BUILDABLES[GameData.BUILD_ORDER[i]]["cost"], stash, true))
	for i in _cards.size():
		_cards[i].add_theme_stylebox_override("panel", Kit.card_style("selected" if i == selected else "normal"))
	var data: Dictionary = GameData.BUILDABLES[selected_kind()]
	if not problem.is_empty():
		_status.text = problem.split(" / ")[0]
		_status.add_theme_color_override("font_color", UiTheme.DANGER)
	elif not bool(_director.call("can_afford", data["cost"])):
		_status.text = "Faltam recursos: %s" % BuildSite.cost_string(data["cost"])
		_status.add_theme_color_override("font_color", UiTheme.DANGER)
	else:
		_status.text = "Clique/J erguer · R ou Shift+roda girar (%d°) · 1-9/roda trocar · B/Esc sair" % roundi(yaw)
		_status.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
