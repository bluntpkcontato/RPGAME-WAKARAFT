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
const OK_COLOR := Color(0.45, 1.0, 0.6, 0.5)
const BAD_COLOR := Color(1.0, 0.35, 0.3, 0.5)
## The projection breathes between these alphas so it reads on light grass
## and at night alike.
const GHOST_PULSE := Vector2(0.4, 0.62)
## Outline of the footprint and the reach circle draw over everything.
const REACH_COLOR := Color(1.0, 0.9, 0.62, 0.42)
const HIDDEN_FOCUS := Vector4(0, -100, 0, 0)
const BAR_WIDTH := 690
const SLOT_SIZE := 56

var active := false
var dismantle_mode := false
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
var _outline_mat: StandardMaterial3D
var _reach: MeshInstance3D
var _dismantle_ring: MeshInstance3D
var _dismantle_mat: StandardMaterial3D
var _hovered_site: Node3D
var _pulse := 0.0
var _rings: Node3D
var _rings_sig := ""
var _mouse_time := -100.0
var _cooldown := 0.0
var _cards: Array[PanelContainer] = []
var _dismantle_tag: PanelContainer
var _detail_name: Label
var _detail_cost: HBoxContainer
var _detail_info: Label
var _chips: HBoxContainer
var _stash_sig := ""
var _status: Label


func _ready() -> void:
	add_to_group("build_mode")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar()
	visible = false


## Compact bar at the bottom right: one row of pieces (icon + key), then the
## chosen piece's name, cost and use, and the status line. It stays low so the
## site view above it keeps the hero, the projection and the reach in sight.
func _build_bar() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -(BAR_WIDTH + 12)
	offset_right = -12
	offset_top = -12
	offset_bottom = -12
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var panel := Kit.hud_frame(UiTheme.SPACE_S + 2)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.SPACE_XS + 2)
	panel.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", UiTheme.SPACE_M)
	box.add_child(header)
	header.add_child(Kit.heading("Construção", UiTheme.FONT_BODY + 1))
	_dismantle_tag = Kit.tag("X · Desmontar (50%)", UiTheme.DANGER)
	header.add_child(_dismantle_tag)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", UiTheme.SPACE_M)
	_chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_chips)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.SPACE_XS)
	box.add_child(row)
	for i in GameData.BUILD_ORDER.size():
		var kind: String = GameData.BUILD_ORDER[i]
		var card := Kit.card("normal", Vector2(SLOT_SIZE, SLOT_SIZE))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.tooltip_text = str(GameData.BUILDABLES[kind]["name"]).split(" / ")[0]
		var picture := TextureRect.new()
		picture.texture = ItemIcons.texture_for(kind)
		picture.custom_minimum_size = Vector2(SLOT_SIZE - 16, SLOT_SIZE - 16)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = ItemIcons.filter_for(kind)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(picture)
		var key := Kit.label("%d" % (i + 1) if i < 9 else "↻", UiTheme.FONT_CAPTION, UiTheme.GOLD)
		key.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		key.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		key.add_theme_constant_override("outline_size", 4)
		card.add_child(key)
		row.add_child(card)
		_cards.append(card)
	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", UiTheme.SPACE_M)
	box.add_child(detail)
	_detail_name = Kit.label("", UiTheme.FONT_SMALL + 1, UiTheme.TEXT, true)
	detail.add_child(_detail_name)
	_detail_cost = HBoxContainer.new()
	_detail_cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	detail.add_child(_detail_cost)
	_detail_info = Kit.label("", UiTheme.FONT_CAPTION + 1, UiTheme.TEXT_MUTED)
	_detail_info.clip_text = true
	_detail_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	detail.add_child(_detail_info)
	_status = Kit.label("", UiTheme.FONT_CAPTION + 1)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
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
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_X, KEY_DELETE, KEY_BACKSPACE]:
		_update_placement()
		if not dismantle_mode and _hovered_site != null:
			confirm_dismantle()
		else:
			set_dismantle_mode(not dismantle_mode)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("build_next"):
		dismantle_mode = false
		select((selected + 1) % GameData.BUILD_ORDER.size())
	elif event.is_action_pressed("build_prev"):
		dismantle_mode = false
		select((selected - 1 + GameData.BUILD_ORDER.size()) % GameData.BUILD_ORDER.size())
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		dismantle_mode = false
		select(event.keycode - KEY_1)
	elif event.is_action_pressed("attack"):
		if dismantle_mode:
			confirm_dismantle()
		else:
			confirm()
		get_viewport().set_input_as_handled()


