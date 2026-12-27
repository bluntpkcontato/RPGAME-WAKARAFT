# Regra para todo mundo novo

Pedido do dono em 27/12/2026: o relevo não pode prender o passo nem engolir poder, em mundo nenhum, e todo mapa tem o que coletar e o Elfo. Vale para o Mundo Sombrio e para qualquer mapa depois dele.

`tests/new_world_rules_smoke.gd` roda em segundos e reprova um mapa novo que esqueça algum destes itens.

1. **Mapa:** `scripts/world/<nome>_map.gd` com `static func holds(...)`, trilhas e altura. Acrescente o nome em `WorldTerrain.REALMS` e em `WorldTerrain.realm()`.
2. **Relevo:** chame `WorldTerrain.mark_relief(corpo)` em todo corpo que seja chão ondulado. É essa marca que faz herói e bicho subirem sem travar e golpe, projétil e área passarem pela ondulação. Pedra, parede e casa **não** levam a marca: continuam barrando.
   - Movimento novo (investida, montaria, forma): use `ride()` antes do `move_and_slide()` e `settle()` depois.
   - Poder novo: compare alturas com `level_with()` e só pare em morro com `hill_ahead()`. Nunca use diferença de `y` fixa.
   - Ladeira de trilha até 58° se anda; acima disso é penhasco.
3. **Coleta:** uma função com o nome do mapa em `scripts/world/land_harvest.gd`: madeira, pedra, fibra, cogumelo, fruta e minério, com a cara do lugar. Nada de "bolinha", nada dentro de pedra nem em cima de onde bicho nasce.
4. **Elfo:** uma linha em `REALMS` de `scripts/world/region_elf.gd`. Ele anda sozinho pelas trilhas do mapa e já aparece no minimapa.
5. **Bichos:** ponto de nascimento sempre livre. Encontro novo entra no **fim** de `WILD_ENCOUNTERS`, porque o save usa a posição na lista. Comum aguenta perto de 10 s do golpe básico; chefe de grupo usa `party_health`.
6. **História:** missões num arquivo próprio, como `desert_story.gd`, e rumores em `rumors.gd`.

## Testes a rodar no mapa novo

| Teste | O que garante |
| --- | --- |
| `new_world_rules_smoke` | nada da lista acima foi esquecido |
| `relief_rules_smoke -- <mapa>` | andar em toda direção sem travar; golpe e projétil passam pela ondulação |
| `land_harvest_smoke` | quantidade, espaço livre e coleta |
| `elf_everywhere_smoke` | o Elfo anda, não trava e abre a loja |
| `spawn_room_smoke` | nenhum bicho nasce dentro de pedra |
| `mob_balance_probe` | segundos para vencer e golpes para cair |
