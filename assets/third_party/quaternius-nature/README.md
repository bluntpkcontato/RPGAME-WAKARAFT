# Vegetação / Vegetation — Quaternius Standard

Autor / Author: **Quaternius**. Pack: **Stylized Nature MegaKit — Standard**.
Licença / License: **CC0 1.0**, preserved in `License_Standard.txt`.

- Página original / Original page: https://quaternius.itch.io/stylized-nature-megakit
- Distribuição pelo autor / Author's distribution: https://opengameart.org/content/stylized-nature-megakit
- Arquivo / Archive: https://opengameart.org/sites/default/files/stylized_nature_megakitstandard.zip
- SHA-256: `298f6732b872e4cf7b30e6e7abf9641c7f6dc6b326df37ac089533ed7e3d58c9`
- Data de obtenção / Retrieved: 2026-12-10.

14 modelos selecionados / 14 selected models: CommonTree 1–3, Pine 1–3,
TwistedTree 1, DeadTree 1, Bush Common, Bush Common Flowers, Fern 1,
Clover 1, Flower 3 Group, Flower 4 Group. Arquivos glTF/bin e texturas
originais; nenhum shader pago do autor foi incluído.

Original glTF/bin files and textures; no paid Source-edition shaders included.

## Adaptação / Adaptation

`scripts/world/stylized_nature.gd` normaliza altura em metros, preserva as
superfícies e transformações, aplica materiais próprios e gera LODs compartilhados.
As folhas dos atlas `_C` recebem a paleta do bosque pela intensidade da textura.
As texturas têm mipmaps e limite de importação de 1024 px; os PNGs originais
permanecem preservados. O capim é geometria própria (`meadow_mesh.gd`).

The loader normalizes heights to metres, preserves surfaces/transforms, applies
project-authored interactive materials and generates shared LODs. Colored `_C`
leaf atlases are recolored from texture intensity. Textures use mipmaps and a
1024 px import limit; original PNGs are retained. Grass geometry is project-authored.

Vento, reação à passagem, recuperação do capim e recorte das copas são efeitos
visuais locais. Corte, coleta, colisões e renascimento continuam usando os
sistemas existentes de recursos e autoridade do servidor.

Wind, player bending, grass recovery and canopy cutaways are local visuals.
Harvesting, collision and regrowth retain the existing server-authoritative systems.
