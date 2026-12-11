# Assets de personagem — Ecos do Ermo

> **Decisão de direção (atualizada em 10/12/2026):** O pipeline oficial de personagens do jogo é o de **heróis 2D/2.5D em `Sprite3D`** (Runa, Haldor, Sigrid e Bjorn Rotarson) com **retratos HD** em `assets/characters/portraits/` na tela de seleção (`scripts/ui/hero_select.gd`) e realce de armadura por tier no shader `shaders/sprite_hero_armor.gdshader`. O sistema 3D modular (`modular_hero.glb` / `character_avatar.gd`) permanece apenas como modo legado (`F8` em jogo), sem novas peças previstas.

## 0. Estado atual dos Sprites 2D e pendências de geração

### Concluído
- **Retratos HD normalizados (512×560, alpha limpo):** `assets/characters/portraits/{runa,haldor,sigrid,druid}.png` usados como destaque principal na tela de escolha de herói (com o sprite 1x em jogo girando no canto inferior esquerdo).
- **Haldor:** vistas esquerdas verdadeiras (SW e W, mantendo espada na mão direita e escudo no braço esquerdo) em `idle`, `walk` e `attack`; **rolamento real de 2 quadros / 8 direções verdadeiras** (`haldor_dodge_roll_8dir_v1/v2.png`, sequência `[0, 1, 1, 0]`, sem giro 360° artificial).
- **Sigrid:** folha de mira `sigrid_attack_8dir_v1.png` refeita em 8 direções verdadeiras (arco na mão esquerda, corda limpa, sem flechas flutuantes); flechas soltas removidas de `sigrid_attack_8dir_v2.png`; **rolamento real de 2 quadros / 8 direções verdadeiras** (`sigrid_dodge_roll_8dir_v1/v2.png`); nitidez de redução ajustada (`sharpen: 20`) para evitar ruído escuro em 68 px.
- **Bjorn (Druida):** arcos verdes de magia removidos de `druid_attack_8dir_v1.png` e poeira de chão removida de `druid_dodge_roll_8dir_v1.png`; retrato HD `druid_starter_seed_v1.png` alinhado à câmera isométrica 40° de Runa e Haldor.
- **Armaduras visíveis em 2D:** `character_avatar.gd` encaminha `set_armor_tier(1..3)` para `sprite_hero_visual.gd`, ativando o contorno/brilho de tier (Couro, Ferro, Rúnica) via `shaders/sprite_hero_armor.gdshader`.

### Fila pendente de geração (aguardando reset de cota de geração de imagem)
- **Bjorn (Druida):** gerar novas folhas 4×2 na câmera isométrica 40° (usando `docs/art/heroes/druid/druid_starter_seed_v1.png` como referência) para `idle`, `walk`, ciclo de corrida `run_v1/v2/v3` e rolamento real `dodge_roll_v1/v2/v3`.
- **Haldor:** gerar vistas esquerdas verdadeiras (`SW, W, NW`) para `run_v1/v2/v3` e vista `NW` para `idle`/`walk`/`attack`.
- **Sigrid:** gerar `run_8dir_v2/v3` (ciclo real de corrida), vista `SW` verdadeira de `idle`, e folhas de ações de trabalho (`build`, `mine`, `chop`, `craft`, `eat`, `sit`).

---

## Histórico legado — Auditoria 3D modular (referência)

Este bloco registra a auditoria do personagem 3D legado, a decisão de parar a modelagem procedural e a especificação antiga caso o modo 3D seja retomado no futuro. O contrato técnico 3D está em [CHARACTER_PIPELINE.md](CHARACTER_PIPELINE.md). O registro de peças está em [ASSET_CATALOG.md](ASSET_CATALOG.md).

Para conferir o estado a qualquer momento:

```powershell
godot --headless --path . --script res://tests/character_audit.gd
```

> A imagem de referência artística citada no pedido não chegou junto com a mensagem. As regras abaixo seguem a descrição escrita (*stylized low poly* profissional, influência de Ragnarok, Minecraft Dungeons, Torchlight e Zelda). Quando a imagem estiver disponível, ela deve ser anexada a `docs/art/reference/` e as proporções da seção 3 revisadas em relação a ela.

---

## 1. Auditoria do personagem atual (medida em 10/12/2026)

Medida com `tests/character_audit.gd` sobre `modular_hero.glb` (fallback) e `SK_Human_Male_Ref.glb` (base externa ativa para humano masculino).

