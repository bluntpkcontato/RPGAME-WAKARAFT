extends SceneTree
## godot --headless --script res://tests/necromancer_lobby.gd
## Roster local e autorização de entrada do servidor, em uma conta isolada.
const Accounts = preload("res://scripts/game/account_store.gd")
const Server = preload("res://scripts/multiplayer/online_server.gd")
const USER := "necro_roster"
var failures := 0


func _initialize() -> void:
	create_timer(45.0).timeout.connect(func() -> void: quit(2))
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("OK " if ok else "FAIL ", label)


func _run() -> void:
	var folder := "user://test_roster_%d" % Time.get_ticks_usec()
	var previous := Accounts.active_username
	var server := Server.new()
	server.dir = folder
	server._net = root.get_node("NetworkManager")
	_check(Accounts.register(USER, "test_only", folder).get("ok",false), "Conta temporária")
	Accounts.active_username = USER
	for cls: String in ["guardian","arcanist","ranger","druid"]:
		_check(server._create(USER, USER, cls, {"name":cls}).get("ok",false), cls)
	var lobby: Variant = load("res://scripts/ui/character_lobby.gd").new()
	lobby.account_dir = folder
	root.add_child(lobby)
	lobby.refresh()
	_check(lobby._has_free_slot() and lobby._first_free_class() == "necromancer", "Quinta vaga disponível")
	var pick: Variant = load("res://scripts/ui/hero_select.gd").new()
	pick.set_account_dir(folder)
	root.add_child(pick)
	pick.select_class(lobby._first_free_class())
	await process_frame
	var selected: Dictionary = pick.selected_hero()
	_check(selected.get("class") == "necromancer" and pick.style == "shadow", "Seleção e estilo")
	var result := server._create(USER, USER, selected["class"], {"name":"Morven", "style":pick.style})
	_check(result.get("characters",{}).size() == 5, "Cinco personagens na conta")
	lobby.refresh()
	lobby._select_index(4)
	_check(lobby.selected_record().get("class") == "necromancer" and not lobby._enter_btn.disabled, "Entrar pelo lobby")
	_check(server._enter(19,USER,USER,"necromancer").get("enter",false), "Entrada aceita")
	var profile: Dictionary = server.take(19).get("character",{})
	_check(profile.get("class") == "necromancer" and profile.get("style") == "shadow", "Perfil do servidor")
	pick.free()
	lobby.free()
	Accounts.active_username = previous
	Accounts.delete_account(USER,folder)
	if FileAccess.file_exists(folder.path_join(".last_account")):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(".last_account")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	print("NECROMANCER LOBBY ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

