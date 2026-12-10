# Pipeline Modular de Personagens — Ecos do Ermo (Blender → Godot 4.7)

Este documento define o contrato técnico obrigatório para qualquer asset 3D externo produzido para o sistema modular de personagens (jogadores, NPCs, aldeões e inimigos humanoides).

---

## 1. Estrutura de Pastas e Nomenclatura

```text
assets/characters/
├── base/           # SK_<Raça>_<Corpo>_Ref.glb      (ex.: SK_Human_Male_Ref.glb)
├── hair/           # Hair_<Nome>_<NN>.glb           (ex.: Hair_Short_01.glb)
├── facial/         # Beard_<Nome>.glb, Brow_<Nome>.glb, Ear_<Nome>.glb
├── clothing/       # Cloth_<Slot>_<Nome>.glb        (ex.: Cloth_Shirt_Peasant.glb)
├── armor/          # Armor_<Slot>_<Nome>.glb        (ex.: Armor_Chest_Iron.glb)
├── accessories/    # Cape_<Nome>.glb, Bag_<Nome>.glb, Hood_<Nome>.glb
├── weapons/        # Wep_<Tipo>_<Nome>.glb          (ex.: Wep_Sword_01.glb)
└── animations/     # Anim_<Grupo>.glb               (opcional se usar rig KayKit)
```

---

## 2. Escala, Orientação e Pose Neutra (Blender)

| Parâmetro | Regra Obrigatória |
|---|---|
| Unidade | `1 Blender Unit = 1.0 metro` |
| Origem / Chão | `(0, 0, 0)` exatamente entre os pés, **sola em `Z = 0`** |
| Frente | **`-Y` no Blender** (exporta como `+Z` no glTF/Godot) |
| Altura padrão (Humano) | **`1.80 m` a `1.85 m`** sem chapéu/cabelo alto |
| Pose Neutra | **A-Pose** simétrica (braços ~35°–40° para baixo, pernas na largura dos ombros) |
| Transformações | `Apply All Transforms` (Location = 0, Rotation = 0, Scale = 1) antes de exportar |

---

## 3. Esqueleto (Rigging) e Pontos de Encaixe

### Opção A — Compatível direto com as 76 animações KayKit (Recomendado)
Use exatamente estes nomes de ossos (case-sensitive):
- Tronco / Cabeça: `root`, `hips`, `spine`, `chest`, `head` (opcional `neck`)
- Braços: `upperarm.l`, `lowerarm.l`, `wrist.l`, `hand.l`, `handslot.l`, `upperarm.r`, `lowerarm.r`, `wrist.r`, `hand.r`, `handslot.r`
- Pernas: `upperleg.l`, `lowerleg.l`, `foot.l`, `toes.l`, `upperleg.r`, `lowerleg.r`, `foot.r`, `toes.r`

### Opção B — `SkeletonProfileHumanoid` do Godot 4.7
Se usar esqueleto humanoide próprio/Mixamo, mapeie o `.glb` via `BoneMap` (`SkeletonProfileHumanoid`) na aba de Importação avançada do Godot e mantenha ossos ou sockets equivalentes para `Head`, `RightHand`, `LeftHand` e `UpperChest`.

### Pontos de Encaixe Rígido (Sockets)
- **`head` (`HeadSocket`)**: Cabelos, barbas, chapéus, elmos → pivô na base do crânio alinhado ao modelo em A-Pose.
- **`handslot.r` (`HandSlot_R`)**: Espadas, cajados, machados, varinhas → pivô no centro da empunhadura.
- **`handslot.l` (`HandSlot_L`)**: Escudos, arcos, livros, tochas → pivô no centro da empunhadura/alça.
- **`chest` (`BackSocket`)**: Capas, mochilas, aljavas → pivô encostado na parte superior das costas.

---

## 4. Sistema Anti-Clipping (Máscaras de Corpo)

No modelo base (`SK_Human_Male_Ref.glb`), divida o corpo em **malhas ou superfícies de material nomeadas por região** com bordas limpas em pescoço, ombros, punhos, cintura e tornozelos:

- `Body_Head`
- `Body_Torso`
- `Body_UpperArms`
- `Body_Forearms`
- `Body_Hands`
- `Body_Pelvis`
- `Body_Thighs`
- `Body_Calves`
- `Body_Feet`

Quando uma peça registrada em `scripts/player/character_assets.gd` declara `mask_regions: ["torso", "upper_arms"]`, o Godot oculta automaticamente `Body_Torso` e `Body_UpperArms` em tempo real sem custo de física.

---

## 5. Shape Keys (Blend Shapes) Padronizadas

Exporte Shape Keys habilitadas no `.glb` usando os nomes exatos abaixo (intervalo `0.0..1.0`, ou par `<nome>_neg` / `<nome>_pos` se quiser slider simétrico `-1.0..1.0`):

### Corpo (aplicado também em camisas/calças/armaduras que acompanham biótipo)
- `body_muscular`
- `body_heavy`
- `shoulders_wide`

### Rosto (na cabeça base)
- `face_width`, `jaw_width`, `chin_length`, `cheeks_full`
- `nose_length`, `nose_width`, `nose_height`
- `eye_height`, `eye_open`, `eye_tilt`
- `mouth_width`, `lip_volume`
- `brow_ridge`, `ear_size`, `ear_pointed`

---

## 6. Materiais, Paleta e Orçamento Low-Poly

- **Orçamento recomendado de triângulos:**
  - Corpo base: `1.500 – 2.500 tris` | Cabeça: `900 – 1.500 tris`
  - Cabelo: `400 – 900 tris` | Roupas / Armaduras: `700 – 1.500 tris` | Armas: `250 – 650 tris`
- **Shading:** *Stylized Low Poly* com arestas bem definidas e materiais foscos (`Roughness 0.80–0.92`, `Metallic 0.0` para pele/pano, `0.25–0.65` para metais).
- **Slots de material nomeados** para tintura dinâmica em tempo real (`shaders/character_palette.gdshader`):
  - `Mat_Skin`, `Mat_EyeWhite`, `Mat_EyeIris`, `Mat_Pupil`, `Mat_Brow`, `Mat_Mouth`, `Mat_Hair`, `Mat_ClothPrimary`, `Mat_ClothSecondary`, `Mat_ClothTrim`, `Mat_Leather`, `Mat_Boots`, `Mat_Metal`, `Mat_Gold`.

---

## 7. Validação Automática Antes de Importar no Godot

Rode o validador Blender 5.2 em qualquer `.glb` novo:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b -P "tools\blender\validate_asset.py" -- `
  --input "assets\characters\base\SK_Human_Male_Ref.glb" --kind base
```

Valores aceitos em `--kind`: `base`, `hair`, `clothing`, `armor`, `weapon`, `accessory`.
