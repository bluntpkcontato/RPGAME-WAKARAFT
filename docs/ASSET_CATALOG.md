# Catálogo modular de personagem

O catálogo (`scripts/player/character_assets.gd`) junta duas fontes:

1. **Peças previstas** (`BASES`, `ITEMS`): já têm caminho, slot e máscara definidos. Para trocar o provisório pelo final, basta salvar o GLB no caminho indicado. Nenhum código muda.
2. **Peças novas**: qualquer arquivo `*.asset.json` dentro de `assets/characters/` registra uma peça. Ela passa a aparecer na tela de criação, no perfil enviado pela rede e no avatar em jogo.

## Adicionar uma peça nova

Exemplo: um penteado de trança.

```
assets/characters/hair/Hair_Braid_01.glb
assets/characters/hair/Hair_Braid_01.asset.json
```

```json
{
  "slot": "hair",
  "id": "braid",
  "label": "Trança / Braid",
  "glb": "Hair_Braid_01.glb",
  "attach": "socket_head",
  "hides_hair": false,
  "mask": [],
  "races": [],
  "body_types": []
}
```

| Campo | Obrigatório | Significado |
|---|---|---|
| `slot` | sim | `hair`, `beard`, `eyes`, `eyebrows`, `head`, `starter_shirt`, `starter_pants`, `starter_boots`, `armor_chest`, `armor_head`, `cape`, `main_hand`, `off_hand`, `accessory` |
| `id` | sim | Identificador único no slot (letras, números e `_`). Vai no save e na rede. |
| `label` | não | Texto `"Português / English"`. A interface mostra só o idioma ativo. |
| `glb` | sim | Caminho relativo ao manifesto ou absoluto (`res://`). |
| `attach` | não | `skinned`, `socket_head`, `socket_hand_r`, `socket_hand_l`, `socket_back`. O padrão vem do slot. |
| `mask` | não | Regiões do corpo ocultadas: `head`, `torso`, `upper_arms`, `forearms`, `hands`, `pelvis`, `thighs`, `calves`, `feet`. |
| `hides_hair` | não | `true` para elmos e capuzes fechados. |
| `races`, `body_types` | não | Reservados para restringir a peça; vazio = todos. |

Um manifesto com o mesmo `slot` e `id` de uma peça prevista substitui aquela entrada.

## Conferir

```powershell
godot --headless --path . --script res://tests/character_audit.gd
```

A seção `CATALOG` lista cada peça como `OK` ou `MISSING`, com a origem (`built-in` ou `manifest`), e mostra os erros de manifesto.

Na tela de criação:

- O aviso "Arte provisória · N peças", no canto do visualizador, lista os arquivos que faltam para o personagem em tela.
- O campo com uma escolha sem arte final diz qual GLB falta.
- Os sliders de rosto sem blend shape correspondente aparecem desativados.

## Materiais personalizáveis

Os nomes de material listados em [CHARACTER_PIPELINE.md](CHARACTER_PIPELINE.md#6-materiais-paleta-e-orçamento-low-poly) recebem o shader `character_palette.gdshader`, que aplica pele, cor do cabelo, cor dos olhos e cor do tecido. Materiais com textura são mantidos como vieram.
