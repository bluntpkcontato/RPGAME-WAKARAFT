# Assets do mapa inicial / Starter map assets

Seleção de modelos low poly para uma clareira medieval, com pinheiros, trilha de terra e refúgio de lona e madeira.

Low-poly models selected for a medieval clearing with pine trees, a dirt path, and a canvas-and-timber camp.

| Pasta / Folder | Conteúdo / Contents | Fonte original / Original source |
|---|---|---|
| `kenney/nature-kit` | 8 GLBs. Pinheiros, árvore de copa larga, toco, pedra, capim e cogumelos / Pines, broadleaf tree, stump, rock, grass and mushrooms | [Kenney Nature Kit 2.1](https://kenney.nl/assets/nature-kit) |
| `kenney/survival-kit` | 14 GLBs. Picareta, machado, tora, tábuas, madeira, pedras, bancada, fogueira, armação e lona de barraca, cama de rolo e cerca / Pickaxe, axe, log, planks, wood, rocks, workbench, campfire, tent frame and canvas, bedroll and fence | [Kenney Survival Kit 2.0](https://kenney.nl/assets/survival-kit) |
| `kenney/fantasy-town-kit` | 6 GLBs. Parede, parede com porta, parede com janela, telhado, chaminé e peça de caminho / Wall, door wall, window wall, roof, chimney and road tile | [Kenney Fantasy Town Kit 2.0](https://kenney.nl/assets/fantasy-town-kit) |
| `quaternius-nature` | Árvores, arbustos, flores e, desde 2026-12-10, 3 rochas grandes, 11 seixos, 10 pedras de caminho, mais árvores, plantas, cogumelos e capins / Trees, bushes, flowers; since 2026-12-10 also 3 large rocks, 11 pebbles, 10 path stones, more trees, plants, mushrooms and grasses | [Quaternius Stylized Nature MegaKit (Standard)](https://quaternius.itch.io/stylized-nature-megakit) |
| `quaternius-village` | 176 peças modulares de vila medieval (paredes, telhados, portas, janelas, escadas, varandas, cercas, trepadeiras, carroça) com texturas / 176 modular medieval village pieces with textures | [Quaternius Medieval Village MegaKit (Standard)](https://quaternius.itch.io/medieval-village-megakit) |
| `poly-haven` | Textura de cor em 1K para trilha de terra / 1K base-color texture for a dirt path | [Stony Dirt Path, Eye Candy / Poly Haven](https://polyhaven.com/a/stony_dirt_path); desde 2026-12-14 também cor e normal 1K de [Cobblestone Floor 08](https://polyhaven.com/a/cobblestone_floor_08), [Castle Wall Slates](https://polyhaven.com/a/castle_wall_slates) e [Medieval Blocks 02](https://polyhaven.com/a/medieval_blocks_02) (praça, portão e chafariz da vila); e [Metal Plate](https://polyhaven.com/a/metal_plate) (cor e normal) e [Fabric Pattern 07](https://polyhaven.com/a/fabric_pattern_07) (só normal), nos uniformes dos guardas |

Todos os assets acima são [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). A seleção dos kits da Kenney veio de uma [cópia pública com os avisos originais](https://github.com/Vitexus/ishtaria-client/tree/1cc1017b21c3045867bcf44928789205445bfe1f/assets/kenney). Os avisos acompanham cada pasta. A textura veio do [servidor oficial do Poly Haven](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/stony_dirt_path/stony_dirt_path_diff_1k.jpg). Aquisição em 2026-12-07. Os dois kits da Quaternius (CC0, `License_Standard.txt` em cada pasta) vieram do itch.io oficial do autor em 2026-12-10.

All assets above are CC0 1.0. The selected Kenney files came from the public copy linked above, with the original notices retained in each kit folder. The ground texture came from Poly Haven's official server. Acquired on 2026-12-07.

A lona da barraca / The tent canvas was added from the [Shooter Asset Library mirror](https://github.com/Touhid-HZ/shooter-asset-library/blob/main/assets/props/k-survival-tent-canvas.glb).

Ao mover GLBs dos kits Survival e Fantasy Town, preserve o caminho relativo `Textures/colormap.png` de cada kit. Use os modelos como visuais em cenas do jogo, com colisão e interação configuradas na cena que os instancia.

When moving GLBs from the Survival and Fantasy Town kits, keep each kit's relative `Textures/colormap.png` path. Use the models as visuals in game scenes, with collision and interaction set on the scene that instances the model.

- `quaternius_nature/`: Ultimate Nature Pack, Quaternius (https://quaternius.itch.io/150-lowpoly-nature-models), CC0 1.0. Peças de inverno juntadas por `tools/blender/snow_pack.py`.
- `ambientcg_snow010a/`: Snow010A, ambientCG (https://ambientcg.com/view?id=Snow010A), CC0 1.0.