func select(index: int) -> void:
	selected = clampi(index, 0, GameData.BUILD_ORDER.size() - 1)


func set_dismantle_mode(enabled: bool) -> void:
	dismantle_mode = enabled and active
	_stash_sig = ""


func set_active(value: bool) -> void:
	active = value and _can_build()
	if not active:
		dismantle_mode = false
		_hovered_site = null
	_stash_sig = ""
	visible = active
	if _player != null:
		_player.set("building", active)
	if not active:
		_clear_rings()
		_clear_reach()
		_clear_dismantle_ring()
		RenderingServer.global_shader_parameter_set(&"build_focus", HIDDEN_FOCUS)
	if not active and _ghost != null:
		_ghost.queue_free()
		_ghost = null
		_ghost_kind = ""


func selected_kind() -> String:
	return GameData.BUILD_ORDER[selected]


## Asks the host to dismantle the hovered built structure for a 50% refund.
func confirm_dismantle() -> bool:
	if not active or _cooldown > 0.0:
		return false
	_update_placement()
	if _hovered_site == null or not is_instance_valid(_hovered_site):
		return false
	var site_id := str(_hovered_site.get("id"))
	if not str(_director.call("dismantle_problem", site_id, _player.global_position)).is_empty():
		return false
	_cooldown = 0.25
	_director.rpc_id(1, "request_dismantle", site_id)
	if _player.has_method("play_build_swing"):
		_player.call("play_build_swing")
	_hovered_site = null
	return true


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
	_update_dismantle_ring()
	_update_reach()
	_update_bar()
	_pulse += delta
	# Canopies between the camera and the piece dither away like around the hero.
	var footprint: Vector2 = GameData.BUILDABLES[selected_kind()]["footprint"]
	RenderingServer.global_shader_parameter_set(&"build_focus",
		Vector4(place_position.x, place_position.y + 0.9, place_position.z, maxf(footprint.x, footprint.y) * 0.6 + 2.2))


func _exit_tree() -> void:
	if active:
		RenderingServer.global_shader_parameter_set(&"build_focus", HIDDEN_FOCUS)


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
	_hovered_site = _find_hovered_structure()
	problem = str(_director.call("placement_problem", kind, place_position, yaw, _player.global_position))


