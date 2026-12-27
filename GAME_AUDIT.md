# Ecos do Ermo — Auditoria do jogo

Auditoria técnica, de gameplay e visual feita em 13/12/2026 sobre a cópia de trabalho atual (commit `5ab6a44` mais as mudanças locais ainda sem commit: contorno nas sprites, troll e lobo mecânico maiores, mobs novos e efeitos). **Nenhum código foi alterado nesta etapa.** Este documento existe para decidir, junto com o Léo, o que corrigir primeiro.

Como cada ponto foi verificado:

- **Código:** leitura dos sistemas centrais (`game_director.gd`, `player_controller.gd`, `enemy.gd`, `sprite_hero_visual.gd`, `sprite_enemy_visual.gd`, `character_avatar.gd`, `game_hud.gd`, `survival.gd`, `campaign.gd`, `network_manager.gd`, cenas `main.tscn`, `player.tscn`, `enemy.tscn`).
- **Testes:** a suíte inteira foi rodada (resultado na seção 10). Um teste só conta como aprovado com código de saída 0 e sem `SCRIPT ERROR`.
- **Imagem:** capturas recentes de `docs/art/` (dia, noite, combate, mochila, câmera de ombro).
- **O que não foi verificado:** partida real com 2 a 4 computadores em rede e uma sessão longa jogada à mão. Os pontos que dependem disso estão marcados como **"a confirmar em janela/rede"**.

---

## 1. Resumo para decisão

O jogo tem uma base técnica sólida para um protótipo avançado: servidor autoritativo para combate, avisos no chão antes de todo golpe inimigo, esquiva com invulnerabilidade, árvore de talentos completa para as 4 classes, salvamento do mundo, campanha com 6 missões e uma interface escura coerente (`ui_theme.gd` + `ui_kit.gd`). Quase todos os testes passam.

O que ainda faz o jogo **parecer protótipo** não é falta de sistemas, e sim o acabamento entre eles:

1. **Inimigos somem ao morrer** (um "puf" de partículas e o nó é apagado). Não há animação de morte, e os heróis caídos usam a pose de **sentar**.
2. **Golpes não mexem nos inimigos.** Não há atordoamento: um inimigo no meio do ataque nunca é interrompido, e o empurrão só vale enquanto ele persegue.
3. **Três estilos de arte na mesma tela:** heróis pintados em alta resolução (204 px de altura, filtro suave), inimigos em pixel art de baixa resolução (34–160 px, filtro "nearest") e cenário low-poly de faces chapadas. A aranha e a Sentinela ainda são modelos 3D procedurais.
4. **O mundo é claro, saturado e alegre**, o oposto da "fantasia sombria" pedida. A noite é azul-esverdeada e confortável, não ameaçadora.
5. **Controles de movimento relativos ao cursor:** com a mira livre, `W` anda *na direção do mouse* e `A/D` andam em círculo em volta dele. Num isométrico, o jogador espera `W` = para cima na tela.
6. **Textos quebrados:** o banner central mostra a legenda em inglês com o jogo em português ("Day 1 — The Clearing", "was destroyed!") e frases montadas erradas ("Baú foi destruída!").
7. **Dois monstros usam só metade do repertório:** a gosma e o olho alado nunca fazem o segundo ataque, por causa da regra de escolha de ataque da IA nova. É isso que derruba o `slime_smoke`.
8. **Atalhos de depuração ativos no jogo final:** F6, F7 e F8 trocam o visual do herói entre quatro sistemas diferentes no meio da partida.

Não encontrei nenhum problema que **impeça** jogar (P0 de verdade): ver a seção 4.

---

## 2. Arquitetura e organização

### 2.1 Mapa dos sistemas

| Camada | Onde | Papel | Tamanho |
|---|---|---|---|
| Rede | `scripts/multiplayer/network_manager.gd` (autoload) | ENet, até 4 jogadores, registro e identificador por computador | 237 linhas |
| Diretor | `scripts/game/game_director.gd` | relógio dia/noite, ondas, coleta, estoque, construção, fabricação, combate (resolução de golpes e projéteis), torres, armadilhas, bosques, talentos, campanha, salvamento, sincronização | **2.505 linhas** |
| Dados | `game_data.gd`, `talents.gd`, `rpg_random.gd`, `campaign.gd` | números do jogo, árvores, sorteios, missões | ~1.300 linhas |
| Jogador | `player_controller.gd` | movimento, mira, ataques, esquiva, interação, dano recebido | **1.547 linhas** |
| Visual do herói | `character_avatar.gd` → `sprite_hero_visual.gd` (oficial) / `modular_hero_visual.gd` / `guardian_visual.gd` / avatar procedural | escolha e animação do visual | ~2.860 linhas somadas |
| Inimigos | `enemy.gd`, `sprite_enemy_visual.gd`, `enemy_models.gd` | IA, ataques, visual | ~1.300 linhas |
| Mundo | `frontier.gd`, `wilds.gd`, `wild_places.gd`, `world_terrain.gd`, `forest_*`, `woodland*`, `village*`, `waystone_ruins.gd`… | gera o mapa inteiro por código ao abrir a cena | ~6.000 linhas |
| Interface | `game_hud.gd`, `inventory_panel.gd`, `craft_menu.gd`, `build_mode.gd`, `talent_window.gd`, `hero_select.gd`, `multiplayer_hud.gd`, `ui_kit.gd`, `ui_theme.gd` | HUD, menus, sistema de design | ~5.000 linhas |

