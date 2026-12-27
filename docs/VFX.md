# Efeitos visuais (VFX)

Efeitos próprios do jogo, em peças 3D low poly. O pixelfx saiu do jogo em 22/12/2026 (as folhas
eram desenhadas de perfil e ficavam tortas na câmera isométrica); a cópia do que foi retirado está
em `../backups/vfx-lowpoly-20261222/pixelfx_removido`.

| Peça | Para quê |
|---|---|
| `scripts/combat/game_vfx.gd` | toca `vfx/<nome>.vfx.json` (motor `addons/maneki_vfx`, licença na pasta). `play(pai, nome, posição, escala, {way, ground, near, seconds})`. Traduz os tipos do `PixelFx.emit` em `KINDS` |
| `tools/vfx/make_specs.py` | escreve os `vfx/*.vfx.json`: clarão, cristais, lascas, faíscas, marcas no chão. Editar aqui e rodar `python tools/vfx/make_specs.py` |
| `tools/vfx/make_meshes.gd` | gera as malhas de `vfx/meshes` |
| `scripts/combat/vfx_pool.gd` | faíscas, lascas, poeira, brasas e bolas de fogo, num desenho por camada |
| `scripts/combat/flame_bed.gd` | fogo que dura: `area`, `line`, `ring`, `jet` (sopro do mago e do dragão) |
| `shaders/fire_ramp.gdshaderinc` | a cor e a forma do fogo, uma vez só para o jogo todo |
| `scripts/combat/pixel_fx.gd` | porta de entrada antiga, `PixelFx.emit(pai, posição, "tipo")`; o nome ficou por causa dos chamadores |

Regras:

- Matéria (poeira, pedra) recebe a luz da cena; só fogo, gelo, raio e aço brilham.
- Laranja e dourado são do jogador; vermelho e roxo, dos inimigos (`class_perks_smoke` confere).
- O tonemap AgX desbota para pêssego o que passa muito de 1: mais brilho não é mais fogo.
- No chão, usar `ground: true` ou `GameVfx.ground_sheet`, que seguem a ladeira. O lampejo da
  esquiva só acende onde o herói chega.

Conferir: `tests/compile_vfx_shaders.gd` (sem janela) e, com janela,
`tests/power_capture.gd -- <pasta> <classe> <estilo> [x,z]` (fotos de todos os poderes e acertos).

## Camada orgânica (procedural, sem quadradinhos)

Por cima das peças acima, o combate usa uma camada procedural em camadas
(movimento principal → rastro → partículas → impacto → dissipação):

| Arquivo | O que faz |
|---|---|
| `scripts/combat/vfx_ribbon.gd` + `shaders/vfx_ribbon.gdshader` | fitas (ImmediateMesh) por curva Catmull-Rom/Bézier: golpes em arco e rastros que seguem um nó; borda irregular por ruído, fibras, dissolve da cauda para a cabeça. `set_flat(true)` = rastro rente ao chão com teste de profundidade |
| `scripts/combat/vfx_pool.gd` + `shaders/vfx_particle`, `vfx_lowpoly`, `vfx_dust`, `vfx_fire_puff` | pool de partículas em MultiMesh (faíscas, lascas, poeira, brasas, fogo), simulação própria com gravidade, arrasto e quique no terreno; limite fixo por camada |
| `shaders/vfx_shock.gdshader` | onda de choque no chão com frente ruidosa, rachaduras e queimado |
| `scripts/combat/organic_fx.gd` | biblioteca: `swing`, `trail`, `bolt`, `beam`, `lightning`, `impact`, `shockwave`, `slam`, `companion` (camadas de cada tipo do `PixelFx`) |
| `scripts/combat/creature_fx.gd` | preparação/golpe/magia por criatura (lobo, goblin, aranha, slime, mago esqueleto, mecalobo, zoifly, raposa-escorpião, troll, sentinela) |
| `scripts/enemies/enemy_motion.gd` | animação procedural por anatomia (quadrúpede, bípede, blob, conjurador, voador, aranha, pesado, golem) |
| `shaders/telegraph.gdshader` (`organic = 1`) | áreas de perigo com borda corroída, sombra que se acumula, arranhões e crista quebrada |

Tudo é local em cada máquina e disparado pelos RPCs que já existiam: nenhuma
partícula trafega na rede. Chaves `enabled` (OrganicFx, EnemyMotion,
SpriteMotion) voltam ao visual antigo para comparar.

Laboratório: `scenes/tools/vfx_lab.tscn` (F6). Teclas: `T` antigo/novo,
`1` criaturas atacam, `2` heróis atacam, `3` esquivas, `4` impactos,
`5` habilidades, `6` caminhada/corrida, `[ ]` foco, `0` visão geral, `A` demo.
Captura automática: `godot --path . --script res://tests/vfx_lab_capture.gd -- <pasta> [novo|antigo|ambos] [nome]`.

Ainda procedurais fora do combate: fagulhas e fumaça da fogueira (`campfire.gd`), brasas (`structure_models.gd`), partículas da fenda (`rift.gd`).

## Poderes das classes (teclas 1 a 5)

Dados em `GameData.CLASS_POWERS`, regra no servidor em `scripts/game/class_powers.gd`,
efeitos em `scripts/combat/power_fx.gd` (uma entrada em `PowerFx.play` por efeito).
Cada efeito junta: marca no chão desenhada em código (`shaders/power_ground.gdshader`:
runas, alvo, rachaduras, poça), feixes e colunas (`shaders/power_beam.gdshader`),
partículas e ondas do OrganicFx, peças do GameVfx, luz e tremor de câmera.

