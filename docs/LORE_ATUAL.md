# Ecos do Ermo — Lore que existe hoje

Levantamento feito em 20/12/2026 lendo o código (`campaign.gd`, `quests.gd`, `village_*.gd`, `harbor.gd`, `cave_maps.gd`, `territories.gd`, `game_data.gd`, `route_villager.gd`, `wild_places.gd`), os documentos de design (`docs/design/campanha_capitulo_terra.md`, `vila_reconstrucao.md`, `PROXIMOS_PASSOS.md`) e o README.

Legenda:
- **NO JOGO** — texto ou sistema que o jogador encontra hoje.
- **PLANEJADO** — está só nos documentos; ainda não foi implementado.
- **LACUNA** — o que a lore pede e ainda não existe.

> Aviso: o briefing original (`ECOS_DO_ERMO_LORE.md`), em que o plano da campanha se baseia, **não está dentro da pasta do projeto**. O que está aqui do conceito geral vem do resumo que o próprio documento de campanha faz dele. Se o arquivo original estiver com você, vale conferir este resumo contra ele.

---

## 1. A premissa

**NO JOGO / documentos de design**

- Existiu uma **antiga civilização**, mais velha que qualquer vila. Ela construiu santuários, altares e pedras rúnicas.
- Essa civilização **quis calar a morte** — e **a terra se partiu**. É a **Ruptura**. A frase aparece, quase literal, na inscrição do altar das Ruínas do Marco:
  > “…quisemos calar a morte, e a terra se partiu.”
- Da Ruptura sobraram as **Fendas**: feridas na terra por onde saem criaturas, principalmente à noite. O estudioso do plano diz: *“As fendas são cicatrizes, não portas.”*
- **Essência** é a energia residual da magia antiga: cai dos monstros e serve para refazer talentos, poções, armadura rúnica e o Farol de Fenda.
- O mundo chama-se **o Ermo** (o nome do mundo e da região da Terra ainda é dúvida em aberto: hoje só “Ermo”).
- **A Última Chama:** a fogueira inicial é a fogueira da antiga civilização. *“Esta chama é mais velha que qualquer vila. Enquanto ela arder, o Ermo hesita.”* É também o ponto de renascimento padrão e o lugar onde se aprende a técnica de classe. Se o fogo se apaga na partida clássica, aparece: “O FOGO SE APAGOU! Metade dos recursos se perdeu.”
- Os heróis são **viajantes que chegam ao Ermo**, não moradores. Cada classe tem uma vantagem fora do combate (Guardião constrói mais rápido, Arcanista sente fendas, Patrulheira rastreia, Druida colhe mais).

### Os quatro elementos (estrutura da campanha)

**PLANEJADO** (só a estrutura existe no código: `CHAPTERS`, `ELEMENTS`, `guardians`, `cores`)

A campanha tem seis capítulos: **Terra, Ar, Fogo, Água, Ruínas e Epílogo**. Cada elemento tem um **Guardião** que o grupo **liberta, não mata** (estados `sealed` → `awake` → `freed`), e que deixa um **Núcleo**. O núcleo pode ficar com o grupo, na fogueira ou com o **Estudioso**. Cada núcleo libertado abre uma fileira nova da árvore de talentos (“a energia do guardião desperta em vocês”).

Faixas de nível previstas (teto 40): Terra 1–10, Ar 10–18, Fogo 18–26, Água 26–34, Ruínas/final 34–40.

Plano de desconfiança: ao entregar o Núcleo da Terra, o Estudioso diz *“Posso guardá-lo para vocês…”* — a primeira semente de que ele não é de confiança. Hoje isso é só intenção de roteiro.

---

## 2. Capítulo I — A Terra (missões da campanha)

**NO JOGO** (`Campaign.MISSIONS`, em ordem; o save guarda o índice, então a ordem não muda)

