# Movimento, pintura e voo dos mobs

O que os vídeos de bichos de verdade mostraram, e onde isso está no jogo.

| O que se vê | Onde está |
|---|---|
| A coluna dobra e estica a cada passada; ombros sobem alternados | `quadruped_rig.py` (ossos `scap*`, coluna) |
| A cabeça fica quase parada e vira primeiro; o corpo vem atrás; a cauda atrasa | `scripts/enemies/mob_follow.gd` + `TURN_SMOOTH` |
| O pé fica preso no chão durante o apoio | IK nos três rigs; `WALK_MPS`/`RUN_MPS` em `mob_model_visual.gd` |
| O salto encolhe, estica e só então cai | clipes `windup`/`attack` e `windup_<cue>`/`attack_<cue>` |
| Aranha anda com quatro patas no chão, em dois grupos alternados | `spider_rig.py` |
| A asa desce rápido e aberta, sobe devagar e recolhida, com a ponta atrasada | `beat()` e `wing_pose()` em `dragon_rig.py` |

## Scripts (Blender 5.2)

    blender -b -P tools/blender/quadruped_rig.py -- [tiger boar wolf scorpion_fox] [--preview pasta]
    blender -b -P tools/blender/biped_rig.py -- [goblin hood_raider troll mecawolf skeleton_mage] [--preview pasta]
    blender -b -P tools/blender/spider_rig.py -- [--preview pasta]
    blender -b -P tools/blender/dragon_rig.py -- [pasta]
    blender -b -P tools/blender/golem_rig.py -- [--dry] [--preview pasta] [--clips a,b]   # Golem de Cristal
    blender -b -P tools/blender/repaint_mobs.py -- [mob]      # pintura pela folha 2D de 8 vistas
    python tools/make_golem_textures.py                       # pedra, musgo e âmbar do golem

Depois de exportar um GLB, reimporte o projeto no Godot. O script antigo `export_tiger_boar.py`
foi superado: rodá-lo apaga o esqueleto novo do tigre e do javali.

## Dragão voando

Estados `takeoff`, `fly` e `land` em `scripts/enemies/enemy.gd` (decide o anfitrião). Sem ninguém no
covil e com a vida cheia, ele descansa de 40 a 75 s (`FLY_REST`), decola, passa por cima de um herói
a até 170 m do covil (ou de um ponto qualquer), dá uma volta e pousa no ninho. Se alguém entra no
covil, ele volta e pousa para lutar. No ar ele não ataca.
`LAIR_ACTIVATION_RADIUS` faz o dragão existir a partir de 170 m do covil, em vez de 42 m.

## Golem de Cristal

`golem_rig.py` separa cada braço do tronco como bloco de pedra com tampa (era o braço colado na perna que
esticava) e dá ombreira própria. Clipes: `idle`, `walk`, `run` e um par `windup`/`attack` por golpe: normal
(dois punhos), `_sweep` (varrida) e `_quake` (pisão). `--dry` só mede quanto a malha estica, sem exportar.
No jogo ele tem `"weight"` (`game_data.gd`), a mesma inércia do dragão: `room` é a distância em que recua e
`prowls: false` tira a ronda. `likes` e `best_from` nos golpes pesam a escolha (`_heavy_choice`).

## Golem das runas (Sentinela)

O corpo é animado por `scripts/enemies/sentinel_motion.gd`: pés cravados no chão que dão passos de verdade
(joelho e tornozelo por IK), corpo que cai em cima da pisada e molas mais moles quanto mais longe do quadril.
`LOAD`, `BLOW`, `SPENT` e `ROAR` são as poses de preparo, golpe, cansaço e rugido.


`golem_finish.gd` chanfra cada face, clareia a quina e aplica as texturas. As malhas são montadas uma
vez no carregamento (`EnemyModels.warm()`).

## Mobs de gelo

Gosma de Gelo, Lobo Branco, Tigre Dente de Sabre e Dragão de Gelo usam esqueleto, clipes e regras do
bicho de origem (`"base"` em `game_data.gd`) com GLB próprio (`"model"`). Se o bicho de origem mudar:

    python tools/frost_mobs_paint.py                      # recolore gosma, lobo e dragão; pinta o tigre
    blender -b -P tools/blender/frost_sabertooth.py       # presas modeladas e exportação do tigre
    godot --path . --script res://tests/frost_mobs_smoke.gd -- <pasta> frost_wolf frost_dragon

Cores dos golpes em `creature_fx.gd` (`"ice": true`); `look()` escolhe o perfil da espécie exata.

Yeti (esqueleto e regras do troll), Morsa Couraçada, Coruja das Neves e Elemental de Gelo são modelados
e animados por código, um arquivo cada, com as peças comuns em `beast_kit.py`:

    blender -b -P tools/blender/frost_yeti.py -- --preview <pasta>     # também frost_walrus, frost_owl, frost_elemental, frost_polar_bear

Coruja e Elemental flutuam na própria malha (`AFLOAT` em `mob_model_visual.gd`).

### Segunda etapa dos golpes (`"echo"`)

