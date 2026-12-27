> **25/12/2026:** peitoral, calça, luva e bota dos 13 sets agora saem de `tools/alfaiate/armaduras.py`. Esta pasta continua valendo só para os elmos. Não rode `compose.py`: ele grava por cima das peças novas.

# Pintar armaduras e modelar elmos

Tudo parte das folhas do usuário (`ref1.webp`, `ref2.webp` aqui; elmos em `docs/art/hero_creator/roupas/elmos_20261222/`).

1. `blender -b -P dump.py` : malhas e UV para `src/*.npz`.
2. `python bake.py 2048 dragao ferro` e `python bake.py 4096 <nove sets>` : projeta a folha no UV.
3. `blender -b -P ../blender/fit_nove_sets.py` : encaixe leve dos 9 sets (`-- pescoco <src/pescoco.npz>` grava a pele do pescoço).
4. `python compose.py` : texturas finais, recolorações (verde-água, aço azulado), gola e elmos de placa. Lê os GLB originais de `../backups/armaduras-20261222/`.
5. Elmos (sem Blender, uns 15 s):
   - `python elmos.py [set ...]` : os nove elmos/máscaras, GLB e `tex/nove_elmos.jpg` direto. A casca segue o perfil de um crânio (`PERFIL_NUCA` chapa, `PERFIL_PANO` capuz) e o desenho da frente dá a volta nela.
   - `python elmos_placa.py` : ferro, cavaleiro e os dois dragões, levados ao mesmo perfil. Lê os originais de `../backups/elmos-cores-20261225/` (não apagar).
   - Depois importar no Godot e rodar `tools/bake_body_sculpt.gd`.
   - Conferir: `PERTO=1 godot --path . --script res://tests/helm_sheet.gd -- saida.png set,set [feminino]` (`CORPO=1` = corpo inteiro). Olhar sempre de lado e de costas.
   - `../blender/elmos_nove.py` não é mais usado.
6. `godot --path . -s res://tests/item_icon_render.gd -- <pasta>` e `python icones.py <pasta> assets/ui/icons` : ícones.
7. `folha.gd -- saida.png set,set` : confere frente e costas no material do jogo.

Não rodar `polish_armors.py`, `fit_tripo_armors.py` nem `make_armor_set.py` nesses sets: sobrescrevem os GLB.
`src/` é intermediário (pode apagar).

Costas dos 9 sets: `ref_costas.webp` (folha do usuário, mesma ordem). `elmo_aberto.py` abre o ferro e o dragão para o rosto aparecer; `ESCALA` em `elmos.py` iguala a cúpula dos outros. As cores das 13 armaduras (`tools/alfaiate/armaduras.py`) foram medidas nos elmos.
`compose.py` ajusta os GLB no lugar: rodar sempre o passo 3 antes dele. A calça é encostada na pele e entra no cano da bota (`ajusta_calca`).