| # | Missão | Fala de abertura | Objetivo |
|---|---|---|---|
| 0 | **A Última Chama** | “Esta chama é mais velha que qualquer vila. Enquanto ela arder, o Ermo hesita.” | Coletar madeira (10) e pedra (6); reforçar a fogueira com pedras |
| 1 | **Refúgio** | “Uma chama precisa de quem a guarde. Ergam um refúgio ao redor dela.” | Montar bancada e barraca |
| 2 | **Ferramentas** | “A pedra daqui é dura e velha. Vocês vão precisar de algo melhor que as mãos.” | Fabricar picareta de pedra |
| 3 | **Ecos nas Ruínas** | “Ao sul, pedras rúnicas ainda brilham fracas. Alguém construiu aquilo antes do Ermo.” | Restaurar as Ruínas do Marco. Ao concluir: inscrição do altar (frase da Ruptura) e a marca `read_rupture` |
| 4 | **Vozes da Vila** | “Na vila a oeste, alguém pode saber o que significa a inscrição.” | **Pendente** (é pulada sem recompensa) |
| 5 | **Fogo de Forja** | “Pedra corrompida come ferramenta ruim. O cobre da encosta é o próximo passo.” | Construir forja; fabricar picareta de cobre |
| 6 | **A Carga Perdida** | “Lia encontrou marcas de uma carroça quebrada perto da lagoa. Recupere os mantimentos antes que os goblins voltem.” | Recuperar 2 fardos roubados dos goblins |
| 7 | **Estrada sob Vigia** | “A estrada precisa de um posto abastecido para os viajantes cruzarem a região em segurança.” | Construir um baú; juntar 12 madeiras |

**PLANEJADO** (continuação do capítulo, ainda sem código)

- **6a · O Veio Doente** — picareta de ferro e três pistas (Ruínas, caverna, rastro de pedras corrompidas). Fala do Estudioso: *“Onde a pedra chora, a terra lembra.”*
- **6b · A Passagem Selada** — achar a fenda escondida na rocha atrás do Vigia (nordeste, ~140 m da fogueira). Aviso: “A rocha respira.”
- **7 · O Guardião da Terra** — nível mínimo 8; encontro no molde das Ruínas (3 pilares → altar → luta). Ao cair, não morre: ajoelha, vira pedra com musgo e brilho verde. Última fala: *“…eu me lembro do verde.”*
- **8 · O Núcleo da Terra** — levar o núcleo à fogueira. Fim do capítulo.
- Ao longo da campanha: uma fala extra por classe nas missões-chave (Runa nas fendas, Haldor no santuário, Sigrid nos rastros, Bjorn no veio doente).

---

## 3. Lugares

### Ruínas do Marco **(NO JOGO)**
- Ao sul da fogueira (centro ≈ 28, 107). Aparece no mapa como “Ruínas”.
- Fluxo: acender **duas pedras rúnicas** → tocar o altar → despertar e derrotar a **Sentinela do Marco** → recolher a oferenda (6 cristais) → vira **ponto de renascimento** e libera a técnica de classe.
- É a **primeira pista da Ruptura** e o molde de todos os encontros de guardião previstos.
- À noite, **Espreitadores da Fenda** (*Rift Wraiths*) vagam perto das Ruínas e da Baixada. Dropam **Fragmento da Fenda**.
- Troféu da vila “Segredo das Ruínas: Núcleo do Marco” (Núcleo do Marco + Lente de Olho Alado) rende o Set de Safira.

### Mirante do Construtor **(NO JOGO)**
- Baú único por mundo, “esconderijo de um antigo construtor”. Abre com 6 essências e uma ferramenta. Sem texto próprio ainda (um registro escrito é opcional no plano).

### Vila do Ermo **(NO JOGO)**
- Fica a oeste (≈ −196, 4), numa mesa elevada, com portão a leste.
- Lugares: Casa do Ancião, Taverna, Ferraria, Mercado, Quartel, Estalagem, Horta e praça com o Mural de Contratos.
- **Praça:** o Mago Mestre Aldren estuda ali. Há um “Selo Arcano” previsto sobre a praça ao fim da trama dele.
- **Castelo e Salão do Rei:** a vila tem um castelo com Guardas Reais. O Rei fala quatro frases (ver §5).
- A vila foi cercada por **goblins que levaram aldeões** para jaulas nos acampamentos (ver Capitão Tarlon).

