# Continuidade de animação / Animation continuity

Referência: os heróis existentes de Ecos do Ermo. Preservar identidade e equipamento; complementar os movimentos. Diagnóstico local de 10/12/2026, sem alteração dos atlases existentes.

## Inventário medido / Measured inventory

Quadros por direção declarados nos arquivos `<hero>_atlas.json`:

| Herói / Hero | Repouso / Idle | Caminhada / Walk | Corrida / Run | Sequência atual de corrida / Current run sequence |
|---|---:|---:|---:|---|
| Sigrid | 1 | 2 | 1 | Sem ciclo; alterna corrida e caminhada / No cycle; alternates run and walk |
| Haldor | 1 | 1 | 3 | 0, 2, 1, 2 |
| Runa | 1 | 1 | 3 | 0, 2, 1, 2 |
| Bjorn (druid) | 1 | 1 | 1 | Sem ciclo; alterna corrida e caminhada / No cycle; alternates run and walk |

O fallback de `sprite_hero_visual.gd` usa a primeira linha de caminhada quando falta um ciclo de corrida. Alternar ações não garante alternância anatômica das pernas. A existência de três linhas também exige revisão visual: contagem não comprova qualidade da passada.

The renderer's single-run-frame fallback uses the first walk row. Alternating actions does not guarantee alternating anatomical legs. Three rows still require visual review.

## Primeira entrega / First deliverable: Sigrid

1. Preservar `sigrid_run_8dir_v1.png` como passada A.
2. Produzir `sigrid_run_8dir_v2.png`: passada B, pernas opostas em cada vista, braço livre em contrapeso. Não espelhar o personagem inteiro.
3. Produzir `sigrid_run_8dir_v3.png`: passagem entre apoios, pernas próximas e joelho em avanço. Conferir se basta para as duas metades do ciclo; criar passagem oposta separada se necessário.
4. Depois da revisão, configurar `run: [0, 2, 1, 2]` no construtor somente se as três pranchas formarem esse ciclo. Não registrar índices de imagens ainda ausentes.
5. Gerar atlas com o construtor existente e revisar as oito direções em movimento, na escala nativa de 68 px e dentro do jogo.

Preserve stride A, draw the opposite stride B and a passing frame, then configure playback only after reviewing the actual drawings. Never mirror the entire equipped character to fake an opposite stride.

## Restrições / Locks

- Mesma identidade, rosto, proporções, pintura, luz, paleta e equipamento da referência aprovada.
- Mesma câmera e direção por célula; a prancha fonte e o atlas final têm mapeamentos distintos no construtor. Conferir a vista SW da Sigrid antes de aplicar espelhamento automático a uma prancha nova.
- Arco na mesma mão anatômica; aljava, corda e adaga nos mesmos lados.
- Manter escala e centro do tronco estáveis; a passada pode alterar o ponto de contato dos pés, sem deslocar o personagem inteiro entre quadros.
- PNG com alfa real; sem fundo, xadrez desenhado, sombras no chão ou texto.
- Sem cortes, membros extras, peças que desaparecem ou troca de pé de apoio inconsistente entre vistas.

Same identity, camera, palette, equipment and anatomical handedness. Stable body scale and torso anchor, true alpha, no clipping or unintended equipment changes. Review every facing before import.

## Estado / Status

A geração da passada B foi tentada com a prancha de corrida e a referência enviada pelo usuário. A ferramenta retornou `usage_limit_reached`; nenhum quadro novo foi produzido. O pedido reproduzível está em `sigrid/prompts/run_stride_b.txt`. Os arquivos atuais permanecem como estavam no início deste trabalho.

Stride B generation was attempted using the run sheet and the user's identity reference. The image tool returned `usage_limit_reached`; no new frame has been generated. Reproducible prompt: `sigrid/prompts/run_stride_b.txt`.