## Built structure under the cursor (or nearest to the projection), excluding
## the fixed starting hearth.
func _find_hovered_structure() -> Node3D:
	if _player == null or _director == null:
		return null
	# 1) Direct physics raycast under the mouse hits the exact structure body.
	if Time.get_ticks_msec() / 1000.0 - _mouse_time <= MOUSE_IDLE and DisplayServer.get_name() != "headless":
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var mouse := get_viewport().get_mouse_position()
			var from := camera.project_ray_origin(mouse)
			var dir := camera.project_ray_normal(mouse)
			var query := PhysicsRayQueryParameters3D.create(from, from + dir * 140.0, 1)
			query.exclude = [_player.get_rid()]
			var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				var collider: Object = hit.get("collider")
				if collider is Node and (collider as Node).has_meta("structure_id"):
					var sid := str((collider as Node).get_meta("structure_id"))
					if sid != "hearth":
						for site: Node in get_tree().get_nodes_in_group("camp_structures"):
							if str(site.get("id")) == sid and bool(site.get("built")):
								if str(_director.call("dismantle_problem", sid, _player.global_position)).is_empty():
									return site as Node3D
	# 2) Fallback near the projection point (also works on keyboard/gamepad).
	var best: Node3D = null
	var best_dist := INF
	for site: Node in get_tree().get_nodes_in_group("camp_structures"):
		if not (site is Node3D) or not bool(site.get("built")):
			continue
		var sid := str(site.get("id"))
		if sid == "hearth":
			continue
		if not str(_director.call("dismantle_problem", sid, _player.global_position)).is_empty():
			continue
		var sdata: Dictionary = site.get("data")
		var fp: Vector2 = sdata.get("footprint", Vector2(2, 2))
		var pick_r := maxf(fp.length() * 0.52, 1.35)
		var d := float(site.call("distance_to", place_position))
		if d <= pick_r and d < best_dist:
			best_dist = d
			best = site as Node3D
	return best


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
	if dismantle_mode:
		if _ghost != null:
			_ghost.visible = false
		_clear_rings()
		return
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
		# A bright frame around the footprint, drawn over grass, logs and trees.
		_outline_mat = StandardMaterial3D.new()
		_outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_outline_mat.no_depth_test = true
		_outline_mat.render_priority = 2
		var half := (footprint + Vector2(0.2, 0.2)) * 0.5
		for edge: Array in [[Vector3(0, 0, -half.y), Vector3(half.x * 2.0 + 0.08, 0.03, 0.08)], [Vector3(0, 0, half.y), Vector3(half.x * 2.0 + 0.08, 0.03, 0.08)],
				[Vector3(-half.x, 0, 0), Vector3(0.08, 0.03, half.y * 2.0)], [Vector3(half.x, 0, 0), Vector3(0.08, 0.03, half.y * 2.0)]]:
			var line := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = edge[1]
			line.mesh = box
			line.position = edge[0] + Vector3(0, 0.06, 0)
			line.material_override = _outline_mat
			line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_ghost.add_child(line)
	_ghost.visible = true
	var affordable := bool(_director.call("can_afford", GameData.BUILDABLES[kind]["cost"]))
	var base_color := OK_COLOR if problem.is_empty() and affordable else BAD_COLOR
	var breath := lerpf(GHOST_PULSE.x, GHOST_PULSE.y, 0.5 + 0.5 * sin(_pulse * 4.2))
	_ghost_mat.albedo_color = Color(base_color, breath)
	_outline_mat.albedo_color = Color(base_color.lightened(0.25), 0.95)
	_ghost.global_position = place_position
	_ghost.rotation_degrees.y = yaw
	_update_rings(int(GameData.BUILDABLES[kind].get("tier", 0)))


## Pulsing amber-red ring around the built structure ready to be dismantled.
func _update_dismantle_ring() -> void:
	if _hovered_site == null or not is_instance_valid(_hovered_site):
		_clear_dismantle_ring()
		return
	if not is_instance_valid(_dismantle_ring):
		_dismantle_ring = MeshInstance3D.new()
		_dismantle_ring.name = "DismantleHighlight"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.85
		torus.outer_radius = 1.0
		torus.rings = 32
		torus.ring_segments = 4
		_dismantle_ring.mesh = torus
		_dismantle_mat = StandardMaterial3D.new()
		_dismantle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dismantle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dismantle_mat.no_depth_test = true
		_dismantle_mat.render_priority = 3
		_dismantle_ring.material_override = _dismantle_mat
		_dismantle_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_tree().current_scene.add_child(_dismantle_ring)
	var fp: Vector2 = (_hovered_site.get("data") as Dictionary).get("footprint", Vector2(2, 2))
	var r := maxf(fp.length() * 0.55, 0.9)
	var pulse := 0.65 + 0.30 * (0.5 + 0.5 * sin(_pulse * 6.0))
	_dismantle_mat.albedo_color = Color(1.0, 0.32, 0.22, pulse if dismantle_mode else pulse * 0.65)
	_dismantle_ring.scale = Vector3(r, 0.25, r)
	_dismantle_ring.global_position = _hovered_site.global_position + Vector3(0, 0.12, 0)


func _clear_dismantle_ring() -> void:
	if is_instance_valid(_dismantle_ring):
		_dismantle_ring.queue_free()
	_dismantle_ring = null
	_dismantle_mat = null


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