### Territórios inimigos **(NO JOGO)** (`territories.gd`)

| Território | Nível | Observação |
|---|---|---|
| Acampamento Goblin | 3 | Tem jaulas de aldeões; limpar rende peças do Set de Pelagem |
| Ninho das Aranhas | 5 | “Queimar o Ninho”; peças do Set Sombrio |
| Covil Goblin | 6 | Jaulas; peças do Set de Pelagem |
| Forte das Ossadas | 8 | Peças do Set Carmesim |
| Forte da Baixada | 9 | — |

### Cavernas (guardião + selo rúnico + baú) **(NO JOGO)**

| Caverna | Onde | Nível | Guardião |
|---|---|---|---|
| Caverna do Ferro | leste (≈ 90, −38) | 5 | Troll da Caverna |
| Toca do Brejo | sudoeste (≈ −134, 182) | 8 | Rainha (aranha/quitina) |
| Cripta das Ossadas | sul (≈ 2, 134) | 9 | Lich |

Cada uma tem um **Selo Rúnico** na entrada (pisar nas lajes na ordem) e só abre o baú depois que o guardião cai. Monstros voltam no dia seguinte.

### Porto **(NO JOGO)**
- Ao sul (≈ 7, 310): píer, navio grande, farol, feira e doca.
- Frase de ambiente: *“De dia o cais é calmo. À noite, só confie na luz do farol.”*
- Os moradores estão em §5.

### Lugares de beira de estrada **(NO JOGO)** (`wild_places.gd`)
Acampamento abandonado (um deles guarda a chave da Sigrid), círculo de pedras, poço velho (um deles tem o cofre do mensageiro), carroça quebrada (a carga da Lia), santuário (livro de vigílias), círculo de fadas, colmeias, cabana em ruínas, lenhador.

### Outros pontos do mapa
Ponte e Ponte Sul, Bosque, Pomar (barraca da Lia), Vigia / Posto da Vigia (Rovan), Lagoa, Baixada, Brejo, Mirante, Cripta, Toca do Brejo. Há placas de “Escalada em breve” em alguns pés de morro.

---

## 4. Personagens-chave

| Personagem | Papel | Onde |
|---|---|---|
| **Mestre Aldren** | Mago. Conduz a trama “O Selo das Fendas” (4 atos). “As Fendas estão vazando energia pela clareira.” | Praça da vila |
| **Capitão Tarlon** | Comanda a guarda. “Goblins levaram [N] aldeões para as jaulas do Acampamento e do Covil.” Premia o resgate com o Set de Pelagem. | Diante do Quartel |
| **Bruno, o Ferreiro** | Forja e missões (eixo partido, listras na estrada). Perdeu o martelo na mina (“Martelo Perdido de Bruno”). | Ferraria |
| **Tico, o Mascate** | Poções. “Essência dos rasgos vira cura.” | Mercado |
| **Lia, intendente** | Guia a caravana. A carroça quebrou a sudoeste da lagoa. | Barraca do Pomar |
| **Batedora Sigrid** | Perdeu a chave do depósito numa barraca abandonada. Único acesso ao Set da Vigia. “Olhe para os sinais, não só para os monstros.” | Na estrada, depois da ponte |
| **Intendente Rovan** | Abastece o Posto da Vigia. | Posto da Vigia |
| **Elarion, o Caravaneiro** / **Elfo Viajante** | Comerciantes que andam pelas trilhas. “Poções frescas e relíquias do Ermo!” | Estradas |
| **O Rei** | Senta no trono do castelo. | Castelo |
| **Caio, mestre do porto** | Quer consertar o píer. | Porto |
| **Iara, pescadora** | Redes rasgadas por “alguma coisa grande”. Dá a Vara de Pesca. | Porto |
| **Caramelo** | Cachorro da vila; segue o jogador. | Vila |
| **O Ancião** e **O Estudioso** | Previstos para a missão 4 e para a trama das desconfianças. **Não existem como personagens ainda.** | — |

