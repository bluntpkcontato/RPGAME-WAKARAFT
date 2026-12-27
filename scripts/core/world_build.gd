extends RefCounted
## Montagem do mundo em fatias. No jogo com tela, as telas de conta e personagem aparecem logo e
## o mundo vai sendo montado atrás delas; a partida só começa com ele inteiro (o servidor manda
## mensagens para objetos do mapa inteiro, e eles precisam existir).
## Quem monta algo pesado chama `await WorldBuild.breathe()` entre uma peça e outra. No servidor e
## nos testes `sliced` fica desligado: nada espera e tudo sai de uma vez, na mesma ordem.

const CALM := 9000        # µs de montagem por quadro com a pessoa mexendo nas telas
const RUSH := 60000       # com a pessoa esperando para entrar

static var sliced := false
static var rush := false
static var progress := 0.0         # 0 a 1, para a barra
static var hands_off := 0        # µs: enquanto a pessoa digita, a montagem espera a mão dela parar
static var _since := 0
static var _open := {}             # nós ainda montando


## Devolve a vez para a tela se esta fatia já gastou o tempo dela.
static func breathe() -> void:
	if not sliced or Time.get_ticks_usec() - _since < (RUSH if rush else CALM):
		return
	await (Engine.get_main_loop() as SceneTree).process_frame
	while Time.get_ticks_usec() < hands_off and not rush:
		await (Engine.get_main_loop() as SceneTree).process_frame
	_since = Time.get_ticks_usec()


## Um nó que respira dentro do _ready avisa quando começa e quando acaba...
static func begin(node: Node) -> void:
	if sliced:
		_open[node.get_instance_id()] = true


static func done(node: Node) -> void:
	_open.erase(node.get_instance_id())


## ...e quem o adicionou espera, para a próxima peça não nascer no meio dele.
static func settled(node: Node) -> void:
	while sliced and _open.has(node.get_instance_id()):
		await (Engine.get_main_loop() as SceneTree).process_frame
	await breathe()


static func typing() -> void:
	hands_off = Time.get_ticks_usec() + 500000


static func reached(part: float) -> void:
	progress = maxf(progress, part)


static func finish() -> void:
	sliced = false
	rush = false
	progress = 1.0
	_open.clear()


## Espera o mundo ficar pronto, agora com pressa. Já pronto, segue na hora.
static func ready_to_play() -> void:
	rush = sliced
	while sliced:
		await (Engine.get_main_loop() as SceneTree).process_frame
