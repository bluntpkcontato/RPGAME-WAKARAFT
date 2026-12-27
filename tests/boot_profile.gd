extends SceneTree
## Onde vai o tempo de abrir o mundo: --headless --script res://tests/boot_profile.gd
var last := 0
var prev := ""

func _initialize() -> void:
	last = Time.get_ticks_msec()
	node_added.connect(func(n: Node) -> void: mark("+" + str(n.get_path())))
	run.call_deferred()

func mark(what: String) -> void:
	var now := Time.get_ticks_msec()
	if now - last > 250:
		print("%6d ms  +%5d  entre %s  e  %s" % [now, now - last, prev.right(90), what.right(90)])
	last = now
	prev = what

func run() -> void:
	mark("início")
	var packed: PackedScene = load("res://scenes/world/main.tscn")
	mark("cena carregada")
	var world := packed.instantiate()
	mark("cena instanciada")
	root.add_child(world)
	mark("mundo pronto")
	for i in 5:
		await process_frame
		mark("quadro %d" % i)
	print("TOTAL %d ms" % Time.get_ticks_msec())
	quit()
