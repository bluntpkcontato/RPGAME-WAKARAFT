# Integração dos sprites gerados / Generated sprite integration

Os conjuntos ativos estão em `assets/characters/sprites/<hero>/painted/`, incluindo `painted/generated/`, com manifesto por herói. A revisão de definição/projeção está documentada em [PAINTED_RENDERING.md](PAINTED_RENDERING.md). As versões antigas de baixa resolução permanecem preservadas. As pranchas fonte continuam em `docs/art/heroes/<hero>/drafts/`. O conversor seleciona as versões utilizáveis mais recentes, não inclui tentativas rejeitadas/duplicadas ou Runa v2 com fundo opaco.

## Cobertura efetiva

| Conjunto | Haldor | Runa | Sigrid | Bjorn |
|---|---|---|---|---|
| Repouso elevado | 8 vistas | 8 vistas | 8 vistas | 8 vistas |
| Repouso baixo | 8 vistas, 6 fases SE | anterior | anterior | anterior |
| Corrida nova | NE 6 fases, SE 6 | NE 6 | NE 8, incluindo duas continuações individuais | NE 6 |
| Ataque novo | NE/E 3 fases, SE 6 | NE/E 3, SE 6 | NE/E 3, SE 6 | NE/E 3, SE 6 |

NE/E/SE são direções relativas à tela. Onde falta um clipe novo, permanece o atlas anterior, inclusive trabalho, pulo, esquiva e outras direções. Não usar o desenho de uma diagonal em todas as direções. As 21 pranchas fonte selecionadas geram 13 atlases; o manifesto registra os caminhos de origem e a contagem por direção. Espaços transparentes dos atlases esparsos não são selecionados.

## Câmera

A inclinação real de `Camera3D` controla a troca: entra no conjunto elevado a 40 graus, volta ao normal abaixo de 34 graus. A faixa entre os limites mantém o estado anterior para evitar oscilação. Sem dependência de uma tecla ou apenas do nome do modo de câmera.

Só há arte elevada nova de repouso. Movimento/ataque continuam usando os clipes de ação existentes/novos até serem produzidas suas próprias animações elevadas. Não congelar o personagem numa pose de repouso ao se mover. O plano do sprite elevado acompanha a câmera para não aplicar o encurtamento da perspectiva duas vezes.

## Reprodução e importação

`Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/sprites/build_generated_hero_atlas.gd`

Depois importar o projeto com `--headless --path . --import`. O conversor fatia as grades 4x2/3x2 e os sprites individuais, limpa alfa fraco, redimensiona e alinha em células 396x288, linha dos pés 264, preservando os PNGs originais. Não gera arte nova nem espelha equipamento. O manifesto declara célula e linha dos pés; o runtime não presume mais 132x96.

As ações usam seu tempo real de execução para percorrer os quadros da direção escolhida. Corrida repete a sequência; repouso do Haldor usa ritmo mais lento. Quantidades diferentes de quadros por direção são suportadas. Os espíritos mantêm o carregamento anterior.

## Verificação

`tests/generated_sprites_smoke.gd` verifica os quatro heróis, avanço dos clipes, direções sem clipe novo, oito vistas elevadas não vazias, troca de câmera com histerese, movimento sob câmera elevada e compatibilidade dos espíritos. `-- --capture` também salva três renders do elenco em `docs/art/generated-integration/roster_*.png`.

A captura anterior `hero_sprite_capture.gd` foi executada: carregamento/spawn e sprites apareceram no cenário, mas a suíte falhou em mouse/direções sob controle ao vivo, expectativa antiga de quantidade de linhas/nome de textura e inclinação da esquiva. Não é reportada como passando. Há avisos locais de permissões de cache/configuração do editor; a importação concluiu e os novos testes renderizados passaram.

Limite artístico: algumas pranchas ainda têm diagonais repetidas, variação de escala ou passadas similares. A integração não transforma esses rascunhos em animação perfeita. É possível revisar/substituir a fonte e reconstruir os atlases sem modificar as regras de jogo.
