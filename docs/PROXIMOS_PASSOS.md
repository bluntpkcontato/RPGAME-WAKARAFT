# Ecos do Ermo — próximos passos (proposta de 16/12/2026)

Proposta para discutir. Nada disto foi implementado ainda. Os números são rascunho.

## O ciclo do jogo
Explorar → matar → pegar a sacolinha → juntar materiais e ouro → ferreiro monta a peça → vencer bicho mais forte.

## Sobrevivência
- Sai: fome, coleta de madeira/pedra/minério, construção livre.
- Fica: craft de armas e armaduras, poções (compradas), construção só em puzzle.
- Antes de cortar: conferir o que em missões e campanha depende de construir ou coletar.

## Loot
- Bicho morto solta uma sacolinha (ouro + materiais).
- Coleta difícil (22/12): no máximo 4 coisas por sacolinha ou golpe (chefe: 4 de cada item), metade do ouro de bicho e de venda. Constantes `GOLD_SHARE`, `DROP_MAX`, `DROP_MAIN` em `game_data.gd`; `tests/collect_smoke.gd` mostra a média por bicho.
- E pega tudo; F abre para escolher item por item (conferir se o F está livre).
- Sacolinha brilha diferente quando tem item raro; some depois de 2 min.
- Material raro tem chance, com garantia depois de N mortes sem cair.

## Sets (uma missão por peça, no ferreiro)
| Set | Visual que já existe | De onde vem |
|---|---|---|
| Couro (inicial) | `couro` (falta elmo) | lobo, goblin |
| Ferro | `cavaleiro` | esqueleto, mecawolf, troll |
| Dragão | `dragao` | dragão, scorpion fox |

Exemplo: 5 escamas de dragão + 200 de ouro = elmo; presas = luvas e botas; coração = peitoral.
Bônus de set com 3 e com 5 peças.

## Mochila
- Grade de 24 espaços; +8 por expansão, paga com ouro do jogo.
- Boneco 3D do herói no meio, vagas: elmo, peitoral, calça, luva, bota, arma, escudo.
- Hoje a armadura visual é escolhida no criador e o bônus é uma vaga única: ligar cada peça do inventário ao visual e tirar os sets do criador.

## Mercador
Um ou dois andando pelas estradas: vende poção, bandagem, antídoto; compra drop que sobra.

## Puzzles (estilo Zelda)
Bloco de empurrar, ponte de tábua, alavanca, braseiro, placa de pressão. Só em lugares marcados (começar pelas cavernas).

## Rede
O jogo já é cada um no seu PC (ENet, porta 7000), não tem tela dividida. Manter; esconder "J1" e o quadro de grupo quando jogar sozinho. Se houver travamento, medir antes de culpar a rede.

## Visto de cima
- Malhas pesadas: conjunto couro ≈136 mil triângulos, dragão ≈143 mil, gibão 61 mil; cavaleiro ≈26 mil. Reduzir as pesadas para perto de 5 mil por peça.
- Cabelos com silhuetas diferentes vistas de cima.
- Criador com um botão "ver como no jogo" (câmera isométrica).

## Cabelos numa folha só
Testar primeiro com 4 na mesma placa do Tripo, sobre cabeças carecas iguais. `tools/blender/hunyuan/tripo_pick.py` já separa figuras; `fit_hair.py` encaixa. Se sair bom (nuca e costas completas), fazer o resto. A cor é do shader.

## Lista para gerar
**Cabelos (10):** curto bagunçado, rabo de cavalo, coque, longo liso, trança, moicano, espetado, cacheado/black, raspado lateral com franja, duas marias-chiquinhas.
**Barbas (4):** curta, cheia, cavanhaque, bigode grosso.
**Armadura (1):** elmo (capuz) de couro.
**Armas (8):** espada, escudo, cajado e arco em versão ferro e versão dragão (a espada dourada existente pode ser uma delas).
**Mundo:** sacolinha de loot; mercador; mochila/carroça do mercador.
**Puzzle (5):** bloco, ponte de tábua, alavanca, braseiro, placa de pressão.
**Não precisa gerar:** ícones das peças (dá para renderizar dos modelos).

## Ordem sugerida
1. Sacolinha + ouro
2. Mochila com boneco e peças
3. Missões do ferreiro
4. Mercador
5. Puzzles e corte da sobrevivência

Cabelos e armas correm em paralelo, conforme forem gerados.

## Outro rei (guardado em 25/12/2026)
O rei de manto de arminho saiu do trono: quem senta lá é o Rei Aldemar do Tripo. Ele fica guardado para ser um rei perdido no mapa de gelo ou no do deserto, quando existir. Falta nome, história e lugar.
Receita (corpo do herói, `CreatedHeroVisual`): pele bronzeada, cabelo medio grisalho, top tunica brasa, bottom calca carvao, height 1.12, weight 0.5; depois `NpcUniform.dress(visual, "king", NpcUniform.CRIMSON)`.