| Problema relatado | Causa encontrada | Corrigível por código? |
|---|---|---|
| Rosto sem definição | `Base_Head` tem **92–116 triângulos** (orçamento: 900–1.500). Olhos são caixas sobrepostas. Cada conjunto de olhos tem **528 tris**, cinco vezes mais que a cabeça. | Não. Precisa de uma cabeça esculpida. |
| Cabelo de triângulos sobrepostos | `Hair_Short` = 168–360 tris em **uma superfície**, feita de cunhas soltas sem volume base (calota). | Não. Precisa de um penteado modelado. |
| Anatomia e proporções | Tronco `Body_Torso` = 60 tris, coxas 48, antebraços 48: caixas. A cabeça é pequena para o estilo alvo e o pescoço é um cilindro fino. | Não. |
| Encaixe entre partes | **Corrigido.** Camisas sem GLB ocultavam o antebraço (máscara da peça final) e a túnica provisória de manga curta deixava as mãos flutuando. A máscara agora segue a peça realmente visível (`CharacterAssets.fallback_mask`). | Sim, feito. |
| Iluminação estourada | Luz-chave 1,2 + rim 0,8 + ambiente 0,55 + sombras duras do cabelo atravessando o rosto. | **Corrigido** no estúdio da criação: luz de três pontos mais suave, sem autossombra no rosto. |
| Materiais muito brancos | Espada e escudo usam a textura do KayKit (`knight_texture`, albedo 1,0). `Mat_EyeWhite` e `Mat_Fang` têm luminância de 0,91 a 0,95. | Parcial. A luz nova reduz o estouro. O certo é a arma final com `Mat_Metal` fosco. |
| Braços abertos no idle | As 77 animações do KayKit foram feitas para o corpo atarracado do KayKit. Na base humana mais esguia, `upperarm` fica cerca de 50° afastado do tronco. | Não, sem gambiarra. Precisa de um conjunto de animações para as novas proporções (seção 2.6). |
| Equipamentos desproporcionais | A espada KayKit tem quase o comprimento do braço estendido. Com os braços abertos, ela sai do enquadramento. O escudo cobre o antebraço inteiro. | Não. Peças finais com a escala definida na seção 2.5. |
| Opções sem efeito visual | 4 camisas, 3 calças e 3 botas usam a **mesma** malha provisória. Sobrancelhas não têm malha. Os 14 ajustes faciais não funcionam no fallback, que não tem blend shapes. | A interface agora **avisa** em cada campo qual GLB falta. O efeito real depende dos assets. |
| Normais e sobreposição | Malhas *flat shaded*, sem normais invertidas detectadas. Há sobreposição intencional de variantes (olhos, bocas, orelhas), alternadas por visibilidade. | — |

**Decisão:** a modelagem procedural (`tools/blender/build_modular_hero.py`, `build_human_reference.py`) **não atinge** a qualidade pedida e foi interrompida como solução final. Os scripts continuam disponíveis apenas para gerar *placeholders* e validar o pipeline. Nenhum substituto inferior foi criado como definitivo. Toda peça provisória aparece marcada na tela de criação ("Arte provisória · N peças", com a lista de arquivos ao passar o mouse).

---

## 2. Lista de produção

Prioridade: **P0** desbloqueia a tela de criação com qualidade final para o caso mais comum; **P1** completa a personalização; **P2** completa o equipamento de classe.

### 2.1 Corpos base e cabeças — P0

Uma base por raça e tipo corporal. Cada base inclui a cabeça, ou a cabeça vem separada em `heads/` (slot `head`, skinned ao osso `head`).

| Arquivo | Prioridade | Observações |
|---|---|---|
| `base/SK_Human_Male_Ref.glb` | P0 (substituir) | Já existe, mas é procedural (cabeça de 116 tris). Refazer. |
| `base/SK_Human_Female_Ref.glb` | P0 | Hoje cai no humano masculino escalado. |
| `base/SK_Elf_Male_Ref.glb`, `base/SK_Elf_Female_Ref.glb` | P1 | Orelhas pontudas como malhas separadas `Ear_*`. |
| `base/SK_Dwarf_Male_Ref.glb`, `base/SK_Dwarf_Female_Ref.glb` | P1 | Proporção baixa e larga **no modelo**, não por escala. |
| `base/SK_Orc_Male_Ref.glb`, `base/SK_Orc_Female_Ref.glb` | P1 | Presas como `Mouth_Fangs`. Mandíbula larga. |

