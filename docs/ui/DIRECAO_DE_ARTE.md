# Direção de arte da interface: "Cinza & Osso"

Proposta aplicada ao HUD principal e à Mochila (I). O resto dos menus herda
os mesmos componentes, mas só será revisado depois da aprovação.

## Ideia

Um caderno de campo de sobrevivente: superfícies planas de carvão e grafite,
texto cor de osso, pergaminho só onde algo importa, musgo para a vida e
ferrugem para alarmes. Nada de moldura dourada, brilho, gradiente, pedra ou
arabesco. A identidade vem de três marcas repetidas em tudo:

1. **O entalhe**: um traço curto de pergaminho no início das réguas, sob a aba
   ativa e nos slots de habilidade ativos.
2. **Os cantos de registro**: pequenos "L" de pergaminho nos cantos das
   janelas, como marcas de corte de gráfica.
3. **A régua**: barras de vida com marcas a cada 10%, lidas de relance.

## Paleta (`scripts/ui/ui_theme.gd`)

| Token | Cor | Uso |
|---|---|---|
| CHARCOAL | `#0f1110` | fundo mais profundo, sombras de texto |
| GRAPHITE / SURFACE | `#171a18` | janelas |
| SURFACE_HUD | grafite 78% | placas do HUD |
| BONE (TEXT) | `#e9e2d1` | texto principal |
| PARCHMENT (ACCENT, LINE) | `#cdbf9b` | seleção, entalhe, cantos |
| ASH (TEXT_MUTED) | `#8e918a` | rótulos, dicas |
| MOSS (HEALTH) | `#7f9862` | vida, botão principal |
| OCHRE (HUNGER, WARN) | `#bf9b5c` | fome, avisos |
| RUST (DANGER, HEALTH_LOW) | `#c8663f` | alarmes, vida baixa, alvo travado |

Cores de classe e de jogador foram dessaturadas para conviver com a paleta.

## Tipografia

- **Títulos e nomes**: serifa de exibição (Sitka Display; cai para Constantia ou Georgia).
- **Rótulos, teclas e números**: grotesca condensada espaçada (Bahnschrift), em
  versalete para rótulos (`Kit.eyebrow`) e normal para valores (`Kit.figure`).
- **Leitura**: Segoe UI.

## Componentes (`scripts/ui/ui_kit.gd`)

- `window`: grafite plano, filete fino, cantos de registro, título serifado e régua com entalhe.
- `hud_frame`: placa translúcida, um filete, sem sombra.
- `meter`: trilho escuro, preenchimento sólido, borda acesa no valor, marcas de régua.
- `ability_slot`: quadrado, ícone em linha, tecla no canto, recarga radial com segundos; ativo ganha filete e entalhe; habilidades de classe levam um entalhe da cor da classe.
- `button`: retângulo plano (principal musgo, secundário filete, destaque pergaminho, perigo ferrugem).
- `tabs`: texto; a aba ativa ganha o entalhe embaixo.
- `tag`, `key_badge`, `Swatch`: caixas de filete, quadrados no lugar de losangos.

Contratos, sinais e nomes de nós foram mantidos; só o desenho mudou.

## UX (não só visual)

- **HUD lido por função, da esquerda para a direita**: vitais (nome, nível, vida em régua, fome, XP) | ações de combate | cinto de consumíveis | menus.
- **Barra só com o que tem estado**: Atacar, Esquiva (cargas), Especial e Técnica (recarga). Pular e Interagir continuam funcionando, mas saíram da barra; Interagir aparece como aviso contextual compacto ("E  Cortar árvore") só quando há algo a fazer.
- **Cinto** (H Poção, Z Curativo, G Comer): mesmo slot das habilidades, com estoque no canto, apagado quando acaba e uma linha ferrugem quando é o item que ajuda agora (vida < 35%, envenenado, fome baixa). O curativo vira "Antídoto" quando há veneno.
- **Menus no canto inferior direito**: I Mochila, P Poderes (+pontos livres), B Construir (acende no modo construção), Esc Menu.
- **Mochila no I** (Tab saiu). Consumíveis e equipamento fabricado em seções separadas; consumíveis esgotados somem (fruta e poção de cura ficam). O inspetor segue o mouse e o foco do teclado/controle e, para equipamento, diz o que ele substitui. Dica de uso no rodapé.

## Capturas

`docs/ui/direction/` (gerado por `tests/ui_direction_capture.gd`): HUD calmo e
em combate, Mochila em 1280x720, 1920x1080, 1366x768, 1024x768, em inglês e o
menu da sala.

## Fica para depois da aprovação

- Tela inicial e criação de personagem (`multiplayer_hud.gd`, `front_style.gd`, `lobby_art.gd`) ainda usam o dourado antigo.
- Bancada, construção, árvore de poderes e ficha herdam os componentes novos, mas não foram revisados um a um.
- Os ícones pintados de itens (`assets/ui/icons`) continuam; trocá-los por um conjunto próprio é um passo à parte.

## Expansão para os demais menus (aprovada)

- **Bancada** (`craft_menu.gd`): lista compacta à esquerda (número, ícone, nome, custo, etiqueta de estado) e detalhe à direita (estação · nível, efeito, custo "tenho/preciso" por recurso, motivo do bloqueio, Fabricar · J e Equipar · I). O detalhe acompanha o mouse; ↑/↓ e Enter também navegam e fabricam. Estações fechadas mostram um cadeado vetorial, não emoji. Itens já feitos aparecem em tom neutro, sem alerta.
- **Poderes** (`talent_window.gd`): grade real, com uma coluna por ramo e uma linha por nível (NV 1/3/5/7/10). A linha da subclasse é marcada; as fileiras fechadas ficam apagadas. Contorno claro = pode aprender agora; borda da cor da classe = já aprendido. O grau aparece como "1/3". Enter aprende o poder em foco.
- **Construção** (`build_mode.gd`): a barra fica embaixo ao centro, no lugar do bloco de vitais (que se esconde durante o modo). O estoque vai no rodapé da barra, para nada vazar da tela.
- **Tela inicial / multiplayer** (`multiplayer_hud.gd`, `front_style.gd`): coluna editorial à esquerda (rótulo, título em serifa, régua), modos como linhas com ícones de linha (mundo, pessoas, seta), entalhe de pergaminho no escolhido e duplo clique para seguir. O mundo aparece à direita sob um véu carvão. O botão principal é musgo e o seletor PT/EN é só texto sublinhado. As constantes `GOLD`/`GOLD_BRIGHT` de `front_style` agora guardam pergaminho/osso, o que estende o tema à seleção e à criação de herói sem tocar no layout delas.

Capturas: `docs/ui/direction/08_bancada.png`, `08b_bancada_forja.png`, `09_poderes.png`, `10_construcao.png`, `11_tela_inicial.png`, `12_confirmacao_heroi.png`.