**Modelo de rede:** o anfitrião decide combate, inimigos, estoque, construção e campanha. Cada cliente é dono da posição e da vida do próprio herói (`MultiplayerSynchronizer` com `position`, `velocity`, `health`) e decide sozinho se a esquiva evitou o golpe (`_receive_hit`). Para um coop entre amigos isso é aceitável e dá controle sem atraso. Não serve para jogo competitivo, e não precisa servir.

### 2.2 Estado real de cada funcionalidade

| Funcionalidade | README diz | Estado verificado |
|---|---|---|
| Host/entrar até 4 jogadores | pronto | **Funciona.** Testado com 4 processos pela sessão anterior. Sem suavização própria das posições remotas (ver P2-09). |
| Movimento 8 direções, pulo, esquiva | pronto | **Funciona.** WASD relativo ao cursor no modo de mira livre (P1-04). |
| Combo de 3 golpes, especial, técnica | pronto | **Funciona.** O dano corpo a corpo é aplicado no clique, não no quadro do impacto. Os projéteis decidem o alvo no disparo (P1-06). |
| Avisos no chão dos inimigos | pronto | **Funciona** e é o ponto mais forte do combate. |
| IA dos inimigos (matilha, flanco, kite) | pronto | **Funciona**, mas gosma e olho alado nunca usam o 2º ataque (P1-01). Sem atordoamento (P1-05). |
| Coleta, mineração, ferramentas por nível | pronto | **Funciona** (`frontier_smoke`, `exploration_smoke`). |
| Construção livre com bancada por perto | pronto | **Funciona** (`build_view_smoke`, `combat_builder_smoke`). |
| Fabricação, forja, alquimia, comida | pronto | **Funciona.** `food_smoke` falhou 1 checagem (ver seção 10). |
| Fome, frutas, poções, veneno, bandagem | pronto | **Funciona.** Fruta e poção ficam com o herói, o resto da comida fica no estoque do grupo. Mistura confusa (P2-05). |
| Talentos das 4 classes, subclasse, refazer | pronto | **Funciona** (`talents_smoke`, `trees_smoke`). Nível máximo 10 no código, 40 no plano da campanha (P3-01). |
| Campanha capítulo I | missões 0, 1, 2, 3 e 5 | **Funciona.** A missão 4 ("Vozes da Vila") é pulada sozinha porque está marcada como pendente. Depois da missão 5 o HUD volta para a lista antiga de objetivos de exploração. |
| Ruínas do Marco + Sentinela | pronto | **Funciona** (`waystone_smoke`). A Sentinela ainda é modelo 3D procedural (P1-08). |
| Salvamento do mundo | pronto | **Funciona** (`save_smoke`). Um save com versão diferente é descartado inteiro (P2-11). |
| Vila, NPCs, cachorro | parcial | Ferreiro, mascate e cachorro existem. As falas são frases soltas sobre a cabeça. |
| Inglês | "PT / EN" em todo texto | Por decisão atual, só português. Ainda há inglês vazando no banner (P1-02). |

### 2.3 Sistemas duplicados, abandonados ou em conflito

| # | O quê | Situação | Recomendação |
|---|---|---|---|
| D1 | **Quatro visuais de herói**: sprite pintado (oficial), herói modular GLB, piloto KayKit do Guardião e avatar procedural | O oficial é o sprite (`ASSETS_NEEDED.md`). Os outros três continuam carregados no código e respondem a F6/F7/F8 em qualquer partida. `project.godot` ainda diz `visual/modular_hero=true`. | Desligar os atalhos fora de build de depuração (P1-07). Depois, numa conversa com o Léo, decidir se os três legados saem do jogo (ficam no histórico do git). |
| D2 | **Dois criadores de personagem**: `hero_select.gd` (em uso) e `character_creator.gd` (1.243 linhas, escondido na cena, ainda guarda o perfil enviado ao servidor) | O antigo não é mais visto, mas a escolha do herói passa por ele. | Mover o perfil para `hero_select`/`NetworkManager` e tirar o criador antigo da cena. Mudança estrutural: discutir antes. |
| D3 | **Dois modos de jogo**: "clássico" (plano por dias `DAYS`, incursão diária, Troll no dia 3) e "expedição" (padrão, campanha) | O clássico não é mais jogado, mas o banner do dia 1 ainda usa o título dele ("Dia 1 — A Clareira"). | Decidir se o clássico vira um modo "Sobrevivência" oficial ou sai. Enquanto isso, o banner deve usar o título da missão. |
| D4 | **Dois sistemas de objetivos**: missões da campanha e `EXPLORATION_GOALS` | O segundo só aparece quando a campanha acaba, repetindo metas já feitas. | Transformar as metas de exploração em missões do capítulo I ou numa lista de "metas livres" separada. |
| D5 | **Inimigos em sprite e em modelo procedural** (`enemy_models.gd`) | Aranha e Sentinela ainda são low-poly 3D, ao lado de lobos e goblins em sprite. | Registrar as folhas que faltam (P1-08). Não improvisar substituto. |
| D6 | **Duas vinhetas**: `PostFx` (shader) e o `ColorRect` vermelho do HUD | Não conflitam (a do HUD é o aviso de dano), mas escurecem a borda duas vezes quando o herói apanha. | Rever junto com o pós-processamento (P1-09). |