Requisitos obrigatórios de cada base:

- Rig com os nomes de osso da Opção A do pipeline (compatível com as animações), A-pose, sola em Z = 0, frente em −Y no Blender.
- Altura de 1,80 a 1,85 m (humano); as demais raças são proporcionais.
- Malhas separadas por região para o anti-clipping: `Body_Head`, `Body_Torso`, `Body_UpperArms`, `Body_Forearms`, `Body_Hands`, `Body_Pelvis`, `Body_Thighs`, `Body_Calves`, `Body_Feet`.
- Cabeça de 900 a 1.500 tris, com feições legíveis na câmera isométrica: sobrancelha marcada, nariz com plano próprio, boca com lábio superior e inferior, olhos com pálpebra.
- Shape keys com estes nomes exatos: `face_width`, `jaw_width`, `chin_length`, `cheeks_full`, `nose_length`, `nose_width`, `nose_height`, `eye_height`, `eye_open`, `eye_tilt`, `mouth_width`, `lip_volume`, `brow_ridge`, `ear_size` (rosto) e `body_muscular`, `body_heavy`, `shoulders_wide` (corpo). Use `<nome>_pos` e `<nome>_neg` para sliders de −1 a 1. **Sem essas shape keys, os sliders do rosto ficam desativados na tela, com aviso.**
- Slots de material: `Mat_Skin`, `Mat_Mouth`, `Mat_EyeWhite`, `Mat_EyeIris`, `Mat_Pupil`, `Mat_Brow` (rugosidade entre 0,80 e 0,92, metálico 0).

### 2.2 Rosto — P1

| Arquivo | Slot |
|---|---|
| `facial/Eyes_Standard_01.glb`, `Eyes_Fierce_01`, `Eyes_Bright_01`, `Eyes_Wise_01` | `eyes` |
| `facial/Brow_Standard_01.glb`, `Brow_Thick_01`, `Brow_Arched_01`, `Brow_Scarred_01` | `eyebrows` |

Os olhos devem ficar entre 60 e 200 tris (hoje são 528). Pivô no centro da cabeça, preso ao `HeadSocket`. As sobrancelhas usam `Mat_Brow`, que é tingido pela cor do cabelo.

### 2.3 Cabelo e barba — P1

| Arquivo | Orçamento |
|---|---|
| `hair/Hair_Short_01.glb`, `Hair_Tied_01.glb`, `Hair_Long_01.glb` | 400–900 tris |
| `facial/Beard_Trimmed_01.glb`, `Beard_Long_01.glb` | 150–500 tris |

O cabelo precisa de uma calota base com volume e mechas agrupadas em massas (3 a 7 blocos legíveis), sem planos soltos. Use `Mat_Hair` e teste com o chapéu de mago, o capuz e o elmo. Toda peça que cobrir o cabelo deve declarar `hides_hair`.

### 2.4 Vestuário inicial — P1

| Slot | Arquivos | Máscara de corpo |
|---|---|---|
| `starter_shirt` | `clothing/Cloth_Shirt_Peasant.glb`, `Cloth_Shirt_Traveller`, `Cloth_Shirt_Scout`, `Cloth_Shirt_Acolyte` | conforme `character_assets.gd` |
| `starter_pants` | `clothing/Cloth_Pants_Linen.glb`, `Cloth_Pants_Breeches`, `Cloth_Pants_Padded` | pelvis, thighs (+ calves) |
| `starter_boots` | `clothing/Cloth_Boots_Leather.glb`, `Cloth_Boots_Shoes`, `Cloth_Boots_Tall` | calves e/ou feet |

As roupas devem ser *skinned* no mesmo rig e trazer as shape keys de corpo (`body_muscular`, `body_heavy`, `shoulders_wide`) para acompanhar o biótipo. Use `Mat_ClothPrimary`, que é tingido pela "Cor do tecido", e `Mat_ClothSecondary`, `Mat_ClothTrim` e `Mat_Leather` para profundidade: barra, costura, cinto e camadas sobrepostas. Cada peça deve ter silhueta distinta, porque hoje as 4 camisas são idênticas.

### 2.5 Equipamento de classe e armas — P2

