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

No lobby, escolha o nome, a raça (Humano ou Anão), a classe (Guardião ou Arcanista), o cabelo, a barba, o tom de pele e a cor da roupa. Use as setas abaixo da prévia 3D para girar o modelo e então crie ou entre em uma sala. A classe define o equipamento visual nesta etapa. As escolhas acompanham o personagem durante a sessão.

In the lobby, choose your name, race (Human or Dwarf), class (Guardian or Arcanist), hairstyle, beard, skin tone, and outfit color. Use the arrows below the 3D preview to rotate the model, then host or join a room. Class defines visual equipment at this stage. Your choices carry into the session.

O mesmo avatar procedural aparece no criador e na partida. Ajuste as proporções em `scenes/player/character_avatar.tscn` pelo Inspector, as cores de pele e roupa em `scripts/player/character_catalog.gd` e os acentos do grupo em `SLOT_COLORS`, em `scripts/player/player_controller.gd`.

The creator and the game share the procedural avatar. Adjust its proportions in the Inspector for `scenes/player/character_avatar.tscn`, skin and outfit colors in `scripts/player/character_catalog.gd`, and party accents in `SLOT_COLORS` in `scripts/player/player_controller.gd`.

A animação passa de repouso para caminhada e corrida conforme a velocidade. Incline pouco o analógico para caminhar ou use entrada plena para correr. Ajuste o exagero dos passos e o balanço da capa no Inspector do avatar.

The animation blends from idle to walking and running based on speed. Tilt the stick partway to walk or use full input to run. Adjust stride exaggeration and cape sway in the avatar Inspector.

Para verificar a replicação local, rode `godot --headless --path . --script res://tests/character_multiplayer_smoke.gd -- host 57319` na pasta do projeto. Após cada mensagem `READY`, abra outra instância com o mesmo comando, trocando `host` por `client1`, `client2` e finalmente `client3`.

To verify local replication, run `godot --headless --path . --script res://tests/character_multiplayer_smoke.gd -- host 57319` from the project folder. After each `READY` message, start another instance with the same command, replacing `host` with `client1`, `client2`, and finally `client3`.

## Próximas partes / Next parts

1. ~~Fundação jogável / Playable foundation~~ (Concluída / Done)
2. ~~Host e entrada de até quatro jogadores / Host and join for up to four players~~ (Concluída / Done)
3. Ataque, esquiva e criatura de teste / Attack, dodge, and test creature
4. Árvore coletável e inventário / Harvestable tree and inventory
5. Construção de parede / Wall placement
6. Salvamento do mundo / World persistence

## Abrir / Open

Abra `project.godot` usando Godot 4.7.2 ou outra versão estável compatível da série 4.7.

Open `project.godot` with Godot 4.7.2 or another compatible stable release from the 4.7 series.
