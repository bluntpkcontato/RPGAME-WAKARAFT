# Pipeline Blender 5.2 — Ecos do Ermo

Scripts headless para padronizar assets vindos de APIs 3D (Meshy / Tripo / Rodin) ou modelagem manual no estilo low-poly facetado do jogo e reconstruir a base modular de personagem sobre o esqueleto CC0 do KayKit (+50 animações).

## 1. Padronizar qualquer peça da sua API 3D (`stylize_asset.py`)

Converte qualquer `.glb`, `.gltf`, `.fbx` ou `.obj` para low-poly facetado (*flat shading*, material fosco e pivô alinhado ao osso):

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b -P "tools\blender\stylize_asset.py" -- `
  --input "caminho\para\peca_da_api.glb" `
  --output "assets\characters\parts\meu_elmo.glb" `
  --slot head `
  --target-tris 900 `
  --target-height 0.55
```

Slots suportados em `--slot`:
- `head` (chapéus, elmos, cabelos, cabeças — pivô na base central)
- `handslot.r` (armas — pivô no cabo, 22% da altura)
- `handslot.l` (escudos / foco — pivô no centro)
- `chest` (peitorais / amuletos — pivô no centro)
- `shoulder.l` / `shoulder.r` (ombreiras — pivô na face interna)
- `back` (capas, mochilas, aljavas — pivô na face frontal)
- `ground` (props do cenário — pivô na base)

## 2. Reconstruir a Base Modular Rigada (`build_modular_hero.py`)

Gera `tools/blender/source/modular_hero.blend` (editável no Blender, ignorado pelo importador do Godot) e `assets/characters/modular_hero.glb` (pronto para o Godot 4.7 com o esqueleto e todas as animações do KayKit):

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b -P "tools\blender\build_modular_hero.py"
```
