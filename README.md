# Ecos do Ermo

Protótipo de RPG de sobrevivência cooperativo para até quatro jogadores, construído em Godot 4.7.

Survival RPG prototype for up to four cooperative players, built with Godot 4.7.

## Parte 1 / Part 1

- Clareira 3D com trilha, acampamento e floresta ao redor / 3D clearing with a dirt trail, campsite and surrounding woodland
- Personagem com movimento relativo à câmera isométrica e colisão / Camera-relative character movement and collision
- Câmera isométrica ortográfica estável com interpolação física e limites / Stable orthographic isometric camera with physics interpolation and bounds
- Controles `W`, `A`, `S`, `D`, setas e controle / `W`, `A`, `S`, `D`, arrow keys, and gamepad controls

Em `scenes/world/starter_clearing.tscn`, selecione `Woodland` no Inspector para ajustar a semente, a densidade de árvores na borda, a densidade de arbustos e as cores. Execute a cena de novo após editar os parâmetros. Os pontos principais das árvores e das rochas estão em `scripts/world/woodland.gd`.

In `scenes/world/starter_clearing.tscn`, select `Woodland` in the Inspector to adjust the seed, tree density along the edge, shrub density, and colors. Run the scene again after changing these settings. Main tree and rock positions are defined in `scripts/world/woodland.gd`.

## Parte 2 / Part 2

- Autoload `NetworkManager` com `ENetMultiplayerPeer` para até 4 jogadores (Host + 3 clientes) / `NetworkManager` autoload with `ENetMultiplayerPeer` for up to 4 players
- Spawn autoritativo via `MultiplayerSpawner` (`spawn_function`) com 4 pontos de nascimento / Authoritative spawning via `MultiplayerSpawner` with 4 spawn points
- Sincronização de posição, velocidade e rotação via `MultiplayerSynchronizer` / Position, velocity, and facing sync via `MultiplayerSynchronizer`
- Nome flutuante com cor por vaga (`Label3D`) / Floating `Label3D` name with a distinct slot color
- Interface de Lobby (Host / Join por IP e porta) e lista de jogadores conectados / Lobby UI (Host / Join by IP and port) and connected player list

## Criador de personagem / Character creator

No lobby, escolha o nome, a raça (Humano, Anão, Elfo ou Orc), a classe (Guardião, Arcanista, Patrulheiro ou Druida), o cabelo, a cor do cabelo, a barba, o tom de pele e a cor da roupa. Use as setas abaixo da prévia 3D para girar o modelo e então crie ou entre em uma sala. A raça dá um bônus e a classe define o equipamento e as habilidades; o resumo aparece abaixo da prévia. As escolhas acompanham o personagem durante a sessão.

In the lobby, choose your name, race (Human, Dwarf, Elf or Orc), class (Guardian, Arcanist, Ranger or Druid), hairstyle, hair color, beard, skin tone, and outfit color. Use the arrows below the 3D preview to rotate the model, then host or join a room. Race grants a perk and class defines gear and abilities; a summary appears under the preview. Your choices carry into the session.

O mesmo avatar procedural aparece no criador e na partida. Ajuste as proporções em `scenes/player/character_avatar.tscn` pelo Inspector, as cores de pele e roupa em `scripts/player/character_catalog.gd` e os acentos do grupo em `SLOT_COLORS`, em `scripts/player/player_controller.gd`.

The creator and the game share the procedural avatar. Adjust its proportions in the Inspector for `scenes/player/character_avatar.tscn`, skin and outfit colors in `scripts/player/character_catalog.gd`, and party accents in `SLOT_COLORS` in `scripts/player/player_controller.gd`.

A animação passa de repouso para caminhada e corrida conforme a velocidade. Incline pouco o analógico para caminhar ou use entrada plena para correr. Ajuste o exagero dos passos e o balanço da capa no Inspector do avatar.

The animation blends from idle to walking and running based on speed. Tilt the stick partway to walk or use full input to run. Adjust stride exaggeration and cape sway in the avatar Inspector.

Para verificar a replicação local, rode `godot --headless --path . --script res://tests/character_multiplayer_smoke.gd -- host 57319` na pasta do projeto. Após cada mensagem `READY`, abra outra instância com o mesmo comando, trocando `host` por `client1`, `client2` e finalmente `client3`.

To verify local replication, run `godot --headless --path . --script res://tests/character_multiplayer_smoke.gd -- host 57319` from the project folder. After each `READY` message, start another instance with the same command, replacing `host` with `client1`, `client2`, and finally `client3`.

## Parte 3 / Part 3 — Ciclo de sobrevivência / Survival loop

