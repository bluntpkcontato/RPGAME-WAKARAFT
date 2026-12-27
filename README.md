# Ecos do Ermo

Protótipo de RPG de sobrevivência cooperativo para até quatro jogadores, construído em Godot 4.7.

Survival RPG prototype for up to four cooperative players, built with Godot 4.7.

## Parte 1 / Part 1

- Clareira 3D com trilha, acampamento e floresta ao redor / 3D clearing with a dirt trail, campsite and surrounding woodland
- Personagem com movimento relativo à câmera isométrica e colisão / Camera-relative character movement and collision
- Vista isométrica em tempo real, com um só ângulo fixo (diagonal de 45°, inclinação de 45°, lente estreita), para ler o combate sempre do mesmo jeito. O cursor fica escondido dentro da janela e vira uma retícula que vai a qualquer ponto da tela; o herói olha e ataca o que estiver debaixo dela (chão, barranco, mesa, inimigo). A roda do mouse aproxima e afasta. Menus, mochila e construção devolvem o cursor normal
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

A entrada do jogo tem duas etapas. **1 · Partida:** criar uma sala (porta), entrar em uma (endereço e porta) ou continuar o mundo salvo. **2 · Herói:** escolha entre Runa (Arcanista), Haldor (Guardião), Sigrid (Patrulheira) e Bjorn Rotarson (Druida). Cada um gira no palco e mostra lore, atributos, habilidades com tecla e recarga, a vantagem fora do combate e os 3 caminhos do nível 5; "Iniciar aventura" começa a partida. Os textos ficam em `scripts/ui/hero_select.gd` e os números vêm de `GameData`/`Talents`. O criador antigo (`character_creator.gd`) continua na cena, escondido, guardando o perfil enviado ao servidor; para voltar a ele basta reverter `_go_to` em `multiplayer_hud.gd`. Capturas: `godot --path . --script res://tests/hero_select_capture.gd -- <pasta>`.

The front-end has two steps: match setup, then hero choice (Runa, Haldor, Bjorn) with lore, stats, abilities and subclass paths. The old creator stays hidden in the scene and still holds the profile sent to the server.

O idioma (PT ou EN, no canto superior direito) vale para o jogo inteiro e fica salvo em `user://settings.cfg`. Textos escritos como `"Português / English"` mostram só o idioma ativo. / Language is global and saved; `"PT / EN"` strings show one side only (`scripts/core/pair_translation.gd`).

Assets externos e o que falta produzir: [docs/ASSETS_NEEDED.md](docs/ASSETS_NEEDED.md) e [docs/ASSET_CATALOG.md](docs/ASSET_CATALOG.md). Capturas e verificação da interface: `godot --path . --script res://tests/front_capture.gd -- <pasta>`.

O mesmo avatar procedural aparece no criador e na partida. Ajuste as proporções em `scenes/player/character_avatar.tscn` pelo Inspector, as cores de pele e roupa em `scripts/player/character_catalog.gd` e os acentos do grupo em `SLOT_COLORS`, em `scripts/player/player_controller.gd`.

The creator and the game share the procedural avatar. Adjust its proportions in the Inspector for `scenes/player/character_avatar.tscn`, skin and outfit colors in `scripts/player/character_catalog.gd`, and party accents in `SLOT_COLORS` in `scripts/player/player_controller.gd`.

A animação passa de repouso para caminhada e corrida conforme a velocidade. Incline pouco o analógico para caminhar ou use entrada plena para correr. Ajuste o exagero dos passos e o balanço da capa no Inspector do avatar.

The animation blends from idle to walking and running based on speed. Tilt the stick partway to walk or use full input to run. Adjust stride exaggeration and cape sway in the avatar Inspector.

Para verificar a replicação local, rode `godot --headless --path . --script res://tests/character_multiplayer_smoke.gd -- host 57319` na pasta do projeto. Após cada mensagem `READY`, abra outra instância com o mesmo comando, trocando `host` por `client1`, `client2` e finalmente `client3`.

