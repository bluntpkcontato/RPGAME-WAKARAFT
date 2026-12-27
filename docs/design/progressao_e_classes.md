# Ecos do Ermo — Progressão, classes e fabricação

Documento de design para discutir com o Leo antes de implementar. Decisões fechadas em 09/12/2026; números são ponto de partida para balancear.

## Decisões fechadas

| Tema | Decisão |
|---|---|
| Tempos de espera | Só **recarga** (sem barra de energia). |
| Quarta classe | **Assassino vira subclasse do Patrulheiro.** |
| Árvore de poderes | **Pontos livres, com liberação por nível.** |
| Construção complexa | **Exige bancada (ou estação) por perto.** |
| Progresso | **Salvo por sala/mundo**: quem cria a sala mantém um progresso longo. |

---

## 1. Recargas (regra única)

Sem energia, tudo que espera é uma recarga, com a mesma linguagem visual em qualquer lugar.

- **Ataque básico:** sem recarga, só o ritmo do combo.
- **Esquiva:** **2 cargas** que voltam uma por vez (2,0–2,6 s cada, por classe; `charges`/`recharge` em `GameData.CLASSES`). ✅ Implementado: os losangos sob o ícone mostram as cargas e a próxima enchendo.
- **Especial de classe e poderes da árvore:** recarga própria de cada um.
- ✅ **Poderes à escolha:** dez por classe (cinco do estilo e cinco que servem a qualquer estilo dela, abertos nos níveis 2, 5, 8, 12 e 16); a barra leva cinco. Lista em `docs/VFX.md`.
- **Mundo:** recurso renasce, fabricação demora X s, comida dura X min. Mostrado no objeto ou no menu, nunca fixo no HUD.

Visual padrão: o ícone escurece e clareia em sentido horário, com número quando falta mais de 1 s, e dá um brilho curto quando fica pronto.

## 2. Fabricação por níveis

| Nível | Onde | Fase do refúgio | Exemplos |
|---|---|---|---|
| 0 | Na mão (sem estação) | Acampamento | tocha, fogueira, paliçada, bandagem, ferramenta tosca |
| 1 | Bancada | Acampamento → Refúgio | barraca, baú, machado/picareta melhores, armas básicas, tábuas |
| 2 | Oficina / Forja | Refúgio | couro curtido, metal, armaduras, portão, torre |
| 3 | Mesa arcana / Altar | Assentamento | encantamentos, runas nas defesas |

- **Construir perto da estação:** peças de nível 1+ só podem ser erguidas dentro do raio de uma estação do mesmo nível ou maior (a projeção fica vermelha: "Precisa de uma bancada por perto").
- **Matéria processada:** tronco → tábua, pedra → bloco, pele → couro, feitos na estação.
- Cada fase do refúgio libera a estação seguinte.
- ✅ Implementado (níveis 0–2): à mão vão paliçada, tocha e bancada; barraca, baú, torre, cabana, farol e forja precisam de uma bancada (ou forja) a até 10 m, mostrada por um anel dourado no modo construção. Na bancada, a aba **Materiais** faz tábuas (4 madeira → 2), blocos (4 pedra → 2) e couro curtido (2 pele → 1), que vão para o estoque. Cabana e torre usam tábuas e blocos; as armaduras usam couro. Números em `STATION_TIERS`, `STATION_RADIUS`, `BUILDABLES` (`tier`) e `RECIPES` (`yield`). Ainda faltam: receitas feitas à mão, a mesa arcana (nível 3) e liberar estações pela fase do refúgio.

## 3. Classes e subclasses

Cada classe tem **3 ramos**. O terceiro nó de um ramo define a **subclasse** (só uma por personagem).

| Classe | Ramos / subclasses | Papel fora do combate |
|---|---|---|
| **Guardião** | Baluarte (defesa) · Vingador (dano corpo a corpo) · Mestre de Obras (construção) | constrói e repara mais rápido, estruturas com mais vida, forja armaduras e escudos |
| **Arcanista** | Elementalista (dano em área) · Encantador (itens e runas) · Andarilho (mobilidade) | encanta itens (melhor ou exclusivo), mais essência, vê fendas antes de abrir |
| **Patrulheiro** | Arqueiro (distância) · Caçador (armadilhas, animais) · **Assassino** (furtividade, crítico, golpe nas costas) | mais couro e carne, rastreia animais no minimapa, fabrica flechas e armadilhas |
| **Druida** | Curandeiro (cura do grupo) · Invocador (lobo → urso espiritual) · Metamorfo (forma de urso) | ervas, plantio, comida e poções com bônus, doma animais |