---

## 3. Performance e gargalos

| # | Onde | O que acontece | Impacto | Verificado |
|---|---|---|---|---|
| F1 | Carga do mundo (`main.tscn`) | <<CARGA>> | O jogador olha uma janela parada antes de ver o menu. Cada teste leva ~20 s por isso. | medido (seção 10) |
| F2 | `_sync_state` do diretor | Manda o dicionário inteiro (estoque, **todas as construções**, equipamentos, buffs) por RPC confiável até ~7 vezes por segundo sempre que algo muda. `_apply_state_visuals` percorre todas as construções a cada pacote. | Cresce com a base. Com 100 peças, cada pancada numa parede reenvia tudo. | código |
| F3 | `enemy.gd` `_physics_process` | Separação da matilha chama `get_nodes_in_group("enemies")` por inimigo a cada quadro físico (O(n²) + uma lista nova por inimigo). | Baixo com 10 inimigos; sobe na incursão com fendas abertas. | código |
| F4 | `game_hud.gd` `_process` | `evaluate_objectives()` e uma chave de texto com `str(list)` montadas **a cada quadro**, além de `_check_objectives()` a 60 Hz no anfitrião. | Pequeno, mas gasto contínuo sem motivo. Basta reagir a `state_changed`. | código |
| F5 | `shaders/post_look.gdshader` | Desfoque de 9 amostras com mipmap da tela inteira, a cada quadro, no renderizador Compatibility. | Custo em placas fracas. | código |
| F6 | Tochas construídas | Cada tocha é uma `OmniLight3D`. No Compatibility há limite de luzes por objeto. | Uma base com muitas tochas pode perder luz em alguns objetos e pesar. | código, **a confirmar em janela** |
| F7 | Folhas de caminhada pintadas | `*_walk.png` passaram de ~350 KB para ~2 MB cada (3168×1440). | ~20 MB de memória de vídeo só em caminhadas sem compressão. | arquivo |

---

## 4. P0 — impedem jogar corretamente

Nenhum problema encontrado impede jogar. Os candidatos foram descartados assim:

- `slime_smoke` falha, mas o defeito é de comportamento (a gosma não pula). O jogo continua jogável: entrou em P1-01.
- `food_smoke` falhou numa checagem de valor exato de fome; ver seção 10.
- A partida real com 2 a 4 computadores não foi testada nesta auditoria. Se aparecer dessincronização ali, ela entra aqui.

---

## 5. P1 — prejudicam diretamente a experiência

### P1-01 · Gosma e olho alado quase nunca usam o segundo ataque
- **Sistema:** IA dos inimigos, `scripts/enemies/enemy.gd` `_choose_attack`.
- **Problema:** quando o ataque da vez está fora de alcance, a IA usa qualquer outro que alcance. A gosma (cuspe 4,6 m; pulo 3,3 m) a 4 m cospe, avança o índice, vê o pulo fora de alcance e cospe de novo, sem parar. Ela só pula se o herói chegar a menos de 3,3 m. O olho alado se afasta até 4,8 m, e o mergulho só dispara a 4,2 m. Entrou no commit `5ab6a44` ("smarter enemy AI").
- **Consequência:** dois monstros ficam repetitivos e fáceis. Contra Arcanista, Patrulheiro e Druida, que lutam de longe, o pulo da gosma (com folha `jump` própria) praticamente nunca aparece. `slime_smoke` falha.
- **Solução:** o ataque oportunista não pode repetir o último ataque usado; sem outro ataque disponível, o monstro se aproxima até o alcance do ataque da vez. O olho alado precisa de um ajuste de dados (alcance do mergulho ≥ distância mantida, ou parar de manter distância quando o mergulho é o próximo).
- **Complexidade:** baixa. **Dependências:** nenhuma. Rodar `slime_smoke`, `zoifly_smoke` e os demais testes de monstros com janela.