To verify local replication, run `godot --headless --path . --script res://tests/character_multiplayer_smoke.gd -- host 57319` from the project folder. After each `READY` message, start another instance with the same command, replacing `host` with `client1`, `client2`, and finally `client3`.

## Parte 3 / Part 3 — Exploração e sobrevivência / Exploration and survival

- **Região / Region.** A partir da clareira, as trilhas ligam um mapa de 320 × 300 unidades. O pomar fica do outro lado do rio, as ruínas no sul guardam um veio de cristal e o mirante ao nordeste tem um patamar acessível por saltos. A lagoa oriental tem juncos nas margens. / Trails connect the 320 × 300 world. Cross the river to the orchard, search the southern ruins for crystal, jump up the lookout in the northeast, or gather reeds at the eastern pond.
- **Coleta e fome / Gathering and hunger.** Segure `E` junto a árvores, troncos, pedras soltas e arbustos com frutas. Passe perto das frutas caídas para pegá-las e aperte `G` para comer uma. As frutas são pessoais. A fome baixa impede a cura passiva do abrigo. Quando chega a zero, a vida cai lentamente até um ponto. / Hold `E` near trees, logs, loose stones and fruit bushes. Walk over fallen fruit and press `G` to eat one. Fruit is personal. Low hunger prevents passive shelter healing. At zero hunger, health slowly falls to one point.
- **Refúgio / Shelter.** Use `B` para construir onde houver terreno livre. A cabana cura quem está dentro. Segure `E` junto à porta para abrir ou fechar. Cabana e barraca servem como pontos de renascimento. Uma tocha ilumina a caverna. / Use `B` to build on clear ground. Cabins heal occupants. Hold `E` by the door to open or close it. Cabins and tents are respawn points. Torches light the cave.
- **Fabricação / Crafting.** Segure `E` para coletar e abrir a bancada ou a forja. A bancada faz a picareta de pedra e a armadura de couro (com couro curtido das peles de lobo e fibras do rio). Na aba **Materiais** da bancada, madeira vira tábua, pedra vira bloco e pele vira couro, tudo para o estoque do grupo. **Níveis:** paliçada, tocha e bancada se erguem em qualquer lugar; barraca, baú, torre, cabana, farol e forja precisam de uma bancada a até 10 m (o modo construção mostra o alcance com um anel dourado). Cabana e torre usam tábuas e blocos. A picareta de pedra extrai cobre. Na forja, o cobre vira a picareta para extrair ferro. A picareta de ferro abre os veios de cristal. Couro, ferro e runas são armaduras visíveis no personagem. As receitas usam o estoque compartilhado e o equipamento fica com quem fabrica. Cada baú aumenta a capacidade por material. / Hold `E` to gather or open a crafting station. The workbench makes a stone pick and leather armor from wolf hides and river fiber. The forge works copper, iron and crystal. Each tool unlocks the next material. Gear is personal and crafted from the shared stash, which chests expand. The workbench also processes planks, blocks and leather; most buildings need a workbench within 10 m.
- **Ameaças / Threats.** Criaturas rondam à noite. Para desafiar uma incursão na sua base, construa o Farol de Fenda e segure `E` nele durante o dia. Ter armadura de ferro ou rúnica na equipe atrai o Troll durante a incursão. / Creatures roam at night. Build the Rift Beacon and hold `E` by it during the day to summon a raid at your base. The Troll joins raids once the group has iron or runic armor.
- **Combate / Combat:** combo básico de 3 golpes (segure para continuar), esquiva com invulnerabilidade e 2 cargas que voltam uma por vez, especial por classe. Lobos, goblins, aranhas e o troll marcam no chão (círculo, cone ou linha) onde vão bater antes de atacar — saia da área ou esquive. Basic 3-hit combo, dodge with i-frames and 2 charges, and a class special. Enemies paint a ground warning before every strike.
- **Classes:** Guardião (espada e escudo, Brado provoca e protege), Arcanista (projéteis, teleporte curto, Nova Gélida), Patrulheiro (flechas, rolamento, Armadilha), Druida (garras: esquerdo rasga de perto, direito lança espinhos que curam; Bosque que cura o grupo; vira bicho).
- **Fora do combate / Outside combat:** Guardião constrói e repara mais rápido; Arcanista ganha +1 essência nos próprios abates e sente as fendas no minimapa de dia; Patrulheiro tira +2 pele dos lobos e rastreia inimigos a 30 m no minimapa; Druida colhe mais frutas, e elas alimentam mais e curam. Teste: `tests/class_perks_smoke.gd` (com janela e uma pasta depois de `--`, salva `ability_fx.png`). / Each class has a bonus away from the fight, shown in the lobby.
- **Raças / Races.** Humano constrói mais rápido, Anão extrai mais pedra e minério, Elfo se move mais rápido, Orc colhe mais madeira. Qualquer raça pode usar qualquer classe. / Humans build faster, dwarves mine more stone and ore, elves move faster, and orcs gather more wood. Every race can choose every class.
- **Derrubado / Downed.** Um aliado segura `E` para ajudar. Após 12 s o personagem renasce no abrigo mais próximo ou na fogueira inicial. / An ally can hold `E` to revive. After 12 seconds, the player respawns at the nearest shelter or the starting fire.
- **Salvamento / Saving.** O mundo se salva sozinho no computador do anfitrião a cada amanhecer, quando alguém sai, quando o anfitrião sai da sala e ao fechar o jogo; `Esc → Sala → Salvar mundo` salva na hora. Retome em `Continuar mundo salvo`. É um arquivo local, com uma cópia anterior de reserva. Cada computador guarda um identificador (`user://player_id.cfg`), e o personagem é esse identificador mais raça e classe: quem volta com a mesma raça e classe recupera equipamento, armadura, técnica e mochila, mesmo com outro nome. Mundos salvos antes disso passam o personagem antigo (por nome) para o identificador na primeira volta. O jogo retoma ao amanhecer seguinte se foi salvo depois do pôr do sol. / The world autosaves on the host at dawn, when someone leaves, when the room closes and on quit. Each computer keeps a player id; id + race + class is the character, so renames keep progress.