Moradores do porto (só falas): Nando (marinheiro), Tonho (marujo), Dona Cida (feirante), Juca (estivador), Seu Beto (pescador), Brás (guarda do porto).

---

## 5. Histórias secundárias e falas

### O Selo das Fendas (Mestre Aldren, 4 atos) **(NO JOGO)**
1. **Sinais no Pomar** — “As Fendas estão vazando energia pela clareira.” Pede 3 Geleias de Gosma e 2 Orelhas de Goblin para calibrar o astrolábio. Recompensa: Set do Andarilho.
2. **Os Olhos da Escuridão** — “Algo vigia a vila!” Membranas de asa e seda de aranha para uma lente de rastreio. “Rastreei a fonte nas Ruínas ao sul.” Recompensa: Set Sombrio.
3. **Ecos das Ruínas** — “Os Magos Esqueleto nas Ruínas alimentam o rasgo.” Pó de osso e brasa de alma para inverter o feitiço. Recompensa: Set de Safira.
4. **A Âncora Arcana** — Cristais e engrenagens de latão (Lobos Mecânicos) “para erguermos o Selo Arcano da Vila do Ermo.” Final: “O Selo Arcano brilha sobre a praça! … a Vila do Ermo está salva!” Recompensa: Set Noturno.

### O correio dos mortos (“Dead letters”) **(NO JOGO)**
Um mensageiro desapareceu. Uma carta junto da carroça quebrada cita o **livro de vigílias** no santuário ao norte; o livro diz que **a lua abre o cofre junto ao poço** a sudeste do Pomar; o selo do mensageiro vai para Aldren. Final: *“Aldren quebrou o selo. O mensageiro atravessou a Fenda para salvar a caravana.”*

### Caravana de Bruno e Lia **(NO JOGO)**
- **O eixo partido** — Lia remendou o eixo; Bruno precisa de couro e tábuas.
- **Listras na estrada** — um tigre ronda ao sul do Pomar/Baixada. “As carroças voltaram. A guilda reconhece sua escolta.”
- **Carga perdida** — carga junto da roda caída a sudoeste da lagoa.
- **Abastecer a Vigia** (Rovan) — fardos roubados e madeira.

### Chave da Barraca Esquecida (Sigrid) **(NO JOGO)**
Procurar a barraca caída ao norte da ponte, a oeste do rio. Final: “Agora você enxerga a estrada como uma batedora. O Set da Vigia é seu.”

### Porto **(NO JOGO)**
- **O píer que range** (Caio) — “Agora aguenta até tempestade! O porto deve uma a vocês.”
- **Redes rasgadas** (Iara) — “Hoje tem peixe na brasa para todo mundo.”

### Falas soltas
- **Rei:** “Bem-vindo ao meu salão, viajante.” / “Os rasgos não passam destas muralhas enquanto eu viver.” / “O Capitão Tarlon precisa de braços fortes. Procure-o na vila.” / “Ouvi falar de um tesouro sob a terra... ainda não é hora.”
- **Ferreiro:** “O fogo tá no ponto.” “Traz minério que eu bato.” “Machado cego não corta nada.”
- **Tico:** “Poções frescas, quase sem efeito colateral!” “Li num livro que isso funciona.”
- **Sigrid:** “A trilha muda depois da ponte.”
- **Aldeões de estrada:** “O santuário ao norte guarda um livro de vigílias.” “A Vigia precisa de suprimentos. Procure Rovan.” “Um mensageiro sumiu na estrada da lagoa.” “O capitão procura voluntários no quartel.”
- **Banner de noite:** “As fendas se abrem...”, “Defendam o acampamento!”, “Amanheceu! Vocês sobreviveram à noite N.”

### Mural de Contratos **(NO JOGO)**
Entregas e caçadas diárias (lenha para a taverna, pedra para o poço, peles para o curtidor, praga de gosmas, caça aos lobos, goblins, aranhas, sapos do brejo, espreitadores) e **troféus únicos** que contam a história dos bichos: “Presa Alfa & Insígnia”, “O Martelo de Bruno”, “Núcleo do Marco”, “Arquivo Proibido: Grimório & Selo da Cripta”, “Domínio das Fendas: Cristal de Invocação”.