- **Dia e noite / Day and night:** dia → crepúsculo → noite → amanhecer, com sol, céu, névoa e fogueira mudando ao longo do ciclo (`scripts/world/day_night_lighting.gd`). No crepúsculo as fendas roxas se abrem; à noite vem a onda; o amanhecer queima as criaturas restantes. Day → dusk → night → dawn with sun, sky, fog and campfire changing over the cycle. Rifts open at dusk, the wave comes at night, dawn burns the survivors.
- **Acampamento / Camp:** segure `E` perto de árvores e rochas para coletar madeira e pedra (essência cai das criaturas). Plantas-guia flutuantes mostram onde construir paliçadas, tochas, a fogueira reforçada e a torre de vigia; segure `E` para erguer ou consertar. Hold `E` by trees and rocks to gather; floating blueprints show where to build walls, torches, the upgraded hearth and the watchtower; hold `E` to build or repair.
- **Objetivos / Objectives:** cada dia tem metas (coletar, construir, sobreviver, consertar, chefe). O dia 3 traz o Troll. Depois disso as noites escalam sem fim. Each day has goals; day 3 brings the Troll boss, then nights keep scaling.
- **Combate / Combat:** combo básico de 3 golpes (segure para continuar), esquiva com invulnerabilidade, especial por classe. Lobos, goblins, aranhas e o troll marcam no chão (círculo, cone ou linha) onde vão bater antes de atacar — saia da área ou esquive. Basic 3-hit combo, dodge with i-frames and a class special. Enemies paint a ground warning before every strike.
- **Classes:** Guardião (espada e escudo, Brado provoca e protege), Arcanista (projéteis, teleporte curto, Nova Gélida), Patrulheiro (flechas, rolamento, Armadilha), Druida (espinhos que curam, Bosque que cura o grupo).
- **Raças / Races:** Humano constrói mais rápido, Anão tem mais vida e pedra, Elfo recarrega o especial mais rápido, Orc corta mais madeira e bate mais forte.
- **Base atacada / Base raids:** criaturas atacam paredes, tochas e a fogueira. Se a fogueira cair, metade do estoque se perde. The hearth falling costs half the stash.
- **Derrubado / Downed:** com vida zero o jogador cai; um aliado segura `E` para levantar, ou ele volta na fogueira após 12 s. At zero health a player is downed; an ally holds `E` to revive, or they respawn at the hearth after 12 s.

### Controles / Controls

| Ação / Action | Teclado e mouse / Keyboard & mouse | Controle / Gamepad |
|---|---|---|
| Mover / Move | `WASD` ou setas | Analógico esquerdo |
| Atacar / Attack | `J` ou clique esquerdo (segure para combo; mira no mouse) | `X` / Quadrado |
| Esquivar / Dodge | `Espaço`, `Shift` ou clique direito | `A` / X |
| Especial / Special | `Q` ou `K` | `Y` / Triângulo |
| Interagir / Interact | segure `E` ou `F` | `B` / Círculo |

### Ajustes / Tuning

Todos os números do jogo (vida, dano, recarga, custos, posições das construções, ondas de cada noite) ficam em `scripts/game/game_data.gd`. A duração do dia e da noite está nas propriedades exportadas do nó `GameDirector` em `scenes/world/main.tscn`.

All gameplay numbers (health, damage, cooldowns, costs, building spots, nightly waves) live in `scripts/game/game_data.gd`. Day and night lengths are exported on the `GameDirector` node in `scenes/world/main.tscn`.

### Direção de arte / Art direction

- Paleta, luz da lanterna e densidade de grama, flores, arbustos e pedras da passagem da floresta: nó `ForestPassage` em `scenes/world/starter_clearing.tscn` (Inspector) ou os padrões em `scripts/world/forest_passage.gd`. / Forest passage palette, lantern light and vegetation density.
- Cores da trilha: material do nó `DirtTrail` na mesma cena (shader `shaders/trail.gdshader`). / Trail colors.
- Sol, lua, ambiente e névoa ao longo do dia: tabela `KEYS` em `scripts/world/day_night_lighting.gd`; exposição e saturação no `Environment` de `scenes/world/main.tscn`. / Sun, moon, ambient and fog over the day; exposure and saturation.
- Grama do chão: `shaders/ground.gdshader`; copas e cores das árvores: `scripts/world/woodland.gd`. / Ground grass and tree colors.
- Capturas de dia e de noite: `godot --path . --script res://tests/art_capture.gd -- docs/art`. / Day and night captures.

### Teste de jogabilidade / Gameplay test

`godot --headless --path . --script res://tests/gameplay_smoke.gd` hospeda uma sala, coleta, constrói, força a noite, luta e confere os avisos no chão, a esquiva e o especial. Sem `--headless` e com uma pasta depois de `--`, salva capturas de tela. It hosts, gathers, builds, forces the night, fights and checks warnings, dodge and special; without `--headless` and with a folder after `--`, it saves screenshots.

## Próximas partes / Next parts

1. ~~Fundação jogável / Playable foundation~~ (Concluída / Done)
2. ~~Host e entrada de até quatro jogadores / Host and join for up to four players~~ (Concluída / Done)
3. ~~Combate, coleta, construção e ciclo dia/noite / Combat, gathering, building and day/night~~ (Concluída / Done)
4. Construção livre com encaixe (snap) e baú, cama, bancada / Free snap building with chest, bed, workbench
5. Comida com bônus e progressão até o nível 10 / Food buffs and progression to level 10
6. Salvamento do mundo / World persistence

## Abrir / Open

Abra `project.godot` usando Godot 4.7.2 ou outra versão estável compatível da série 4.7.

Open `project.godot` with Godot 4.7.2 or another compatible stable release from the 4.7 series.