### P1-02 · Banner com legenda em inglês e frases montadas erradas
- **Sistema:** `scripts/ui/game_hud.gd` `_on_event`; textos em `game_director.gd`.
- **Problema:** o banner divide o texto em `" / "` e usa a 2ª metade como subtítulo. Nos avisos bilíngues, essa metade é a tradução inglesa: "Dia 1 — A Clareira / **Day 1 — The Clearing**". Na campanha, a mesma barra separa título e fala. Além disso, `"%s foi destruída! / was destroyed!"` diz "Baú foi destruída!" e mostra "was destroyed!" como subtítulo.
- **Consequência:** inglês na tela de um jogo que, por ora, é só em português. Frases erradas passam descuido.
- **Solução:** o banner escolhe o idioma ativo com `PairTranslation.pick` e recebe o subtítulo por um separador próprio (por exemplo, `\n`). Corrigir os textos montados para concordar com o nome da peça ("A tocha foi destruída", "O baú foi destruído"). Usar o título da missão no banner do dia em vez do plano do modo clássico.
- **Complexidade:** baixa. **Dependências:** nenhuma. Não mexe em rede (o texto continua igual no RPC).

### P1-03 · Inimigos somem ao morrer; herói caído "senta"
- **Sistema:** `enemy.gd` `take_damage` → `queue_free()` imediato; `sprite_hero_visual.gd` (`fallen` → pose `sit`).
- **Problema:** não há folhas de morte nem de "derrubado". O inimigo desaparece no mesmo quadro do golpe final, e o herói caído aparece sentado.
- **Consequência:** o golpe final não tem peso, que é o momento mais importante do combate. Um aliado caído parece descansando.
- **Solução (código, sem arte nova):** cada cliente recebe o evento de morte que já existe (`_fx_pixel` "enemy_death") e monta um "corpo" visual passageiro com a própria sprite do inimigo: piscar branco, cair de lado, afundar e sumir em ~0,6 s. O nó de rede continua sendo apagado na hora, então o contrato de rede não muda. Para o herói caído, deitar a sprite de lado com uma cor apagada enquanto a pose própria não existe.
- **Dependência de arte (registrar, não improvisar):** folhas `death` para os 8 inimigos em sprite e `downed` para os 4 heróis.
- **Complexidade:** média. **Dependências:** P1-08 para aranha e Sentinela.

### P1-04 · WASD relativo ao cursor no modo de mira livre
- **Sistema:** `player_controller.gd` `_get_move_direction` (`_mouse_move_forward`), commit `5ab6a44`.
- **Problema:** no modo de câmera de cima com mira livre, `W` anda em direção ao cursor, `S` se afasta (com velocidade de recuo 0,72) e `A/D` andam em círculo em volta da mira. Mover o mouse muda para onde as teclas levam.
- **Consequência:** fugir de um aviso no chão exige pensar em relação à mira, não à tela. Em ARPG isométrico (Diablo, Hades, Path of Exile), `W` é sempre "para cima na tela" e o mouse só mira. Isso é a maior perda de precisão nos controles.
- **Solução recomendada:** WASD relativo à câmera (função `_get_camera_relative_direction`, que já existe) e o mouse só mira, mantendo o recuo mais lento e as animações de andar de costas/de lado. Se o Léo quiser manter o modo atual, ele vira uma opção nas configurações.
- **Complexidade:** baixa no código; **é decisão de design**. **Dependências:** testar em janela real (memória do projeto).

### P1-05 · Golpes não interrompem nem empurram inimigos em ataque
- **Sistema:** `enemy.gd` `take_damage` (empurrão só em `state == "chase"`), sem estado de atordoamento.
- **Problema:** não existe "stagger". O 3º golpe do Guardião (empurrão 3) e o orbe do Arcanista não mudam nada num inimigo que está preparando o ataque. Só a cor pisca, e a pose `hit` existe apenas para lobo, goblin e raposa-escorpião.
- **Consequência:** o combate parece "bater em saco de areia". O herói não sente que controla o ritmo.
- **Solução:** resistência simples por inimigo (`poise`): golpes fortes (finalizador do combo, crítico, especial) acumulam e, ao passar do limite, interrompem a preparação (cancela o aviso) com um atordoamento curto (0,3–0,5 s). Chefes têm resistência alta. Um pequeno tremor da sprite em qualquer acerto.
- **Complexidade:** média. **Dependências:** balanceamento com o Léo; folhas `hit` para os inimigos que não têm (registrar).

