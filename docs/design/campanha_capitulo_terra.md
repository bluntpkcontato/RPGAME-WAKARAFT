# Ecos do Ermo — Campanha e capítulo da Terra (plano)

Proposta para discutir com Éric e Léo antes de implementar. Base: `ECOS_DO_ERMO_LORE.md` + leitura do código em 10/12/2026. Nada aqui foi implementado; nenhum teste foi executado nesta análise.

## 1. O que já existe e como a lore se encaixa

| Sistema existente | Onde está | Leitura narrativa | O que falta |
|---|---|---|---|
| Fogueira inicial (reforço para Fogueira de Pedra, renascimento padrão, lugar onde se aprende a técnica de classe) | `GameData.HEARTH`, `HEARTH_POS`, `campfire.gd`, `technique_learning_problem` | **A Última Chama** da antiga civilização | Só texto. Nenhuma regra nova (o briefing pede para não mexer em renascimento/invasão) |
| Fendas (abrem ao anoitecer nas incursões, Farol de Fenda, Arcanista sente fendas) | `rift.gd`, `_build_wave`, `CLASS_PERKS.arcanist` | Feridas da Ruptura | Texto/falas |
| Essência (drop de abates, refazer talentos, armadura rúnica, poções) | `enemy_killed`, `RECIPES` | Energia residual da magia antiga | Texto |
| **Ruínas do Marco**: 2 runas → altar → Sentinela → oferenda → ponto de renascimento + libera a técnica de classe | `waystone_ruins.gd` (`Stage` SEALED…RESTORED, salvo em `"waystone"`) | Santuário da antiga civilização; primeira pista da Ruptura | **É o molde ideal do encontro com o Guardião da Terra** |
| Mirante do Construtor (baú único por mundo) | `lookout_cache.gd` | Esconderijo de um antigo construtor | Opcional: um registro escrito |
| Caverna (ferro e cristal), encosta (cobre) | `MAP_LANDMARKS`, `frontier.gd` | Veios onde a terra está “adoecida” | Lugar da arena do guardião (ver dúvidas) |
| Vila do Ermo com lugares marcados para Ancião, Taverneira, Guarda e Aldeã; só Ferreiro, Mascate e cachorro existem | `village.gd` `NPC_SPOTS`, `village_npc.gd` `ROLES` | Lugar do **Ancião** e do **Estudioso** | NPCs novos e uma conversa de verdade (hoje só há frases soltas sobre a cabeça) |
| Objetivos do modo exploração (lista linear de construir/fabricar) | `EXPLORATION_GOALS`, `evaluate_objectives`, HUD `_refresh_objectives` | Esqueleto das missões | Missões encadeadas, gatilhos de conversa e de lugar |
| Tipos de objetivo: `collect`, `build`, `craft`, `repair`, `boss`, `gear` | `game_director.gd:1753` | Basta reaproveitar | Tipos novos: `talk`, `reach`, `flag` |
| Chefe Troll das Fendas e `boss_defeated` (um único booleano) | `ENEMIES.troll`, `enemy_killed` | Chefe de incursão, não de campanha | Estado próprio para os 4 guardiões |
| Níveis 1–10, árvore de talentos, bônus de classe | `talents.gd`, `CLASS_PERKS` | Profissões da lore já existem como bônus | Nada obrigatório agora |
| Lore dos heróis na seleção | `hero_select.gd` (Runa segue as fendas, Haldor perdeu a aldeia para o Ermo, Sigrid guiava caravanas, Bjorn sente a floresta adoecer) | **Já combina com a lore.** Motivações do briefing são compatíveis | Detalhes pequenos: “ordem desaparecida” de Haldor ainda não aparece; Sigrid fala de estradas, não de migração animal |
| Salvamento do mundo no anfitrião | `world_save.gd` (`VERSION := 1`) | — | Chave nova `"campaign"` (ver §4) |

Observações do código que afetam o plano:

- O modo padrão é `expedition = true`. O plano por dias (`DAYS`, Dia 3 com o Troll) só vale no modo clássico. A campanha deve viver no modo exploração.
- `WorldSave._read_file` **descarta qualquer save com versão diferente**. Subir `VERSION` apagaria os mundos atuais. A campanha deve entrar como chave opcional, sem mudar a versão.
- A morte da Sentinela sai antes de marcar `boss_defeated`, então hoje esse indicador significa “Troll derrotado”. Dá para deixá-lo assim.
- As falas dos NPCs (`village_npc._say`) e o objetivo das ruínas no HUD usam `get_slice(" / ", 0)`, então parecem mostrar sempre o português, mesmo com o jogo em inglês. Isso precisa ser corrigido antes de colocar diálogos.

