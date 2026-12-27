# Auditoria de desempenho — Ecos do Ermo

**20/12/2026 • Godot 4.7.2 Forward+ / Vulkan • AMD Ryzen 7 5800H • NVIDIA GeForce RTX 3050 Laptop.**

## Resultado e metodologia

O projeto foi alterado sem reduzir configuração gráfica, densidade do cenário, geometria dos modelos, texturas ou contornos anime. Encontrou-se um problema preexistente: npc_rest.gd desativava os NPCs e alguns inimigos distantes. A versão entregue remove essa suspensão lógica.

Foi realizado profiling real antes das alterações, via Performance, métricas de viewport, RenderingServer e --gpu-profile. Em seguida foi feito A/B controlado com simulação ativa nos dois lados: live_reference desliga culling visual e chunking de terreno, live_optimized liga ambos. Outras melhorias (xray transparente, AABB, cache) existem nos dois lados. Ambos usam 44 NPCs; no combate, 8 inimigos. O spawn automático foi adiado APENAS no teste controlado para nivelar a população; a sessão natural continua com seus spawns. Resolução 1280×720, escala 3D 1,25 (1600×900), qualidade High, MSAA 4×, VSync desligado e FPS ilimitado. Warm-up 30 frames; 60 frames medidos por cenário.

Média aritmética das médias de floresta, estrada, porto e combate: 28,3 → 48,5 FPS, aproximadamente +71,5%. Cidade fora desta média devido a referência atípica de 8,4 FPS e GPU 110,9 ms. O teste de referência não terminou a amostra do companheiro.

### Comparativo controlado (referência viva → versão atual)
| Cenário | FPS médio | Ganho | FPS mínimo | 1% low | Frame médio ms | P99 ms |
|---|---:|---:|---:|---:|---:|---:|
| cidade | 8,4 → 38,7 | 361,8% | 6,0 → 32,5 | 6,0 → 32,5 | 119,23 → 25,82 | 166,03 → 30,73 |
| floresta | 28,6 → 52,7 | 84,2% | 23,2 → 46,9 | 23,2 → 46,9 | 34,93 → 18,96 | 43,09 → 21,33 |
| estrada | 23,8 → 43,1 | 81,0% | 15,3 → 32,1 | 15,3 → 32,1 | 41,97 → 23,19 | 65,20 → 31,14 |
| porto | 31,2 → 55,0 | 76,1% | 27,2 → 46,8 | 27,2 → 46,8 | 32,02 → 18,18 | 36,71 → 21,35 |
| combate | 29,5 → 43,2 | 46,6% | 20,1 → 21,5 | 20,1 → 21,5 | 33,90 → 23,13 | 49,70 → 46,41 |
| companheiro | — → 63,6 | — | — → 53,9 | — → 53,9 | — → 15,72 | — → 18,55 |

| Cenário | Draw calls | Primitivas visíveis | Objetos renderizados | Draw calls sombras | Primitivas sombras |
|---|---:|---:|---:|---:|---:|
| cidade | 219 → 240 | 794091 → 577328 | 224 → 248 | 656 → 620 | 3346031 → 2452540 |
| floresta | 134 → 130 | 976561 → 746476 | 144 → 146 | 310 → 320 | 1319313 → 894639 |
| estrada | 246 → 260 | 1075674 → 858786 | 260 → 282 | 344 → 377 | 1535450 → 1147245 |
| porto | 39 → 45 | 521281 → 299954 | 39 → 45 | 71 → 79 | 919238 → 466358 |
| combate | 193 → 188 | 1362853 → 1131339 | 212 → 208 | 356 → 348 | 2062527 → 1634975 |
| companheiro | — → 187 | — → 1129619 | — → 203 | — → 337 | — → 1627930 |

| Cenário | CPU render ms | GPU render ms | RAM Godot MiB | VRAM MiB | Script visual ms | Perfil sombras ms |
|---|---:|---:|---:|---:|---:|---:|
| cidade | 2,25 → 1,79 | 110,87 → 11,42 | 635,3 → 597,6 | 2215,3 → 2214,2 | 0,901 → 0,636 | 10,76 → 0,51 |
| floresta | 1,54 → 1,44 | 16,70 → 9,20 | 642,9 → 605,1 | 2215,5 → 2216,0 | 0,740 → 0,574 | 4,21 → 0,86 |
| estrada | 1,79 → 1,62 | 18,89 → 9,25 | 643,5 → 605,9 | 2217,7 → 2215,9 | 0,877 → 0,759 | 3,35 → 0,70 |
| porto | 1,05 → 0,98 | 15,75 → 8,83 | 643,4 → 605,7 | 2215,9 → 2215,7 | 0,721 → 0,575 | 2,57 → 0,25 |
| combate | 1,76 → 1,65 | 16,53 → 10,04 | 650,6 → 612,3 | 2221,2 → 2219,8 | 0,919 → 0,808 | 3,46 → 1,14 |
| companheiro | — → 1,63 | — → 10,23 | — → 613,1 | — → 2219,9 | — → 0,763 | — → 1,20 |

O chunking elevou algumas draw calls porque as seções são independentes, mas reduziu significativamente primitivas visíveis e de sombra. RAM rastreada caiu cerca de 38 MiB em condições controladas; VRAM praticamente igual, pois texturas e modelos continuam residentes.

