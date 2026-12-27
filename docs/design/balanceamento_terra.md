# Balanceamento do Reino da Terra — auditoria e proposta

Data: 15/12/2026. Status: **proposta, nada implementado.** Complementa `campanha_capitulo_terra.md` (§3.3) e não cria sistema novo: cada mudança mexe numa tabela ou fórmula que já existe.

---

## 1. Auditoria: como está hoje

### 1.1 XP e níveis (`scripts/game/talents.gd`, `attributes.gd`)
| Item | Valor atual | Observação |
|---|---|---|
| Nível máximo no código | **10** (`MAX_LEVEL`) | O doc decidiu teto 40, mas o código ainda trava no 10. Para o Capítulo I isso serve. |
| Curva | `xp_to_next(N) = 60 × N` | Do 1 ao 10: **2.700 XP**. |
| Por nível (herói) | +3% vida, +2% dano, 3 pontos de atributo | Con dá +12 de vida por ponto; o atributo principal dá +3% de dano por ponto. **Desde 23/12/2026:** 2 pontos por nível, Con +7 de vida, e as duas primeiras fileiras de poderes ficaram menores (`tests/points_balance_smoke.gd` mede). |
| XP ao amanhecer | 30 por noite sobrevivida (`DAWN_XP`) | Fonte infinita e passiva. |

### 1.2 Inimigos (`game_data.gd` → `ENEMIES`, `REGION_LEVELS`)
| Inimigo | Vida | Dano (golpes) | XP base hoje* |
|---|---|---|---|
| Gosma | 40 | 9 / 13 | 7 |
| Lobo | 58 | 20 / 26 | 10 |
| Zoifly | 52 | 16 / 14 | 9 |
| Aranha | 68 | 24 / 18 | 11 |
| Mago esqueleto | 70 | 19 / 15 | 12 |
| Goblin batedor | 78 | 24 / 32 | 13 |
| Raposa-escorpião | 92 | 22 / 26 | 15 |
| Mecalobo | 135 | 26 / 32 | 23 |
| Goblin bruto | 150 | 36 / 48 | 25 |
| Sentinela das Ruínas (chefe) | 310 | 23 / 28 / 32 | 52 |
| Troll das Fendas (chefe) | 950 | 46 / 34 | 158 |

\* Nenhum inimigo tem `"xp"` na tabela; vale a regra `vida / 6`.

- **Escala por nível:** +15% de vida, +8% de dano e +20% de XP por nível. No nível 10, um inimigo tem 2,35× a vida e 1,72× o dano, e rende 2,8× de XP.
- **Abate muito abaixo do seu nível:** quando o jogador está 3+ níveis acima do inimigo, rende metade da XP. Não existe teto: um grupo de nível 10 ainda farma lobos.
- **Nível por distância da fogueira:** 0–40 m dá nível 1–3, 40–80 m dá 3–5, 80–110 m dá 5–7, 110–150 m dá 8–10, e além disso é sempre 10.

### 1.3 Fontes de XP fixas
| Fonte | Total hoje | Problema |
|---|---|---|
| Missões da campanha (5 jogáveis) | 430 | "Vozes da Vila" está pendente. Missões 6a–8 (pistas, Guardião, núcleo) não existem. |
| Contratos de entrega e caça (6) | 540 **por dia** | Repetíveis todo dia com XP cheia: farm infinito. |
| Contratos de território (4) | 1.130 | Pagam por cima do próprio território: XP em dobro pelo mesmo feito. |
| Territórios (5) | 1.480 | — |
| Resgate do capitão | 600 + 5 × 40 = 800 | — |
| **Total de uma vez (sem abates)** | **≈ 3.840** | Isso já passa de 2.700: hoje se chega ao nível 10 sem lutar, e as regiões de nível 8–10 caem para um jogador de nível 6–7. |

### 1.4 Equipamento (`RECIPES`)
- **Arma:** só existe uma, a Arma Temperada (+20% de dano). Do nível 1 ao 10 a arma não evolui: o equipamento não tem impacto real no combate.
- **Armadura:** couro (+25 de vida), ferro (+45) e rúnica (+60 de vida e +10% de dano). O campo `armor` hoje só diz o nível visual. Não há redução de dano por armadura; a poção de defesa (−30%) é o único redutor.
- **Ferramentas:** machados e picaretas bem escalonados (pedra, cobre, ferro, diamante), cada um destravando um minério. Isso está bom.