## A light circle on the ground around the hero: how far pieces can be placed
## (BUILD_REACH). Drawn over everything so trees never hide it.
func _update_reach() -> void:
	if not is_instance_valid(_reach):
		_reach = MeshInstance3D.new()
		_reach.name = "BuildReach"
		var torus := TorusMesh.new()
		torus.inner_radius = GameData.BUILD_REACH - 0.12
		torus.outer_radius = GameData.BUILD_REACH
		torus.rings = 96
		torus.ring_segments = 4
		_reach.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.albedo_color = REACH_COLOR
		_reach.material_override = mat
		_reach.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_reach.scale = Vector3(1, 0.2, 1)
		get_tree().current_scene.add_child(_reach)
	_reach.global_position = _player.global_position + Vector3(0, 0.06, 0)


func _clear_reach() -> void:
	if is_instance_valid(_reach):
		_reach.queue_free()
	_reach = null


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
	var kind := selected_kind()
	var data: Dictionary = GameData.BUILDABLES[kind]
	var sig := str(stash) + str(cap) + kind
	if sig != _stash_sig:
		_stash_sig = sig
		for child in _chips.get_children():
			child.queue_free()
		for res: String in ["wood", "stone", "plank", "block", "essence"]:
			_chips.add_child(Kit.resource_chip(res, int(stash.get(res, 0)), -1 if res == "essence" else cap))
		for child in _detail_cost.get_children():
			child.queue_free()
		_detail_cost.add_child(Kit.cost_line(data["cost"], stash))
		_detail_name.text = str(data["name"]).split(" / ")[0]
		_detail_info.text = str(data["info"]).split(" / ")[0]
		for i in _cards.size():
			var cost: Dictionary = GameData.BUILDABLES[GameData.BUILD_ORDER[i]]["cost"]
			_cards[i].modulate = Color.WHITE if bool(_director.call("can_afford", cost)) else Color(0.62, 0.62, 0.62, 0.85)
	for i in _cards.size():
		_cards[i].add_theme_stylebox_override("panel", Kit.card_style("selected" if (not dismantle_mode and i == selected) else "normal"))
	if _dismantle_tag != null:
		_dismantle_tag.modulate = Color(1.0, 0.85, 0.85, 1.0) if dismantle_mode else Color(0.72, 0.72, 0.72, 0.82)
	if dismantle_mode:
		if _hovered_site != null and is_instance_valid(_hovered_site):
			var sdata: Dictionary = _hovered_site.get("data")
			var skind := str(sdata.get("kind", ""))
			var refund := GameData.dismantle_refund(skind)
			var refund_str := BuildSite.cost_string(refund) if not refund.is_empty() else "0 recursos"
			_status.text = "MODO DESMONTAR · Clique/J: desmontar %s (devolve 50%%: %s) · X ou 1-9 voltar" % [str(sdata.get("name", skind)).split(" / ")[0], refund_str]
			_status.add_theme_color_override("font_color", UiTheme.WARN)
		else:
			_status.text = "MODO DESMONTAR · Aponte para uma construção sua para desmontar (50% recursos) · X/1-9 voltar"
			_status.add_theme_color_override("font_color", UiTheme.DANGER)
		return
	if _hovered_site != null and is_instance_valid(_hovered_site):
		var sdata: Dictionary = _hovered_site.get("data")
		var skind := str(sdata.get("kind", ""))
		var refund := GameData.dismantle_refund(skind)
		var refund_str := BuildSite.cost_string(refund) if not refund.is_empty() else "0 recursos"
		_status.text = "X/Del: desmontar %s (devolve 50%%: %s) · Clique/J erguer · R girar" % [str(sdata.get("name", skind)).split(" / ")[0], refund_str]
		_status.add_theme_color_override("font_color", UiTheme.WARN)
	elif not problem.is_empty():
		_status.text = problem.split(" / ")[0]
		_status.add_theme_color_override("font_color", UiTheme.DANGER)
	elif not bool(_director.call("can_afford", data["cost"])):
		_status.text = "Faltam recursos: %s" % BuildSite.cost_string(data["cost"])
		_status.add_theme_color_override("font_color", UiTheme.DANGER)
	else:
		_status.text = "Clique/J erguer · X desmontar (50%%) · R girar (%d°) · 1-9/roda trocar · B/Esc sair" % roundi(yaw)
		_status.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