| Classe | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Arcanista | Cometa | Raio | Barreira | Onda | Espinhos |
| Guardião | Salto | Redemoinho | Investida | Grito | Julgamento |
| Patrulheiro | Chuva | Perfurar | Leque | Pontapé | Explosiva |

Efeitos prontos do Effekseer só entram quando ficam do tamanho do poder visto da
câmera isométrica: `Wind1` (bolha que cobria o herói), `Fire4` (mancha escura),
`Holy2`, `MonsterRoar`, `Gohlem_Shield1`, `Icicle1` e `Attack_Impact` em área
ficaram de fora (só o golpe de escudo da Investida usa o último). No lugar:
`_crystals` (estacas de gelo), `_column` (coluna de luz) e `_shield_wall`
(escudo da Investida), em `power_fx.gd`.

Para um poder novo: uma linha em `CLASS_POWERS`, um `case` em `class_powers.gd`,
os efeitos `cast_<id>` (preparação) e o do impacto em `power_fx.gd`, e a animação em
`tools/blender/hero_hunyuan_body.py`.

## Poderes à escolha (mais 5 por classe)

- Cada classe tem os 5 poderes do estilo e mais 5 que valem para qualquer estilo dela. A barra leva cinco: a escolha é na aba **Barra 1–5** (tecla P). Os novos abrem nos níveis 2, 5, 8, 12 e 16 e nunca entram na barra sozinhos.
- Guardião: Fenda, Corrente, Martelo, Solo, Espadas. Arcanista: Caçadoras, Vórtice, Runa, Disco, Cataclisma (na cor do elemento). Patrulheiro: Facas, Rede, Veneno, Falcão, Bombas. Druida (forma humana): Coroa, Enxame, Cipós, Lua, Manada.
- Números e textos em `scripts/game/extra_powers.gd`; regras do servidor em `scripts/game/extra_rules.gd`; efeitos (`x_*` e `cast_<id>`) em `scripts/combat/extra_fx.gd`.
- `GameData.class_powers()` devolve os dez; `classic_powers()` só os cinco do estilo (é o que a barra usa para se encher).
- Para criar outro: entrada em `extra_powers.gd`, um `match` em `extra_rules.gd`, o efeito em `extra_fx.gd`, os sons em `sound_manager.gd` e o ícone em `tools/make_extra_icons.py` (depois `--headless --import`).
- Testes: `tests/extra_powers_smoke.gd -- <estilo>`, `tests/extra_powers_network_smoke.gd` (dois processos) e `tests/passives_balance_smoke.gd` (a passiva não pode passar de 12%). Fotos: `tests/extra_powers_capture.gd`.

## Formas do Druida

O Druida vira o bicho (não é pet): `player_controller.form`, corpo em `scripts/player/druid_form_visual.gd`.
- Números (mana por segundo, duração, recarga, dano): `scripts/game/druid_data.gd`. Regras no anfitrião: `scripts/game/druid_forms.gd`.
- Aura fixa enquanto transformado: `shaders/spirit_beast.gdshader` (marcas que pulsam) e `spirit_shell.gdshader` (labareda), círculo de runas, folhas e rastro. Nos 4 s finais a aura pisca.
- Efeitos dos golpes: `scripts/combat/spirit_fx.gd` (nomes `druid_*`).
- Modelos: `tools/blender/druid_prep.py`, `tools/druid_paint.py`, `tools/blender/druid_rig.py`. Ícones: `tools/druid_icon_poses.gd` e `tools/druid_icons.py`.
- Conferir: `tests/druid_forms_capture.gd -- <pasta> <human|tiger|bear|eagle|dolphin>` (janela), `druid_network_smoke.gd`, `druid_creator_capture.gd`.

## Golpes básicos (botões do mouse)

- Regras, números e textos em `scripts/game/basics.gd`; efeitos em `scripts/combat/basic_fx.gd`.
- Cada botão leva um golpe; a escolha é na aba **Golpes** (tecla P), grátis em qualquer fogueira, e fica guardada por jeito de lutar.
- Bloqueio, contra-corte e recarga são opções da mesma lista. Forma de bicho não escolhe: o direito é o golpe pesado do combo.
- `clip = [animação, começo, fim]` ajusta o clipe ao golpe; `push = [m/s, quando]` é o passo à frente ou o coice.
- Ícones: `python tools/make_basic_icons.py` e `python tools/make_extra_icons.py`. Fotos: `tests/basics_capture.gd`. Testes: `tests/basics_smoke.gd -- <estilo> [ids]` e `tests/basics_network_smoke.gd`.

## Embalo do corpo e trilhas (25/12/2026)

- `scripts/player/hero_flow.gd`: último ajuste do corpo (inclina na arrancada, na freada e na curva). A cabeça não balança para os lados. Medir com `tests/hero_flow_bench.gd`.
- `scripts/player/hero_ghost.gd`: vulto que fica para trás nos poderes de avanço.
- Trilhas de terra não têm malha: `scripts/world/trail_map.gd` guarda a distância até a trilha e `shaders/ground.gdshader` pinta a terra no próprio chão; o mato some em cima dela.
- Quadros por segundo em pontos fixos: `tests/fps_spots.gd`.
