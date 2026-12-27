# Ecos do Ermo — identidade visual Woodland

Direção escolhida pelo jogador: aproveitar a logo e a arte original do login,
pausa e missão. Madeira entalhada, ferragens de pedra/metal, cobre, ouro velho,
folhas e pergaminho. A floresta continua como palco dos modelos 3D reais.

## Fontes e assets

- `assets/ui/art/login_board.png`: a faixa com o nome original é reaproveitada no login.
- `assets/ui/art/ecos_logo.png`: emblema reutilizado no lobby.
- `assets/ui/art/pause_board.png` e `mission_board.png`: referências de linguagem visual.
- `assets/ui/art/woodland_panel.png`: moldura nove fatias, sem texto embutido.
- `assets/ui/art/woodland_button.png`: botão nove fatias, com estados visuais.
- `assets/ui/art/vitals_frame.png`: moldura compacta existente para HUD e mapa.

As artes-fonte foram preservadas em `docs/ui/redesign/`. Os estilos de janela,
botão, HUD e cores são compartilhados em `ui_theme.gd`, `ui_kit.gd` e
`front_style.gd`. Textos, opções, sinais, inventário, compras e missões continuam
funcionais e independentes da arte. Pequenas escolhas usam chips discretos.

## Validação

`tests/ux_redesign_smoke.gd`: login, lobby, opções e criação de personagem,
incluindo cliques no viewport, cinco abas de aparência, retorno ao lobby e
dimensões de janela 1280x720, 1366x768 e 1024x768 (capturas na proporção do canvas).

`tests/woodland_ingame_smoke.gd`: partida local de teste sem autosave ou save
de personagem; abas do pause e talentos, nove espaços do inventário, diário,
fabricação, baú, ferreiro, aprimoramento, loja (compra/venda), contratos, saque,
mapa e viagem rápida. Verifica abertura, fechamento, limites das janelas e
centralização da viagem rápida. As transações econômicas e conexões externas
de multiplayer não fazem parte destes testes de layout.

Capturas reais e registros dos testes ficam nesta pasta (`layout_*.png`).
As correções de diagramação mantêm a arte original: botões compactos para
símbolos, subtítulos longos em outra linha, rolagem única do inventário,
palco 3D mais amplo, atalhos em duas colunas, FPS no canto inferior esquerdo,
fundo escurecido nos menus de interação e mapa com título/legenda separados.
