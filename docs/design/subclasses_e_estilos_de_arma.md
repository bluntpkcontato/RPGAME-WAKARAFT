# Ecos do Ermo: subclasses e estilos de arma

Proposta de 21/12/2026. Os números são ponto de partida.

**Estado (21/12/2026):** base dos estilos, mago de fogo, mago de raio, duas espadas e armas duplas do Patrulheiro já estão no jogo. Falta o bônus do cajado do mesmo elemento. As missões dos mestres (`masteries.gd`) estão sendo feitas em outra sessão.

- **Missões dos mestres (feitas em 21/12/2026):** `scripts/game/masteries.gd` (mestres, missões, objetivos), `scripts/world/class_master.gd` (NPCs). Ysolda ensina duas espadas, Davin as armas duplas. Os elementos do Arcanista são livres (decisão do usuário): só custam essência na fogueira, e as provas de Nerissa dão XP, essência e o acesso ao Cajado Chifre-Lunar. O avanço é por personagem, em `progress[peer]["mastery"]`. Duas espadas e armas duplas exigem `style_known`; em testes, usar `learn_style`. Missão nova = uma entrada em `QUESTS`. Testes: `masteries_smoke` (um por classe), `masteries_network_smoke`, `masteries_capture`.
- **Tecla H, alternar o jeito de lutar (27/12/2026, pedido do usuário):** `GameDirector.request_swap_style`, `swap_target` e `swap_problem`. Arcanista: leva dois elementos do nível 8 em diante (`progress["second"]`, escolhido na aba da barra; o primeiro é grátis, mudar depois é na fogueira por 6 de essência) e alterna em qualquer lugar, até em combate. Druida: depois de aprender as Feras Primais, alterna livre; transformado, passa direto para a fera do mesmo papel (`DruidData.twin_of`), se ela já descansou. Guardião e Patrulheiro: quem manda é a arma; H traz a última usada do outro jeito (`progress["swap_gear"]`), com os 3 s fora de combate de sempre. Necromante: segundo caminho ainda por decidir. Teste: `swap_style_smoke -- <classe>`.
- Dados: `GameData.CLASS_STYLES`, `STYLE_KITS`, `STYLE_POWERS`. Um estilo novo entra ali.
- Quem decide: `GameDirector.style_of` / `set_style` / `request_style` (fogueira, 6 de essência).
- Raio (estilo "thunder"): regras em class_powers.gd, efeitos em thunder_fx.gd, ícones e sons por tools/make_thunder_assets.py. Carga = mark_kind 2; o salto não marca de novo, para não virar cadeia sem fim.
- Regras do fogo: `class_powers.gd`. Efeitos: `fire_fx.gd`, `flame_bed.gd` e `shaders/fire_ramp.gdshaderinc`.
- Duas espadas (estilo "dual"): quem decide é a vaga do escudo (`_sync_weapon_style`), não a fogueira. Constantes `OFFHAND_*`, `RHYTHM_*`, `COUNTER_*` em `game_data.gd`; efeitos em `blade_fx.gd`; pontos de Ritmo em `rhythm_pips.gd`; clipes por `tools/blender/dual_clips.py`; ícones por `tools/make_blade_icons.py`. Testes: `dual_blades_smoke`, `dual_network_smoke` (dois processos), `dual_blades_capture` (janela).
- Armas duplas (estilo "guns"): quem decide é a arma na mão (`GameData.gun_kind`), depois do nível 8 e de aprender com Mestre Davin (`learn_style`). Munição e recarga em `sidearms.gd` (servidor); constantes `GUNS*`, `RELOAD_*`, `HOT_*`, `ROLL_AMMO` em `game_data.gd`; poderes em `class_powers.gd`; efeitos em `gun_fx.gd`; anel da mira em `ammo_ring.gd`; clipes por `tools/blender/gun_clips.py`; ícones e sons por `tools/make_gun_assets.py`. Testes: `sidearms_smoke`, `sidearms_network_smoke` (dois processos), `sidearms_style_capture` (janela).
- Testes do mago: `fire_mage_smoke`, `fire_network_smoke` (dois processos), `fire_mage_capture` (janela).

## A regra central

**A arma na mão define o ataque básico, o botão direito e os cinco poderes.** A subclasse, na árvore de talentos, deixa um dos estilos mais forte.

| Classe | Estilo que já existe | Estilo novo | O que faz trocar |
|---|---|---|---|
| Guardião | espada + escudo | **Duas espadas** | pôr uma segunda espada na vaga do escudo |
| Patrulheiro | arco | **Duas pistolas** | equipar o par de pistolas na vaga da arma |
| Arcanista | gelo | **Fogo** e **Raio** | escolha de elemento; o cajado dá bônus |

- **Trocar de arma:** livre, com 3 s fora de combate. Ninguém fica preso ao estilo.
- **Barra 1 a 5:** o jogo guarda uma barra para cada estilo e troca sozinho.
- **Recargas:** continuam correndo ao trocar, para a troca não zerar poderes.

## Quando libera