### Controles / Controls

| Ação / Action | Teclado e mouse / Keyboard & mouse | Controle / Gamepad |
|---|---|---|
| Mover / Move | `WASD` ou setas | Analógico esquerdo |
| Atacar / Attack | `J` ou clique esquerdo (segure para combo; mira no mouse) | `X` / Quadrado |
| Mirar | Mover o mouse: a retícula vai a qualquer ponto da tela e a flecha ou o golpe vai até ela, inclusive em cima de uma mesa ou embaixo de um barranco | Analógico direito (a mira gira em volta do herói; empurrar mais leva a mira mais longe) |
| Câmera | Fixa na vista isométrica; a roda do mouse aproxima e afasta | — |
| Travar alvo / Lock target | Clique do meio ou `R`/`X` trava e troca, `C` solta; a esquiva com clique direito sobre um inimigo também o trava. Ao abater o alvo travado, a trava salta para o inimigo mais próximo (até 9 m). O anel pisca quando um golpe pesado interrompe o ataque e fica vermelho abaixo de 35% de vida / The lock jumps to the nearest enemy on a kill; the ring blinks when a heavy hit would interrupt and turns red below 35% health | — |
| Marcas / Marks | Cada acerto do combo básico marca o inimigo (até 3, por 8 s). `Q` (Brado, Nova Gélida, armadilha) ou a flecha da técnica do Patrulheiro estoura: +10 de dano por marca, e com 3 quebra a preparação de mobs comuns. As marcas aparecem para o grupo todo / Basic combo hits mark enemies (max 3, 8 s); `Q` or the Ranger's technique arrow bursts them | — |
| Pular / Jump | `Espaço` (segure para um salto mais alto) | `A` / X |
| Esquiva / Dodge | `Shift` ou clique direito | `LT` / L2 |
| Comer fruta / Eat fruit | `G` | Clique no analógico direito / R3 |
| Beber poção / Drink potion | `H` | Clique no analógico esquerdo / L3 |
| Mochila / Backpack | `Tab` fora do modo de construção | `RB` / R1 fora do modo de construção |
| Poderes / Powers | `P` (ou o botão na mochila) | botão na mochila |
| Especial / Special | `Q` ou `K` | `Y` / Triângulo |
| Técnica de classe / Class technique | `T` após aprender na fogueira | `RT` / R2 |
| Interagir / Interact | segure `E` ou `F` | `B` / Círculo |
| Construção / Build mode | `B` (1–9, roda ou `Tab` escolhe, `R` gira, clique/`J` ergue, `Esc` sai) | `Back` (LB escolhe, RB gira, `X` ergue) |
| Fabricação / Crafting | segure `E` junto à estação (1–9 ou clique fabrica, `J` fabrica, `Esc` fecha) | `B` / Círculo junto à estação, `X` fabrica |
| Menu da sala / Room menu | `Esc` | `Start` |

