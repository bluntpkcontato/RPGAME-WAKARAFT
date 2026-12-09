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

## Parte 3 / Part 3 — Exploração e sobrevivência / Exploration and survival

- **Região / Region.** A clareira é o ponto de chegada. Siga as placas para o bosque de caça, as pontes do rio e a encosta da mina. / The clearing is the starting area. Follow the signs to the hunting grove, river bridges and mining ridge.
- **Refúgio / Shelter.** Use `B` para construir onde houver terreno livre. A cabana cura quem está dentro. Segure `E` junto à porta para abrir ou fechar. Cabana e barraca servem como pontos de renascimento. Uma tocha ilumina a caverna. / Use `B` to build on clear ground. Cabins heal occupants. Hold `E` by the door to open or close it. Cabins and tents are respawn points. Torches light the cave.
- **Fabricação / Crafting.** Segure `E` para coletar e abrir a bancada ou a forja. A bancada faz a picareta de pedra e a armadura de couro com peles de lobo e fibras do rio. A picareta de pedra extrai cobre. Na forja, o cobre vira a picareta para extrair ferro. A picareta de ferro abre os veios de cristal. Couro, ferro e runas são armaduras visíveis no personagem. As receitas usam o estoque compartilhado e o equipamento fica com quem fabrica. Cada baú aumenta a capacidade por material. / Hold `E` to gather or open a crafting station. The workbench makes a stone pick and leather armor from wolf hides and river fiber. The forge works copper, iron and crystal. Each tool unlocks the next material. Gear is personal and crafted from the shared stash, which chests expand.
- **Ameaças / Threats.** Criaturas rondam à noite. Para desafiar uma incursão na sua base, construa o Farol de Fenda e segure `E` nele durante o dia. Ter armadura de ferro ou rúnica na equipe atrai o Troll durante a incursão. / Creatures roam at night. Build the Rift Beacon and hold `E` by it during the day to summon a raid at your base. The Troll joins raids once the group has iron or runic armor.
- **Combate / Combat:** combo básico de 3 golpes (segure para continuar), esquiva com invulnerabilidade, especial por classe. Lobos, goblins, aranhas e o troll marcam no chão (círculo, cone ou linha) onde vão bater antes de atacar — saia da área ou esquive. Basic 3-hit combo, dodge with i-frames and a class special. Enemies paint a ground warning before every strike.
- **Classes:** Guardião (espada e escudo, Brado provoca e protege), Arcanista (projéteis, teleporte curto, Nova Gélida), Patrulheiro (flechas, rolamento, Armadilha), Druida (espinhos que curam, Bosque que cura o grupo).
- **Raças / Races.** Humano constrói mais rápido, Anão extrai mais pedra e minério, Elfo se move mais rápido, Orc colhe mais madeira. Qualquer raça pode usar qualquer classe. / Humans build faster, dwarves mine more stone and ore, elves move faster, and orcs gather more wood. Every race can choose every class.
- **Derrubado / Downed.** Um aliado segura `E` para ajudar. Após 12 s o personagem renasce no abrigo mais próximo ou na fogueira inicial. / An ally can hold `E` to revive. After 12 seconds, the player respawns at the nearest shelter or the starting fire.
- **Salvamento / Saving.** O anfitrião salva em `Esc → Salvar mundo` e retoma em `Continuar mundo salvo`. É um arquivo local do anfitrião, com uma cópia anterior de reserva. Para retomar o personagem, convidados entram com o mesmo nome, raça e classe. O jogo retoma ao amanhecer seguinte se foi salvo depois do pôr do sol. / The host saves with `Esc → Save world` and resumes from the lobby. Guests use the same name, race and class to resume their character. A nighttime save resumes the following morning.

### Controles / Controls

| Ação / Action | Teclado e mouse / Keyboard & mouse | Controle / Gamepad |
|---|---|---|
| Mover / Move | `WASD` ou setas | Analógico esquerdo |
| Atacar / Attack | `J` ou clique esquerdo (segure para combo; mira no mouse) | `X` / Quadrado |
| Esquivar / Dodge | `Espaço`, `Shift` ou clique direito | `A` / X |
| Especial / Special | `Q` ou `K` | `Y` / Triângulo |
| Interagir / Interact | segure `E` ou `F` | `B` / Círculo |
| Construção / Build mode | `B` (1–9, roda ou `Tab` escolhe, `R` gira, clique/`J` ergue, `Esc` sai) | `Back` (LB escolhe, RB gira, `X` ergue) |
| Fabricação / Crafting | segure `E` junto à estação (1–8 ou clique fabrica, `J` fabrica, `Esc` fecha) | `B` / Círculo junto à estação, `X` fabrica |
| Menu da sala / Room menu | `Esc` | `Start` |

### HUD

Fixos na tela estão vida, habilidades, minimapa, horário, uma sugestão de exploração e a vida dos aliados. O menu `Esc` mostra o estoque e todas as sugestões. / The HUD shows health, abilities, the minimap, time, an exploration suggestion, and party health. `Esc` shows the stash and all suggestions.

### Herói modular rigado (Blender 5.2) / Modular rigged hero

