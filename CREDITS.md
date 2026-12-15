# Créditos dos assets

Todos baixados do itch.io em dezembro de 2026.

## Modelos 3D

| Asset | Autor | Licença | Uso no jogo |
|---|---|---|---|
| Policial e terrorista | Próprios do projeto | — | Modelados, rigados e animados em código no Blender por `tools/blender/build_characters.py` (`assets/characters/*.glb`) |
| [Free CC0 Guns & Explosives Pack](https://3dmodelscc0.itch.io/free-cc0-guns-explosives-pack) | 3DModelsCC0 | CC0 | Armas, C4 e granadas (`assets/weapons/`: inclui Luger, Grease Gun, frag, flashbang, smoke e molotov) |
| [Low Poly Military Base Pack](https://zsky2000.itch.io/military-base-pack) | Zsky (@Zsky_01) | **CC BY 4.0, atribuição obrigatória** | Caixas, barris, contêineres, sacos de areia (`assets/props/`) |

## Sons

| Asset | Autor | Licença | Uso no jogo |
|---|---|---|---|
| [High-Quality Gun Sound Effects Pack](https://capbuugames.itch.io/high-quality-gun-sound-effects-pack) | Capbuu Games | Gratuito, sem licença declarada | Tiros de pistola, SMG, fuzil, escopeta, sniper |
| [Toolbox SFX: Free Starter](https://arcadeuiforge.itch.io/toolbox-sfx) | arcadeuiforge | Uso comercial livre, crédito apreciado, não revender o pack | Recarga, impactos, passos, interface, C4 |
| [20 Free Explosion Sounds](https://roots-force.itch.io/20-free-explosion-sounds) | RootsForce | Gratuito, sem licença declarada | Explosão da C4 |

O som de "arma vazia" continua sintetizado (`tools/gen_sfx.py`).
Os sons foram cortados, convertidos para mono e normalizados por `make_sfx.py`.

Sons das granadas (`nade_throw`, `nade_bounce`, `flash_bang`, `smoke_hiss`, `fire_ignite`): sintetizados por `tools/gen_sfx_nades.py` (originais).

Mapas Vila, Medina, Depósito e Metrô, suas texturas (`tools/gen_textures_maps.py`) e os objetos de `assets/props/custom/` (`tools/blender/build_props.py`): originais do projeto.

Personagens (`assets/characters/terror.glb`, `police.glb`): modelos fornecidos pelo autor do jogo, reduzidos, rigados e animados por `tools/blender/rig_custom_chars.py` (originais em `F:\Strike Go\downloads\chars_src`, fora do repositorio).

Vozes (`assets/voice/`): 49 falas do pacote "Dublagem PT-BR" fornecido pelo autor do jogo, convertidas por `tools/import_voices.py`. Origem e licenca ainda nao confirmadas: o pacote e uma dublagem das falas de radio do Counter-Strike. Confirmar a permissao dos dubladores antes de publicar o jogo.

Arte da tela de carregamento (`assets/ui/splash_bg.jpg`): fornecida pelo autor do projeto. Imagens dos mapas (`assets/ui/maps/`): renderizadas do próprio jogo.
