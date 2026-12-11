# Conjuntos de câmera / Camera sprite sets

Direção confirmada pelo usuário: terceira pessoa sobre o ombro, vendo sobretudo costas e laterais; câmera elevada exige oito direções vistas de outro ângulo. Não reutilizar uma única projeção para ambas sem revisão.

## Evidência do projeto

`scripts/camera/isometric_camera.gd`: `topdown_pitch_deg = 48.0`, inclinação variável (15–82 graus em `current_pitch_deg`), construção com alvo de 67 graus. Modo sobre o ombro: distância padrão 4.8 m, FOV 58 graus, pivô na altura 1.56 m e inclinação ajustável. Os valores são padrões do script, não uma medição de captura em execução ou garantia de ausência de overrides na cena.

## Contrato de produção

- `shoulder`: perspectiva baixa; prioridade para costas, diagonais traseiras e laterais. A prancha piloto pediu aproximadamente 10 graus para baixo como referência artística, não como valor fixo de runtime.
- `topdown48`: câmera elevada de referência de 48 graus, maior visibilidade do topo de cabeça/ombros e encurtamento do corpo na projeção.
- Em cada conjunto: oito direções relativas à câmera, S, SW, W, NW, N, NE, E, SE; as mesmas ações e fases temporais. Não confundir direção do personagem com fase da animação.
- Não espelhar o herói inteiro para produzir uma direção ausente: espada/escudo/arco/cajado devem manter lados anatômicos.
- Inclinação contínua da câmera ainda requer definir seleção/transição entre conjuntos e verificar extremos. Dois conjuntos não cobrem automaticamente todos os ângulos possíveis.

## Pranchas piloto geradas

Ferramenta nativa de imagens, referência `haldor/direction_sheets/haldor_idle_8dir_v1.png`, edições preservando identidade/roupa/armas, grade 4x2, direções solicitadas acima, alfa transparente, sem chão/sombra/texto.

- `haldor/drafts/haldor_idle_topdown48_8dir_candidate_v1.png`: prompt pediu oito vistas da câmera elevada 48 graus, repouso com espada direita/escudo esquerdo. Projeção mais elevada visível; a quarta célula aponta para a diagonal traseira direita em vez de NW. Ainda não é uma prancha de oito direções validada.
- `haldor/drafts/haldor_idle_shoulder_8dir_candidate_v1.png`: prompt pediu oito vistas de câmera baixa aproximadamente 10 graus, mesmo equipamento e roupa. Projeção baixa visível; a quarta célula também repete a diagonal traseira direita. Precisará corrigir direção, escala/âncora e conferir proporções antes da integração.

## Ataques de costas/lateral já salvos

Cada herói tem `drafts/<hero>_attack_back_side_phases3_v1.png`, gerado com sua prancha original de ataque: três colunas (preparação, execução, recuperação); linha superior de costas em três quartos e inferior lateral elevada. A lateral gerada conserva algum três-quartos; revisar câmera, perspectiva e anatomia. Haldor: espada direita/escudo esquerdo; Runa: cajado direito/mão livre esquerda; Sigrid: arco esquerdo/puxada direita, flecha ausente após soltura; Bjorn: cajado nas duas mãos, preservar desenho pixelado sem arco mágico externo. São candidatos, sem alteração dos atlases ou do seletor de câmera em runtime.