## 2. Capítulo I — A Terra (missões curtas)

Princípio: cada missão reaproveita um objetivo que o jogador já faria. A campanha só acrescenta o motivo, a fala e o gatilho seguinte. Progresso já feito em um save antigo conta na hora, porque os objetivos são calculados a partir do estado atual.

| # | Missão | Gatilho | Objetivos (tipo existente/novo) | Fala curta (exemplo) | Recompensa / estado |
|---|---|---|---|---|---|
| 0 | **A Última Chama** | Mundo novo | `collect` madeira 10 e pedra 6; `build` hearth | *Fogueira:* “Esta chama é mais velha que a vila. Enquanto ela arder, o Ermo hesita.” | XP; `flag: flame_awakened` |
| 1 | **Refúgio** | M0 concluída | `build` workbench, tent | — | XP |
| 2 | **Ferramentas** | M1 | `gear` stone_pick | — | XP |
| 3 | **Ecos nas Ruínas** | M2 | `flag` waystone restaurado (estado atual das ruínas) | *Inscrição no altar:* “…quisemos calar a morte, e a terra se partiu.” | Recompensa atual das ruínas + técnica; `flag: read_rupture` |
| 4 | **Vozes da Vila** | M3 | `talk` Ancião; `talk` Estudioso | *Estudioso:* “As fendas são cicatrizes, não portas. Uma delas pulsa sob a caverna.” | Marcador no minimapa; `flag: met_scholar` |
| 5 | **Fogo de Forja** | M4 | `build` forge; `gear` copper_pick | *Ferreiro:* “Cobre primeiro. Pedra corrompida come ferro ruim.” | XP |
| 6a | **O Veio Doente** | M5 | `gear` iron_pick; juntar 3 pistas (ver §3.1), em qualquer ordem | *Estudioso:* “Onde a pedra chora, a terra lembra.” (vago de propósito) | Cada pista marca uma área aproximada, nunca o ponto exato |
| 6b | **A Passagem Selada** | 3 pistas | `reach` a passagem escondida no Vigia; quebrar o selo com picareta de ferro | *HUD:* “A rocha respira.” | Passagem aberta para sempre no mundo (`flags.earth_gate_open`) |
| 7 | **O Guardião da Terra** | 6b + nível mínimo (§3.2) | Encontro no molde das ruínas: 3 pilares → altar → luta | *Guardião, ao cair:* “…eu me lembro do verde.” | Guardião **libertado**, não morto; `guardians.earth = "freed"` |
| 8 | **O Núcleo da Terra** | M7 | `flag` levar o núcleo à fogueira (segurar `E`) | *Estudioso:* “Posso guardá-lo para vocês…” (primeira semente de desconfiança; o jogador não tem escolha ainda) | `cores.earth = true`; melhoria do refúgio (§3); receita liberada; fim do capítulo |

Depois do capítulo: a lista `EXPLORATION_GOALS` (ferro, armadura rúnica) continua como objetivos livres, e o Troll continua nas incursões.

## 3. O Guardião da Terra e o núcleo

Decidido em 10/12/2026: o santuário fica **longe do acampamento** e **escondido**, e o guardião tem **nível mínimo**. Os outros três guardiões vão para biomas novos, abertos aos poucos com a expansão do mapa.

### 3.1 Onde fica e como se descobre

- **Lugar:** no extremo nordeste, atrás do Vigia (105, −92), na crista rochosa da borda do mapa (`_natural_border`). Fica a ~140 m da fogueira e é o ponto mais distante do mapa atual. Também é a direção natural para expandir: os próximos biomas podem continuar o mapa a partir dali.
- **Escondido:** a entrada é uma fenda na rocha que parece parte da borda. Não aparece no minimapa (`MAP_LANDMARKS`), não tem trilha e só ganha uma interação depois que o grupo junta as pistas. Antes disso, a rocha é só rocha.
- **Três pistas**, uma em cada lugar que o jogador já visita. Juntas, apontam a região:
  1. **Ruínas do Marco:** a inscrição do altar fala de um “guardião que dorme onde o sol nasce sobre a pedra” (nordeste).
  2. **Caverna:** um cristal rachado no fundo, que só pode ser examinado com picareta de ferro, “pulsa em direção à crista”.
  3. **Rastro na natureza:** pedras corrompidas espalhadas, cada vez mais densas perto do Vigia. Encontrar uma conta como pista.
