# Base humanoide universal (SK_Humanoid_Base)

Base 3D para heróis, NPCs e inimigos humanoides. Gerada 100% por script no Blender 5.2:
nada é esculpido ou pintado à mão, então qualquer ajuste é feito no script e reconstruído.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b -P tools\blender\build_humanoid_base.py
```

Opções depois de `--`: `--no-render`, `--no-verify`, `--only=ref,game,deform,anim,topo,variants`.

## Arquivos

| Arquivo | O que é |
|---|---|
| `tools/blender/build_humanoid_base.py` | gerador (malha, rig, pesos, shape keys, materiais, animações, renders, exportação) |
| `tools/blender/source/SK_Humanoid_Base.blend` | cena editável (coleções organizadas, controles IK/FK, widgets) |
| `assets/characters/base/SK_Humanoid_Base.glb` | exportação para o Godot (só ossos que deformam, morphs, 10 animações) |
| `tools/blender/source/SK_Humanoid_Base.fbx` | exportação FBX (pasta ignorada pelo Godot, para não duplicar o personagem) |
| `shaders/toon_character.gdshader` | cel shading suave + variação de pintura + máscara de regiões |
| `shaders/toon_outline.gdshader` | contorno por casco invertido com largura constante em pixels (next_pass) |
| `tests/humanoid_base_check.gd` | confere o GLB no Godot e tira capturas na câmera isométrica |
| `docs/art/humanoid_base/` | renders de validação, `stats.json`, `export_check.json` |

## Proporções e malha

- 1,83 m, ~7 cabeças, pose A a 40°, frente em −Y. ~4.100 triângulos (quase tudo quads).
- Laços de arestas em ombros, cotovelos, punhos, quadris, joelhos e tornozelos; dedos das mãos
  e dos pés individuais; orelhas; nariz discreto; olhos amendoados (branco, íris, pupila,
  brilho, pálpebra) e sobrancelha fina em materiais separados.
- Malha da pele fechada (as únicas bordas abertas são as do nariz, que é uma peça sobreposta).

## Rig

Nomes no padrão KayKit (`hips`, `spine`, `chest`, `neck`, `head`, `shoulder.l`, `upperarm.l`,
`lowerarm.l`, `wrist.l`, `hand.l`, `handslot.l`, dedos `index.01.l`…, `upperleg.l`,
`lowerleg.l`, `foot.l`, `toes.l`). São 56 ossos que deformam.

- **Dobradiças:** em braços e pernas o eixo Z local aponta para a frente, então **girar no X local
  dobra a articulação**. Exemplos: cotovelo X+ leva o antebraço para frente; joelho X− leva a canela para trás.
  O cotovelo fica 1 cm atrás da linha do braço e o joelho 1,2 cm à frente da linha da perna.
  Essa pré-dobra define o lado certo para o IK.
- **IK/FK:** propriedades do rig `ik_leg_l/r` e `ik_arm_l/r` (0 = FK, 1 = IK). Controles
  `ik_foot`, `ik_hand`, `pole_knee` e `pole_elbow`. O ângulo do polo é calibrado no build: o
  script mede se joelho e cotovelo ficam parados com o IK ligado e imprime `HB_POLE ... erro_mm`.
- **Pé reverso:** `ik_foot` → `foot_heel` → `foot_tip` → `foot_ball` → `mch_foot` (alvo do IK).
  A propriedade `foot_roll_l/r` vai de −1 (apoia no calcanhar, dedos sobem) a +1 (sobe na ponta,
  com os dedos plantados). `ctrl_toes` dobra os dedos.
- Coleções de ossos: `Deform`, `Controls_IK`, `Fingers`, `Sockets`, `MCH` (oculta).

## Pesos

São gerados por função e não pintados à mão. Ao longo de cada membro, a transição entre ossos é
uma curva suave. Nas articulações a transição é **assimétrica**:

- **Lado que dobra** (dentro do cotovelo, atrás do joelho, frente do quadril, axila): transição
  curta e puxada para o osso pai. Isso evita o colapso de volume.
- **Lado que estica** (ponta do cotovelo, rótula, glúteo, topo do ombro): transição larga.

Se precisar de retoque fino, pinte no `.blend`. Atenção: rodar o script de novo sobrescreve a pintura.

## Variações e expressões (shape keys)

- **Corpo:** `body_masculine`, `body_feminine`, `body_muscular`, `body_thin`, `body_heavy`,
  `shoulders_wide`, `head_size`.
- **Rosto:** `face_width`, `jaw_width`, `chin_length`, `cheeks_full`, `brow_ridge`, `eye_height`,
  `eye_size`, `ear_size`, `ear_pointed`.
- **Expressões:** `expr_blink`, `expr_angry`, `expr_sad`, `expr_mouth_open`, `expr_smile`.

Alto e baixo usam escala uniforme do nó, não shape key.

## Roupas e armaduras sem atravessar o corpo

Cada face guarda o id da sua região em bits na cor de vértice (RGBA = bits 0..3):

| Id | Região |
|---|---|
| 1 | cabeça |
| 2 | pescoço |
| 3 | tronco |
| 4 | pelve |
| 5 | braço |
| 6 | antebraço |
| 7 | mão |
| 8 | coxa |
| 9 | panturrilha |
| 10 | pé |

Uma peça de equipamento esconde o corpo embaixo dela ligando os bits no uniform `hidden_regions`
dos dois shaders. Exemplo: uma bota esconde o pé e a panturrilha com `(1 << 10) | (1 << 9)`.

## Limitações conhecidas

- **Sem escultura fina.** Músculos, clavícula e abdômen vêm só do volume dos anéis da malha. Detalhe
  extra, se for desejado, entra como textura pintada ou como peças de equipamento.
- **Sem ossos de torção.** Para manter compatibilidade com o KayKit não há twist bones. Girar muito o
  antebraço ou o braço afina a malha nesse trecho.
- **Contorno no Blender** feito com Solidify invertido. No GLB ele não vai: o Godot usa
  `toon_outline.gdshader`.