- **Duas espadas e pistolas: nível 8.** É o nível em que a árvore já abre a fileira da subclasse, e o capítulo da Terra vai do 1 ao 10. O jogador aprende o estilo antes de enfrentar o guardião do capítulo.
- **Como:** missão curta com um mestre na vila (derrotar um elite e passar num treino). A recompensa é o primeiro par, fraco; os melhores vêm da forja.
- **Elemento do mago: nível 1**, na criação do personagem, porque muda todos os poderes. Para trocar depois, paga essência na fogueira. Personagens atuais continuam no gelo.
- **Poderes das duas espadas e das pistolas:** dois no nível 8, depois 10, 14 e 18.

## 1. Guardião: Duas Espadas

Troca defesa por velocidade. Sem escudo, não existe bloqueio.

**Mecânica nova: Ritmo.** Cada acerto acende um ponto, até 5, em volta do herói. Cada ponto dá +5% de velocidade de ataque. Levar um golpe apaga 2; ficar 4 s sem acertar apaga todos. Alguns poderes gastam o Ritmo.

**Botão direito: Contra-corte.** Janela curta de aparar. Se acertar o tempo, devolve o golpe e enche o Ritmo. Se errar, fica exposto por um instante.

**Segunda espada:** soma 35% do dano dela e usa a própria habilidade com metade da chance. Fogo na direita e gelo na esquerda vira uma combinação escolhida pelo jogador. As seis lâminas prontas já servem.

| Poder | O que faz |
|---|---|
| Corte Cruzado | X à frente; põe 2 marcas |
| Passo Cortante | atravessa os inimigos em linha; volta a ficar pronto se matar |
| Ciclone Duplo | giro andando; dura mais conforme o Ritmo gasto |
| Lâmina Lançada | arremessa a espada da esquerda, que prende o alvo e volta |
| Dança das Lâminas | salta entre até 5 inimigos marcados e estoura as marcas |

## 2. Arcanista: Fogo, Gelo ou Raio

As marcas do combo básico já existem (até 3, estouradas no `Q`). Cada elemento muda o que elas fazem:

| | Fogo | Gelo | Raio |
|---|---|---|---|
| Papel | dano contínuo em área | controle | dano rápido em grupo |
| Marca | Brasa: queima | Geada: atrasa | Carga: o golpe salta para um inimigo perto |
| 3 marcas | o inimigo explode ao morrer e espalha brasas | congela por 1,2 s; o próximo golpe pesado estilhaça | o próximo golpe chama um raio |
| `Q` | Combustão | Nova Gélida (atual) | Descarga entre todos os marcados |
| Poder 1 | Meteoro | Cometa (atual) | Trovão |
| Poder 2 | Sopro de Chamas | Raio Glacial (atual) | Corrente |
| Poder 3 | Manto de Brasas (queima quem bate) | Barreira (atual) | Campo Estático (choca quem chega perto) |
| Poder 4 | Anel de Fogo | Onda (atual) | Passo do Relâmpago |
| Poder 5 | Muralha de Fogo | Espinhos (atual) | Tempestade |

- **Cajado:** se for do mesmo elemento, +15% no efeito da marca. Se for de outro, vale só o dano.
- **Em grupo:** fogo em inimigo congelado dá um golpe extra (Choque Térmico); raio em inimigo com Geada salta para mais um alvo. Isso dá motivo para dois magos jogarem juntos.
- **Cores:** vermelho e roxo são só dos inimigos. Fogo fica laranja e dourado; raio, amarelo-claro e branco; gelo continua azul.
- **Animações:** nenhuma nova. Os clipes de magia atuais servem para os três.

## 3. Patrulheiro: Duas Pistolas

**Visual decidido pelo usuário (21/12/2026):** minibestas e garruchas de estilo medieval, modeladas no Blender. Isso substitui as pistolas rúnicas de cristal. Referências em `docs/art/pistolas/referencias/`:

- `garrucha_ornamentada`: cano azul-aço longo, madeira com arabescos dourados, pederneira.
- `garrucha_boca_larga`: cano curto que abre na boca, ouro facetado, cabo azul, faixa com medalhão e penas.
- `minibesta_bronze`: arco de madeira grosso com placas de bronze, pano turquesa no cabo, virote de ferro.
- `minibesta_madeira`: madeira torcida com pontas em espiral, ferro claro, corda cor de palha.

São inspiração de forma e cor, não para copiar igual.

**Modelos prontos (21/12/2026):** `gilded_pistol`, `flare_pistol`, `bronze_handbow`, `briar_handbow`, por `tools/blender/sidearms.py`, com ícone. O herói já segura uma em cada mão (`WEAPON_RIG` com `sidearm`, `_build_sidearms`); fotos por `tests/sidearms_capture.gd`. Na mira, os braços ficam abertos, senão as duas minibestas se cruzam. O estilo completo entrou no mesmo dia.
O arco alcança 14 m. O tiro das armas duplas é dado andando, sem perder velocidade.

**Mecânica nova: Tambor.** Garrucha: 8 tiros fortes, alcance 8 m. Minibesta: 12 tiros rápidos, alcance 11 m. A munição aparece em volta da mira.