### P1-06 · Dano no clique e projéteis "teleguiados"
- **Sistema:** `game_director.gd` `resolve_attack`.
- **Problema:** o golpe corpo a corpo acerta no instante do pedido, antes do quadro de impacto da animação. Os projéteis escolhem os alvos no disparo por raio e o dano chega depois: um lobo que sai da linha ainda é atingido, e um que entra na frente não é.
- **Consequência:** acertos que "não deviam" e erros que "deviam acertar", que o jogador percebe como imprecisão.
- **Solução:** atrasar o dano corpo a corpo para o quadro de impacto (~40% do tempo do passo) e, para projéteis, refazer o teste de colisão ao longo do caminho no momento da chegada (o projétil vira um segmento que avança no anfitrião).
- **Complexidade:** média. **Dependências:** mexe no ritmo do combate; testar com os testes de combate e em janela.

### P1-07 · Atalhos de depuração ativos no jogo
- **Sistema:** `character_avatar.gd` `_unhandled_key_input` (F6, F7, F8), `project.godot` (`visual/modular_hero=true`).
- **Problema:** qualquer jogador que aperte F6/F7/F8 troca o herói para o modelo 3D procedural ou para o piloto KayKit no meio da partida, só na tela dele.
- **Consequência:** o jogo "quebra" visualmente com uma tecla, e o resultado parece arte errada.
- **Solução:** só aceitar esses atalhos com `OS.is_debug_build()` **e** uma configuração `ecos_do_ermo/debug/visual_toggles`, desligada por padrão. Não remove nenhum sistema.
- **Complexidade:** baixa. **Dependências:** nenhuma.

### P1-08 · Três estilos de arte na mesma cena
- **Sistema:** `sprite_hero_visual.gd` (pintado, filtro linear, ~115 px por metro), `sprite_enemy_visual.gd` (pixel art, filtro nearest, ~40 px por metro), `enemy_models.gd` (aranha e Sentinela low-poly), props low-poly de faces chapadas.
- **Problema:** o herói é desenhado com quase 3 vezes a resolução dos inimigos e com outro filtro. A aranha e a Sentinela são modelos 3D numa cena de sprites.
- **Consequência:** a tela parece montada com peças de jogos diferentes. Esse é o maior sinal visual de protótipo.
- **Solução:** escolher **um** padrão para personagens (o pintado dos heróis é o mais bonito e já é o oficial) e refazer as folhas dos inimigos no mesmo padrão, na mesma câmera de 40°, com o mesmo contorno. Até lá, não trocar por imagens genéricas: registrar a dependência.
- **Dependência de arte:** folhas pintadas de lobo, goblin, gosma, mago esqueleto, troll, lobo mecânico, olho alado e raposa-escorpião, mais aranha e Sentinela do zero.
- **Complexidade:** alta (arte). **Dependências:** decisão de estilo com o Léo.

### P1-09 · O ambiente não é "fantasia sombria"
- **Sistema:** `day_night_lighting.gd` (`KEYS`), `Environment` de `main.tscn`, paletas de `woodland.gd`/`stylized_nature.gd`, `post_look.gdshader`.
- **Problema:** o dia é verde-limão saturado (`adjustment_saturation = 1.14`, `contrast` 1.09), com flores rosas e brancas e céu sem nuvens. A noite é azul-petróleo uniforme. O desfoque nas faixas de cima e de baixo esconde justamente a área de onde os inimigos chegam na câmera de cima.
- **Consequência:** o tom é de "aconchegante"; o Ermo não assusta. O desfoque atrapalha a leitura do combate.
- **Solução (sem trocar assets):** grade de cor por região e hora, com menos saturação, verdes mais oliva, sombras frias e neblina baixa no fim da tarde; noite mais escura com luz quente só nas fontes (fogueira, tochas, runas); reduzir o desfoque a um mínimo ou ligá-lo só fora do combate. Fazer em pares de capturas antes/depois para o Léo aprovar.
- **Complexidade:** média. **Dependências:** aprovação visual.

### P1-10 · Câmera fora do ângulo para o qual a arte foi desenhada
- **Sistema:** `isometric_camera.gd` (`topdown_pitch_deg = 48`, inclinação de −26° a +22°, ou seja, de 22° a 70°).
- **Problema:** a direção de arte e as folhas dos heróis são para 40°. O jogo abre a 48° e deixa inclinar livremente; acima de 40° entra a arte "vista de cima" só para o herói parado.
- **Consequência:** proporções que mudam com a câmera; personagens "deitados" ou "achatados" em ângulos extremos.
- **Solução:** abrir a 40° e limitar a inclinação a uma faixa pequena (por exemplo, 34°–50°), mantendo a câmera de obra e a de ombro como estão.
- **Complexidade:** baixa. **Dependências:** testar em janela real; confere com P1-09.

---

## 6. P2 — melhorias importantes de qualidade