- **Ajuda das classes (opcional, nunca obrigatória):** o Arcanista sente o pulso no minimapa quando está a menos de 40 m; o Patrulheiro vê o rastro das pedras corrompidas de mais longe; o Druida ouve “a rocha respirar” ao passar perto. Sozinho e sem essas classes, as pistas bastam.
- O lugar exato não é marcado; as pistas só dizem “nordeste, perto da crista”. Quem explora encontra.

### 3.2 Nível mínimo

- **Regra:** o altar só acorda o guardião se quem o toca tiver **nível 8 ou mais**. Antes disso a interação aparece apagada com o texto “A pedra não reconhece sua força (nível 8)”. Assim o jogador sabe o que falta e não fica perdido.
- **Por que 8:** com teto 40, a faixa da Terra é 1–10. A subclasse abre no nível 5, então no 8 o grupo já tem a subclasse e alguns poderes dela. Pela curva atual (60 × nível), chegar ao 8 pede 1.680 de XP.
- **Co-op:** basta quem toca o altar ter o nível; os outros podem entrar na luta. Para quem entra no mundo depois, ver a dúvida sobre XP de alcance em §7.
- **O desafio de verdade vem do nível do chefe**, não só da trava: o guardião e os monstros do nordeste têm nível alto (§3.3), então chegar lá cedo já é perigoso.

### 3.3 Nível dos monstros (proposta)

Hoje cada inimigo tem números fixos (`GameData.ENEMIES`) e só aumenta de vida com o número de jogadores. Proposta: cada inimigo ganha um **nível vindo da região onde nasce**, e os números base continuam os mesmos.

| Região | Distância da fogueira | Nível dos monstros |
|---|---|---|
| Clareira e pomar | até ~40 m | 1–3 |
| Floresta, rio, bosque | 40–80 m | 3–5 |
| Ruínas do Marco, caverna funda, lagoa | 80–110 m | 5–7 |
| Nordeste, perto do Vigia | > 110 m | 8–10 |
| **Guardião da Terra** | — | **10** (chefe) |

- **Fórmula inicial (a balancear):** vida × (1 + 0,15 × (nível − 1)), dano × (1 + 0,08 × (nível − 1)), XP × (1 + 0,2 × (nível − 1)). Somada à escala por jogador que já existe.
- **Diferença de nível:** monstro 3 ou mais níveis abaixo do grupo dá metade da XP; 3 ou mais acima recebe uma caveira ao lado do nível na barra de vida.
- **À noite e nas incursões:** as criaturas das fendas usam o nível do grupo (média, sem passar do teto da região onde está a base). Assim as noites continuam difíceis sem ficarem impossíveis.
- **Exibição:** “Nv 5” ao lado do nome na barra de vida (`LowPoly.health_bar`), com cor por diferença: cinza (fácil), branco (igual), laranja (+2) e vermelho (+3 ou mais).
- **Onde mexer:** o nível é calculado pelo anfitrião ao criar o inimigo (`_spawn_creature`), guardado no inimigo e aplicado em `enemy.gd` onde a vida já é escalada. Nenhuma tabela de inimigos é reescrita.
- **Teto de nível:** 40 (§3.3.1).

### 3.3.1 Nível máximo 40 (decidido em 10/12/2026)

O jogo será relativamente longo, e o teto foi fixado em **40**. Mesmo assim, **o teto e as faixas ficam em dados** (`MAX_LEVEL` e uma tabela de faixas por capítulo), e cada capítulo novo pode subir o teto sem quebrar saves, porque o nível é calculado a partir da XP.

| Teto | Terra | Ar | Fogo | Água | Ruínas / final |
|---|---|---|---|---|---|
| 20 | 1–8 | 8–12 | 12–16 | 16–20 | 20 |
| **40 (decidido)** | 1–10 | 10–18 | 18–26 | 26–34 | 34–40 |

Com teto 40, o nível mínimo do Guardião da Terra é 8 e os monstros do nordeste ficam no nível 8–10. A curva de XP precisa ser revista (60 × nível até o 40 pede 46.800 de XP): sugestão de crescer mais devagar depois do 10 e dar mais XP por missão de campanha.