Base de personagem modular (`assets/characters/modular_hero.glb`, gerada por `tools/blender/build_modular_hero.py` sobre o esqueleto CC0 do KayKit com 76 animações) compartilhada pelas 4 raças e 4 classes, garantindo que as armaduras (`Couro`, `Ferro`, `Rúnica`) e acessórios encaixem em qualquer personagem. Inclui abas **Corpo / Body** e **Rosto / Face** no lobby com olhos, cor dos olhos, orelhas (automáticas/humanas/pontudas/longas), nariz e bocas, além de shader estilizado (`shaders/character_palette.gdshader`). Ativo por padrão (`Projeto > Configurações > ecos_do_ermo/visual/modular_hero`); pressione `F7` em jogo ou use `-- --no-modular-hero` para alternar com o avatar procedural. Para estilizar peças externas (ex.: geradas por API 3D), veja `tools/blender/README.md`. Teste: `godot --headless --path . --script res://tests/modular_hero_smoke.gd` (capturas com `-- --capture` em `docs/art/`).

### Piloto: Guardião rigado / Rigged Guardian pilot

Humano Guardião com o modelo KayKit (CC0, `assets/third_party/kaykit/guardian/`) e uma AnimationTree com parado, andar, correr, combo de 3 golpes, golpe carregado, bloqueio, esquiva, dano, queda, cortar, minerar, construir e reerguer. Ative em `Projeto > Configurações > ecos_do_ermo/visual/guardian_pilot`, com `-- --guardian-pilot` na linha de comando ou com `F6` em jogo para comparar com o avatar procedural. A velocidade de andar/correr segue a velocidade real para os pés não deslizarem (`walk_clip_speed`, `run_clip_speed` em `scripts/player/guardian_visual.gd`).

Seis efeitos pixelados (`scripts/combat/pixel_fx.gd`, tabela `RECIPES`): impacto, impacto do final do combo (com tremor de câmera), bloqueio, poeira da esquiva, folhas da árvore, pedras da mineração e o Brado dourado. Cada computador gera as partículas localmente a partir de eventos curtos; o hit-stop congela só o modelo de quem bateu e nunca o tempo do jogo. Teste: `godot --headless --path . --script res://tests/guardian_pilot.gd` (capturas com `-- --capture` em `docs/pilot/`).

### Ajustes / Tuning

Todos os números do jogo (vida, dano, recarga, custos e tamanho de cada construção em `BUILDABLES`, receitas da bancada em `RECIPES`, limite do estoque em `STASH_BASE`/`STASH_PER_CHEST`, alcance de construção, ondas de cada noite) ficam em `scripts/game/game_data.gd`. A duração do dia e da noite está nas propriedades exportadas do nó `GameDirector` em `scenes/world/main.tscn`.

All gameplay numbers (health, damage, cooldowns, costs, building spots, nightly waves) live in `scripts/game/game_data.gd`. Day and night lengths are exported on the `GameDirector` node in `scenes/world/main.tscn`.

### Direção de arte / Art direction

- Paleta, luz da lanterna e densidade de grama, flores, arbustos e pedras da passagem da floresta: nó `ForestPassage` em `scenes/world/starter_clearing.tscn` (Inspector) ou os padrões em `scripts/world/forest_passage.gd`. / Forest passage palette, lantern light and vegetation density.
- Resto da floresta (ruínas, santuários com velas, troncos, samambaias, cogumelos, pedras, arbustos): nó `ForestDressing` na mesma cena ou `scripts/world/forest_dressing.gd` (posições das ruínas em `RUINS`). / Rest of the forest.
- Copas que somem em pontilhado perto do jogador: `shaders/foliage_fade.gdshader` (`fade_radius`, `fade_strength`). / Canopies dither away around the player.
- Cores da trilha: material do nó `DirtTrail` na mesma cena (shader `shaders/trail.gdshader`). / Trail colors.
- Sol, lua, ambiente e névoa ao longo do dia: tabela `KEYS` em `scripts/world/day_night_lighting.gd`; exposição e saturação no `Environment` de `scenes/world/main.tscn`. / Sun, moon, ambient and fog over the day; exposure and saturation.
- Grama do chão: `shaders/ground.gdshader`; copas e cores das árvores: `scripts/world/woodland.gd`. / Ground grass and tree colors.
- Capturas de dia e de noite: `godot --path . --script res://tests/art_capture.gd -- docs/art`. / Day and night captures.

### Teste de jogabilidade / Gameplay test

`godot --headless --path . --script res://tests/gameplay_smoke.gd` hospeda uma sala, coleta, constrói (inclusive baú e bancada), fabrica equipamento, força a noite, luta e confere os avisos no chão, a esquiva e o especial. Sem `--headless` e com uma pasta depois de `--`, salva capturas de tela. It hosts, gathers, builds, forces the night, fights and checks warnings, dodge and special; without `--headless` and with a folder after `--`, it saves screenshots.

`godot --headless --path . --script res://tests/frontier_smoke.gd` verifica construção fora da clareira, progressão de minério e armaduras, incursões opcionais e retomada do mundo. / Checks building beyond the clearing, ore and armor progression, optional raids and resuming a save.

## Próximas partes / Next parts

1. ~~Fundação jogável / Playable foundation~~ (Concluída / Done)
2. ~~Host e entrada de até quatro jogadores / Host and join for up to four players~~ (Concluída / Done)
3. ~~Combate, coleta, construção e ciclo dia/noite / Combat, gathering, building and day/night~~ (Concluída / Done)
4. ~~Construção livre, cabana, bancada e forja / Free building, cabin, workbench and forge~~ (Concluída / Done)
5. ~~Primeira região aberta, minérios e salvamento local / First open region, ores and local saves~~ (Concluída / Done)
6. Comida com bônus e progressão até o nível 10 / Food buffs and progression to level 10

## Abrir / Open

Abra `project.godot` usando Godot 4.7.2 ou outra versão estável compatível da série 4.7.

Open `project.godot` with Godot 4.7.2 or another compatible stable release from the 4.7 series.