As raças continuam dando o tempero (Orc mais madeira, Anão mais pedra e vida, Elfo recarga menor, Humano constrói mais rápido).

## 4. Árvore de poderes (pontos livres com liberação por nível)

- **1 ponto por nível** (nível 1 começa com 1). Nível máximo 10 por enquanto → 10 pontos.
- Cada poder tem **1 a 3 graus**; o jogador gasta os pontos onde quiser.
- **Fileiras liberadas por nível:** fileira 1 no nível 1, fileira 2 no nível 3, fileira 3 (**subclasse**) no nível 5, fileira 4 no nível 7, fileira 5 (poder final) no nível 10.
- Para entrar numa fileira, precisa de pelo menos 1 ponto na fileira anterior do mesmo ramo.
- Ao escolher a subclasse, as fileiras 3–5 dos outros dois ramos ficam fechadas.
- **Refazer as escolhas na fogueira**, com custo pequeno em essência.
- Pelo menos um poder por ramo ajuda o grupo (sinergia do coop).
- ✅ Implementado para o **Patrulheiro** (`scripts/game/talents.gd`, janela em `P`). Experiência compartilhada: cada abate dá ~vida/6 a todos e cada amanhecer dá 30; subir do nível N custa 60 × N. Ramos: **Arqueiro** (Mira Firme, Vigia [grupo], Flechas Perfurantes, Saraivada, Olho de Falcão), **Caçador** (Esfolar [grupo], Laço Reforçado, Caçador, Presa Marcada [grupo], Campo Minado), **Assassino** (Golpe Traiçoeiro, Precisão, Fumaça, Marca da Morte [grupo], Execução). Visual do Assassino: fumaça escura ao rolar.
- ✅ **Guardião:** Baluarte (Pele de Ferro, Brado Restaurador [grupo], Baluarte, Desafio, Fortaleza), Vingador (Golpe Pesado, Fúria, Vingador, Grito de Guerra [grupo], Golpe do Juízo), Mestre de Obras (Mãos Firmes, Estacas Reforçadas [grupo], Mestre de Obras, Engenheiro, Cidadela).
- ✅ **Arcanista:** Elementalista (Foco Arcano, Frio Profundo, Orbe Instável, Geada Cortante [grupo], Tempestade de Gelo), Encantador (Eco das Fendas [grupo], Runa de Defesa, Armas Encantadas, Runa Protetora, Lâmina Rúnica), Andarilho (Passo Leve, Lampejo Longo, Andarilho = 3 cargas, Vento a Favor [grupo], Dobra do Espaço).
- ✅ **Druida:** Curandeiro (Seiva, Ervas [grupo], Curandeiro, Bênção [grupo], Renascer), Invocador (Espinhos, Raízes Famintas, Lobo Espiritual, Matilha [grupo], Urso Espiritual), Metamorfo (Couro Grosso, Garras, Forma de Urso, Rugido [grupo], Fera Ancestral). A forma de urso deixa o personagem maior por 6 s (10 s com Fera Ancestral). Invocador: o Bosque Vital chama um **lobo espiritual** por 20 s, que segue o Druida e caça inimigos a até 10 m dele; com Urso Espiritual (nível 10) vira um **urso** maior, que golpeia em área e fica 30 s. Matilha faz o espírito morder 50% mais forte. Raízes Famintas agora prende e fere (antes eram dois poderes).

## 5. Identidade visual das habilidades

| Classe | Cor | Forma | Sensação |
|---|---|---|---|
| Guardião | dourado | anéis, impacto no chão, escudo | pesado, segura a câmera |
| Arcanista | azul-gelo e violeta | cristais, geometria, partículas paradas no ar | preciso, mágico |
| Patrulheiro | verde-claro | rastros finos e retos; Assassino: fumaça escura e corte | rápido |
| Druida | verde-terra e marrom | folhas, raízes e espinhos subindo do chão; animais espirituais | orgânico |

**Regra de leitura:** vermelho e roxo são só dos inimigos (avisos no chão, fendas). Nada dos jogadores usa essas cores. Por isso o Arcanista ficou só em azul-gelo e branco (o violeta saiu do lampejo, do orbe e dos acertos mágicos).

- ✅ Implementado: cada esquiva deixa o rastro da classe (faíscas douradas do escudo, riscos verde-claros do rolamento, folhas e terra do Druida, cristais de gelo do lampejo). Efeitos novos em `scripts/combat/pixel_fx.gd`: Grito de Guerra (dourado subindo nos aliados), Fumaça do Assassino, disparo e armadilha do Patrulheiro, raízes do Druida (Bosque, Raízes Protetoras e Raízes Presas) e a explosão de pelos da forma de urso. O círculo do bosque é verde-terra e o do Passo Glacial é azul-gelo. O teste `tests/class_perks_smoke.gd` falha se um efeito de jogador usar vermelho ou violeta; a captura fica em `docs/art/ability_fx.png`.