**Ligação com a lore:** cada núcleo libertado abre uma fileira nova da árvore (“a energia do guardião desperta em vocês”). O nível dá os pontos e o capítulo libera onde gastá-los, então ninguém fica com a árvore cheia cedo.

Análise original (calculada para o teto 20; a decisão final está em §3.3.2). O que isso muda no código atual (`scripts/game/talents.gd`):

- **Experiência:** com a curva atual (60 × nível), ir do 1 ao 10 pede 2.700 de XP e ir do 1 ao 20 pede 11.400. A XP maior dos monstros de nível alto (§3.3) compensa parte disso. Sugestão: manter 60 × nível e ajustar depois de jogar.
- **A árvore não aguenta 20 pontos como está.** Cada classe tem 15 poderes. Somando os graus que ainda dá para comprar depois de escolher a subclasse, cabem **17 a 18 pontos** (Arcanista 17, os outros 18). No nível ~18 a árvore estaria cheia e os últimos pontos sobrariam. Além disso, sobrando pontos, todo mundo pega quase tudo das fileiras 1–2 dos três ramos, e as subclasses ficam parecidas.
- **Hoje o nível não dá atributos:** só dá pontos. Se os monstros ganham vida e dano por nível (§3.3), o herói também precisa crescer, senão a diferença fica toda no equipamento.

Proposta para fechar com o Léo:

| Opção | Como funciona | Custo de design |
|---|---|---|
| **A (recomendada)** | 1 ponto por nível até o 10; do 11 ao 20, 1 ponto a cada 2 níveis (**15 pontos** no total, abaixo dos 17–18 que cabem). Duas fileiras novas **só da subclasse**: fileira 6 no nível 14 e fileira 7 (poder máximo) no nível 20. Atributos sobem um pouco por nível (por exemplo +4% de vida por nível). | 2 poderes novos por subclasse = 24 poderes (12 subclasses) |
| B | 1 ponto por nível (20 no total) e três fileiras novas (13/16/20) em todos os ramos | ~36 poderes novos; risco de todos pegarem tudo |
| C | Manter 10 pontos e usar os níveis 11–20 só para atributos e liberar regiões e receitas | Nenhum poder novo; a progressão fica sem graça depois do 10 |

Testes afetados: `tests/talents_smoke.gd` já lê `Talents.MAX_LEVEL`, então continua válido. Saves antigos não quebram: o nível é calculado a partir da XP salva, e quem estava no 10 com XP sobrando sobe na hora.

### 3.3.2 Árvore até o 40: uma fileira por núcleo (decidido em 10/12/2026)

Uma fileira nova só abre quando **duas condições** estão cumpridas: o personagem tem o nível e o grupo já libertou o guardião daquele capítulo (estado `cores` do mundo, §4).

| Fileira | Nível | Exige | Momento da campanha |
|---|---|---|---|
| 1–5 (atuais) | 1, 3, 5, 7, 10 | — | Capítulo da Terra |
| 6 | 12 | Núcleo da Terra | Começo do Ar |
| 7 | 20 | Núcleo do Ar | Começo do Fogo |
| 8 | 28 | Núcleo do Fogo | Começo da Água |
| 9 | 36 | Núcleo da Água | Ruínas |
| 10 (poder supremo) | 40 | Final da campanha | Pós-final |

- **Só da subclasse:** as fileiras 6–10 seguem a regra atual (escolhida a subclasse, as fileiras de cima dos outros ramos fecham). Cada fileira nova tem **1 poder por subclasse** (até 2 graus), ou seja, 12 poderes por capítulo, desenhados junto com o capítulo e não todos de uma vez.
- **Pontos:** 1 por nível até o 10 e depois 1 a cada 2 níveis → **25 pontos no nível 40**. A árvore passa a aceitar até ~28 (18 de hoje + 5 fileiras × 2 graus), então ainda é preciso escolher.
- **Tema do núcleo:** cada fileira pode ter o sabor do elemento libertado (Terra: resistência e controle; Ar: mobilidade; Fogo: dano contínuo; Água: cura e controle), sempre dentro da identidade da subclasse e sem usar vermelho/roxo nos efeitos dos jogadores.
- **Co-op e saves:** os núcleos são do mundo, então quem entra num mundo avançado tem as fileiras abertas assim que atinge o nível. Os talentos continuam salvos por personagem. Em um mundo sem a chave `campaign`, só as fileiras 1–5 aparecem (igual a hoje).
- **Na janela de poderes (`P`):** a fileira fechada mostra o nível e o núcleo que faltam, por exemplo “Nv 12 · Núcleo da Terra”.
- **Código:** `ROW_LEVELS` ganha as fileiras novas e uma tabela `ROW_CORES` (fileira → núcleo). A validação de `request_learn` passa a consultar o estado da campanha no anfitrião; a janela consulta o estado sincronizado.