### 1.5 Regiões × atos pedidos: onde não bate
O nível vem da distância, não da região. Por isso vários lugares caem no ato errado:

| Lugar | Distância | Nível hoje | Ato pedido |
|---|---|---|---|
| Caverna | 46 m | 3 | Ato 3 (5–7) |
| Lagoa | 116 m | 8 | Ato 3 (5–7) |
| Vigia | 141 m | 10 | Ato 2 (3–5) |
| Covil Goblin | 117 m | 8, mas o território diz nível 6 | — |
| Baixada / Brejo | 190–240 m | 10 | Ato 4 (7–9) |

### 1.6 Chefe da Terra
O Guardião ainda não existe. A arena planejada (§3 do doc da campanha) fica escondida atrás do Vigia. O molde é a Sentinela das Ruínas (`waystone_sentinel`).

---

## 2. Proposta

### 2.1 Curva de XP: mais lenta, sem mudar o teto
`xp_to_next(N) = 100 × N + 50` (só a fórmula muda; `MAX_LEVEL` continua 10 no Capítulo I).

| Nível | XP para o próximo | XP acumulada | Ato |
|---|---|---|---|
| 1 → 2 | 150 | 150 | 1 |
| 2 → 3 | 250 | 400 | 1 |
| 3 → 4 | 350 | 750 | 2 |
| 4 → 5 | 450 | 1.200 | 2 |
| 5 → 6 | 550 | 1.750 | 3 |
| 6 → 7 | 650 | 2.400 | 3 |
| 7 → 8 | 750 | 3.150 | 4 |
| 8 → 9 | 850 | 4.000 | 4 |
| 9 → 10 | 950 | **4.950** | 5 |

Fica 1,8× mais longo que hoje (4.950 contra 2.700). Cada ato pede: Ato 1, 400; Ato 2, 800; Ato 3, 1.200; Ato 4, 1.600; Ato 5, 950.

### 2.2 Orçamento por ato
Regra: o conteúdo de cada ato rende **cerca de 115%** do que o ato pede. Quem faz tudo sobe com folga; quem pula conteúdo opcional completa com combate. A divisão fica perto de 35% combate, 30% missões e contratos, 20% conquistas e 15% exploração.

**Ato 1 — Vila, Pomar, Bosque (níveis 1–3, pede 400, rende 460)**
| Fonte | XP |
|---|---|
| Combate (~20 abates de gosma, lobo e goblin, 6–10 cada) | 160 |
| Missões: A Última Chama 40 · Refúgio 50 · Ferramentas 60 | 150 |
| Contratos (1ª vez): Lenha 20 · Pedra 20 · Gosmas 40 | 80 |
| Exploração: Vila 15 · Pomar 15 · Bosque 20 · Ponte 20 | 70 |
| **Total** | **460** |

**Ato 2 — Acampamento Goblin e Vigia (níveis 3–5, pede 800, rende 920)**
| Fonte | XP |
|---|---|
| Combate (~28 abates, 9–14 cada) | 320 |
| Missão Fogo de Forja | 150 |
| Contratos: Peles 40 · Caça aos lobos 50 · Recompensa por goblins 50 | 140 |
| Acampamento Goblin: conquista 160 · contrato 40 · 2 jaulas × 20 | 240 |
| Exploração: Vigia 40 · Mirante 30 | 70 |
| **Total** | **920** |

**Ato 3 — Caverna, Lagoa e Ruínas (níveis 5–7, pede 1.200, rende 1.380)**
| Fonte | XP |
|---|---|
| Combate (~26 abates, 13–17 cada) | 380 |
| Ecos nas Ruínas: missão 180 · Sentinela (mini-chefe) 100 | 280 |
| Ninho das Aranhas: conquista 160 · contrato 40 | 200 |
| Covil Goblin: conquista 160 · contrato 40 · 3 jaulas × 20 | 260 |
| Resgate entregue ao capitão | 200 |
| Exploração: Caverna 20 · Lagoa 20 · Ruínas 20 | 60 |
| **Total** | **1.380** |

