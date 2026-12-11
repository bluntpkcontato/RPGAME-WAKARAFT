# Repouso elevado: Runa, Sigrid e Bjorn

Pedido: uma prancha semelhante à imagem de Haldor fornecida pelo usuário para todos os personagens. Geradas pela ferramenta nativa de imagens com o Haldor como referência de câmera/grade, e a prancha idle original de cada personagem como referência de identidade/roupa/equipamento.

## Arquivos

- Runa: `runa/drafts/runa_idle_topdown_8dir_v3.png` (câmera corrigida e nova passagem de remoção de fundo). `v1` é mais baixa; `v2` tem fundo parcialmente opaco, rejeitado para importação.
- Sigrid: `sigrid/drafts/sigrid_idle_topdown_8dir_v1.png`.
- Bjorn: `druid/drafts/druid_idle_topdown_8dir_v1.png`.
- Haldor já existente: `haldor/drafts/haldor_idle_topdown48_8dir_candidate_v1.png`.

As novas pranchas têm oito figuras em grade 4x2, 1536x1024. São referências candidatas de repouso, não ciclos temporais de animação ou atlases de runtime.

## Prompts e restrições

Prompt comum: replicar a projeção elevada aproximada de 48–55 graus, escala, enquadramento e grade 4x2 do Haldor enviado; preservar identidade e estilo da referência do herói; oito direções solicitadas S/SW/W/NW/N/NE/E/SE; neutral idle; alfa real, sem chão/sombra/texto/xadrez. Runa: cajado com cristal azul na mão direita, trança/rabo roxo com detalhe azul, capa cinza/azulada e túnica violeta. Sigrid: arco na esquerda, cabelo loiro trançado, capa/tabardo verdes, aljava/mochila/corda/adaga. Bjorn: cabelo vermelho, tatuagens/espiral, capa oliva, couro/peles, cajado nas costas e mãos livres; preservar textura pixelada.

Runa v2: corrigir apenas a projeção para maior visibilidade do topo de cabeça/ombros e encurtamento do corpo. Runa v3: remover fundo branco/cinza com alfa zero fora das silhuetas, preservando desenhos/grade/cores.

## Revisão antes de importação

Direções e inclinação ainda variam: Runa e Sigrid repetem uma diagonal frontal em vez de mostrar SW claramente; alguns perfis permanecem em três quartos. Conferir mãos, lados dos equipamentos/tatuagens, escala e âncoras. Não espelhar equipamento anatômico como correção automática. A geração não garante ângulo matemático exato. Amostras de fundo dos primeiros PNGs foram verificadas; Runa v2 falhou e não deve ser usada. Nenhum atlas existente foi substituído.