### 3.3.3 Curva de XP e atributos por nível (aprovado em 10/12/2026 como ponto de partida)

- **XP:** mantém 60 × nível até o 10 (2.700 no total, como hoje). Depois, 600 + 30 × (nível − 10) por nível. Chegar ao 40 pede ~33.750 de XP no total. Missões da campanha dão XP fixa (por exemplo 10% do nível atual por missão, e 50% ao libertar um guardião), para a história andar junto com o nível.
- **Atributos:** a cada nível, +3% de vida máxima e +2% de dano (no 40: +117% de vida e +78% de dano). O resto do poder vem do equipamento e da árvore.
- **Monstros:** a fórmula de §3.3 (+15% de vida e +8% de dano por nível) cresce mais rápido que o herói de propósito, porque o equipamento cobre a diferença. Revisar depois de testar a Terra jogando.

### 3.4 Luta e recompensa

- **Encontro:** um novo `EarthShrine` copiando o padrão de `waystone_ruins.gd` (estágios, `snapshot`/`restore`, `send_to`, reset se o grupo sair da arena, checkpoint). Melhor extrair o que é comum do que duplicar 400 linhas, mas só se a extração for pequena.
- **Chefe:** entrada `earth_guardian` em `GameData.ENEMIES` com `"boss": true`, `"encounter": "earth"`, ataques nas formas que já existem (círculo, cone, linha e `rupture`). Mecânica nova mínima sugerida: pilares de pedra que ele levanta e que bloqueiam/servem de cobertura. Pode ficar para uma segunda versão.
- **Libertação:** ao chegar a 0 de vida, o guardião não usa `boss_death`: ajoelha, perde o tom roxo e vira pedra com musgo e brilho verde. O efeito novo pode sair de `pixel_fx.gd` (`RECIPES`).
- **Núcleo da Terra (proposta de efeito, a balancear):** colocado na fogueira, dá +vida máxima à fogueira e um raio maior de cura passiva no refúgio, e libera uma receita de nível 2/3 (por exemplo, a mesa arcana prevista no doc de progressão). Nenhum bônus exclusivo de classe.

## 4. Estado persistente e multiplayer

Nó novo `Campaign` filho do `GameDirector` (como `Survival`), com autoridade do anfitrião:

```gdscript
# chave "campaign" no save (opcional; mundos antigos começam no padrão)
{
  "chapter": "earth",           # earth, air, fire, water, ruins, epilogue
  "step": 3,                    # índice da missão do capítulo
  "flags": {"read_rupture": true, "met_scholar": true},
  "guardians": {"earth": "freed"},   # sealed | awake | freed (um por elemento)
  "cores": {"earth": "hearth"},      # onde está cada núcleo: "" | "party" | "hearth" | "scholar"
}
```

- **Compatível:** `WorldSave.VERSION` continua 1. `restore` usa `.get` com valor padrão e valida tipos como `waystone_ruins.restore`. `boss_defeated` fica intacto para o Troll.
- **Autoridade:** só o anfitrião avança `step`, marca `flags` e resolve guardiões. Pedidos `talk`/`reach`/`flag` chegam por RPC `any_peer` e são validados por distância e estado, como em `use_focus`.
- **Sincronização:** `send_to(peer)` na entrada e `_sync_state` confiável quando muda, como nas ruínas. Os objetivos continuam sendo calculados em cada máquina a partir do estado sincronizado.
- **Progresso do grupo:** a campanha é do mundo, não do personagem. Quem entra depois já vê o capítulo atual.
- **Falas:** quem conversa dispara; todo o grupo vê a fala num painel curto do `ui_kit`, com 3 a 5 linhas e sem escolhas, e a última fala fica numa aba **Diário** do menu (aba nova ao lado de Objetivos).
- **Quatro guardiões:** o mesmo dicionário serve para os quatro; não é preciso outro booleano por chefe.