| # | Sistema / arquivo | Problema | Consequência | Solução | Complexidade | Dependências |
|---|---|---|---|---|---|---|
| P2-01 | `sprite_hero_visual.gd` / `sprite_enemy_visual.gd` `_direction_index` | A direção de 8 lados é arredondada sem histerese. | Com a mira no mouse, perto da fronteira entre duas direções a sprite pisca entre elas. **A confirmar em janela.** | Só trocar de direção quando passar ~8° da fronteira. **Em andamento para os heróis na sessão "Estética do game"** (`_motion.column`); falta nos inimigos. | baixa | — |
| P2-02 | `game_director.gd` (2.505 linhas) | O diretor faz quase tudo: relógio, combate, construção, fabricação, talentos, campanha, rede. | Toda mudança mexe no mesmo arquivo, que é o mais arriscado. | Extrair aos poucos, sem mudar o RPC: `CombatResolver` (resolve_attack, special, técnica, projéteis), `BuildService` (placement, dismantle, sites). | alta | testes atuais como rede de segurança |
| P2-03 | `game_director.gd` `_sync_state` | Estado inteiro reenviado a cada mudança (F2). | Rede pesada com base grande. | Mensagens separadas para estrutura (por id), estoque e equipamento. | média | mudança de contrato de rede: testar com 4 processos |
| P2-04 | Carga do mundo (F1) | Mundo gerado por código no `_ready`, sem tela de carregamento. | Janela parada na abertura. | Tela de carregamento mínima primeiro; depois gerar por partes (vários quadros) ou salvar o mundo gerado em cena. | média | — |
| P2-05 | `survival.gd`, `inventory_panel.gd` | Fruta e poções são pessoais; mel, cogumelo, peixe e carne ficam no estoque do grupo. `G` come qualquer um. A mochila mostra "Fruta x0". | O jogador não sabe o que é dele e o que é do grupo. | Mostrar na mochila duas seções claras ("Sua bolsa" / "Estoque do grupo") e esconder itens zerados. | baixa | — |
| P2-06 | `player_controller.gd` `_apply_visual_identity` | O próprio nome ("J1 · Fulano") aparece grande sobre a cabeça, inclusive na câmera de ombro. | Polui a tela e cobre a mira. | Esconder o próprio rótulo (manter para os aliados). | baixa | — |
| P2-07 | `game_director.gd` `_enter_phase("day")` | `collected` zera a cada amanhecer; a missão "Colete madeira 10" perde o progresso se a noite chegar. | Objetivo que regride sem explicação. | Contar a coleta desde o início da missão. | baixa | campanha |
| P2-08 | Testes de monstros (`mecawolf`, `slime`, `troll`, `zoifly`, `scorpion_fox`, `skeleton_mage`, `enemy_calm_idle`) | Esperam `frame_post_draw` sem checar se há tela: em modo headless ficam presos até o tempo limite. | A suíte não roda sozinha; falhas passam despercebidas. | Pular as capturas quando `DisplayServer.get_name() == "headless"` e manter as checagens. | baixa | — |
| P2-09 | `player.tscn`, `enemy.tscn` | Posições remotas aplicadas direto, sem suavização entre pacotes. | Tremor de aliados e inimigos com rede real. **A confirmar em rede.** | Interpolar a posição visual remota (o nó lógico segue o pacote, o visual segue suave). | média | teste com 2 computadores |
| P2-10 | `game_director.gd`, `player_controller.gd` | O anfitrião não confere a cadência de ataque pedida pelo cliente. | Um cliente modificado ataca sem parar. Em coop entre amigos, impacto baixo. | Cadência mínima por passo do combo no anfitrião. | baixa | — |
| P2-11 | `world_save.gd` | Save com versão diferente é descartado inteiro. | Qualquer mudança futura de formato apaga mundos. | Migração por versão (ler a antiga, converter). | média | — |
| P2-12 | `shaders/post_look.gdshader` + vinheta do HUD | Duas vinhetas e desfoque de tela inteira (F5). | Custo e leitura pior. | Juntar numa só passada, desfoque opcional. | baixa | P1-09 |
| P2-13 | `enemy.gd` | Separação O(n²) e listas novas por quadro (F3). | Custo crescente nas incursões. | Lista de inimigos mantida pelo diretor e consulta por vizinhança. | baixa | — |
| P2-14 | `game_hud.gd` `_process` | Objetivos reavaliados a cada quadro (F4). | Gasto contínuo. | Atualizar em `state_changed` e a cada 0,5 s. | baixa | — |
| P2-15 | `sprite_hero_visual.gd` | Corrida a 9 quadros/s fixos, sem acompanhar a velocidade real. | Pés deslizando com bônus de velocidade (Elfo, Andarilho, poções). | Escalar o ritmo pela velocidade como a caminhada já faz. **Em andamento na sessão "Estética do game"** (`sprite_motion.gd`). | baixa | — |
| P2-16 | `tests/progression_smoke.gd` | O teste procura o nó `ModularHero` (visual legado). Como o herói agora é sprite, `_run` para com erro na linha 42 e o teste imprime `PROGRESSION PASS` com código 0 sem ter testado fabricação nem progressão. | Falsa segurança: a progressão está sem teste. | Tirar a checagem dos clipes do Blender (ou pulá-la quando o visual é sprite). O executor da suíte passa a falhar quando houver `SCRIPT ERROR`. | baixa | D1 |

