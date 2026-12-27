# Bichinhos (pets que viram montaria)

| Peça | Para quê |
|---|---|
| `scripts/game/pets.gd` | lista dos bichos (`LIST`), quem tem qual, onde pode montar, o selvagem da hora, iscas e a missão do Tico |
| `scripts/world/wild_creature.gd` | o selvagem: assusta com corrida, doma segurando E |
| `scripts/player/companion.gd` | pet atrás do herói e troca pela montaria |
| `scripts/player/creature_visual.gd` | corpo e passo; `scripts/player/rider_pose.gd` é a pose sentada |
| `scripts/combat/poof.gd` | a fumaça |
| `tools/blender/creature_prep.py`, `creature_paint.py`, `creature_rig.py` | limpar a malha do Tripo, pintar pela folha, esqueleto e animações |

Bicho novo: rodar os três scripts com o nome, pôr em `LIST`, e o m/s do passo em `WALK`/`RUN`.
Os 8 crus estão em `docs/art/creatures/*.npz` e os 8 estão no jogo. Retratos da mochila: `tools/blender/creature_icons.py`.

- **Aeralon** voa: Espaço decola e sobe, Ctrl desce e pousa, G pousa e desmonta (`_tick_flight` em `player_controller.gd`, teto `FLY_TOP`).
  No ar não luta e os inimigos do chão não alcançam; clipes `hover` e `glide`.
- **Aquorim** nada: entra na água montado, boia em `DRAFT`, dá para montar sem sair da água; clipe `swim`.
- `fly` e `swim` em `LIST` são a velocidade no ar e na água; `speed`, no chão.
- Qual anda ao lado: seção Bichinhos na mochila (`request_active`). Selvagens só nos lugares de `PLACES`.

## Domar

| Bicho | Quando | Isca | Onde |
|---|---|---|---|
| Aeralon | manhã | 4 membranas de asa | Vigia e arredores |
| Terragorn | manhã | 4 cristais | Caverna do Ferro |
| Floragon | manhã | 4 cogumelos | Bosque |
| Vulpixor | tarde | 2 ferrões incandescentes | Ruínas |
| Aquorim | tarde | 3 peixes crus | Lagoa |
| Lumira | tarde | 2 favos de mel | Clareira, Pomar |
| Umbralisk | noite | 4 carnes | Cachoeira, Brejo |
| Voltzir | noite | 1 condensador de energia | Baixada, Vigia |

- A isca sai da mochila do grupo ao domar (`tame`, no anfitrião). Fugir não gasta.
- Manhã = amanhecer + 1ª metade do dia; tarde = 2ª metade; noite = entardecer + noite (`hour()`). Passou a hora, some.
- Rumor (`rumors.gd`, campo `pet`) ou ver o bicho de perto grava `pet_clues`: a mochila passa a mostrar hora, lugar e isca.
- Missão **Pegadas douradas** (`first_mount`, com o Tico): duas pegadas (`pet_track.gd`) e uma Lumira mansa no Bosque a qualquer hora, por 3 frutas.
  Se fugir, volta em segundos. Quem estiver a até 60 m ganha uma também.

Testes: `tests/pets_quest_smoke.gd` (missão e rumores), `tests/pets_smoke.gd`, `tests/pets_powers_smoke.gd` (cada um monta, voo, nado), `tests/pets_indoor_smoke.gd` (castelo e cavernas), `tests/pets_armor_capture.gd` (cada set montado), `tests/pets_network_smoke.gd` (host/client), fotos em `tests/pets_capture.gd` e `tests/pets_all_capture.gd` (todos, voo, nado, mochila).
Rascunho a balancear: velocidade, galope, `CHANCE` de aparecer por parte do dia, iscas (`treat`) e recompensas da missão.