### FPS original (carga diferentes; não são A/B equivalente)
| Cenário | Original congelava NPCs | Só render otimizado, ainda congelando | Mundo vivo natural, antes de remover xray transparente | Final controlado |
|---|---:|---:|---:|---:|
| cidade | 53,2 | 73,3 | 34,3 | 38,7 |
| floresta | 47,3 | 70,2 | 39,3 | 52,7 |
| estrada | 46,2 | 68,4 | 33,0 | 43,1 |
| porto | 62,3 | 94,5 | 42,4 | 55,0 |
| combate | 59,7 | 69,1 | 40,6 | 43,2 |

O segundo estágio não é a entrega: mantinha a suspensão lógica antiga. O mundo vivo natural acumulou até 40 inimigos. A versão final é mais eficiente sob simulação equivalente, mas não supera o FPS original em todos os casos, pois agora executa trabalho que antes interrompia. Não se deve anunciar o ganho intermediário como o resultado final.

## Código implementado
- world_terrain.gd: patches gráficos de 48 m usando os mesmos vértices, normais e UVs, material único e colisão trimesh integral intacta. Frustum do renderer descarta patches independentemente.
- wilds.gd: AABB conservador das instâncias originais por chunk, objetos escondidos abaixo do terreno não ampliam caixas; preserva instancing, coleta, colisores e distribuição; libera lotes temporários.
- npc_rest.gd: deixa de alterar process_mode dos NPCs/inimigos; conserva apenas a política de sombras de pequenos enfeites preexistente.
- visual_sleep.gd, created_hero_visual.gd, tripo_npc_visual.gd, mob_model_visual.gd: suspensão visual com margem para possíveis sombras e volume na direção da luz solar; relógios de locomotion avançam em modo manual. Ações complexas, pesca, golpes e bone poses relevantes ficam ativos. Rig visual não controla simulação ou colisões. Não há desaparecimento forçado de casters.
- wagon_caravan.gd: mantém fase da roda/cavalo, trajeto, tempo, velocidade e colisão independentes das escritas visuais; acorda inclusive quando parada.
- npc_uniform.gd / village_life.gd / created_hero_visual.gd: elimina passe xray anteriormente transparente, conservando contorno/stencil e silhueta do jogador.
- foliage_interaction.gd e mob_model_visual.gd: atualizações de shader somente quando valores mudam e cache de busca de asas Zoifly.
- perf_counters.gd: métricas opcionais de GDScript, padrão desligado.

## Técnicas preservadas ou não aplicadas
Frustum, GPU skinning e LOD de GLB já são nativos; vegetação já usa MultiMesh por chunks de 28 m e grade de coleta; vila/porto têm batching estático por material; VFX já têm pool com MultiMesh. Atlas e recursos de texturas compartilhados existentes foram preservados. Não forcei LOD extra de corpos (projeto tinha problemas de cabelo/roupa atravessando a malha no LOD), não reduzi sombras ou resolução, não apliquei occluders a árvores e geometria com fade. HLOD, atlas de GLB, occluders exclusivos de estruturas opacas, batching adicional e streaming assíncrono completo exigem outra fase de validação; o preload existente evita travar no primeiro spawn.

## Validação
- visual_sleep_smoke.gd: PASS no renderer real. NPC Tripo e modular dormem visualmente, relógio avança, ciclo recomeça no estado correto, NPC próximo protegido pela margem de sombra. A última verificação confirmou a remoção do passe xray invisível sem perder a cadeia de contornos normais. Logs: perf-visual-test-last.log e perf-world-final.log.
- performance_world_smoke.gd: PASS. 229.600 triângulos originais; posições, UVs e normais de emendas iguais; collider original; raycast do terreno correto; 14 NPCs remotos se moveram, carroça continuou na rota, espírito companheiro ativo.
- Perfis de execução real não registraram erros de script nos benchmarks completos. Avisos de RIDs/Texture ao encerrar já estavam presentes antes e continuam; investigar limpeza de recursos.

## Limitações e próximos gargalos
Amostra curta: com 60 frames o 1% low equivale ao pior frame, não há garantia estatística de estabilidade. Contadores de RAM são memória estática do Godot, VRAM é memória relatada pelo renderer; não medem RSS total do processo nem percentuais de utilização de CPU/GPU. A consulta CIM foi negada. Primitivas do viewport são predominantemente triângulos; objetos renderizados são instâncias gráficas, não entidades de gameplay. Script visual mede apenas GDScript (não inclui custo nativo de AnimationMixer/Skeleton3D/GPU skinning); sombra em ms é média aproximada das amostras periódicas CLI entre resultados. Não existe comparação pixel-a-pixel de cada ângulo, noite, caverna, efeitos e multiplayer.

Restantes: custo native de rig/acessórios visíveis, draw calls de roupas/armas, depth pre-pass, opaque pass, CPU/IA e colisões com acumulação de mobs. Medir em sessões de 5–10 minutos e perfis CPU por sistema; explorar índices espaciais de ameaças, streaming async seguro, HLOD de estruturas e occluders opacos; revisar efeitos fora da tela sem suprimir sua contribuição.

## Reprodução
Na raiz do projeto, com Godot 4.7.2:
```powershell
godot --path . --disable-vsync --gpu-profile --script res://tests/performance_audit.gd -- live_reference 60 controlled
godot --path . --disable-vsync --gpu-profile --script res://tests/performance_audit.gd -- live_optimized 60 controlled
godot --path . --disable-vsync --gpu-profile --script res://tests/performance_audit.gd -- natural 120
godot --path . --script res://tests/visual_sleep_smoke.gd
godot --headless --path . --script res://tests/performance_world_smoke.gd
```

Resultados brutos agregados: measurements.json. Os logs originais estão na raiz do projeto (perf-*.log).