### HUD

Fixos na tela estão vida, habilidades, minimapa (centrado no herói, 60 m em volta, girado com a câmera: cima no mapa é cima na tela; fogueira e aliados longe aparecem como setas na borda), horário, uma sugestão de exploração e a vida dos aliados. O menu `Esc` é uma janela só, com abas Objetivos, Estoque e Sala (jogadores, salvar, sair); `←/→` troca de aba. A fabricação separa as receitas por estação (Bancada, Forja). / The HUD shows health, abilities, the minimap, time, an exploration suggestion, and party health. `Esc` opens one window with Objectives, Stash and Room tabs.

**Economia / Economy.** O ouro vem dos bichos e das vendas; a essência serve para melhorar e encantar (vendida, vale 1). O custo da melhoria segue o nível da peça (`GameData.upgrade_cost`). Peça sem uso vai para o Elfo (ouro, com as 12 últimas em Recomprar), para o ferreiro (Desmanchar: metade do material e essência) ou para o baú; o cadeado impede vender, desmanchar e largar. Regras em `scripts/game/gear_trade.gd`; conta por nível em `tests/economy_model.gd`. / Gold comes from kills and sales, essence is for upgrades; spare gear is sold, salvaged or stored.

**Níveis e poderes / Levels and powers.** Todo o grupo ganha a mesma experiência a cada abate e a cada amanhecer (nível 1 a 10, 60 × nível para subir). Cada nível dá 1 ponto. Em `P`, a árvore da classe tem 3 ramos e 5 fileiras que abrem nos níveis 1, 3, 5, 7 e 10; uma fileira pede um ponto na de cima, e a fileira 3 escolhe a subclasse e fecha as dos outros ramos. Refazer custa 6 de essência, na fogueira inicial. Nível e poderes ficam salvos no personagem. O **Patrulheiro** já tem a árvore: Arqueiro (dano, aura de grupo, flechas que atravessam, saraivada), Caçador (mais pele, armadilha mais forte e rápida, presas tomam mais dano, campo minado) e **Assassino** (golpe traiçoeiro, crítico, fumaça ao rolar, cura ao abater, execução). O **Guardião** tem Baluarte (vida, Brado que cura, menos dano, provocação e guarda maiores), Vingador (dano, fúria com pouca vida, crítico, Grito de Guerra que fortalece o grupo, golpe final) e Mestre de Obras (reparos maiores, construções mais resistentes, torres mais fortes e rápidas). O **Arcanista** tem Elementalista (Nova Gélida maior e mais longa, orbe que deixa lento, inimigos lentos tomam mais dano do grupo), Encantador (essência extra por abate, torres e construções reforçadas, aura de dano) e Andarilho (velocidade, lampejo mais longo, 3 cargas, aura de velocidade, golpe forte depois do lampejo). O **Druida** tem Curandeiro (bosque cura mais e dura mais, poções do grupo curam mais, bosque protege e reergue caídos), Invocador (bosque que fere e prende, espírito que caça, aura de dano) e Metamorfo (vida, garras e **forma de urso** ao invocar o bosque: maior, recebe menos dano, bate mais e ruge). O Invocador chama com o bosque um **lobo espiritual** que caça perto do Druida e, no nível 10, um **urso espiritual** que golpeia em área (`scripts/game/spirits.gd`). Cada ramo tem ao menos um poder que ajuda o grupo. Regras e números em `scripts/game/talents.gd`. / Shared XP from kills and dawns, 1 point per level, a 3-branch tree for every class, each with group powers; respec at the campfire for essence.