**Botão direito: Recarga no tempo.** Um marcador corre pelo anel; apertar de novo na faixa clara recarrega na hora e deixa os próximos 6 tiros carregados (+30%). Errar custa a recarga inteira, 1,2 s. Rolar devolve 3 tiros. Zerou o tambor, recarrega sozinho.

| Poder | O que faz |
|---|---|
| Rajada Dupla | descarrega 6 tiros num alvo |
| Ricochete | a bala salta entre 4 inimigos; marcados recebem mais |
| Deslize Cruzado | desliza atirando para os dois lados |
| Tiro de Quebra | tiro pesado de perto, empurra e interrompe a preparação do inimigo |
| Giro da Morte | gira atirando em volta, gasta o tambor todo |

O arco continua melhor de longe e com alvo único; as pistolas, em média distância e em movimento.

## Árvore de talentos

A janela tem três ramos por classe. A proposta é trocar um ramo, devolvendo os pontos gastos:

- **Guardião:** Lâminas Gêmeas entra no lugar de **Mestre de Obras**, que perde sentido se a construção livre sair.
- **Patrulheiro:** Pistoleiro entra no lugar de **Caçador**. A armadilha continua sendo o `Q` do arco.
- **Arcanista:** Elementalista deixa de falar só de gelo e passa a valer para o elemento escolhido.

## Animações

Consultado em 21/12/2026. O Mixamo **não tem** pacote de duas espadas nem de duas pistolas, só peças soltas. O plano é combinar três fontes:

| Movimento | Fonte | Situação |
|---|---|---|
| Combo de duas espadas | Mixamo, *Dual Weapon Combo* | baixar; cortar em golpes |
| Estocada dupla | Mixamo, *Double Dagger Stab* | baixar |
| Corte, talho e estocada com duas armas | KayKit, `Dualwield_Melee_Attack_Slice/Chop/Stab` | **já no projeto** (`assets/third_party/kaykit/guardian/Knight.glb`), licença livre CC0 |
| Ciclone | clipe `Whirl` atual | já no jogo |
| Parado com duas pistolas | Mixamo, *Looking Around* (duas pistolas) | baixar |
| Tiros | Mixamo, *Shooting Gun* e *Gunplay* (rajada em pé, canhão de mão) | baixar; espelhar para a mão esquerda |
| Andar e correr mirando | Mixamo, *Pistol/Handgun Locomotion Pack* (20 clipes) | baixar; ajustar o braço esquerdo |
| Recarga | KayKit, `1H_Ranged_Reload` | **já no projeto** |

- O jogo já separa pernas e tronco no ataque andando. Com isso, o tiro usa as pernas da corrida atual.
- **Risco:** o boneco KayKit é cabeçudo e de braços curtos. Os clipes dele precisam passar para o nosso esqueleto e podem ficar duros. Testar um golpe antes dos outros.
- **Se não ficar bom:** existem pacotes pagos. O *Stylish Dual Gunner Pack* (Unity) aparece por US$ 34,99; o *Dual Sword Animations V1* (GameDevHero) tem 110 clipes. Conferir preço, licença e formato antes de comprar.

## Efeitos e modelos

- **Primeiro o que já temos:** as peças low poly (`docs/VFX.md`) e Effekseer para chamas, faíscas, clarão do tiro e impacto.
- **Blender para o que precisa de volume:** as minibestas e garruchas (em par), meteoro, muralha de fogo e raio ramificado.
- **Shader:** rastro das duas lâminas e brilho do cristal.
- **Ícones:** 20 poderes novos, mais os dois `Q` do mago, no mesmo estilo da folha atual.

## O que muda no código

1. `GameData`: poderes e ataque básico passam a ser buscados por **estilo**, não só por classe. Cada arma ganha um campo `style`.
2. `GameDirector`: a barra de poderes salva passa a ser uma por estilo; a vaga do escudo aceita espada; a habilidade da segunda arma dispara também.
3. `class_powers.gd` e `power_fx.gd`: poderes novos, aproveitando as funções de área, linha, leque, giro e feixe.
4. `created_hero_visual.gd`: arma na mão esquerda e conjunto de animações por estilo.
5. `player_controller.gd`: o botão direito passa a depender do estilo.
6. Personagens salvos: quem já existe entra como escudo, arco ou gelo, sem perder nada.

## Ordem

1. **Base dos estilos**, sem mudar nada para quem joga hoje.
2. **Mago, fogo e depois raio.** Não depende de animação nova e já prova a base.
3. **Teste de animação:** um golpe de duas espadas e um tiro duplo no nosso herói, vistos na câmera do jogo.
4. **Duas espadas** completas.
5. **Pistolas** completas.
6. **Missões dos mestres**, forja e equilíbrio com dois jogadores.
7. Só então o mapa novo.

## Para decidir

1. O mago escolhe o elemento no nível 1 (proposta) ou começa neutro e escolhe no 8?
2. Podem sair os ramos Mestre de Obras e Caçador?
3. ~~Pistolas rúnicas de cristal ou de pirata?~~ Decidido: minibestas e garruchas medievais.