**Bônus fora do combate** (`GameData.CLASS_PERKS`, aparecem no lobby): Guardião constrói 35% e repara 40% mais rápido; Arcanista ganha +1 essência nos próprios abates e vê no minimapa, de dia, onde as fendas vão abrir; Patrulheiro tira +2 pele dos lobos que abate e vê um anel de rastro nos inimigos a até 30 m; Druida colhe +1 fruta por arbusto, e as frutas alimentam 50% mais e curam 8. Ficam para depois: encantar itens, fabricar flechas e armadilhas, plantio e domar animais.

## 5.1 Passiva de combate (24/12/2026)

Uma por classe, igual em todos os estilos, desde o nível 1 e sem gastar ponto. Regras em `scripts/game/passives.gd`, medalhão ao lado da vida em `scripts/ui/passive_badge.gd`.

| Classe | Passiva | Regra |
|---|---|---|
| Guardião | Troco | 5 golpes levados ou defendidos: o golpe final do combo ganha +16 de dano e cura 6% da vida |
| Arcanista | Eco Arcano | depois de 3 poderes (o Q conta), o próximo não gasta mana e causa +20% |
| Patrulheiro | Passo do Caçador | matar ou estourar marcas devolve uma esquiva e dá +15% de corrida por 3 s; descansa 4 s |
| Druida | Seiva Guardada | golpes em forma de bicho guardam até 10 de seiva; ao voltar a humano, cura 3 por ponto em 6 m |

Equilíbrio medido por simulação (`tests/passives_balance_smoke.gd`), ainda sem partida jogada: nenhuma passa de 12% de dano a mais, nem de 10% no nível 5.

## 6. Interface (design system)

Um conjunto único para lobby, HUD, menus e textos flutuantes:
- **Tokens:** cores de fundo, destaque dourado, cores de estado (ok, perigo, essência), 2 fontes, raios de borda, espaçamentos.
- **Componentes:** painel, cartão, botão, barra, chip de recurso, ícone com recarga, aviso de interação, janela de menu.
- Toda tela nova usa só esses componentes. Antes de mexer no jogo, uma folha com todos lado a lado para aprovação.

## 7. Salvamento

- **O mundo fica salvo no computador de quem cria a sala:** construções, estoque, dia, fase do refúgio.
- **Os personagens ficam salvos dentro desse mundo:** nível, pontos, poderes, equipamento. Cada jogador tem um identificador guardado no próprio computador, então volta com o mesmo personagem quando entra de novo na sala.
- Salvamento automático ao amanhecer e ao sair da sala.
- ✅ Implementado: identificador em `user://player_id.cfg`; personagem = identificador + raça + classe (trocar de classe cria outro personagem, o antigo continua no mundo); salva também quando alguém sai e ao fechar o jogo. Nível, pontos e poderes entram no mesmo registro quando a árvore existir.

## 8. Ordem de implementação sugerida

1. ✅ Design system da interface (folha de componentes, depois aplicar no jogo).
2. ✅ Recargas unificadas (esquiva com cargas, ícones padrão).
3. ✅ Salvamento do mundo e dos personagens.
4. ✅ Fabricação por níveis (estações, raio, matéria processada).
5. ✅ Níveis, experiência e árvore de poderes das quatro classes.
6. ✅ Bônus de classe fora do combate e visual próprio de cada habilidade.
7. ✅ Invocações do Druida (`scripts/game/spirits.gd`): o anfitrião move o espírito e manda posição e estado 10 vezes por segundo; cada computador desenha o lobo ou o urso translúcido em verde-terra. Capturas em `docs/art/spirit_wolf.png` e `spirit_bear.png`.

## Perguntas em aberto para o Leo

- ~~10 níveis bastam para pontos livres, ou subimos para 20 depois?~~ **Decidido em 10/12/2026: nível máximo 40** (jogo longo, uma faixa de níveis por capítulo/guardião). Como a árvore cresce: ver `campanha_capitulo_terra.md` §3.3.1.
- Como se ganha experiência: só combate, ou também coletar, construir e fabricar? (Por enquanto: abates e amanheceres, para o grupo todo.)
- Equipamento fabricado se perde ao morrer, desgasta, ou é permanente?
- Encantar é exclusivo do Arcanista ou qualquer um encanta pior?
- Quantas salvas de mundo por host (uma ou várias)?
