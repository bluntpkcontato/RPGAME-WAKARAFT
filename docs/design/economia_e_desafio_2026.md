# Economia e desafio — primeira auditoria

Estado: diagnóstico e metas de teste. Referência: código local em 19/12/2026. Este jogo é um RPG de ação cooperativo; os valores de D&D 5e servem para comparar a importância de um dragão, não para copiar pontos de vida de um combate por turnos.

## O que o código faz hoje

| Sistema | Valor observado | Efeito |
|---|---:|---|
| Dragão vermelho | Antes: 2.450 HP, 42–62 de dano base, 540 XP | Todo chefe nasce no nível interno 1 (`enemy_level`), então o dragão não recebe escala por nível. |
| Escala de monstro normal | +22% HP e +13% dano por nível | Um monstro de nível 7 tem 2,32 vezes o HP base e 1,78 vez o dano base. |
| Escala de chefe em grupo | +45% HP por jogador além do primeiro | Dois jogadores enfrentam 3.552,5 HP do dragão; o dano do chefe não escala. |
| Ouro por abate | HP base ÷ 14, com variação de ±20% | Lobo: ~4; dragão: ~175. O nível real do monstro não entra na fórmula. |
| Saque mínimo do dragão | 6 escamas, 2 presas, 1 coração | Venda: 540 ouro; junto do ouro direto, ~715 por morte. Guardar os materiais impede essa venda. |
| Reaparecimento de encontros selvagens | 65 segundos, inclusive o dragão | A mesma fonte de ouro e materiais raros podia ser repetida rapidamente. |
| Conjunto de dragão | 1.020 ouro e 18 escamas, entre outros itens | O limite de escamas implica ao menos três abates. |
| Contratos diários com ouro | 55 + 70 por dia | Fonte repetível condicionada a materiais/abates. |
| Ouro do grupo | Um estoque compartilhado | Com mais jogadores, o custo de equipamento cresce por herói, mas o ouro por abate continua uma recompensa do grupo. |
| Esquiva | 2 cargas no início; recarga depende da classe | Chefes com golpes muito espaçados podem ser anulados por quem domina o tempo da esquiva. |

`GM` no nome do personagem ativa uma conta de teste com 5.000 ouro, nível máximo e equipamentos. Saves assim não servem para medir a economia.

## Primeira correção

O dragão fica preso ao covil (raio de 34 m), mas antes aceitava dano de um jogador fora desse raio e mantinha a vida perdida após o grupo ir embora. O combate podia ser vencido em ataques repetidos sem exposição ao chefe. Agora golpes de jogadores fora do covil não causam dano, e um chefe de covil recupera toda a vida após seis segundos sem alvo e de volta ao centro. Esta regra é exclusiva de chefes marcados com `lair`.

Chefes de encontros selvagens agora reaparecem depois de 600 segundos, enquanto inimigos comuns mantêm 65 segundos. É um primeiro ajuste ao farm repetido; a recompensa da primeira morte não muda. Com o saque mínimo vendido, o teto teórico de ouro do dragão cai de cerca de 660 para 71,5 por minuto de espera, antes de considerar o tempo real da luta. Esses valores ainda precisam de teste de sessão.

O dragão recebeu 3.200 HP (+31%) e aproximadamente 15% mais dano por golpe, preservando o tempo dos avisos. Seu ouro direto ficou definido em 175 antes da variação aleatória, separado do HP, para que o aumento de dificuldade não aumente a geração de ouro. Os valores são provisórios até o teste de luta solo.

## Metas para o próximo passe

1. **Medir combate real:** tempo para matar, acertos recebidos, poções gastas, mortes, interrupções, distância do covil e número de jogadores. Coletar pelo menos cinco lutas solo e cinco em dupla no nível 7 e no nível pretendido para o dragão. Jogador experiente deve poder vencer cedo, mas com uso de recursos e risco claro.
2. **Definir faixa do dragão:** indicar nível recomendado na interface e calibrar HP, dano, intervalos e segunda fase a partir das lutas. Evitar multiplicar HP e dano pela fórmula de inimigo normal: aplicar o nível 10 diretamente daria 7.301 HP e mais que dobraria os golpes, sem demonstrar que isso melhora a luta.
3. **Medir ouro por hora e por marco:** registrar ouro vindo de abates, contratos, missões e vendas, e ouro gasto em forja, mochila, poções e melhorias. Comparar jogador solo e grupo de quatro; o saldo do grupo é a unidade econômica correta.
4. **Ajustar a economia pelo gargalo encontrado:** se ouro sobrar, criar gastos úteis e recorrentes antes de cortar recompensas. Se faltar, aumentar fontes próximas ao marco de equipamento, principalmente para grupos. Preservar a escolha entre vender materiais raros e fabricar equipamento.
5. **Separar públicos de teste:** jogador novo deve conseguir aprender o combate inicial; jogador experiente deve encontrar desafio nos chefes e nas regiões altas. Testar os dois perfis, pois um único número de dificuldade não atende ambos.

## Referências de design

- [DnD 5E API, versão SRD 5.1](https://docs.dnd5eapi.co/introduction): referência primária do projeto para criaturas e regras padrão. O jogo usa combate em tempo real, então CR e HP do SRD não se convertem diretamente.
- [D&D Beyond, construção de encontros](https://www.dndbeyond.com/sources/dnd/basic-rules-2014/building-combat-encounters): dificuldade depende de recursos, terreno e condições do grupo; observar uma luta isolada não basta.
- [Quantic Foundry, modelo de motivações](https://quanticfoundry.com/2015/07/20/how-we-developed-the-gamer-motivation-profile-v2/): desafio e estratégia são motivações de domínio; progressão e poder são motivações distintas. Jogadores variam nessas preferências.
- [Game Developer, fontes de moeda em MMOs](https://www.gamedeveloper.com/design/the-f-words-of-mmos-faucets): acompanhar entrada e saída de moeda evita inflação e gargalos de progressão.

Não há pesquisa de preferência dos jogadores deste projeto ainda. Essas fontes dão princípios e hipóteses; os valores finais precisam dos dados de sessão do jogo.
