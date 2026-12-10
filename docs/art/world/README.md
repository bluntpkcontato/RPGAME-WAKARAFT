# Passe visual do mundo

`before/` e `after/` são capturas dos mesmos 14 pontos, feitas pelo
`tests/world_tour.gd`. `before_after.png` mostra as duas lado a lado.

| Pasta | Conteúdo |
|---|---|
| `after_night/` | Os mesmos pontos à noite |
| `places/` | Os lugares novos do ermo |

Para gerar as capturas de novo (sem `--headless`):

```
godot --path . --script tests/world_tour.gd -- <pasta> [day|night] [places]
```

Média de ~7 ms por frame, a mesma de antes do passe.

## O que entrou

- **`scripts/world/wilds.gd`**: natureza decorativa no mapa inteiro.
  - Ruído divide o terreno em quatro biomas:
    - floresta: pinheiros ao norte, folhosas ao sul;
    - campina com flores agrupadas por cor;
    - capim aberto com bosquetes;
    - área rochosa.
  - Margens do rio e da lagoa: juncos com taboa, pedras, seixos e nenúfares.
  - Tudo vai em MultiMesh por blocos de 28 m, cortados pela distância.
  - Cada planta ganha uma leve variação de cor.
  - Semente fixa: todos os jogadores veem o mesmo mapa. Nada passa pela rede e nada vai para o save.
  - Árvores e pedras grandes têm colisão, mas não bloqueiam construções: `clear_area` esconde a decoração debaixo de cada estrutura colocada.
- **`scripts/world/wild_places.gd`**: 14 lugares pequenos. São eles: acampamento abandonado, círculo de pedras, poço velho, carroça quebrada, santuário com velas, anel de cogumelos, colmeias, cabana em ruínas e clareira do lenhador.
- **`scripts/world/ambient_life.gd`**: vida local em cada jogador, que só existe perto da câmera:
  - de dia, borboletas nas campinas e libélulas na água;
  - à noite, vaga-lumes;
  - bandos de pássaros em V cruzando o céu;
  - círculos de peixe na água.
- **`shaders/ground.gdshader`**: sombras de nuvens que se movem, areia molhada em volta da lagoa e pontinhos de flores no chão.
- **`scripts/world/frontier.gd`**:
  - Os octógonos verdes dos lotes viraram anéis de pedras com estacas e fita vermelha.
  - A lagoa ganhou leito redondo, sem os cantos escuros.
- **Luz** (`day_night_lighting.gd`, `main.tscn`): menos névoa de dia, um pouco mais de saturação e contraste.

## Limitações

- Os lugares usam os kits Kenney que já estão no projeto, mais formas low-poly. Os modelos do survival-kit têm uma paleta salmão clara que não combina totalmente com o resto. Modelos próprios (tenda, carroça, poço) ficariam melhores.
- Os lugares são só decoração: não têm saque nem interação. Dá para ligar eventos ou mobs neles depois (`Wilds.places` guarda o tipo e a posição de cada um).