| Slot | Arquivos | Escala-alvo (humano de 1,8 m) |
|---|---|---|
| `armor_head` | `accessories/Acc_WizardHat_01.glb`, `Acc_RangerHood_01`, `Acc_DruidCrown_01`, `armor/Armor_Head_IronHelm.glb` | — |
| `cape` | `accessories/Cape_Hero_01.glb` (skinned), `Cape_Adventurer_01.glb` | Barra até a panturrilha |
| `armor_chest` | `armor/Armor_Chest_Leather.glb`, `Armor_Chest_Iron`, `Armor_Chest_Runic` | — |
| `main_hand` | `weapons/Wep_Sword_01.glb`, `Wep_Staff_Arcane`, `Wep_Staff_Druid` | Espada de 0,75 a 0,85 m; cajados de 1,5 a 1,7 m |
| `off_hand` | `weapons/Wep_Shield_01.glb`, `Wep_Bow_01.glb` | Escudo de 0,55 a 0,65 m de diâmetro; arco de 1,2 m |

Armas: pivô no centro da empunhadura, ponta em +Y, `Mat_Metal`/`Mat_Wood`/`Mat_Leather` foscos (metálico entre 0,25 e 0,65, nunca albedo branco puro).

### 2.6 Animações — P0 (junto com a primeira base nova)

`animations/Anim_Core.glb` contém as ações que o jogo usa, com os mesmos nomes (Idle, Walking_A, Running_A, 1H_Melee_Attack_*, Dodge_*, Jump_*, Hit_A, Death_A, Interact, Spellcast_*, Blocking, Cheer), **feitas ou ajustadas para as proporções da nova base**. O idle deve trazer os braços junto ao corpo, com respiração e peso. Sem esse conjunto, as animações do KayKit continuam abrindo os braços cerca de 50°.

---

## 3. Padrão artístico (a confirmar com a referência)

- Proporção: de 5,5 a 6 cabeças de altura (estilizado, não chibi). Mãos e pés levemente maiores para leitura isométrica.
- Silhueta legível a 64 px de altura: cabelo, ombros e arma devem identificar a classe sem cor.
- Facetas grandes e intencionais. Sem ruído de triângulos pequenos. Arestas duras nas dobras de tecido e nos planos do rosto.
- Paleta fosca, com no máximo 5 valores por peça. Nenhum branco acima de 0,85 de luminância, exceto o brilho do olho.

---

## 4. Limitações técnicas conhecidas

- **Renderizador GL Compatibility**: sem SSAO nem sombras suaves no preview. O estúdio usa luz de três pontos e uma sombra de contato falsa sob os pés.
- **HUD em jogo**: textos desenhados à mão (`draw_string`) em `game_hud.gd` ainda não passam pela troca de idioma global. Use `GameLocale.text("PT / EN")` ao migrá-los.
- **Exportação**: inclua `*.asset.json` no filtro de recursos não importados do preset de exportação; sem isso, os manifestos não entram no build.
- **Multiplayer**: todos os jogadores precisam ter os mesmos GLBs e manifestos. Uma peça desconhecida no perfil recebido volta para a primeira opção do campo (`Catalog.normalize`).

## 5. Itens, poções e bancada de poções (10/12/2026)

- **Pranchas de ícones 6 e 7** (recursos/drops e pedra/poções): mostradas no chat, mas não estão no disco. Como importar: `assets/ui/icons/README.md`. Até lá, os recursos aparecem como bolinha de cor e as poções de força/defesa como frasco procedural.
- **Modelo 3D da bancada de poções:** o projeto não tem caldeirão nem frascos em 3D. A bancada junta a `workbench.glb` e a `campfire-pit.glb` (Kenney Survival Kit, CC0) com caldeirão e frascos low-poly em código (`StructureModels._alchemy`). Se surgir um caldeirão GLB (o Kenney tem kits com caldeirão, mas não estão baixados), ele entra no lugar do caldeirão em código.
- **Ícone próprio da bancada de poções:** falta. Por enquanto ela usa o da poção de cura.
- **Amoras e morangos:** os ícones existem na prancha 6, mas o mapa só tem a "fruta silvestre" (maçã). Precisam de arbustos no mapa antes de virarem itens.
- **"Meleca de Troll":** cai do Troll das Fendas (8) e, com 40% de chance, das aranhas, para dar para fazer a poção de defesa antes do chefe.
