# Reconstrução visual da Vila — auditoria e plano

Data: 15/12/2026. Status: **auditoria feita; reconstrução aguardando OK.**

## 1. Auditoria

### 1.1 Onde a vila vive
- **Código:** `scripts/world/village.gd`, que monta casas, praça, portão, guardas, adereços e o anel de árvores. `scripts/world/village_life.gd` (feito hoje) cuida de ruas por A*, placas, bandeirolas, lanternas, fumaça, aldeões e galinhas. `village_guard.gd`, `village_captain.gd`, `village_npc.gd` e `village_dog.gd` são os NPCs.
- **Terreno:** `WorldTerrain._compute_height` aplaina um platô redondo na altura 2,6 até 27–32 m do centro (-196, 4). Por isso a vila é uma mesa lisa, sem nenhuma variação de altura.
- **Limites:** decoração da mata a partir de 36 m (`wilds.gd`, `_clear`); muro de árvores em 37–41 m (`_outskirts`); saída só a leste, pelo portão (x = +29).

### 1.2 Modelos disponíveis
| Pacote | O que serve |
|---|---|
| Quaternius Village (já usado) | Paredes de reboco/enxaimel e tijolo; portas e janelas com venezianas; telhados de telha redonda 4×4 a 8×14; **telhado de tábuas** (`Roof_Wooden_2x1_*`), bom para estábulo e armazém; **sacadas** (`Balcony_*`); **escadas externas** (`Stairs_Exterior_*`); **beirais do 2º andar** (`Overhang_*`); chaminés; cercas de madeira e de metal; carroça; caixas; heras. |
| Quaternius Nature | Árvores, arbustos com flores, pedras de caminho, flores e plantas de horta. |
| Kenney Fantasy Town / Survival | Pouco: parede, telhado, chaminé, barraca, bancada, fogueira. |
| Poly Haven (fotográfico) | Calçamento, muro, blocos e metal. **Conflita com a nova direção** ("sem texturas realistas"): sai da vila e é trocado por pedras low-poly de cor chapada. |

**Não há telhado de palha nos pacotes.** Proposta: palha feita em código, com faixas facetadas amarelo-palha e contorno, só no estábulo e no armazém.

### 1.3 Por que parece provisório (lendo a screenshot)
1. **A praça é um disco perfeito de 8 m** e, desde hoje, um anel liso de 11,4 m. Uma plataforma gigante e vazia, com textura fotográfica.
2. **As 12 casas são o mesmo molde** (paredes 2×2 ou 3×2, telhado de telha). Nenhuma tem sacada, beiral, escada ou anexo.
3. **Terreno plano** e casas em dois anéis concêntricos: leitura de "grade", não de vila que cresceu.
4. **Adereços soltos** (caixas, carroça, barris) sem área de atividade.
5. **Faltam pontos de interesse do pedido:** armazém, estábulo/carroças, área de descanso. A horta existe, mas é pequena.

### 1.4 O que precisa continuar funcionando (não mexer)
| Ponto | Onde | Função |
|---|---|---|
| Ferreiro Bruno | `Npc_blacksmith`, (-14, 6,4) | Forja e bancada (`near_craft_station`) |
| Mercador | `Npc_merchant`, (14, 7,4) | Alquimia e poções |
| Mural de Contratos | `QuestBoard`, praça | Contratos (`quests.gd`) |
| Capitão Tarlon | diante do Quartel, (3,2, -21) | Missão de resgate |
| Guardas e cavaleiros | rotas no anel de 10 m e na rua do portão | Defesa |
| Espeto da taverna | `TavernSpit` | Cozinhar |
| Caramelo | `village_dog.gd` | Segue o jogador |
| Árvores da vila | `VillageTree_*` | Coleta de madeira |
| Testes | `village_smoke` (ferreiro, mercador, cachorro), `rescue_smoke` (capitão) | — |

Nenhum dos testes depende da posição exata das casas; os NPCs são achados pelo nome. A câmera, os controles e a progressão não serão tocados.

## 2. Plano (implementação em 4 passos, cada um verificado na janela)

**Passo 1 — Layout e terreno**
- **Terreno:** o platô liso vira três patamares suaves (2,6 / 3,1 / 2,2): a praça no meio, o bairro do Quartel e da Taverna 0,5 m acima ao norte, a horta e o estábulo 0,4 m abaixo ao sul. Rampas largas entre eles, porque o herói anda e a câmera precisa ler. A mudança fica dentro de `_compute_height`, no bloco da vila.
- **Praça orgânica:** some o disco e o anel. Entra um largo irregular (contorno com ruído, ~14 × 10 m), feito de **lajes low-poly facetadas** em 3 tons de pedra, com contorno escuro e frestas com grama. A fonte fica no meio e o poço desce para uma esquina.
- **Ruas:** caminhos de terra batida com bordas irregulares e pedras soltas nas bordas. Vão do largo até cada porta, ao portão leste e a dois becos entre casas. O traçado continua no A* de `village_life.gd`.
- **Casas:** saem dos anéis concêntricos e ficam em lotes com pequenas rotações (±12°) e recuos diferentes. A ordem é Mercado e Armazém perto do portão, Taverna e Estalagem no largo, Ferraria num quintal próprio a oeste. Os NPCs vão junto com o seu prédio.

**Passo 2 — Arquitetura com personalidade** (cada prédio com uma receita própria)
| Prédio | O que ganha |
|---|---|
| Taverna | 2 andares com beiral, sacada no 2º andar, placa com caneca e terraço coberto |
| Ferraria | Telheiro de tábuas sobre a forja, muro baixo de pedra, chaminé larga |
| Mercado | Toldo listrado e bancas encostadas na fachada |
| Quartel | Pedra, estandartes, escada externa e pátio de treino com bonecos de palha |
| Armazém (novo) | Telhado de palha, porta larga, sacos e caixas empilhados por tipo |
| Estábulo / carroças (novo) | Telhado de tábuas aberto, cocho, feno e a carroça |
| Casas | Variam entre enxaimel, pedra, beiral, floreira, anexo e cerca de quintal |

**Passo 3 — Lugares e vida**
- **Área de descanso:** junto à Estalagem, fogueira com bancos de tronco.
- **Horta ampliada:** canteiros com cerca e espantalho.
- **Varal, lenha empilhada e ferramentas:** encostados nas paredes onde fazem sentido.
- **Aldeões:** posições coerentes, como alguém varrendo a frente da Taverna, outro na horta e outro na banca.

**Passo 4 — Direção de arte**
- Tirar as texturas fotográficas da vila: tudo em cor chapada com cel shading e o mesmo contorno (`AnimeInk`).
- Paleta mais viva: telhados laranja e vinho, reboco creme, madeira mel e pedra cinza-azulada.
- **Câmera:** conferir que nenhum telhado esconde o herói na isométrica; se esconder, aplicar o mesmo fade que as árvores já usam.

**Verificação:** fotos de dia e de noite (largo, ruas, cada ponto de interesse), `village_smoke` e `rescue_smoke`, e um passeio de ponta a ponta sem prender em colisão.
