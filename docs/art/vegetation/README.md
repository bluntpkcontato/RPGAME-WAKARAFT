# Vegetação estilizada / Stylized vegetation

Direção: floresta de fantasia com copas recortadas, verdes musgo/oliva,
samambaias e trevos baixos, capim curvo em manchas e trilhas legíveis.

Direction: fantasy woodland with textured canopy silhouettes, moss/olive greens,
low ferns and clover, curved patchy grass and readable paths.

## Implementação / Implementation

- 14 modelos gratuitos CC0 do Quaternius; origem e licença em
  `assets/third_party/quaternius-nature/README.md`.
- Árvores do acampamento, fronteira e natureza distante compartilham a família visual.
- Capim reage aos pés e recupera sua forma em cerca de 1,15 s; teleporte limpa o rastro.
- Copas que encobrem o herói são recortadas; troncos e árvores coletáveis mantêm colisão.
- MultiMesh por região, LODs, cache de malhas, mipmaps e antisserrilhado 2×.
- A vegetação removida para construir mantém transformações invertíveis para os shaders.

The new family spans camp, frontier and wilds. Grass responds to footsteps and
recovers in about 1.15 seconds; teleporting clears the wake. Canopies reveal an
occluded hero. Region batches, shared mesh caches, LODs, mipmaps and 2× MSAA keep
the presentation suitable for the Compatibility renderer. Building clearance
retains invertible transforms for the displacement shaders.

## Validação / Validation

- `tests/vegetation_smoke.gd`: imports, units, surface textures, shared meshes,
  chopping, resource award, regrowth, grass recovery and teleport reset.
  Building clearance needs the real renderer (headless dummy has no transform readback).
- `tests/exploration_smoke.gd`: harvesting, fruit, movement, jump, dash,
  obstacle collision, save and resume.
- `tests/vegetation_capture.gd`: fixed isometric and action camera screenshots
  in `final/`, independent of mouse movement.
- Project reference checker: no missing references.

O teste de passeio de 14 pontos, antes do ajuste final de cobertura e MSAA,
mediu em média 11,1 ms/quadro na RTX 3050 Laptop com Compatibility em 1280×720.
É uma amostra local curta; não é garantia de desempenho em outras máquinas.
A câmera do passeio antigo responde ao mouse, portanto não representa um
benchmark rigoroso de antes/depois. Use as capturas fixas para revisão visual.

The 14-location tour before the final coverage/MSAA pass averaged 11.1 ms/frame
on the local RTX 3050 Laptop at 1280×720, Compatibility. This is a short local
sample, not a cross-device performance guarantee. The old tour camera accepts
mouse movement, so it is not a rigorous before/after benchmark.