---

## 7. P3 — melhorias futuras e conteúdo novo

| # | Tema | O que falta | Dependências |
|---|---|---|---|
| P3-01 | Progressão | Nível máximo 10 no código; o plano da campanha pede 40 com uma fileira de talentos por núcleo. | design fechado com o Léo |
| P3-02 | Níveis de inimigo por região | Nada no código ainda: todos os inimigos têm números fixos, só escalam com o nº de jogadores. | P3-01 |
| P3-03 | Vila | Ancião, Taverneira, Guarda, Aldeã e Estudioso; conversa de verdade (missão 4 está pendente). | arte dos NPCs, texto |
| P3-04 | Fabricação | Receitas feitas à mão, mesa arcana (nível 3), liberar estações pela fase do refúgio. | design |
| P3-05 | Animações dos heróis | Corrida do Druida, vistas esquerdas da corrida do Haldor, SW do idle da Sigrid, poses de trabalho, `hurt`, `downed`, `death` (ver `docs/ASSETS_NEEDED.md`). | geração de arte |
| P3-06 | Inimigos | Folhas `hit`/`death` para todos; aranha e Sentinela em sprite. | P1-08 |
| P3-07 | Classe Druida | Doma de animais, plantio. | design |
| P3-08 | Legados | Remover avatar procedural, herói modular e piloto KayKit se o Léo confirmar que não voltam (D1, D2). | decisão |

---

## 8. Auditoria de gameplay (visão de jogador experiente)

**Movimento e controles.** A resposta é boa: aceleração alta, buffer de entrada de 0,14 s, tempo de coiote, pulo com altura variável, esquiva que cancela o fim do golpe. O que atrapalha é o WASD seguir o cursor (P1-04). O controle por gamepad está mais coerente que o do teclado, porque o analógico esquerdo segue a câmera.

**Transições de animação.** Herói: parado → caminhada → corrida pela velocidade, rolamento girando sobre o próprio corpo com rastro, aterrissagem com poeira. Faltam dano, queda e morte (P1-03). A corrida não acompanha a velocidade (P2-15), e pode haver troca rápida de direção perto das diagonais (P2-01).

**Corpo a corpo e distância.** Combo de 3 passos com avanço, finalizador giratório, crítico, números de dano. A distância tem mira livre com bloqueio por cenário, o que é ótimo. Os dois problemas de "sensação" são o dano no clique e os projéteis que decidem o alvo no disparo (P1-06).

**Reação e IA dos inimigos.** Ponto forte: aviso no chão para todo golpe, direção travada durante a preparação, janela de punição (+25% de dano na recuperação), matilha que flanqueia e espera a vez (no máximo 2 atacando o mesmo herói), conjuradores que mantêm distância. Ponto fraco: sem atordoamento (P1-05), sem morte (P1-03) e o bug do 2º ataque (P1-01).

**Dificuldade e equilíbrio.** Dano por segundo do combo básico contra um alvo: Guardião ~38, Arcanista ~32 (mais respingo do orbe), Patrulheiro ~24 a ~38 e Druida ~25 a ~37, conforme quantas flechas ou espinhos do 3º passo acertam (o Druida ainda cura). Lobo (58 de vida) cai em 2 s, Troll (950 × 1,45 por jogador extra) em ~25 s com 1 jogador. O Arcanista (95 de vida) morre com 5 mordidas de lobo. Sem nível de inimigo, a dificuldade não cresce com o mapa (P3-02). Precisa de uma passada de equilíbrio guiada por nível, já prevista na memória do projeto.

**Exploração e descoberta.** O mapa (400 × 300) tem marcos claros (pomar, ruínas, mirante, caverna, encosta, lagoa, vila) e um baú escondido no Mirante do Construtor. O minimapa mostra os nomes. Falta motivo para sair da trilha depois da missão 5.

**Coleta, mineração e fabricação.** Escada de ferramentas clara (pedra → cobre → ferro → cristal), materiais processados na bancada, construção limitada pela bancada. A dúvida pessoal × grupo na comida confunde (P2-05).

**Progressão.** XP compartilhado (abates, amanheceres, missões) e 1 ponto por nível. A subclasse chega no nível 5, mais ou menos ao fim das missões do capítulo I, um bom ritmo. O teto 10 encerra cedo (P3-01).

**Cooperação entre classes.** Bem pensada: Brado provoca e protege, Nova deixa lento e o grupo bate mais em lentos, Armadilha prende, Bosque cura e reergue, auras de grupo em todos os ramos. É o melhor sistema do jogo.