**Ato 4 — Brejo, Baixada e Forte das Ossadas (níveis 7–9, pede 1.600, rende 1.840)**
| Fonte | XP |
|---|---|
| Combate (~22 abates de elite, 25–34 cada) | 640 |
| Forte das Ossadas: conquista 300 · contrato 80 | 380 |
| Forte da Baixada: conquista 320 · contrato novo na mesma tabela 80 | 400 |
| Missão O Veio Doente (6a: picareta de ferro e 3 pistas) | 250 |
| Exploração: Brejo 30 · Baixada 30 · Ponte Sul 20 · 3 pistas × 30 | 170 |
| **Total** | **1.840** |

**Ato 5 — Santuário da Terra (nível 9 → 10, pede 950, rende 1.090)**
| Fonte | XP |
|---|---|
| Missão 6b: passagem escondida no Vigia | 250 |
| 3 pilares do santuário, cada um com um guardião de pedra (120 cada) | 360 |
| Combate em volta do santuário | 280 |
| Descobrir o santuário | 50 |
| Contratos repetidos (25%, ver §2.4) | 150 |
| **Total** | **1.090** |

O Guardião da Terra rende 600 XP e o Núcleo 300. Essa XP fica guardada para o Capítulo II: `level_for` já trava no teto e a XP continua somando.

### 2.3 XP de inimigo
- Cada inimigo ganha um campo explícito `"xp"` (o campo que o código já lê), em vez de vida / 6:

  | Inimigo | XP |
  |---|---|
  | Gosma | 6 |
  | Lobo | 8 |
  | Zoifly | 9 |
  | Goblin batedor | 10 |
  | Aranha | 11 |
  | Mago esqueleto | 14 |
  | Raposa-escorpião | 15 |
  | Goblin bruto | 18 |
  | Mecalobo | 20 |
  | Sentinela | 100 |
  | Troll | 200 |

- **XP por nível do inimigo:** cai de +20% para **+10%** (`ENEMY_XP_PER_LEVEL = 0.1`). No nível 10 fica 1,9×, contra 2,8× hoje.
- **Diferença de nível** (dentro do `_grant_kill_xp` que já existe):
  - inimigo 2 níveis abaixo: −25%;
  - 3–4 níveis abaixo: −50%;
  - 5 ou mais abaixo: −80% (mínimo 1);
  - inimigo acima do jogador: +10% por nível, até +30%. Isso premia quem explora cedo.

### 2.4 Contratos e fontes passivas
- **Contratos diários:** só a 1ª entrega dá XP cheia; as seguintes dão **25%** e continuam pagando os recursos. Usa o `done_day` que já existe, com um contador de vezes.
- **Contratos de território:** passam a pagar ~25% da conquista (40–80 XP), porque a conquista já paga.
- **XP ao amanhecer:** cai de 30 para 15. Continua sendo um bônus, fora do orçamento.

### 2.5 Exploração
Dar XP na primeira visita a cada lugar de `MAP_LANDMARKS`: é a tabela que já desenha o minimapa e o mapa M, então não precisa de sistema novo. Um raio de 12 m, um valor por lugar (§2.2), salvo na mesma lista de flags da campanha.

### 2.6 Nível dos monstros por região (não por distância)
`region_level(away)` passa a receber a posição. Primeiro procura uma zona com nome; se não achar, usa a distância como hoje (fallback):

| Zona | Centro | Raio | Níveis |
|---|---|---|---|
| Acampamento, Bosque, Mirante | (0, 0) | 45 | 1–2 |
| Vila e Pomar | (-150, 4) | 60 | 1–3 |
| Acampamento Goblin | (-58, -48) | 30 | 3–4 |
| Estrada e Vigia | (105, -92) | 32 | 4–5 |
| Caverna (interior) | (39, -36) | 20 | 5–6 |
| Ninho das Aranhas / Lagoa | (85, 40) | 40 | 5–6 |
| Covil Goblin | (-110, -40) | 30 | 6 |
| Ruínas do Marco | (28, 110) | 32 | 6–7 |
| Forte das Ossadas | (-24, 116) | 30 | 8 |
| Brejo | (-108, 214) | 35 | 7–8 |
| Baixada | (40, 192) | 45 | 8 |
| Forte da Baixada | (66, 236) | 25 | 9 |
| Santuário da Terra (atrás do Vigia) | a definir | 25 | 10 |