**Ermo UI (design system):** toda a interface usa os tokens de `scripts/ui/ui_theme.gd` (cores, tipografia, espaçamento, uma cor por classe) e os componentes de `scripts/ui/ui_kit.gd` (janela, moldura do HUD, cartão, etiqueta, botão, abas, barra, recurso, custo, slot de habilidade com recarga circular, tecla, aviso, notificação). Regras: janela com rebites = menu que se abre; moldura leve = o que fica na tela; vermelho só quando falta algo; vermelho e roxo no mundo são dos inimigos. Folhas de referência: `godot --path . --script res://tests/ui_sheet.gd -- docs/ui`. / All UI builds from these tokens and components; reference sheets in `docs/ui/`.

Poções são fabricadas na bancada e ficam na mochila de quem as prepara. A mochila também troca a armadura equipada. Depois de restaurar as Ruínas do Marco, volte à fogueira inicial e abra a mochila para aprender a técnica da sua classe. / Brew potions at the workbench. Potions are personal, and the backpack also lets you change armor. Restore the Waystone Ruins, return to the starting campfire and open the backpack to learn your class technique.

### Herói modular rigado (Blender 5.2) / Modular rigged hero

Base de personagem modular (`assets/characters/modular_hero.glb`, gerada por `tools/blender/build_modular_hero.py` sobre o esqueleto CC0 do KayKit com 76 animações) compartilhada pelas 4 raças e 4 classes, garantindo que as armaduras (`Couro`, `Ferro`, `Rúnica`) e acessórios encaixem em qualquer personagem. Inclui abas **Corpo / Body** e **Rosto / Face** no lobby com olhos, cor dos olhos, orelhas (automáticas/humanas/pontudas/longas), nariz e bocas, além de shader estilizado (`shaders/character_palette.gdshader`). Ativo por padrão (`Projeto > Configurações > ecos_do_ermo/visual/modular_hero`); pressione `F7` em jogo ou use `-- --no-modular-hero` para alternar com o avatar procedural. Para estilizar peças externas (ex.: geradas por API 3D), veja `tools/blender/README.md`. Teste: `godot --headless --path . --script res://tests/modular_hero_smoke.gd` (capturas com `-- --capture` em `docs/art/`).

### Piloto: Guardião rigado / Rigged Guardian pilot

Humano Guardião com o modelo KayKit (CC0, `assets/third_party/kaykit/guardian/`) e uma AnimationTree com parado, andar, correr, combo de 3 golpes, golpe carregado, bloqueio, esquiva, dano, queda, cortar, minerar, construir e reerguer. Ative em `Projeto > Configurações > ecos_do_ermo/visual/guardian_pilot`, com `-- --guardian-pilot` na linha de comando ou com `F6` em jogo para comparar com o avatar procedural. A velocidade de andar/correr segue a velocidade real para os pés não deslizarem (`walk_clip_speed`, `run_clip_speed` em `scripts/player/guardian_visual.gd`).

Seis efeitos pixelados (`scripts/combat/pixel_fx.gd`, tabela `RECIPES`): impacto, impacto do final do combo (com tremor de câmera), bloqueio, poeira da esquiva, folhas da árvore, pedras da mineração e o Brado dourado. Cada computador gera as partículas localmente a partir de eventos curtos; o hit-stop congela só o modelo de quem bateu e nunca o tempo do jogo. Teste: `godot --headless --path . --script res://tests/guardian_pilot.gd` (capturas com `-- --capture` em `docs/pilot/`).

