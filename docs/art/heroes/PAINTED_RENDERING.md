# Correção de definição e proporção / Painted sprite rendering

As quatro classes agora carregam a família `assets/characters/sprites/<hero>/painted/`:
35 atlases de ações existentes recuperados das fontes e 13 atlases de clipes gerados.
Os PNGs anteriores não foram substituídos. O total novo ocupa aproximadamente 24 MiB em disco.

## O que mudou

- A arte vem das pranchas originais, com resolução linear 3 vezes maior (células 396x288; Bjorn 396x336). Não é ampliação dos sprites de 48 cores. Cores originais preservadas.
- Importação sem compressão destrutiva, mipmaps e filtragem linear para câmera próxima/distante. Alfa fraco das fontes é limpo antes da redução.
- Plano acompanha a câmera tanto nas vistas baixas quanto nas elevadas. Removida a compensação vertical dos personagens pintados; desenho mantém proporção entre largura e altura.
- Escala uniforme por classe/pose/direção, com redução gradual na vista elevada. Os pés permanecem no ponto do personagem; removida a translação artificial de respiração que levantava as botas.
- Tamanho da sombra e espessura do efeito de armadura independem da resolução da textura.
- Metadados de célula/linha dos pés dos clipes gerados são lidos pelo runtime. Espíritos conservam sua família e comportamento anteriores.

## Reconstrução

Executar a partir da raiz do jogo, nesta ordem:

```powershell
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/sprites/build_painted_hero_atlas.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/sprites/build_generated_hero_atlas.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . --import
```

O primeiro conversor usa o layout e as âncoras dos atlases antigos, mas recorta as fontes originais; o segundo reconstrói as pranchas temporais. Cada manifesto registra suas fontes. O mapeamento de direções e os espelhamentos legados do conversor anterior são preservados.

## Verificação

- `painted_sprites_smoke.gd`: quatro classes, células de todas as ações, mipmaps, bordas, escala da sombra/armadura; proporção e pés em 6 inclinações × 8 direções × 3 velocidades.
- `generated_sprites_smoke.gd`: avanço de corrida/ataque, oito vistas elevadas, histerese e fallback. `-- --capture` registra o elenco em três situações.
- `hero_stature_smoke.gd`: constância de escala entre repouso/andar/correr e estatura relativa das classes.
- `hero_look_session.gd`: Runa capturada no cenário em exploração, ombro e câmera elevada, parada e correndo, em `docs/art/painted-validation/`.

Os três testes passaram. Renders foram inspecionados. A importação completou com aviso de permissão de gravação das preferências globais do editor; os assets do projeto foram importados.

## Limites da arte existente

Esta revisão corrige perda de detalhe e deformação na renderização. Não cria novas passadas ou direções que não existem nas fontes. A vista elevada dedicada continua sendo de repouso; as ações usam os clipes disponíveis com projeção uniforme. Algumas fontes ainda repetem diagonais/passadas e mantêm espelhamentos de equipamento legados. A cobertura artística completa está em `GENERATED_INTEGRATION.md`.