**Clareza dos objetivos.** Missão atual no canto, com fala de entrada; banner ao concluir. Problemas: legenda em inglês (P1-02), progresso de coleta que zera (P2-07) e a volta para metas antigas depois da campanha (D4).

**O que faz o jogo parecer protótipo,** em ordem de impacto: (1) mistura de estilos de arte; (2) inimigos que somem e heróis que sentam ao cair; (3) golpes sem reação; (4) WASD preso ao mouse; (5) clima alegre num jogo sombrio; (6) textos com inglês e concordância errada; (7) atalhos de depuração ativos; (8) carga longa sem tela.

---

## 9. Identidade visual: falhas de continuidade e soluções

Direção pedida: fantasia sombria, isométrico 2.5D, personagens em Sprite3D, câmera a 40°, ambiente atmosférico, interface escura e elegante, animações e proporções consistentes.

| Aspecto | Estado | Falha | Proposta (sem trocar assets por imagens genéricas) |
|---|---|---|---|
| Interface | escura, moldura dourada, rebites, ícones coerentes | quase nenhuma; textos bilíngues vazando | manter; P1-02 |
| Heróis | pintados, contorno de tinta, estatura por herói (`HERO_STATURE`) | sem dano/queda/morte; vistas esquerdas e corridas pendentes | P1-03 e P3-05 |
| Inimigos | pixel art 8 direções, contorno | resolução e filtro diferentes dos heróis; aranha e Sentinela em 3D | P1-08 |
| Cenário | low-poly com faces chapadas, árvores texturizadas, grama densa | saturado e alegre; flores rosas e brancas por toda parte | P1-09: grade de cor e paleta por região, sem trocar modelos |
| Câmera | 48° com inclinação livre | arte desenhada para 40° | P1-10 |
| Pós-processamento | desfoque em cima e em baixo, vinheta, tom quente/frio | esconde a área de chegada dos inimigos | P1-09 / P2-12 |
| Noite | azul-petróleo uniforme | pouco contraste entre luz quente e escuro | P1-09 |

<<TESTES>>

---

## 11. Plano de execução proposto (Fase 5)

As cinco correções abaixo foram escolhidas por impacto direto na experiência, risco baixo e por não dependerem de arte nova. Cada uma é feita isoladamente, seguida da suíte de testes e de um registro no fim deste arquivo.

| Ordem | Item | Por quê agora | Mexe em rede? | Teste |
|---|---|---|---|---|
| 1 | **P1-01** IA: 2º ataque da gosma e do olho alado | bug real, teste falhando, correção pequena | não | `slime_smoke`, `zoifly_smoke` e demais testes de monstros com janela |
| 2 | **P1-02** Banner e textos montados | inglês na tela, frases erradas | não (texto igual no RPC) | `locale_smoke`, `campaign_smoke`, teste novo do banner |
| 3 | **P1-03** Morte dos inimigos e herói caído (código, sem arte nova) | maior ganho de "peso" no combate | não (o corpo é só visual local, a partir do evento que já existe) | testes de monstros com janela + captura |
| 4 | **P1-07** Atalhos de depuração só em build de depuração | evita quebrar o visual com uma tecla | não | `painted_sprites_smoke`, `modular_hero_smoke` |
| 5 | **P1-04** WASD relativo à câmera (se aprovado; senão **P2-08** testes de monstros rodando sem janela) | maior ganho de precisão nos controles | não | `gameplay_smoke`, `aim_window_session` em janela real |

**Trabalho em paralelo.** Durante esta auditoria, a sessão "Estética do game" estava mexendo em `sprite_hero_visual.gd` (novo `sprite_motion.gd`: passada pela distância andada e histerese de direção, que cobrem P2-01 e P2-15), no contorno das sprites, no pós-processamento e na luz. Para não haver dois escritores nos mesmos arquivos, o plano acima não toca em `sprite_hero_visual.gd`, `post_look.gdshader`, `day_night_lighting.gd` nem nos shaders de sprite. Por isso P1-09 e P1-10 ficam com aquela sessão, e o corpo do inimigo de P1-03 é montado num script próprio de efeito. Se isso mudar, P1-10 (câmera a 40°) volta a ser candidato.

**Precisam de decisão sua e do Léo antes de entrar:**
- P1-04 (controle): manter o WASD que segue o mouse ou passar para o padrão do gênero?
- P1-05 (atordoamento) e P1-06 (momento do dano): mudam o ritmo do combate.
- P1-08 e P1-09 (estilo e clima): definem a cara do jogo.
- D1–D3 (remover legados e o modo clássico).

Ficam fora do plano por dependerem de arte: folhas de morte/dano/queda, inimigos no padrão pintado, aranha e Sentinela em sprite. Eles estão registrados como dependências, sem substitutos improvisados.

---

## 12. Registro de mudanças

*(Preenchido durante a Fase 5, uma entrada por correção.)*