Os níveis dos territórios em `Territories.CAMPS` passam a seguir esta tabela. O Covil está escrito 6 mas hoje nasce no 8; com a tabela os dois batem.

**Ponto de atenção:** a estrada do Vigia (Ato 2) passa perto da boca da Caverna (Ato 3). A proposta deixa só o **interior** da caverna no 5–6. Assim a estrada fica segura e a caverna continua sendo um aviso de perigo à vista.

### 2.7 Herói × inimigo: atributos por nível
| | Hoje | Proposta |
|---|---|---|
| Herói, por nível | +3% vida · +2% dano | **+4% vida · +3% dano** |
| Inimigo, por nível | +15% vida · +8% dano | **+12% vida · +7% dano** |
| Pontos de atributo | 3 por nível | 3 por nível (sem mudança) |

Nível 10 contra nível 10, só com nível (sem atributos nem equipamento):
- **Vida:** herói 1,36×, inimigo 2,08×.
- **Dano:** herói 1,27×, inimigo 1,63×.

A diferença (cerca de 1,6× em tempo para matar e 1,2× em dano levado) é exatamente o que o equipamento cobre (§2.8). Um herói de nível 10 sem equipamento sofre; equipado, fica no ritmo do nível 1.

### 2.8 Equipamento com impacto real
Tudo continua na tabela `RECIPES` de hoje, sem sistema novo.

**Armas** (slot `weapon`, `damage_mult` por ato)

| Receita | Ato | Custo | Efeito |
|---|---|---|---|
| Arma Temperada (já existe) | 1 | madeira, pedra, essência | +15% de dano (hoje +20%) |
| Lâmina de Cobre (nova) | 2 | 6 cobre, 4 madeira, 3 essência · forja | +35% de dano |
| Lâmina de Ferro (nova) | 3 | 8 ferro, 2 couro, 5 essência · forja | +55% de dano |
| Lâmina Rúnica (nova) | 4 | 6 cristal, 4 ferro, 10 essência, 2 presas · forja | +80% de dano e +5% de crítico |

**Armaduras** (slot `armor`)

| Receita | Ato | Vida | Dano recebido |
|---|---|---|---|
| Couro | 1 | +30 | — |
| Ferro | 3 | +60 | −10% |
| Rúnica | 4 | +80 | −15%, e +5% de dano |

A redução de dano usaria o mesmo caminho do buff da poção de defesa. Precisa só ler um `damage_taken_mult` da armadura vestida.

- **Regra de ouro:** cada peça nova vale mais ou menos 1,5 nível de diferença. Pular a forja deixa o ato seguinte claramente mais difícil, mas não impossível.
- **Regiões antigas continuam úteis:** o cobre e o couro do Ato 1–2 entram nas receitas do Ato 4, as presas e orelhas de goblin nas poções, e os contratos repetidos seguem pagando recursos.

### 2.9 O Guardião da Terra (nível 10)
- **Vida:** 2.400 no nível 10, já com a escala (base 1.150). Isso dá cerca de 90 s contra 2 jogadores com Lâmina Rúnica.
- **Dano:** golpes de 40, 55 e 70 no nível 10 (base 25, 34, 43). Leva um herói de 330 de vida (nível 10, armadura rúnica, alguns pontos em Con) em 5–6 golpes.
- **Fases:** a Sentinela tem 1 fase. O Guardião teria 3, cada uma abrindo com um pilar do santuário: pedras, raízes e tremor.
- **Trava:** o altar abre no **nível 9**. A arena aceita entrar antes, mas avisa.

### 2.10 Ordem sugerida de implementação (em passos pequenos, testáveis)
1. Curva de XP, XP explícito de inimigo, diferença de nível e contratos repetidos a 25% (§2.1, 2.3, 2.4). Teste de XP.
2. Zonas de nível (§2.6) e níveis dos territórios.
3. Atributos herói × inimigo (§2.7) e armas e armaduras novas (§2.8).
4. XP de exploração (§2.5).
5. Missões 6a e 6b, santuário e Guardião (§2.9). Esta parte é o conteúdo que falta, não balanceamento.

Cada passo preserva o save: XP e níveis continuam no mesmo campo. Quem tiver save antigo só sobe mais devagar a partir dali.