Qualquer ataque em `game_data.gd` pode ter `"echo"`: zonas que estouram depois do golpe, cada uma com
aviso no chão. `pattern`: `fan` (fileiras à frente), `ring` (anéis), `rain` (chuva em volta do alvo),
`chase` (uma de cada vez sob o alvo), `sweep` (varre de lado a lado), `cage` (fecha em volta do alvo e
estoura no meio), `trail` (por onde ele passou). `fx`: `spikes`, `snow`, `boulder`, `icicle`, `bomb`, `egg`, `stone`, `rift`, `eye_sweep`. `damage` é fração do
golpe. O servidor decide o dano (`enemy.gd`, `_start_echo`); o desenho fica em `creature_fx.gd`, `echo()`.
`"under_hp": 0.65` libera um golpe só abaixo dessa vida (avalanche do Yeti).

## Poder de cada um

Dois mobs não repetem o mesmo poder; `earth_mobs_smoke.gd -- poderes` acusa se repetir. Os de gelo ficam como estão.

| Mob | Poder próprio | Nos dados |
|---|---|---|
| Gosma | poça de gosma que pesa o passo | `pool` com `slow` |
| Lobo | uivo: a matilha corre e ataca mais | `call` |
| Javali | até três arrancadas seguidas | `follow` dentro de `follow` |
| Goblin / Bruto | bomba de pavio / fenda de pedras | `echo` `bomb` / `rock` |
| Saqueador | armadilhas de urso que ficam no chão | `trap` |
| Aranha / Rainha | teia que prende / teia e chuva de ovos | `root` / `echo` `egg` |
| Sapo | linguada que puxa e pulo duplo | `shove` negativo, `follow` |
| Olho Alado | raio que varre o chão; asada que empurra | `echo` `sweep`, `shove` |
| Troll Minerador | desabamento do teto | `echo` `stone` |
| Senhor das Ossadas | jaula de ossos | `echo` `cage` |
| Espreitador | reaparece nas costas; fenda que corre | `blink`, `echo` `rift` |
| Escaravelho Solar | empurra uma bola de sol que rola em linha | `echo` `sunball` |
| Escorpião das Dunas | pinça que segura e o ferrão logo atrás; leque de peçonha | `root` + `follow`, `echo` `venom` |
| Vigia de Azhar | bate a lança e brotam lanças de luz em roda | `echo` `sunspear` |
| Múmia do Sol | faixas furam a areia e fecham em volta | `echo` `wraps` |
| Devorador das Areias | mergulha, nada sob a areia e sai debaixo do herói; colunas de areia | `dive`, `echo` `geyser` |
| Basilisco de Vidro | abre o leque e o olhar prende; a areia vira vidro em leque | `root`, `echo` `glass` |
| Abutre-Rei | mergulho de asa fechada; chuva de penas que fincam | `lunge`, `echo` `plumes` |
| Djinn Renegado | corta e emenda no rodopio; redemoinhos perseguem a pessoa | `follow`, `echo` `dustdevil` |

`"harmless": true`: o golpe não fere, só o que ele deixa. `"every"`: segundos até poder repetir. Preso, o herói
se solta com a esquiva; esquiva, defesa e aparada também evitam prender, puxar e empurrar
(`hinder_from_server` em `player_controller.gd`). Desenho em `scripts/combat/mob_powers_fx.gd`.

## Bichos de Azhar

Modelo e movimento por código em `scripts/enemies/desert_beasts.gd`: uma função monta (`_scarab`, `_scorpion`, `_guard`,
`_mummy`, `_worm`) e outra move (`_move_*`). Cada peça vira uma malha só, dividida entre os exemplares. O verme é uma linha
de 13 gomos: a pose é o ângulo embaixo e em cima, e `deep` diz quanto dele nada sob a areia. Fotos e poderes no jogo:

    godot --path . --script res://tests/desert_beasts_shot.gd -- <pasta> <porta> sun_mummy dune_devourer

## Conferir

    godot --headless --path . --script res://tests/earth_mobs_smoke.gd -- poderes        # ou golpes|arcanist|ranger [mob ...]

    godot --path . --script res://tests/mob_motion_capture.gd -- <pasta> <mob> [mob]     # até 2 por vez
    godot --path . --script res://tests/mob_portrait_capture.gd -- <pasta> <mob> ...     # foto e morte
    godot --path . --script res://tests/dragon_flight_session.gd -- <pasta>              # voo inteiro

## Pássaros de ambiente

Gaivota (costa), pombo (vila, castelo, abadia, moinho) e gralha-azul (mata). Só visuais, locais a cada
jogador: `scripts/world/bird_life.gd` cuida da rotina por hora, dos sustos e do voo; a pose (asa, cabeça,
pernas, sono) é do shader `bird.gdshaderinc`, sem esqueleto.

    blender -b --factory-startup -P tools/blender/birds.py -- [gull pigeon jay] [--preview pasta]
    godot --headless --path . --script res://tools/bird_perches.gd      # se vila, porto ou ruínas mudarem
    godot --headless --path . --script res://tests/bird_life_smoke.gd