### Ajustes / Tuning

Todos os números do jogo (vida, dano, recarga, custos e tamanho de cada construção em `BUILDABLES`, receitas da bancada em `RECIPES`, limite do estoque em `STASH_BASE`/`STASH_PER_CHEST`, alcance de construção, ondas de cada noite) ficam em `scripts/game/game_data.gd`. A duração do dia e da noite está nas propriedades exportadas do nó `GameDirector` em `scenes/world/main.tscn`.

All gameplay numbers (health, damage, cooldowns, costs, building spots, nightly waves) live in `scripts/game/game_data.gd`. Day and night lengths are exported on the `GameDirector` node in `scenes/world/main.tscn`.

### Direção de arte / Art direction

- O HUD usa ícones da classe, vida, comida e habilidades, com recargas legíveis. Ícones de [Tabler Icons](https://github.com/tabler/tabler-icons), licença MIT. / The HUD uses Tabler's MIT-licensed icons for class, health, food and abilities, with visible cooldowns.
- O rio e a lagoa usam `shaders/frontier_water.gdshader`, que adapta a amostragem pixelada do [shader da Taillight Games](https://github.com/taillight-games/godot-4-pixelated-water-shader), licença MIT. / River and pond adapt Taillight Games' MIT-licensed pixel sampling. As licenças acompanham os arquivos em `assets/third_party`. / License notices are included in `assets/third_party`.
- O herói principal combina parado, caminhada e corrida pela velocidade. Decolagem, pose no ar e aterrissagem usam clipes separados. / The main hero blends idle, walk and run by speed. Takeoff, airborne pose and landing use separate clips.

- Paleta, luz da lanterna e densidade de grama, flores, arbustos e pedras da passagem da floresta: nó `ForestPassage` em `scenes/world/starter_clearing.tscn` (Inspector) ou os padrões em `scripts/world/forest_passage.gd`. / Forest passage palette, lantern light and vegetation density.
- Resto da floresta (ruínas, santuários com velas, troncos, samambaias, cogumelos, pedras, arbustos): nó `ForestDressing` na mesma cena ou `scripts/world/forest_dressing.gd` (posições das ruínas em `RUINS`). / Rest of the forest.
- Copas que somem em pontilhado perto do jogador: `shaders/foliage_fade.gdshader` (`fade_radius`, `fade_strength`). / Canopies dither away around the player.
- Cores da trilha: material do nó `DirtTrail` na mesma cena (shader `shaders/trail.gdshader`). / Trail colors.
- Sol, lua, ambiente e névoa ao longo do dia: tabela `KEYS` em `scripts/world/day_night_lighting.gd`; exposição e saturação no `Environment` de `scenes/world/main.tscn`. / Sun, moon, ambient and fog over the day; exposure and saturation.
- Grama do chão: `shaders/ground.gdshader`; copas e cores das árvores: `scripts/world/woodland.gd`. / Ground grass and tree colors.
- Capturas de dia e de noite: `godot --path . --script res://tests/art_capture.gd -- docs/art`. / Day and night captures.

### Teste de jogabilidade / Gameplay test

`godot --headless --path . --script res://tests/locale_smoke.gd` verifica a troca entre português e inglês e a liberação da tradução ao fechar. Confira também o código de saída: deve ser **0**. O autoload remove sua tradução do `TranslationServer` antes do encerramento do GDScript; isso corrige a falha nativa que acontecia mesmo após os testes imprimirem `PASS`. / Checks Portuguese/English switching and translation cleanup. The process must also exit with **code 0**. The autoload unregisters its translation before GDScript shuts down, fixing the native crash that occurred even after tests printed `PASS`.

`godot --headless --path . --script res://tests/gameplay_smoke.gd` hospeda uma sala, coleta, constrói (inclusive baú e bancada), fabrica equipamento, força a noite, luta e confere os avisos no chão, a esquiva e o especial. Sem `--headless` e com uma pasta depois de `--`, salva capturas de tela. It hosts, gathers, builds, forces the night, fights and checks warnings, dodge and special; without `--headless` and with a folder after `--`, it saves screenshots.

`godot --headless --path . --script res://tests/talents_smoke.gd` confere níveis, regras da árvore, subclasse, efeitos em combate, refazer, a janela e o salvamento (com janela e uma pasta depois de `--`, salva `talents.png`). `tests/trees_smoke.gd` confere as árvores do Guardião, do Arcanista e do Druida jogando com cada classe (com pasta, salva `talents_guardian.png`, `talents_arcanist.png` e `talents_druid.png`). / Checks levels, tree rules, combat effects, respec and saving; trees_smoke covers the other three classes.

`godot --headless --path . --script res://tests/save_smoke.gd` confere o salvamento automático (amanhecer, sair da sala), o identificador do jogador, renomear e mundos antigos. / Checks autosave, player ids, renames and old saves.

`godot --headless --path . --script res://tests/campaign_smoke.gd` confere o estado da campanha (capítulo, missão, marcos, guardiões e núcleos): mudanças só pelo anfitrião, salvar e reabrir, mundos antigos sem campanha e dados estragados.

`godot --headless --path . --script res://tests/frontier_smoke.gd` verifica construção fora da clareira, progressão de minério e armaduras, incursões opcionais e retomada do mundo. / Checks building beyond the clearing, ore and armor progression, optional raids and resuming a save.

### Combate e Mirante do Construtor / Combat and Builder's Lookout

Lobos alternam mordida e investida; goblins alternam golpe curto e varredura lenta; aranhas alternam carga venenosa e ataque ao redor. A direção fica travada durante o aviso. Investidas acertam durante o percurso, uma vez por alvo, e param em paredes. Esquive no momento do impacto ou saia da área; inimigos recebem 25% a mais de dano na recuperação. / Wolves alternate bites and lunges; goblins alternate short strikes and delayed sweeps; spiders alternate venom charges and area attacks. Aim locks during the warning. Charges hit once per target while moving and stop at walls. Dodge at impact or leave the warning; enemies take 25% more damage during recovery.

O **Mirante do Construtor**, a sudeste da fogueira (32, 21), tem um baú em uma plataforma alta. Recolha a madeira e a pedra próximas, abra `B`, selecione `9` (Rampa), gire com `R` e encoste a ponta alta na plataforma. Custa **6 madeiras + 2 pedras**, sem bancada, e sobe **3,2 m**. O baú dá **6 essências uma única vez por mundo**; construção e recompensa ficam salvas. A rampa também pode ser usada em outros locais. As árvores da clareira, das trilhas e do mundo estão 35% maiores. / The Builder's Lookout southeast of camp (32, 21) has an elevated cache. Gather nearby timber and stone, press `B`, choose `9` (Ramp), rotate with `R`, and align its high end with the platform. It costs **6 wood + 2 stone**, needs no station and rises **3.2 m**. The cache grants **6 essence once per world**; the ramp and collected reward persist in saves. Ramps also work elsewhere. Trees across the clearing, routes and wilderness are 35% larger.

Validação / Validation: `godot --headless --path . --script res://tests/combat_builder_smoke.gd`. Confere subida usando o controlador real, coleta bloqueada por baixo, recompensa e save, esquiva, dano único por investida, paredes e contra-ataque. Sem `--headless`, também captura o mirante e o menu em `docs/art/builder-*.png`. / Checks the real controller's climb, unreachable cache protection, reward/save, dodge, one hit per charge, walls and recovery damage. A windowed run also captures the lookout and build menu.

## Criar um mundo novo / Creating a new world

Siga [docs/MUNDOS_NOVOS.md](docs/MUNDOS_NOVOS.md): relevo que não prende o passo nem engole poder, coleta e Elfo em todo mapa. / Follow the checklist: terrain never traps movement or eats powers, and every map has gathering and the Elf.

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