## 5. Protótipo mínimo jogável (ordem sugerida)

**Idioma (decidido em 10/12/2026):** por enquanto o conteúdo novo da campanha (falas, missões, pistas, poderes) é escrito **só em português**. O inglês fica para depois, num passe único de tradução. A correção da exibição PT/EN das falas e do objetivo das ruínas (§1) também fica para esse passe.

1. ✅ `Campaign` + chave no save + teste `campaign_smoke.gd` (feito em 10/12/2026: `scripts/game/campaign.gd`, criado pelo `GameDirector`; o envio pela rede entre duas máquinas ainda não foi testado com dois processos).
2. ✅ Missões 0–3 e 5 (feito em 10/12/2026: `Campaign.MISSIONS`, avanço em `GameDirector._advance_campaign`, tipos novos `waystone` e `flag`; a missão 4, Vozes da Vila, fica marcada `pending` e é pulada até o passo 3). Enquanto há missão, ela substitui `EXPLORATION_GOALS` no HUD; depois da última, a lista antiga volta. As Ruínas do Marco viraram missão do capítulo.
3. Tipo `talk` + painel de fala + Ancião e Estudioso na vila (M4).
4. Nível dos monstros por região + exibição na barra + teto de nível 40, curva de XP e atributos por nível (§3.3), com teste de escala e de XP.
5. Pistas, passagem escondida no Vigia e trava de nível no altar (M6a–6b, §3.1–3.2).
6. `EarthShrine` + `earth_guardian` + libertação (M7).
7. Núcleo na fogueira, efeito no refúgio e fileira 6 da árvore (M8, §3.3.2).

Cada etapa fica jogável sozinha. Nada exige animação nova, mapa grande ou cutscene.

## 6. Assets estritamente necessários

| Item | Mínimo para o protótipo | Ideal depois |
|---|---|---|
| Guardião da Terra | Reaproveitar `_waystone_sentinel` de `enemy_models.gd`, maior e em tons de pedra e musgo | Modelo próprio |
| Ancião e Estudioso | Folhas de sprite em 8 direções (`assets/npcs/sprites/`). Temporário: reutilizar `shopkeeper`/`blacksmith` com outra cor | Folhas próprias |
| Santuário da Terra | Peças low-poly já usadas nas ruínas e na caverna | — |
| Passagem escondida e pedras corrompidas | Rocha da borda com uma fenda; pedra com veios roxos (material novo, sem modelo novo) | — |
| Nível na barra de vida | Texto “Nv X” no `Label3D`/barra existente | Ícone de caveira |
| Núcleo da Terra | Ícone em `item_icons.gd` e um brilho na fogueira | — |
| Efeito de libertação | Uma receita nova em `pixel_fx.gd` | — |

## 7. Dúvidas para fechar antes de implementar

1. ~~Arena do Guardião~~ → **decidido:** longe do acampamento, escondida atrás do Vigia (nordeste), com nível mínimo 8 (§3).
1b. ~~Teto de nível~~ → **decidido: 40**, com faixas por capítulo (§3.3.1). Árvore: **uma fileira por núcleo** (§3.3.2). Curva de XP e atributos por nível aprovados como ponto de partida (§3.3.3); ajustar depois de jogar.
1c. **Quem entra depois:** um personagem novo num mundo avançado começa no nível 1. Ele ganha XP extra até alcançar o grupo, ou começa num nível mínimo do capítulo?
1d. **Fórmula de nível dos monstros:** os percentuais de §3.3 servem de ponto de partida?
2. **Campanha × lista atual:** a campanha substitui `EXPLORATION_GOALS` no HUD enquanto houver capítulo ativo (recomendado) ou aparece como uma segunda trilha?
3. **Ruínas do Marco:** viram missão obrigatória do capítulo (recomendado: já são o melhor gancho da Ruptura) ou continuam opcionais?
4. **Estudioso:** nome e onde ele fica (no lugar da Taverneira ou num lugar próprio)? Ele já aparece suspeito no capítulo 1 ou só simpático?
5. **Efeito do núcleo:** melhoria da fogueira/refúgio, receita nova ou as duas?
6. **Falas por classe:** vale ter 1 fala extra por classe nas missões-chave (Runa nas fendas, Haldor no santuário, Sigrid nos rastros, Bjorn no veio doente), sem bloquear nada?
7. **Nome do mundo e da região da Terra** (hoje só “Ermo”).