---

## 6. Bestiário e chefes

**NO JOGO**

| Criatura | Papel na história |
|---|---|
| Lobo, Javali, Tigre | Fauna do Ermo; o tigre bloqueia a estrada da caravana |
| Goblin Batedor, Saqueador Encapuzado, Goblin Sombrio | Sequestraram aldeões e roubaram fardos |
| Aranha Peçonhenta | Ninho ao sul; veneno para o boticário |
| Gosma do Pomar | Praga do pomar |
| Mago Esqueleto | Alimenta o rasgo nas Ruínas |
| Lobo Mecânico | Engrenagens de latão; liga ao Selo Arcano |
| Olho Alado (*Zoifly*) | “Algo vigia a vila” |
| Raposa-Escorpião | Peças do Set do Dragão |
| Sapo-Espinho do Brejo | Caçada no brejo |
| Golem de Cristal | — |
| Espreitador da Fenda | Vaga à noite perto das Ruínas e da Baixada |
| **Sentinela do Marco** | Guardiã do altar das Ruínas |
| **Troll das Fendas** | Chefe de incursão (“O TROLL DAS FENDAS EMERGIU!”) |
| **Troll da Caverna**, **Rainha**, **Lich** | Guardiões das três cavernas |
| **Dragão Vermelho** | Chefe maior, na Baixada (≈ −14, 234). “O Dragão Vermelho caiu!” Drops: escama, presa, coração de dragão |

**Farol de Fenda:** estrutura construível que **invoca** uma incursão (“Relíquia de fenda para contratos da vila”).

---

## 7. Heróis

**NO JOGO** — a seleção hoje é por **classe**, com nome livre e criador de aparência: Guardião (escudo), Arcanista (gelo), Patrulheiro(a) (trilhas) e Druida (espíritos). O **Druida está escondido** da escolha por ora (só 3 classes ativas; código mantido).

**Apenas nos documentos** (já não aparecem na tela de seleção): as histórias dos quatro heróis nomeados, que a campanha trata como compatíveis com a lore:
- **Runa** (Arcanista) — segue as fendas.
- **Haldor** (Guardião) — perdeu a aldeia para o Ermo; “ordem desaparecida” é um detalhe que ainda não aparece.
- **Sigrid** (Patrulheira) — guiava caravanas. Hoje existe como **NPC Batedora Sigrid**, não como herói.
- **Bjorn Rotarson** (Druida) — sente a floresta adoecer.

---

## 8. Lacunas

1. **Missão 4 · Vozes da Vila** é pendente: falta o Ancião, o Estudioso e uma conversa de verdade. A vila tem o lugar do Ancião e as placas, mas só frases soltas sobre a cabeça.
2. **Guardiões e núcleos** existem só como estado salvo. Nenhum guardião, santuário ou núcleo está no jogo.
3. **Os capítulos Ar, Fogo, Água, Ruínas e Epílogo** têm só o nome.
4. **Nome do mundo e da região da Terra** (hoje só “Ermo”).
5. **O que o Rei sabe** (“um tesouro sob a terra… ainda não é hora”) não tem desfecho.
6. **O Mirante do Construtor** não tem texto.
7. O texto da campanha está **só em português** por decisão; o inglês entra num passe único depois.
8. Falas por classe nas missões-chave estão previstas, não escritas.

## 9. Resumo em uma frase por camada

- **Mito:** uma civilização tentou calar a morte; a terra se partiu; as fendas e a essência são o que sobrou.
- **Símbolo:** a Última Chama é a fogueira dela, e enquanto arde o Ermo hesita.
- **Campanha:** quatro elementos, quatro guardiões a libertar, quatro núcleos — com um Estudioso que vai pedir para guardá-los.
- **Chão do jogo hoje:** uma vila sitiada por goblins, um mago que sela as fendas, uma caravana presa na estrada, um porto que precisa de píer e três cavernas com guardiões.
